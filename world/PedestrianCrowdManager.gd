class_name PedestrianCrowdManager
extends Node3D
## BOILER DOWN — student civilian crowd (client-local cosmetic simulation, no RPCs).
##
## Students walk a campus walk graph (Map's CampusPathGraph when present, else OSM walkways + generated
## sidewalks — see entities/npcs/crowd/WalkGraph.gd) between academic buildings and residence halls.
## They sense the synced enemies (group "enemies") and gunfire/explosions locally: flee along the graph away
## from the threat, cower when cornered, cheer when a sector is liberated, and thank players afterwards.
##
## Perf: structure-of-arrays simulation, staggered decisions, A* budget per frame, no physics bodies.
## Near LOD = pooled StudentRig instances (<= 24 within ~35 m of the camera), mid LOD = MultiMesh flipbook
## (StudentAppearance.build_lod_mesh) to ~150 m, culled beyond. Capsule MultiMesh fallback when the visual
## module is missing. Heights from a guarded world height method, else cached physics rays, else y=0.
##
## API (life_mount / tests):
##   setup(world:Node3D, opts:={})   opts: seed:int, max_agents:int, focus_provider:Callable, render:bool,
##                                         graph:RefCounted (pre-built WalkGraph), auto_process:bool
##   set_max_agents(n), get_agent_count(), get_agent_snapshot() -> Array[Dictionary]
##   trigger_panic(origin, radius), notify_sector_state(id, state), set_focus_positions(points)
##   step_simulation(delta)  (manual stepping for headless tests)

signal civilian_reaction(kind: StringName, pos: Vector3)

const WalkGraphScript: Script = preload("res://entities/npcs/crowd/WalkGraph.gd")
const SectorFallback: Script = preload("res://entities/npcs/crowd/SectorFallback.gd")
const CivilianLines: Script = preload("res://entities/npcs/crowd/CivilianLines.gd")
const STUDENT_APPEARANCE_PATH: String = "res://entities/npcs/visual/StudentAppearance.gd"
const OSM_LOADER_PATH: String = "res://world/osm/OsmCampusLoader.gd"

const ST_WALK: int = 0
const ST_IDLE: int = 1
const ST_FLEE: int = 2
const ST_COWER: int = 3
const ST_CHEER: int = 4
const ST_EVAC: int = 5
const ST_DORMANT: int = 6
const ST_SIT: int = 7      # on a bench seat (or a synthetic seat -> sit_ground)
const ST_LAWN: int = 8     # sitting / lying on a lawn
const ST_CHAT: int = 9     # standing in a chat circle
const STATE_NAMES: Array[StringName] = [&"walk", &"idle", &"flee", &"cower", &"cheer", &"evacuate", &"dormant", &"sit", &"lawn", &"chat"]
const SocialSpots: Script = preload("res://entities/npcs/crowd/CrowdSocialSpots.gd")
const PathWorkerScript: Script = preload("res://entities/npcs/crowd/CrowdPathWorker.gd")
const RigBuilderScript: Script = preload("res://entities/npcs/crowd/CrowdRigBuilder.gd")
const SIT_BENCH_R: float = 24.0        # free bench search radius on arrival
const SIT_PASS_R: float = 9.0          # passing a free bench mid-walk
const LAWN_R: float = 28.0
const SOCIAL_PASS_P: float = 0.0015    # per decide tick while walking solo
const SOC_APPROACH_SPEED: float = 1.1
const OFF_RETURN_SPEED: float = 1.2    # m/s an off-path agent drifts back onto its walkway
const GROUP_P: float = 0.26            # chance a new solo walker brings 1-3 friends
const SEED_SOCIAL_P: float = 0.12      # initial population already seated on benches / lawns
const GROUP_CHAT_PASS_P: float = 0.0015 # per decide tick: a walking group stops for a quick chat (~every 45 s)
const GROUP_SPEED: float = 1.25        # groups stroll
const LOD_POSES: Array[StringName] = [&"sit_bench", &"sit_ground", &"lie_lawn"]
const BENCH_RESCANS: Array[float] = [5.0, 15.0, 40.0]

const MOUNT_NONE: int = 0
const MOUNT_BIKE: int = 1
const MOUNT_SCOOTER: int = 2
const MOUNT_BOARD: int = 3

const PRESET_BUDGET: Dictionary = {"low": 60, "medium": 140, "med": 140, "auto": 140, "high": 260, "ultra": 400}
const HARD_MAX_AGENTS: int = 512

const THREAT_R: float = 25.0
const CALM_R: float = 34.0
const CORNER_R: float = 11.0
const BUBBLE_R: float = 170.0
const DESPAWN_R: float = 215.0
const NEAR_R: float = 35.0
const NEAR_MAX: int = 24
const MID_R: float = 150.0
const DECIDE_DIV: int = 4
const PATHS_PER_FRAME: int = 3
const RIG_BUILDS_PER_FRAME: int = 1   # synchronous fallback only (no WorkerThreadPool / rig_async = false)
const RIG_ASYNC_MAX: int = 3          # rig meshes built on worker threads at once
const RIG_ATTACH_PER_FRAME: int = 1   # finished rigs added to the tree per frame (main thread)
const BENCH_SCAN_NODES: int = 300     # scene nodes visited per frame by the incremental bench scan
const RIG_CACHE_MAX: int = 40
const RIG_FULL_R: float = 22.0         # near rigs on screen closer than this animate at full rate
const RIG_ONSCREEN_DOT: float = 0.45   # cos of the half-angle treated as on screen (generous vs the FOV)
const AABB_SLACK: float = 30.0
const HEIGHT_RAYS_PER_TICK: int = 48
const TRIP_MIN: float = 50.0
const TRIP_MAX: float = 420.0
const LAT_MAX: float = 0.9
const LAT_TIGHT: float = 0.3

const DENSITY_UNKNOWN: float = 0.75
const DENSITY_LOCKED: float = 0.4      # occupied sectors still read as inhabited (students hurry / hide at doors)
const DENSITY_CONTESTED: float = 0.65
const LOCKED_INSIDE_P: float = 0.3      # chance a door-huddler in a locked sector goes inside after a cower bout
const LOCKED_STAY_P: float = 0.5        # chance a door-huddler in a locked sector keeps hiding after a cower bout
const DENSITY_LIBERATED: float = 1.0
## Safe zones (HUB + Rest Stops): at least SAFE_MIN agents within SAFE_R regardless of sector state.
const HUB_POS := Vector3(0.0, 0.0, 10.0)
const SAFE_R: float = 120.0
const SAFE_MIN: int = 25
const SAFE_DENSITY: float = 0.9
const REST_STOPS_JSON := "res://data/reststops/stops.json"
## Time-sliced A*: one shared expansion budget per frame; long searches resume next frame.
const PATH_BUDGET_PER_FRAME: int = 300   # ~0.9 ms at ~3 us/expansion (was 3000 = up to 12 ms spikes); count-based, so deterministic
const PATH_MAX_EXPAND: int = 6000
const ASTAR_INFLIGHT_MAX: int = 4     # worker-thread A* searches in flight at once
const BUBBLE_MAX_PER_FRAME: int = 8     # bubble slots (spawn / despawn checks) worked off per frame
const LOCKED_HURRY: float = 1.4
const PANIC_MAX: int = 24
## CPU LOD (map_to_all_cpu_budget.md): movement full rate < TIER0_R, 1/4 rate < TIER1_R, 1/8 beyond.
const TIER0_R: float = 30.0
const TIER1_R: float = 80.0

const BARK_COOLDOWN: Dictionary = {
	&"civ_flee": 7.0, &"civ_cower": 8.0, &"civ_cheer": 2.5, &"civ_grateful": 14.0, &"civ_idle": 28.0,
}
const BARK_HEAR_R: float = 45.0

# --- configuration / environment ---
var _world: Node3D = null
var _setup_done: bool = false
var _render_enabled: bool = true
var _seed: int = 1337
var _rng := RandomNumberGenerator.new()
var _graph: RefCounted = null
var _max_agents: int = 140
var _focus_provider: Callable = Callable()
var _focus: PackedVector3Array = PackedVector3Array()
var _focus_explicit: bool = false
var _focus_timer: float = 0.0
var _frame: int = 0
var _time: float = 0.0

# --- SoA agent arrays ---
var _n: int = 0
var _px := PackedFloat32Array()
var _py := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _yaw := PackedFloat32Array()
var _seg_a := PackedInt32Array()
var _seg_b := PackedInt32Array()
var _seg_t := PackedFloat32Array()
var _seg_len := PackedFloat32Array()
var _lat := PackedFloat32Array()
var _state := PackedByteArray()
var _timer := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _walk_speed := PackedFloat32Array()
var _path: Array[PackedInt32Array] = []
var _path_i := PackedInt32Array()
var _dest := PackedInt32Array()
var _need_plan := PackedByteArray()
var _agent_seed := PackedInt32Array()
var _variant := PackedInt32Array()
var _mount := PackedByteArray()
var _phase := PackedFloat32Array()
var _sector := PackedInt32Array()
var _flee_x := PackedFloat32Array()
var _flee_z := PackedFloat32Array()
var _keep := PackedFloat32Array()     # density lottery ticket per slot (0..1)
var _idle_kind := PackedByteArray()   # 0 idle, 1 phone, 2 wave/chat (sit/lawn: pose variant)
# social: groups, seats, lawns, chat circles
var _grp_lead := PackedInt32Array()     # -1 solo, == i leader, else index of the leader
var _grp_id := PackedInt32Array()       # group id (0 = none); followers must match their leader's id
var _grp_back := PackedFloat32Array()   # follower distance behind the leader along the segment
var _soc_x := PackedFloat32Array()      # social target (seat / lawn spot / circle slot)
var _soc_z := PackedFloat32Array()
var _soc_y := PackedFloat32Array()
var _soc_yaw := PackedFloat32Array()
var _soc_ref := PackedInt32Array()      # seat index while ST_SIT, else -1
var _soc_resume := PackedByteArray()    # social state to go back to after a liberation cheer (0 = none)
var _soc_phase := PackedByteArray()     # 0 walking over, 1 settled
var _off_x := PackedFloat32Array()      # off-path offset that fades out while walking back onto the path
var _off_z := PackedFloat32Array()
var _offg := PackedByteArray()          # 1 = agent is off its segment; capture the offset at next placement
var _spots = null                       # CrowdSocialSpots instance (untyped: dynamic calls)
var _grp_lat := PackedFloat32Array()    # follower lateral offset relative to the leader (m, scaled by path room)
var _grp_rank := PackedByteArray()      # follower rank 1..3 (spacing on tight paths)
var _ground_fn: bool = false            # _osm_ls has get_ground_height
var _lod_frames: int = 2                # LOD frames per variant (2 walk; 5 = walk + sit_bench/sit_ground/lie)
var _osm_ls: Script = null
var _bench_scan_i: int = 0
var _bench_scan_t: float = 0.0
var _next_grp_id: int = 1
var _pose_lod: bool = false             # appearance provides build_lod_pose_mesh(variant, pose)

# --- graph-side caches ---
var _node_amp := PackedFloat32Array()  # lateral amplitude per node (-1 = unknown)
var _node_h_state := PackedByteArray() # 0 unknown, 1 resolved, 2 queued
var _height_queue := PackedInt32Array()
var _height_mode: int = 0              # 0 none/flat, 1 world method, 2 physics ray
var _height_method: StringName = &""
var _height_arg_kind: int = 0          # 0 Vector3, 1 Vector2, 2 (x, z)
var _comp_pois: Dictionary = {}        # comp id -> PackedInt32Array of poi node ids
var _poi_nodes := PackedInt32Array()
var _poi_kind := PackedByteArray()     # 0 academic, 1 residence
var _plan_queue := PackedInt32Array()

# --- sectors / threats ---
var _sector_ids: Array[StringName] = []
var _sector_state: Dictionary = {}      # StringName -> StringName
var _defs_live: bool = false
var _defs: Array = []
var _poly_defs: Array = []             # [{id, polygon, aabb:Rect2}] from SectorDefs (authoritative shapes)
var _defs_timer: float = 0.0
var _enemy_pos := PackedVector3Array()
var _enemy_timer: float = 0.0
var _panic_pts: Array[Vector4] = []     # (x, z, radius, ttl)
var _player_pos := PackedVector3Array()
var _respawn_timer: float = 0.0
var _wake_boost: float = 0.0

# --- barks ---
var _bark_next: Dictionary = {}
var _bark_counts: Dictionary = {}
var _last_bark: Dictionary = {}
var _last_line_idx: Dictionary = {}
var _cheer_bark_queue: Array[Vector3] = []
var _cheer_bark_timer: float = 0.0

# --- rendering ---
var _appearance: Script = null
var _node_y := PackedFloat32Array()       # manager-owned per-node ground height (avoids COW on graph)
var _lod_variants: int = 1
var _mm: Array[MultiMeshInstance3D] = []
var _mm_buf: Array[PackedFloat32Array] = []
var _mm_count := PackedInt32Array()
var _mm_prev_count := PackedInt32Array()
var _mm_stride: int = 12
var _fallback_visual: bool = false
var _rig_root: Node3D = null
var _rig_cache: Dictionary = {}         # agent seed -> Node3D
var _bubble_start: int = 0
var _bubble_k: int = 0
var _bubble_pending: int = 0
var _rig_jobs: Dictionary = {}          # agent seed -> [WorkerThreadPool task id, out Array]
var rig_async: bool = true              # build rig meshes on worker threads (main thread only attaches)
var _rig_last_used: Dictionary = {}     # agent seed -> frame
var _rig_anim: Dictionary = {}          # agent seed -> StringName
var _near_agents := PackedInt32Array()
var _near_flag := PackedByteArray()     # 1 = agent drawn as a near rig this frame
var _cand_d := PackedFloat32Array()
var _cand_i := PackedInt32Array()
var _vis_idx := PackedInt32Array()
var _vis_bucket := PackedInt32Array()
var _sorted_idx := PackedInt32Array()
var _bucket_off := PackedInt32Array()
var _bucket_fill := PackedInt32Array()
var _mid_skip: bool = false
var _near_changed: bool = true
var _aabb_centre := Vector3(1e9, 0.0, 1e9)
var _aabb_dirty: bool = true
var _rig_spd: Dictionary = {}           # agent seed -> last speed sent to set_anim
var _rig_lod: Dictionary = {}           # agent seed -> anim LOD tier sent to set_anim_lod
var _rig_has_set_anim: bool = false
var _rig_has_tick: bool = false
var _rig_has_lod: bool = false
var _cam_pos: Vector3 = Vector3.ZERO
var _shadows: bool = false
var _bus_connected: bool = false
var _job: RefCounted = null          # WalkGraph PathJob (resumable A*)
var _job_agent: int = -1
var astar_async: bool = true            # A* on WorkerThreadPool; results applied on the main thread in request order
var _ajobs: Array = []                  # in flight, request order: [task id, CrowdPathWorker, agent, from, dest]
var _ajob_pool: Array = []              # idle CrowdPathWorker objects (scratch sized on the main thread)
var _rig_split: bool = false            # worker builds the body mesh only; nodes are assembled on the main thread
var _job_from: int = -1
var _job_dest: int = -1
var _path_budget_used: int = 0       # expansions spent in the last plan pass (stats/tests)
var _safe_pts := PackedVector3Array()
var _safe_loaded: bool = false
# Cinematic pause (set_cinematic_pause) + safety-net poll of group "cinematic_playing".
const CINE_POLL_S: float = 0.5
var _cine_on: bool = false
var _cine_frozen: bool = false
var _cine_centre: Vector3 = Vector3.INF
var _cine_r: float = 60.0
var _cine_group_active: bool = false
var _cine_poll_t: float = 0.0
var _cine_prev_visible: bool = true
var _cine_cleared: int = 0            # agents removed from the stage, re-seated on release
var _cine_last_centre: Vector3 = Vector3.INF
var _cine_last_r: float = 60.0
# CPU budget accounting (get_perf_stats / reset_perf_stats; docs/pve/requests/map_to_all_cpu_budget.md).
var _perf_frames: int = 0
var _perf_sim_us: int = 0
var _perf_render_us: int = 0
var _perf_max_us: int = 0
var last_frame_us: int = 0              # crowd cost of the last closed frame (perf probes sample it)
var _perf_astar: int = 0          # A* searches started (sliced jobs + bounded find_path)
var _perf_astar_cached: int = 0   # requests served from the path cache
var _perf_t0_ms: int = 0
var _perf_ticked: int = 0         # agents simulated this frame (tier staggering)
var _perf_ticked_sum: int = 0
var _tier := PackedByteArray()      # 0 full rate (< TIER0_R), 1 quarter rate (< TIER1_R), 2 far (1/8 rate, MultiMesh only)
var _acc := PackedFloat32Array()    # sim time owed to a staggered agent since its last tick
## CPU LOD (think / move staggering by distance). Tests may switch it off to compare against full-rate simulation.
var cpu_lod: bool = true
var _dec_mult: int = 1               # decide period multiplier of the agent being decided (1/2/4)
var _perf_sec := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0])  # usec: decide, move, A*, spawn, -, -, rigs, mid
# Frame-spike attribution: usec per section for the current frame (external calls between frames - sector events,
# panics, physics-ray heights - land in the next frame). Frames costing > SPIKE_US are logged with a breakdown.
const SPIKE_US: int = 2000
const SPIKE_LOG_MAX: int = 200
const FS_NAMES: Array[String] = ["decide", "move", "astar", "spawn", "safe_top_up", "threats", "focus", "sector_defs",
	"bench_rescan", "panic_cheer", "rig_create", "rig_update", "mid", "events", "heights", "other"]
enum { FS_DECIDE, FS_MOVE, FS_ASTAR, FS_SPAWN, FS_SAFE, FS_THREATS, FS_FOCUS, FS_DEFS, FS_BENCH, FS_PANIC,
	FS_RIG_CREATE, FS_RIG_UPDATE, FS_MID, FS_EVENTS, FS_HEIGHTS, FS_OTHER }
var _fs := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _fs_max := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _spike_log: Array[Dictionary] = []
var _spike_count: int = 0
var _setup_us: int = 0


# ================================================================================================
# Lifecycle
# ================================================================================================

func _enter_tree() -> void:
	# Connect here (not only in _ready) so a crowd removed and re-added to the tree reconnects.
	_connect_event_bus()


func _ready() -> void:
	add_to_group(&"pedestrian_crowd_manager")
	add_to_group(&"crowd_manager")
	_connect_event_bus()
	if not _setup_done:
		# Legacy path (scene placed us without calling setup) — set up against the parent next frame.
		call_deferred(&"_auto_setup")


func _auto_setup() -> void:
	if _setup_done or not is_inside_tree():
		return
	var w: Node = get_parent()
	while w != null and not (w is Node3D):
		w = w.get_parent()
	setup(w as Node3D, {})


func _exit_tree() -> void:
	_disconnect_event_bus()
	_drain_rig_jobs()
	_drain_astar_jobs()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_drain_rig_jobs()
		_drain_astar_jobs()


## Wait for in-flight worker A* searches. Their agents are re-queued (results are not applied here).
func _drain_astar_jobs() -> void:
	for e: Array in _ajobs:
		WorkerThreadPool.wait_for_task_completion(int(e[0]))
		_ajob_pool.append(e[1])
		var a: int = int(e[2])
		if a < _n and a < _need_plan.size() and _need_plan[a] == 2:
			_need_plan[a] = 1
			_plan_queue.append(a)
	_ajobs.clear()


## Wait for worker-thread rig builds and free their (never attached) results.
func _drain_rig_jobs() -> void:
	for s: Variant in _rig_jobs.keys():
		var job: Array = _rig_jobs[s]
		WorkerThreadPool.wait_for_task_completion(int(job[0]))
		var out: Array = job[1]
		if not out.is_empty() and out[0] is Node:
			(out[0] as Node).free()
	_rig_jobs.clear()


func _connect_chunk_streamer() -> void:
	if _world == null or not is_instance_valid(_world) or not _world.has_method(&"get_chunk_streamer"):
		return
	var cs: Variant = _world.call(&"get_chunk_streamer")
	if not (cs is Object) or not is_instance_valid(cs) or not (cs as Object).has_signal(&"chunk_loaded"):
		return
	var cb := Callable(self, &"_on_chunk_loaded")
	if not (cs as Object).is_connected(&"chunk_loaded", cb):
		(cs as Object).connect(&"chunk_loaded", cb)


## A streamed-in chunk may bring bench props: scan just that chunk, sliced over frames.
func _on_chunk_loaded(_chunk: Vector2i, chunk_root: Node3D) -> void:
	if _spots != null and _spots.has_method(&"scan_async_add"):
		_spots.call(&"scan_async_add", chunk_root, self, false)


static func clear_cache() -> void:
	WalkGraphScript.call(&"clear_shared")


func setup(world: Node3D, opts: Dictionary = {}) -> void:
	var tsu: int = Time.get_ticks_usec()
	_setup_impl(world, opts)
	# Warm-up at mount time so the first frames don't pay for it: worker A* scratch (big per-node arrays) and the
	# first full mid-LOD MultiMesh fill (instance buffers are already allocated at max_agents in _init_render).
	if astar_async and _graph != null and _ajob_pool.is_empty() and _graph.has_method(&"node_count"):
		var nn0: int = int(_graph.call(&"node_count"))
		for _k: int in range(ASTAR_INFLIGHT_MAX):
			var pw: RefCounted = PathWorkerScript.new()
			pw.call(&"prepare", nn0)
			_ajob_pool.append(pw)
	if _render_enabled and is_inside_tree() and not _mm.is_empty() and _n > 0:
		_update_render(0.0)
	_setup_us = Time.get_ticks_usec() - tsu
	_fs.fill(0)   # mount-time work is reported as setup_ms, not as a frame spike
	_connect_chunk_streamer()


func _setup_impl(world: Node3D, opts: Dictionary) -> void:
	_drain_astar_jobs()   # never swap the graph under running searches
	_ajob_pool.clear()
	_world = world
	_seed = int(opts.get("seed", _seed))
	_rng.seed = hash([_seed, "crowd"])
	_render_enabled = bool(opts.get("render", not _is_headless()))
	var fp: Variant = opts.get("focus_provider", null)
	if fp is Callable and (fp as Callable).is_valid():
		_focus_provider = fp
	var g: Variant = opts.get("graph", null)
	if g is RefCounted:
		_graph = g
	else:
		_graph = WalkGraphScript.call(&"get_shared")
	if _graph == null or not bool(_graph.call(&"is_valid")):
		push_warning("PedestrianCrowdManager: no walk graph; crowd disabled")
		_setup_done = true
		return
	var n_nodes: int = int(_graph.call(&"node_count"))
	# All crowd visuals are written in world space.
	top_level = true
	if is_inside_tree():
		global_transform = Transform3D.IDENTITY
	else:
		transform = Transform3D.IDENTITY
	_load_appearance()
	var gnodes: PackedVector3Array = _graph.get(&"nodes")
	_node_y.resize(n_nodes)
	for k in n_nodes:
		_node_y[k] = gnodes[k].y
	_node_amp.resize(n_nodes)
	_node_amp.fill(-1.0)
	_node_h_state.resize(n_nodes)
	_node_h_state.fill(0)
	if str(opts.get("ground", "auto")) == "flat":
		_height_mode = 0
		_node_h_state.fill(1)
	else:
		_detect_height_mode()
	_index_pois()
	_init_social()
	_refresh_sector_defs()
	_shadows = _preset_name() in ["high", "ultra"]
	var budget: int = int(opts.get("max_agents", opts.get("max_count", -1)))
	if budget <= 0:
		budget = _budget_from_settings()
	_setup_done = true
	if _render_enabled:
		_init_render()
	_update_focus(true)
	set_max_agents(budget)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _process(delta: float) -> void:
	if not _setup_done or _graph == null or _n == 0:
		return
	var t0: int = Time.get_ticks_usec()
	step_simulation(delta)
	var t1: int = Time.get_ticks_usec()
	if _render_enabled:
		_update_render(delta)
	var t2: int = Time.get_ticks_usec()
	_perf_frames += 1
	_perf_sim_us += t1 - t0
	_perf_render_us += t2 - t1
	_perf_ticked_sum += _perf_ticked
	_close_frame(t2 - t0)


## Per-frame spike bookkeeping: 'other' = in-frame time not covered by a section; external (between-frame) work is added.
func _close_frame(in_frame_us: int) -> void:
	var known: int = 0
	for k: int in range(FS_EVENTS):
		known += _fs[k]
	_fs[FS_OTHER] += maxi(0, in_frame_us - known)
	var total: int = in_frame_us + _fs[FS_EVENTS] + _fs[FS_HEIGHTS]
	_perf_max_us = maxi(_perf_max_us, total)
	last_frame_us = total
	for k2: int in range(_fs.size()):
		if _fs[k2] > _fs_max[k2]:
			_fs_max[k2] = _fs[k2]
	if total > SPIKE_US:
		_spike_count += 1
		if _spike_log.size() < SPIKE_LOG_MAX:
			var sec: Dictionary = {}
			for k3: int in range(_fs.size()):
				if _fs[k3] >= 100:
					sec[FS_NAMES[k3]] = snappedf(float(_fs[k3]) / 1000.0, 0.01)
			_spike_log.append({"frame": _frame, "ms": snappedf(float(total) / 1000.0, 0.01), "sections": sec,
				"agents": get_agent_count(), "rigs": _rig_cache.size(), "queue": _plan_queue.size(), "astar_exp": _path_budget_used})
	_fs.fill(0)


## Logged frames above SPIKE_US since reset_perf_stats(): [{frame, ms, sections:{name: ms}, agents, rigs, queue}].
func get_spike_log() -> Array[Dictionary]:
	return _spike_log.duplicate()


## Worst single-frame cost per section (ms) since reset_perf_stats().
func get_section_max_ms() -> Dictionary:
	var d: Dictionary = {}
	for k: int in range(_fs_max.size()):
		d[FS_NAMES[k]] = snappedf(float(_fs_max[k]) / 1000.0, 0.01)
	return d


## CPU cost of the crowd since the last reset_perf_stats() (only real frames through _process).
func get_perf_stats() -> Dictionary:
	var f: int = maxi(_perf_frames, 1)
	var secs: float = maxf(0.001, float(Time.get_ticks_msec() - _perf_t0_ms) / 1000.0)
	var t0n: int = 0
	var t1n: int = 0
	var t2n: int = 0
	var active: int = 0
	for i: int in range(_n):
		if _state[i] == ST_DORMANT:
			continue
		active += 1
		match int(_tier[i]) if i < _tier.size() else 0:
			0:
				t0n += 1
			1:
				t1n += 1
			_:
				t2n += 1
	var mid: int = 0
	for k: int in range(_mm_prev_count.size()):
		mid += _mm_prev_count[k]
	var counts: Dictionary = get_state_counts()
	return {
		"frames": _perf_frames,
		"avg_ms": float(_perf_sim_us + _perf_render_us) / 1000.0 / f,
		"sim_ms": float(_perf_sim_us) / 1000.0 / f,
		"render_ms": float(_perf_render_us) / 1000.0 / f,
		"max_ms": float(_perf_max_us) / 1000.0,
		"spikes": _spike_count,
		"setup_ms": float(_setup_us) / 1000.0,
		"agents": active,
		"tier_full": t0n, "tier_quarter": t1n, "tier_far": t2n,
		"ticked_per_frame": float(_perf_ticked_sum) / f,
		"near_rigs": _near_agents.size(),
		"mid_instances": mid,
		"astar_calls": _perf_astar,
		"astar_per_s": float(_perf_astar) / secs,
		"astar_cached": _perf_astar_cached,
		"plan_queue": _plan_queue.size(),
		"sit": int(counts.get(&"sit", 0)), "lawn": int(counts.get(&"lawn", 0)), "chat": int(counts.get(&"chat", 0)),
		"render": _render_enabled,
		"sec_ms": {
			"decide": float(_perf_sec[0]) / 1000.0 / f, "move": float(_perf_sec[1]) / 1000.0 / f,
			"astar": float(_perf_sec[2]) / 1000.0 / f, "spawn": float(_perf_sec[3]) / 1000.0 / f,
			"rigs": float(_perf_sec[6]) / 1000.0 / f, "mid": float(_perf_sec[7]) / 1000.0 / f,
		},
	}


func reset_perf_stats() -> void:
	_perf_sec.fill(0)
	_perf_frames = 0
	_perf_sim_us = 0
	_perf_render_us = 0
	_perf_max_us = 0
	_perf_astar = 0
	_perf_astar_cached = 0
	_perf_ticked_sum = 0
	_perf_t0_ms = Time.get_ticks_msec()
	_fs_max.fill(0)
	_spike_log.clear()
	_spike_count = 0


func _physics_process(_delta: float) -> void:
	if _setup_done and _height_mode == 2 and not _height_queue.is_empty():
		var th: int = Time.get_ticks_usec()
		_resolve_heights_by_ray()
		_fs[FS_HEIGHTS] += Time.get_ticks_usec() - th


# ================================================================================================
# Public API
# ================================================================================================

## Cinematic pause (request docs/pve/requests/cinematics_to_life_pause_during_intro.md).
## on + finite centre: agents inside `radius` despawn, no spawns/paths into it, barks + reactions muted,
## far crowds keep running. on + Vector3.INF: whole crowd frozen and hidden. off: everything restored.
func set_cinematic_pause(on: bool, centre: Vector3 = Vector3.INF, radius: float = 60.0) -> void:
	if on:
		if not _cine_on:
			_cine_prev_visible = visible
		_cine_on = true
		_cine_centre = centre
		_cine_r = maxf(radius, 1.0)
		_cine_frozen = not centre.is_finite()
		if not _cine_frozen:
			_cine_last_centre = centre
			_cine_last_r = _cine_r
		if _cine_frozen:
			visible = false
		else:
			visible = _cine_prev_visible
			for i: int in range(_n):
				if _state[i] != ST_DORMANT and _in_cine_zone(Vector3(_px[i], 0.0, _pz[i])):
					_make_dormant(i)
					_cine_cleared += 1
				elif _state[i] != ST_DORMANT and _dest[i] >= 0 and _in_cine_zone(_graph_node(_dest[i])):
					_path[i] = PackedInt32Array()
					_path_i[i] = 0
			if _render_enabled:
				_update_render(0.0)
	else:
		var was: bool = _cine_on
		_cine_on = false
		_cine_frozen = false
		_cine_centre = Vector3.INF
		if was:
			visible = _cine_prev_visible
			_wake_boost = 3.0   # refill the cleared area quickly
			_cine_reseat()


## On release, put back roughly the students the stage zone lost (so it doesn't sit empty for a minute).
## Uses dormant slots first, then recycles the active agents farthest from every focus point.
func _cine_reseat() -> void:
	var n_back: int = mini(_cine_cleared, 48)
	var c: Vector3 = _cine_last_centre
	var r: float = _cine_last_r
	_cine_cleared = 0
	_cine_last_centre = Vector3.INF
	if n_back <= 0 or not c.is_finite() or _graph == null or _n <= 0:
		return
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var adj: Array = _graph.get(&"adj")
	var order: Array[int] = []
	var far: Array = []
	for i: int in range(_n):
		if _state[i] == ST_DORMANT:
			order.append(i)
		else:
			var p := Vector3(_px[i], 0.0, _pz[i])
			if Vector2(p.x - c.x, p.z - c.z).length() > r:
				far.append([_min_focus_dist(p), i])
	far.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for e: Array in far:
		order.append(int(e[1]))
	var placed: int = 0
	for i: int in order:
		if placed >= n_back:
			break
		var node: int = -1
		for _k: int in range(8):
			var ang: float = _rng.randf() * TAU
			var rad: float = sqrt(_rng.randf()) * r * 0.95
			var cand: int = int(_graph.call(&"nearest_node", Vector3(c.x + cos(ang) * rad, 0.0, c.z + sin(ang) * rad), 20.0))
			if cand >= 0 and not (adj[cand] as PackedInt32Array).is_empty() and Vector2(nodes[cand].x - c.x, nodes[cand].z - c.z).length() < r:
				node = cand
				break
		if node < 0:
			continue
		if _state[i] != ST_DORMANT:
			_make_dormant(i)
		_sector[i] = _sector_index_at(nodes[node])
		_spawn_at_node(i, node, true)
		placed += 1


func is_cinematic_paused() -> bool:
	return _cine_on


func _cine_suppressed() -> bool:
	return _cine_on or _cine_group_active


func _cine_zone_active() -> bool:
	return _cine_on and not _cine_frozen and _cine_centre.is_finite()


func _in_cine_zone(p: Vector3) -> bool:
	if not _cine_zone_active():
		return false
	var dx: float = p.x - _cine_centre.x
	var dz: float = p.z - _cine_centre.z
	return dx * dx + dz * dz < _cine_r * _cine_r


func _graph_node(n: int) -> Vector3:
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	return nodes[n] if n >= 0 and n < nodes.size() else Vector3.INF


func _emit_reaction(kind: StringName, pos: Vector3) -> void:
	if _cine_suppressed():
		return
	civilian_reaction.emit(kind, pos)


# ================================================================================================
# Social life: walking groups, chat circles, bench sitting, lawn sitting / lying
# ================================================================================================

func _init_social() -> void:
	_spots = null
	_osm_ls = null
	_ground_fn = false
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var ls: Variant = load(OSM_LOADER_PATH)
		if ls is Script:
			_osm_ls = ls
			_ground_fn = _has_static(_osm_ls, "get_ground_height")
	_spots = SocialSpots.new()
	_spots.setup(_graph, _osm_ls)
	if _world != null and is_instance_valid(_world):
		_spots.scan_world_benches(_world)
	_spots.build_synthetic_seats(_poi_nodes)
	_bench_scan_i = 0
	_bench_scan_t = 0.0


## Re-scan the world for bench props (they stream in with map chunks). Returns new bench seats.
func rescan_benches() -> int:
	if _spots == null or _world == null or not is_instance_valid(_world):
		return 0
	return int(_spots.scan_world_benches(_world))


## Queue a whole-world bench rescan that runs time-sliced (BENCH_SCAN_US per frame) from step_simulation.
func rescan_benches_async() -> void:
	if _spots == null or _world == null or not is_instance_valid(_world):
		return
	if _spots.has_method(&"scan_async_add"):
		_spots.call(&"scan_async_add", _world, self, true)
	else:
		rescan_benches()


func is_bench_scan_running() -> bool:
	return _spots != null and _spots.has_method(&"scan_async_running") and bool(_spots.call(&"scan_async_running"))


func get_social_spots() -> RefCounted:
	return _spots


func get_social_stats() -> Dictionary:
	var sit: int = 0
	var lawn: int = 0
	var chat: int = 0
	var groups: int = 0
	var followers: int = 0
	for i: int in range(_n):
		var st: int = _state[i]
		if st == ST_DORMANT:
			continue
		match st:
			ST_SIT:
				sit += 1
			ST_LAWN:
				lawn += 1
			ST_CHAT:
				chat += 1
		if _grp_lead[i] == i:
			groups += 1
		elif _grp_lead[i] >= 0:
			followers += 1
	var d: Dictionary = {"sit": sit, "lawn": lawn, "chat": chat, "groups": groups, "followers": followers,
		"bench_seats": 0, "synthetic_seats": 0, "seats": 0, "lawns": 0}
	if _spots != null:
		d["bench_seats"] = int(_spots.bench_seats)
		d["synthetic_seats"] = int(_spots.synthetic_seats)
		d["seats"] = int(_spots.seat_count())
		d["lawns"] = int(_spots.lawn_count())
	return d


func _ground_y(x: float, z: float, fallback: float) -> float:
	if _ground_fn and _height_mode != 0:
		var v: Variant = _osm_ls.call(&"get_ground_height", Vector2(x, z))
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			return float(v)
	return fallback


## Fade the off-path offset (agent drifting back onto its walkway after a bench / lawn / chat).
func _decay_offset(i: int, delta: float) -> void:
	var ox: float = _off_x[i]
	var oz: float = _off_z[i]
	if ox == 0.0 and oz == 0.0:
		return
	var l: float = sqrt(ox * ox + oz * oz)
	var gl: int = _grp_lead[i]
	var step: float = maxf(OFF_RETURN_SPEED, (1.0 if gl >= 0 and gl != i else 0.7) * _speed[i]) * delta
	if l <= step:
		_off_x[i] = 0.0
		_off_z[i] = 0.0
	else:
		var k: float = (l - step) / l
		_off_x[i] = ox * k
		_off_z[i] = oz * k


func _soc_blocked(xz: Vector2, margin: float) -> bool:
	return _spots != null and bool(_spots._blocked(xz, margin))


func _leave_group(i: int) -> void:
	_grp_lead[i] = -1
	_grp_id[i] = 0
	_offg[i] = 1


func _follow_ok(i: int) -> bool:
	var L: int = _grp_lead[i]
	return L >= 0 and L < _n and L != i and _grp_lead[L] == L and _grp_id[L] == _grp_id[i] and _state[L] != ST_DORMANT


## Formation spot behind / beside the leader (lateral offsets shrink on narrow paths, spacing grows).
func _follow_place(i: int, L: int, delta: float, nodes: PackedVector3Array) -> void:
	_seg_a[i] = _seg_a[L]
	_seg_b[i] = _seg_b[L]
	_seg_len[i] = _seg_len[L]
	_seg_t[i] = _seg_t[L]
	var u: float = clampf(_seg_t[L] / maxf(_seg_len[L], 0.001), 0.0, 1.0)
	var amp: float = lerpf(_amp(_seg_a[L]), _amp(_seg_b[L]), u)
	var fx: float = -sin(_yaw[L])
	var fz: float = -cos(_yaw[L])
	var back: float = _grp_back[i] + (1.0 - amp) * 0.95 * float(mini(_grp_rank[i], 2))
	var lat: float = _grp_lat[i] * amp
	var bx: float = _px[L] - _off_x[L]
	var bz: float = _pz[L] - _off_z[L]
	# right-hand perpendicular of the travel direction, same convention as _place_on_segment
	var tx: float = bx - fx * back - fz * lat
	var tz: float = bz - fz * back + fx * lat
	if _offg[i] != 0:
		_offg[i] = 0
		_off_x[i] = _px[i] - tx
		_off_z[i] = _pz[i] - tz
	_decay_offset(i, delta)
	_px[i] = tx + _off_x[i]
	_pz[i] = tz + _off_z[i]
	_py[i] = _py[L]
	if _off_x[i] * _off_x[i] + _off_z[i] * _off_z[i] > 0.25:
		_py[i] = _ground_y(_px[i], _pz[i], _py[L])
	_yaw[i] = lerp_angle(_yaw[i], _yaw[L], clampf(delta * 8.0, 0.0, 1.0))
	_phase[i] = fmod(_phase[i] + _speed[i] * delta / 2.4, 1.0)


## Group follower tick. Returns true when handled (skip the normal state match).
func _tick_follower(i: int, st: int, delta: float, nodes: PackedVector3Array) -> bool:
	if not _follow_ok(i):
		_leave_group(i)
		if st == ST_WALK or st == ST_IDLE or st == ST_CHAT:
			_soc_phase[i] = 0
			_resume_trip(i)
		return false
	var L: int = _grp_lead[i]
	var ls: int = _state[L]
	match st:
		ST_WALK, ST_IDLE:
			if ls == ST_WALK:
				_state[i] = ST_WALK
				_speed[i] = _speed[L]
				_follow_place(i, L, delta, nodes)
			elif ls == ST_IDLE or ls == ST_CHAT or ls == ST_CHEER:
				_state[i] = ST_IDLE
				_speed[i] = 0.0
				_timer[i] = 999.0
			else:
				# leader fled / cowers / evacuates: everyone for themselves
				_leave_group(i)
				_resume_trip(i)
				return false
			return true
		ST_CHAT:
			if ls != ST_CHAT and not (ls == ST_CHEER and _soc_resume[L] == ST_CHAT):
				_state[i] = ST_WALK
				_soc_phase[i] = 0
				_offg[i] = 1
				_speed[i] = _speed[L]
				return true
			_tick_social_move(i, delta)
			return true
		ST_CHEER:
			if _timer[i] <= 0.0 and not _end_cheer(i):
				_state[i] = ST_WALK
				_offg[i] = 1
			return true
	_leave_group(i)
	return false


## Bring 1-3 friends along (dormant slots join in formation). Returns the number recruited.
func _recruit_group(i: int) -> int:
	if _mount[i] != MOUNT_NONE or _grp_lead[i] >= 0 or _n < 2:
		return 0
	var r: float = _rng.randf()
	var want: int = 1 if r < 0.5 else (2 if r < 0.85 else 3)
	var s: float = 1.0 if _lat[i] >= 0.0 else -1.0
	var lats: Array[float] = [-s * 0.8, -s * 0.8, s * 0.1]
	var backs: Array[float] = [0.1, 1.2, 1.3]
	var gid: int = _next_grp_id
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var got: int = 0
	var start: int = _rng.randi_range(0, _n - 1)
	for k: int in range(_n):
		if got >= want:
			break
		var j: int = (start + k) % _n
		if j == i or _state[j] != ST_DORMANT or _mount[j] != MOUNT_NONE:
			continue
		if got == 0:
			_lat[i] = s * 0.45
			_next_grp_id += 1
			_grp_lead[i] = i
			_grp_id[i] = gid
		_grp_lead[j] = i
		_grp_id[j] = gid
		_grp_rank[j] = got + 1
		_grp_lat[j] = lats[got]
		_grp_back[j] = backs[got]
		_path[j] = PackedInt32Array()
		_path_i[j] = 0
		_need_plan[j] = 0
		_sector[j] = _sector[i]
		_soc_ref[j] = -1
		_soc_phase[j] = 0
		_off_x[j] = 0.0
		_off_z[j] = 0.0
		_offg[j] = 0
		_idle_kind[j] = 0
		_yaw[j] = _yaw[i]
		_state[j] = ST_WALK if _state[i] == ST_WALK else ST_IDLE
		_timer[j] = 999.0
		got += 1
	if got > 0:
		if _state[i] == ST_WALK:
			_speed[i] = minf(_speed[i], GROUP_SPEED)
			_place_on_segment(i, nodes)
		for j2: int in range(_n):
			if j2 != i and _grp_lead[j2] == i and _grp_id[j2] == gid:
				_speed[j2] = _speed[i]
				_follow_place(j2, i, 0.0, nodes)
	return got


## Stop and chat in a circle facing each other (leader + followers that are walking / standing).
func _start_group_chat(i: int, dur: float) -> bool:
	if _grp_lead[i] != i:
		return false
	var members: Array[int] = [i]
	for j: int in range(_n):
		if j != i and _grp_lead[j] == i and _grp_id[j] == _grp_id[i] and (_state[j] == ST_WALK or _state[j] == ST_IDLE):
			members.append(j)
	var n: int = members.size()
	if n < 2:
		return false
	var r: float = 0.35 + 0.12 * float(n)   # neighbours ~1.0-1.2 m apart (2 -> 0.59 m, 4 -> 0.83 m radius)
	var fx: float = -sin(_yaw[i])
	var fz: float = -cos(_yaw[i])
	var here := Vector2(_px[i], _pz[i])
	var cands: Array[Vector2] = [here + Vector2(fx, fz) * 0.6, here - Vector2(fx, fz) * 0.9, here]
	var centre := Vector2.INF
	for c: Vector2 in cands:
		var ok: bool = not _soc_blocked(c, 0.4)
		for k: int in range(6):
			if not ok:
				break
			var a: float = TAU * float(k) / 6.0
			if _soc_blocked(c + Vector2(cos(a), sin(a)) * (r + 0.3), 0.3):
				ok = false
		if ok and _cine_zone_active() and _in_cine_zone(Vector3(c.x, 0.0, c.y)):
			ok = false
		if ok:
			centre = c
			break
	if not centre.is_finite():
		return false
	var a0: float = _rng.randf() * TAU
	for m: int in range(n):
		var j: int = members[m]
		var ang: float = a0 + TAU * float(m) / float(n)
		var sx: float = centre.x + cos(ang) * r
		var sz: float = centre.y + sin(ang) * r
		_state[j] = ST_CHAT
		_soc_x[j] = sx
		_soc_z[j] = sz
		_soc_y[j] = _ground_y(sx, sz, _py[j])
		_soc_yaw[j] = atan2(-(centre.x - sx), -(centre.y - sz))
		_soc_phase[j] = 0
		_soc_ref[j] = -1
		_offg[j] = 1
		_speed[j] = 0.0
		_need_plan[j] = 0
		_timer[j] = dur
		_idle_kind[j] = 0
	return true


## Walk (straight line, cleared at start) to the social target. Bench sitters stop in front of the seat,
## then back into it (phase 2). Returns true once settled (phase 1).
func _tick_social_move(i: int, delta: float) -> bool:
	var ph: int = _soc_phase[i]
	if ph == 1:
		_speed[i] = 0.0
		return true
	var bench: bool = _state[i] == ST_SIT and _idle_kind[i] == 0
	var tx: float = _soc_x[i]
	var tz: float = _soc_z[i]
	if ph == 0 and bench:
		tx += -sin(_soc_yaw[i]) * 0.6
		tz += -cos(_soc_yaw[i]) * 0.6
	var dx: float = tx - _px[i]
	var dz: float = tz - _pz[i]
	var d: float = sqrt(dx * dx + dz * dz)
	var spd: float = SOC_APPROACH_SPEED if ph == 0 else 0.8
	var step: float = spd * delta
	if d <= step or d < 0.02:
		_px[i] = tx
		_pz[i] = tz
		if ph == 0 and bench:
			_soc_phase[i] = 2
			_speed[i] = 0.0
			return false
		_px[i] = _soc_x[i]
		_pz[i] = _soc_z[i]
		_py[i] = _soc_y[i]
		_yaw[i] = _soc_yaw[i]
		_soc_phase[i] = 1
		_speed[i] = 0.0
		return true
	_px[i] += dx / d * step
	_pz[i] += dz / d * step
	if ph == 0:
		_yaw[i] = lerp_angle(_yaw[i], atan2(-dx, -dz), clampf(delta * 8.0, 0.0, 1.0))
		_speed[i] = spd
		_phase[i] = fmod(_phase[i] + step / 2.4, 1.0)
		_py[i] = _ground_y(_px[i], _pz[i], lerpf(_py[i], _soc_y[i], clampf(step / d, 0.0, 1.0)))
	else:
		# turning round and sitting back onto the seat
		_yaw[i] = lerp_angle(_yaw[i], _soc_yaw[i], clampf(delta * 10.0, 0.0, 1.0))
		_speed[i] = 0.0
		_py[i] = lerpf(_py[i], _soc_y[i], clampf(step / d, 0.0, 1.0))
	return false


func _tick_seated(i: int, delta: float) -> void:
	if _soc_phase[i] != 1:
		_timer[i] += delta   # the sitting time starts once seated
		_tick_social_move(i, delta)
		return
	_speed[i] = 0.0
	if _timer[i] <= 0.0:
		_end_social_if(i)
		if _sector_state_by_index(_sector[i]) != &"locked" and _rng.randf() < 0.25:
			_make_dormant(i)   # off to class
			return
		_resume_trip(i)


func _tick_chat(i: int, delta: float) -> void:
	_tick_social_move(i, delta)
	if _timer[i] > 0.0:
		return
	if _grp_lead[i] == i or _grp_lead[i] < 0:
		# leader ends the chat; followers notice and fall in behind
		_soc_phase[i] = 0
		_offg[i] = 1
		_resume_trip(i)


## Maybe sit on a free bench or the lawn. arrival=true at a destination door, false while passing by.
func _try_start_social(i: int, arrival: bool) -> bool:
	if _spots == null or _mount[i] != MOUNT_NONE or _grp_lead[i] >= 0:
		return false
	if _is_locked_unsafe(i):
		return false
	var p := Vector3(_px[i], _py[i], _pz[i])
	var here := Vector2(p.x, p.z)
	var lib: bool = _sector_state_by_index(_sector[i]) == &"liberated"
	if _sector[i] < 0:
		return false   # off-campus: students just pass through
	if _rng.randf() < (0.30 if arrival else 0.5):
		var allow_syn: bool = int(_spots.bench_seats) == 0
		var s: int = int(_spots.find_free_seat(p, SIT_BENCH_R if arrival else SIT_PASS_R, allow_syn))
		if s >= 0:
			var sp: Vector3 = _spots.seat_pos[s]
			if not _in_cine_zone(sp) and bool(_spots.line_clear(here, Vector2(sp.x, sp.z))):
				_start_sit(i, s)
				return true
	var lp: float = 0.16 if arrival else 0.25
	if lib:
		lp *= 1.8
	if _sector[i] < 0:
		return false   # off-campus yards: no
	if _spots.near_mall(p):
		lp *= 1.8
	if _rng.randf() < lp:
		var spot: Dictionary = _spots.sample_lawn(p, LAWN_R if arrival else 16.0, _rng, 6)
		if not spot.is_empty():
			var lpos: Vector3 = spot["pos"]
			if not _in_cine_zone(lpos) and bool(_spots.line_clear(here, Vector2(lpos.x, lpos.z))):
				_start_lawn(i, lpos)
				return true
	return false


func _start_sit(i: int, s: int) -> void:
	_spots.occupy(s, i)
	var sp: Vector3 = _spots.seat_pos[s]
	_state[i] = ST_SIT
	_soc_ref[i] = s
	_soc_x[i] = sp.x
	_soc_z[i] = sp.z
	_soc_y[i] = sp.y
	_soc_yaw[i] = float(_spots.seat_yaw[s])
	_soc_phase[i] = 0
	_idle_kind[i] = int(_spots.seat_kind[s])   # 0 bench -> sit_bench, 1 synthetic -> sit_ground
	_timer[i] = _rng.randf_range(20.0, 60.0)
	_speed[i] = SOC_APPROACH_SPEED
	_need_plan[i] = 0
	_path[i] = PackedInt32Array()
	_path_i[i] = 0


func _start_lawn(i: int, pos: Vector3) -> void:
	_state[i] = ST_LAWN
	_soc_ref[i] = -1
	_soc_x[i] = pos.x
	_soc_z[i] = pos.z
	_soc_y[i] = pos.y
	_soc_yaw[i] = _rng.randf() * TAU
	_soc_phase[i] = 0
	var lie: bool = _rng.randf() < 0.35
	_idle_kind[i] = 1 if lie else 0
	_timer[i] = _rng.randf_range(30.0, 80.0) if lie else _rng.randf_range(20.0, 60.0)
	_speed[i] = SOC_APPROACH_SPEED
	_need_plan[i] = 0
	_path[i] = PackedInt32Array()
	_path_i[i] = 0


## Leave a bench / lawn / chat circle (free the seat; drift back onto the walkway when walking on).
func _end_social_if(i: int) -> void:
	var st: int = _state[i]
	var resuming: bool = _soc_resume[i] != 0
	_soc_resume[i] = 0
	if st != ST_SIT and st != ST_LAWN and st != ST_CHAT and not resuming:
		return
	if _soc_ref[i] >= 0 and _spots != null:
		_spots.release_seat(_soc_ref[i], i)
	_soc_ref[i] = -1
	_soc_phase[i] = 0
	_offg[i] = 1


## Initial population: start already seated (bench / lawn) near the spawn point.
func _seed_social(i: int) -> bool:
	if _spots == null or _is_locked_unsafe(i):
		return false
	var p := Vector3(_px[i], _py[i], _pz[i])
	if _sector[i] < 0:
		return false   # off-campus: students just pass through
	var here := Vector2(p.x, p.z)
	if _rng.randf() < 0.5:
		var s: int = int(_spots.find_free_seat(p, 45.0, int(_spots.bench_seats) == 0))
		if s >= 0 and not _in_cine_zone(_spots.seat_pos[s]) and bool(_spots.line_clear(here, Vector2(_spots.seat_pos[s].x, _spots.seat_pos[s].z))):
			_start_sit(i, s)
			_settle_now(i)
			return true
	var spot: Dictionary = _spots.sample_lawn(p, 45.0, _rng, 6)
	if not spot.is_empty() and not _in_cine_zone(spot["pos"]) and bool(_spots.line_clear(here, Vector2(spot["pos"].x, spot["pos"].z))):
		_start_lawn(i, spot["pos"])
		_settle_now(i)
		return true
	return false


func _settle_now(i: int) -> void:
	_px[i] = _soc_x[i]
	_pz[i] = _soc_z[i]
	_py[i] = _soc_y[i]
	_yaw[i] = _soc_yaw[i]
	_soc_phase[i] = 1
	_speed[i] = 0.0
	_timer[i] *= _rng.randf_range(0.25, 1.0)


## Cheer over: sitters / loungers / chatters go back to what they were doing (unless it is no longer calm).
func _end_cheer(i: int) -> bool:
	var rs: int = _soc_resume[i]
	var st_name: StringName = _sector_state_by_index(_sector[i])
	if rs == 0:
		# After a liberation cheer the mood is good: friends huddle up to chat, others sit down for a bit.
		if st_name != &"liberated" or _mount[i] != MOUNT_NONE:
			return false
		if _grp_lead[i] == i:
			return _rng.randf() < 0.75 and _start_group_chat(i, _rng.randf_range(10.0, 25.0))
		if _grp_lead[i] < 0 and _rng.randf() < 0.6:
			return _try_start_social(i, true)
		return false
	if st_name == &"contested" or _is_locked_unsafe(i):
		_end_social_if(i)
		return false
	_soc_resume[i] = 0
	_state[i] = rs
	match rs:
		ST_SIT:
			_timer[i] = _rng.randf_range(15.0, 40.0)
		ST_LAWN:
			_timer[i] = _rng.randf_range(20.0, 50.0)
		_:
			_timer[i] = _rng.randf_range(8.0, 20.0)
	_speed[i] = 0.0
	return true


func _lod_pose_frame(i: int) -> int:
	if _soc_phase[i] == 0 or (_state[i] != ST_SIT and _state[i] != ST_LAWN):
		return 0
	if _state[i] == ST_SIT:
		return 2 if _idle_kind[i] == 0 else 3
	return 4 if _idle_kind[i] == 1 else 3


func set_max_agents(n: int) -> void:
	var te: int = Time.get_ticks_usec()
	_set_max_agents_impl(n)
	_fs[FS_EVENTS] += Time.get_ticks_usec() - te


func _set_max_agents_impl(n: int) -> void:
	n = clampi(n, 0, HARD_MAX_AGENTS)
	if _graph == null:
		_max_agents = n
		return
	var old: int = _n
	_max_agents = n
	_resize_arrays(n)
	for i: int in range(old, n):
		_init_slot(i)
		_try_spawn(i, true)
	if _render_enabled:
		_ensure_render_capacity()


func get_max_agents() -> int:
	return _max_agents


func get_agent_count() -> int:
	var c: int = 0
	for i: int in range(_n):
		if _state[i] != ST_DORMANT:
			c += 1
	return c


func get_agent_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(_n):
		if _state[i] == ST_DORMANT:
			continue
		out.append({
			"pos": Vector3(_px[i], _py[i], _pz[i]),
			"state": STATE_NAMES[_state[i]],
			"seed": _agent_seed[i],
			"profile_seed": _agent_seed[i],
			"mount": _mount[i],
			"sector": _sector_ids[_sector[i]] if _sector[i] >= 0 and _sector[i] < _sector_ids.size() else &"",
			"index": i,
			"yaw": _yaw[i],
			"group": _grp_id[i],
			"lead": _grp_lead[i],
			"seat": _soc_ref[i],
			"settled": _soc_phase[i] == 1,
			"pose": _anim_for(i),
		})
	return out


func trigger_panic(origin: Vector3, radius: float = 30.0) -> void:
	var te: int = Time.get_ticks_usec()
	_trigger_panic_impl(origin, radius)
	_fs[FS_EVENTS] += Time.get_ticks_usec() - te


func _trigger_panic_impl(origin: Vector3, radius: float) -> void:
	_add_panic_point(origin, maxf(radius, 4.0), 6.0)
	# Immediate reaction for everyone in range (do not wait for the staggered pass).
	for i: int in range(_n):
		var st: int = _state[i]
		if st == ST_DORMANT or st == ST_FLEE or st == ST_COWER:
			continue
		var dx: float = _px[i] - origin.x
		var dz: float = _pz[i] - origin.z
		if dx * dx + dz * dz <= radius * radius:
			_start_flee(i, origin)


func calm_crowds() -> void:
	_panic_pts.clear()
	for i: int in range(_n):
		if _state[i] == ST_FLEE or _state[i] == ST_COWER:
			_resume_trip(i)


func notify_sector_state(sector_id: Variant, state: Variant) -> void:
	var te: int = Time.get_ticks_usec()
	_notify_sector_state_impl(sector_id, state)
	_fs[FS_EVENTS] += Time.get_ticks_usec() - te


func _notify_sector_state_impl(sector_id: Variant, state: Variant) -> void:
	var sid := StringName(str(sector_id))
	var st := StringName(str(state))
	var prev: StringName = _sector_state.get(sid, &"")
	_sector_state[sid] = st
	if not _sector_ids.has(sid):
		_sector_ids.append(sid)
	var sidx: int = _sector_ids.find(sid)
	if st == &"liberated" and prev != &"liberated":
		_on_sector_liberated(sidx)
	elif st == &"contested":
		for i: int in range(_n):
			var s0: int = _state[i]
			if _sector[i] == sidx and (s0 == ST_WALK or s0 == ST_IDLE or s0 == ST_SIT or s0 == ST_LAWN or s0 == ST_CHAT):
				if _grp_lead[i] >= 0:
					_leave_group(i)
				_start_evac(i)
	_wake_boost = 3.0


func set_focus_positions(points: PackedVector3Array) -> void:
	_focus = points
	_focus_explicit = points.size() > 0


func get_sector_state(sector_id: StringName) -> StringName:
	return _sector_state.get(sector_id, &"")


func get_walk_graph() -> RefCounted:
	return _graph


func get_bark_counts() -> Dictionary:
	return _bark_counts.duplicate()


func get_last_bark() -> Dictionary:
	return _last_bark.duplicate()


func get_state_counts() -> Dictionary:
	var d: Dictionary = {}
	for i: int in range(_n):
		var k: StringName = STATE_NAMES[_state[i]]
		d[k] = int(d.get(k, 0)) + 1
	return d


func get_render_stats() -> Dictionary:
	var mid: int = 0
	for c: int in _mm_count:
		mid += c
	return {"near": _near_agents.size(), "mid": mid, "fallback": _fallback_visual, "variants": _lod_variants}


# --- legacy shims (old MainWorld / CampusDirector callers) ---
func get_crowd_count() -> int:
	return get_agent_count()


func set_crowd_count(count: int) -> void:
	set_max_agents(count)


func spawn_crowds() -> void:
	if not _setup_done:
		_auto_setup()


func get_pedestrian_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in range(_n):
		if _state[i] != ST_DORMANT:
			out.append(Vector3(_px[i], _py[i], _pz[i]))
	return out


func get_crowd_positions() -> Array[Vector3]:
	return get_pedestrian_positions()


func is_panicking() -> bool:
	for i: int in range(_n):
		if _state[i] == ST_FLEE or _state[i] == ST_COWER:
			return true
	return false


func is_fleeing() -> bool:
	return is_panicking()


func get_panic_state() -> StringName:
	return &"panic" if is_panicking() else &"calm"


# ================================================================================================
# Simulation
# ================================================================================================

func step_simulation(delta: float) -> void:
	if _graph == null or _n == 0:
		return
	delta = minf(delta, 0.1)
	_cine_poll_t -= delta
	if _cine_poll_t <= 0.0:
		_cine_poll_t = CINE_POLL_S
		_cine_group_active = is_inside_tree() and get_tree().has_group(&"cinematic_playing")
	if _cine_frozen:
		return
	_frame += 1
	_time += delta
	var th0: int = Time.get_ticks_usec()
	_focus_timer -= delta
	if _focus_timer <= 0.0:
		_update_focus(false)
	var th1: int = Time.get_ticks_usec()
	_enemy_timer -= delta
	if _enemy_timer <= 0.0:
		_enemy_timer = 0.2
		_refresh_threats()
	var th2: int = Time.get_ticks_usec()
	_defs_timer -= delta
	if _defs_timer <= 0.0:
		_refresh_sector_defs()
	var th3: int = Time.get_ticks_usec()
	_tick_panic_points(delta)
	_tick_cheer_barks(delta)
	_wake_boost = maxf(0.0, _wake_boost - delta)
	var th4: int = Time.get_ticks_usec()
	if _bench_scan_i < BENCH_RESCANS.size():
		_bench_scan_t += delta
		if _bench_scan_t >= BENCH_RESCANS[_bench_scan_i]:
			_bench_scan_i += 1
			rescan_benches_async()
	if _spots != null and _spots.has_method(&"scan_async_running") and bool(_spots.call(&"scan_async_running")):
		_spots.call(&"scan_async_step", BENCH_SCAN_NODES, get_tree() if is_inside_tree() else null)
	var th5: int = Time.get_ticks_usec()
	_fs[FS_FOCUS] += th1 - th0
	_fs[FS_THREATS] += th2 - th1
	_fs[FS_DEFS] += th3 - th2
	_fs[FS_PANIC] += th4 - th3
	_fs[FS_BENCH] += th5 - th4

	var ts0: int = Time.get_ticks_usec()
	var slot: int = _frame % DECIDE_DIV
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var cine_zone: bool = _cine_zone_active()
	var dec_us: int = 0
	_perf_ticked = 0
	for i: int in range(_n):
		var st: int = _state[i]
		if st == ST_DORMANT:
			continue
		_acc[i] += delta
		if i % DECIDE_DIV == slot:
			if cine_zone and _in_cine_zone(Vector3(_px[i], 0.0, _pz[i])):
				_make_dormant(i)   # straggler that reached the stage (e.g. while fleeing)
				_cine_cleared += 1
				continue
			var tr0: int = _tier_for(i)
			_tier[i] = tr0
			# Think staggering: full rate decides every DECIDE_DIV frames, 30-80 m every 2x, far every 4x
			# (worst case ~16 frames = 0.27 s at 60 fps, so robot reactions stay well under 0.5 s).
			_dec_mult = 1 if tr0 == 0 else (2 if tr0 == 1 else 4)
			if _dec_mult == 1 or ((_frame / DECIDE_DIV) + i) % _dec_mult == 0:
				var td: int = Time.get_ticks_usec()
				_decide(i, delta * DECIDE_DIV * _dec_mult)
				dec_us += Time.get_ticks_usec() - td
				st = _state[i]
				if st == ST_DORMANT:
					continue
		# Movement staggering by distance: full rate < TIER0_R, 1/4 rate < TIER1_R, 1/8 beyond (MultiMesh only).
		# Followers run on their leader's tier and phase so a group always moves in the same frame.
		var gl: int = _grp_lead[i]
		var key: int = i
		var tr: int = _tier[i]
		if gl >= 0 and gl != i and gl < _n:
			key = gl
			tr = _tier[gl]
		if tr == 1:
			if (_frame + key) & 3 != 0:
				continue
		elif tr >= 2:
			if (_frame + key) & 7 != 0:
				continue
		var dt: float = minf(_acc[i], 0.3)
		_acc[i] = 0.0
		_perf_ticked += 1
		_timer[i] -= dt
		if gl >= 0 and gl != i:
			if _tick_follower(i, st, dt, nodes):
				continue
			st = _state[i]
		match st:
			ST_WALK, ST_FLEE, ST_EVAC:
				_advance(i, dt, nodes)
			ST_SIT, ST_LAWN:
				_tick_seated(i, dt)
			ST_CHAT:
				_tick_chat(i, dt)
			ST_IDLE:
				if _timer[i] <= 0.0:
					_resume_trip(i)
			ST_COWER:
				if _timer[i] <= 0.0:
					_after_cower(i)
			ST_CHEER:
				if _timer[i] <= 0.0 and not _end_cheer(i):
					_resume_trip(i)
	var ts1: int = Time.get_ticks_usec()
	_process_plan_queue()
	var ts2: int = Time.get_ticks_usec()
	# Bubble upkeep: a pass of 24 slots every 0.5 s (64 every 0.25 s while refilling), but each pass is worked
	# off over the next frames, at most BUBBLE_MAX_PER_FRAME slots per frame (a 64-slot pass cost 5-6 ms).
	_respawn_timer -= delta
	if _respawn_timer <= 0.0:
		_respawn_timer = 0.25 if _wake_boost > 0.0 else 0.5
		_bubble_start = (_frame * 7) % maxi(_n, 1)
		_bubble_k = 0
		_bubble_pending = mini(_n, 24 if _wake_boost <= 0.0 else 64)
	if _bubble_pending > 0:
		var nb_checks: int = mini(_bubble_pending, BUBBLE_MAX_PER_FRAME)
		_bubble_pending -= nb_checks
		_maintain_bubble(nb_checks)
	var ts2b: int = Time.get_ticks_usec()
	if _frame % 30 == 0:
		_safe_zone_top_up()
	var ts3: int = Time.get_ticks_usec()
	_perf_sec[0] += dec_us
	_perf_sec[1] += ts1 - ts0 - dec_us
	_perf_sec[2] += ts2 - ts1
	_perf_sec[3] += ts3 - ts2
	_fs[FS_DECIDE] += dec_us
	_fs[FS_MOVE] += ts1 - ts0 - dec_us
	_fs[FS_ASTAR] += ts2 - ts1
	_fs[FS_SPAWN] += ts2b - ts2
	_fs[FS_SAFE] += ts3 - ts2b


## LOD tier of agent i from the nearest camera / focus point (players): 0 full, 1 quarter rate, 2 far.
func _tier_for(i: int) -> int:
	if not cpu_lod:
		return 0
	var x: float = _px[i]
	var z: float = _pz[i]
	var best: float = INF
	if _render_enabled:
		var cx: float = _cam_pos.x - x
		var cz: float = _cam_pos.z - z
		best = cx * cx + cz * cz
	for f: Vector3 in _focus:
		var fx: float = f.x - x
		var fz: float = f.z - z
		best = minf(best, fx * fx + fz * fz)
	if best < TIER0_R * TIER0_R:
		return 0
	# Fidelity-sensitive agents stay at full rate wherever they are: fleeing / evacuating, walking back to the
	# walkway from a seat (straight line, no corner cutting) and walking over to a seat / circle.
	var st: int = _state[i]
	if st == ST_FLEE or st == ST_EVAC:
		return 0
	if _off_x[i] * _off_x[i] + _off_z[i] * _off_z[i] > 4.0:
		return 0
	if (st == ST_SIT or st == ST_LAWN or st == ST_CHAT) and _soc_phase[i] == 0:
		return 0
	if best < TIER1_R * TIER1_R:
		return 1
	return 2


func _advance(i: int, delta: float, nodes: PackedVector3Array) -> void:
	var a: int = _seg_a[i]
	var b: int = _seg_b[i]
	var spd: float = _speed[i]
	if _off_x[i] * _off_x[i] + _off_z[i] * _off_z[i] > 4.0:
		# Back from a bench / lawn / circle: walk straight back to the spot where we left the walkway (that line
		# was checked clear when leaving), and only then carry on along the path (no corner cutting).
		var ox0: float = _px[i]
		var oz0: float = _pz[i]
		_decay_offset(i, delta)
		_place_on_segment(i, nodes)
		var mdx: float = _px[i] - ox0
		var mdz: float = _pz[i] - oz0
		if mdx * mdx + mdz * mdz > 1e-6:
			_yaw[i] = lerp_angle(_yaw[i], atan2(-mdx, -mdz), clampf(delta * 8.0, 0.0, 1.0))
		_phase[i] = fmod(_phase[i] + spd * delta / (2.4 if _mount[i] == MOUNT_NONE else 3.5), 1.0)
		return
	var t: float = _seg_t[i] + spd * delta
	var guard: int = 0
	while t >= _seg_len[i] and guard < 4:
		guard += 1
		t -= _seg_len[i]
		if not _next_segment(i):
			t = _seg_len[i]
			break
		a = _seg_a[i]
		b = _seg_b[i]
		if _state[i] == ST_IDLE or _state[i] == ST_COWER or _state[i] == ST_DORMANT:
			t = 0.0
			break
	a = _seg_a[i]
	b = _seg_b[i]
	_seg_t[i] = minf(t, _seg_len[i])
	_phase[i] = fmod(_phase[i] + spd * delta / (2.4 if _mount[i] == MOUNT_NONE else 3.5), 1.0)
	_decay_offset(i, delta)
	_place_on_segment(i, nodes)
	# Smooth yaw toward travel direction.
	var pa: Vector3 = nodes[a]
	var pb: Vector3 = nodes[b]
	var dx: float = pb.x - pa.x
	var dz: float = pb.z - pa.z
	if dx * dx + dz * dz > 1e-4:
		var target: float = atan2(-dx, -dz)
		_yaw[i] = lerp_angle(_yaw[i], target, clampf(delta * 8.0, 0.0, 1.0))


func _place_on_segment(i: int, nodes: PackedVector3Array) -> void:
	var a: int = _seg_a[i]
	var b: int = _seg_b[i]
	var pa: Vector3 = nodes[a]
	var pb: Vector3 = nodes[b]
	var old_x: float = _px[i]
	var old_z: float = _pz[i]
	var len: float = maxf(_seg_len[i], 0.001)
	var u: float = clampf(_seg_t[i] / len, 0.0, 1.0)
	var dx: float = (pb.x - pa.x) / len
	var dz: float = (pb.z - pa.z) / len
	var amp: float = lerpf(_amp(a), _amp(b), u)
	var lat: float = _lat[i] * amp
	# perpendicular (right-hand) of travel direction; sign stays per agent so walkers keep their side
	_px[i] = pa.x + (pb.x - pa.x) * u - dz * lat
	_pz[i] = pa.z + (pb.z - pa.z) * u + dx * lat
	_py[i] = lerpf(_node_y[a], _node_y[b], u)
	if _offg[i] != 0:
		# Coming back from a bench / lawn / chat circle: keep the current spot and fade onto the path.
		_offg[i] = 0
		_off_x[i] = old_x - _px[i]
		_off_z[i] = old_z - _pz[i]
	var ox: float = _off_x[i]
	var oz: float = _off_z[i]
	if ox != 0.0 or oz != 0.0:
		_px[i] += ox
		_pz[i] += oz
		if ox * ox + oz * oz > 0.25:
			_py[i] = _ground_y(_px[i], _pz[i], _py[i])


func _amp(node: int) -> float:
	var v: float = _node_amp[node]
	if v >= 0.0:
		return v
	var adj: Array = _graph.get(&"adj")
	var amp: float = LAT_MAX
	for j: int in (adj[node] as PackedInt32Array):
		if not bool(_graph.call(&"edge_has_room", node, j)):
			amp = LAT_TIGHT
			break
	_node_amp[node] = amp / LAT_MAX
	return amp / LAT_MAX


func _next_segment(i: int) -> bool:
	var b: int = _seg_b[i]
	_request_height(b)
	var path: PackedInt32Array = _path[i]
	var pi: int = _path_i[i]
	if pi >= 0 and pi < path.size():
		var nxt: int = path[pi]
		if _cine_zone_active() and _in_cine_zone(_graph_node(nxt)):
			# Cinematic stage ahead: turn back and pick a destination outside the zone.
			_path[i] = PackedInt32Array()
			_path_i[i] = 0
			_set_segment(i, b, _seg_a[i])
			if _state[i] == ST_WALK:
				_choose_destination(i)
			return true
		_path_i[i] = pi + 1
		_set_segment(i, b, nxt)
		return true
	# Path exhausted (or none yet).
	var st: int = _state[i]
	if st == ST_FLEE:
		var threat := Vector3(_flee_x[i], 0.0, _flee_z[i])
		if not _plan_flee(i, threat):
			_start_cower(i)
			return false
		return _next_segment_from_path(i)
	if st == ST_EVAC:
		# Reached cover: go inside (dormant) unless the sector is calm again.
		if _rng.randf() > _density_for_sector(_sector[i]):
			_make_dormant(i)
			return false
		_start_idle(i, _rng.randf_range(6.0, 14.0))
		return false
	if _need_plan[i] != 0:
		# Still waiting for A* (queued=1 or search in progress=2): wander one hop so nobody freezes mid-walk.
		var adj: Array = _graph.get(&"adj")
		var nb: PackedInt32Array = adj[b]
		if nb.size() > 0:
			var pick: int = nb[_rng.randi_range(0, nb.size() - 1)]
			if nb.size() > 1 and pick == _seg_a[i]:
				pick = nb[(nb.find(pick) + 1) % nb.size()]
			if _cine_zone_active() and _in_cine_zone(_graph_node(pick)):
				pick = _seg_a[i]
			_set_segment(i, b, pick)
			return true
		return false
	# Arrived at destination.
	_arrived(i)
	return false


func _next_segment_from_path(i: int) -> bool:
	var path: PackedInt32Array = _path[i]
	var pi: int = _path_i[i]
	if pi < path.size():
		_path_i[i] = pi + 1
		_set_segment(i, _seg_b[i], path[pi])
		return true
	return false


func _set_segment(i: int, a: int, b: int) -> void:
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	_seg_a[i] = a
	_seg_b[i] = b
	_seg_t[i] = 0.0
	var pa: Vector3 = nodes[a]
	var pb: Vector3 = nodes[b]
	_seg_len[i] = maxf(Vector2(pb.x - pa.x, pb.z - pa.z).length(), 0.01)
	_request_height(b)


func _arrived(i: int) -> void:
	var sidx: int = _sector[i]
	var st_name: StringName = _sector_state_by_index(sidx)
	if _mount[i] != MOUNT_NONE:
		_start_idle(i, _rng.randf_range(0.5, 2.5))
		return
	if _grp_lead[i] == i:
		# Friends arriving together stop and chat in a circle by the door / plaza (or all head inside).
		if st_name != &"locked" and _rng.randf() < 0.2:
			_make_dormant(i)
			return
		if not _start_group_chat(i, _rng.randf_range(12.0, 30.0)):
			_start_idle(i, _rng.randf_range(4.0, 9.0))
		return
	if _try_start_social(i, true):
		return
	# Sometimes students simply go inside the building they walked to (churn; respawned elsewhere).
	if st_name != &"locked" and _rng.randf() < 0.22:
		_make_dormant(i)
		return
	var dur: float = _rng.randf_range(3.0, 11.0)
	if _is_locked_unsafe(i):
		# Robot-held sector: most students huddle by the door, then hurry to the next one.
		if _rng.randf() < 0.85:
			_start_cower(i, true)
			_timer[i] = _rng.randf_range(18.0, 34.0)
			return
		dur = _rng.randf_range(8.0, 16.0)
	_start_idle(i, dur)


func _start_idle(i: int, dur: float) -> void:
	_state[i] = ST_IDLE
	_timer[i] = dur
	_speed[i] = 0.0
	_idle_kind[i] = _rng.randi_range(0, 2)


func _resume_trip(i: int) -> void:
	_state[i] = ST_WALK
	_speed[i] = _walk_speed[i]
	if _mount[i] == MOUNT_NONE and _is_locked_unsafe(i):
		_speed[i] = _walk_speed[i] * LOCKED_HURRY   # hurrying, head down
	elif _grp_lead[i] == i:
		_speed[i] = minf(_speed[i], GROUP_SPEED)
	_path[i] = PackedInt32Array()
	_path_i[i] = 0
	_choose_destination(i)


func _choose_destination(i: int) -> void:
	var cur: int = _seg_b[i]
	var comp: PackedInt32Array = _graph.get(&"comp")
	var c: int = comp[cur] if cur < comp.size() else 0
	var pois: PackedInt32Array = _comp_pois.get(c, PackedInt32Array())
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var here: Vector3 = nodes[cur]
	var best: int = -1
	var locked: bool = _sector_state_by_index(_sector[i]) == &"locked" and not _is_safe(here)
	if pois.size() > 0:
		if locked:
			# Hide near the nearest door.
			var bd: float = INF
			for p: int in pois:
				var d: float = here.distance_squared_to(nodes[p])
				if d < bd and d > 9.0:
					bd = d
					best = p
		else:
			for _k: int in range(10):
				var p2: int = pois[_rng.randi_range(0, pois.size() - 1)]
				var d2: float = here.distance_to(nodes[p2])
				if d2 >= TRIP_MIN and d2 <= TRIP_MAX:
					best = p2
					break
	if best < 0:
		# Random reachable node a few hundred metres away (no POI in range).
		var near: PackedInt32Array = _graph.call(&"nodes_in_radius", here, 160.0)
		if near.size() > 0:
			for _k2: int in range(6):
				var cand: int = near[_rng.randi_range(0, near.size() - 1)]
				if comp[cand] == c and here.distance_to(nodes[cand]) > 30.0:
					best = cand
					break
	if best < 0 or (_cine_zone_active() and _in_cine_zone(nodes[best])):
		_start_idle(i, _rng.randf_range(2.0, 5.0))
		return
	_dest[i] = best
	if _need_plan[i] != 1:   # 0 = idle, 2 = a sliced search is running for an old dest (its result gets dropped)
		_need_plan[i] = 1
		_plan_queue.append(i)


func _process_plan_queue() -> void:
	if astar_async and _graph != null:
		if ("nodes" in _graph) and ("adj" in _graph):
			_process_plan_queue_async()
			return
		astar_async = false   # unknown graph type: synchronous sliced search below
	# One shared expansion budget per frame (M5). A search that runs out of budget is resumed next frame,
	# so at most ~PATH_BUDGET_PER_FRAME node expansions happen per frame no matter how many agents plan.
	if _job == null and _graph != null and _graph.has_method(&"new_path_job"):
		_job = _graph.call(&"new_path_job")
	var budget: int = PATH_BUDGET_PER_FRAME
	var started: int = 0
	while budget > 0:
		if _job_agent < 0:
			if started >= PATHS_PER_FRAME or _plan_queue.is_empty():
				break
			var i: int = _plan_queue[0]
			_plan_queue.remove_at(0)
			if i >= _n or _need_plan[i] != 1:
				continue
			_need_plan[i] = 0
			if _state[i] != ST_WALK and _state[i] != ST_IDLE and _state[i] != ST_EVAC:
				continue
			_need_plan[i] = 2   # search in progress (the agent wanders one hop at a time meanwhile)
			started += 1
			_perf_astar += 1
			if _job == null:
				# Graph without job support: single bounded search, charged fully to the budget.
				var mx: int = mini(PATH_MAX_EXPAND, budget)
				_need_plan[i] = 0
				_apply_path(i, _graph.call(&"find_path", _seg_b[i], _dest[i], mx))
				budget -= mx
				continue
			_job_agent = i
			_job_from = _seg_b[i]
			_job_dest = _dest[i]
			_graph.call(&"path_job_begin", _job, _job_from, _job_dest, PATH_MAX_EXPAND)
		var used: int = int(_graph.call(&"path_job_step", _job, budget))
		budget -= maxi(used, 1)
		var st: int = int(_graph.call(&"path_job_status", _job))
		if st == 1:
			continue   # still running: out of budget this frame, resume next frame
		var a: int = _job_agent
		_job_agent = -1
		if a >= _n or _need_plan[a] != 2 or _dest[a] != _job_dest:
			continue   # agent re-planned / was removed meanwhile: drop the stale result
		_need_plan[a] = 0
		if _state[a] != ST_WALK and _state[a] != ST_IDLE and _state[a] != ST_EVAC:
			continue
		var path: PackedInt32Array = _graph.call(&"path_job_result", _job) if st == 2 else PackedInt32Array()
		if path.size() >= 2 and _seg_b[a] != _job_from:
			# The agent kept walking while the search was sliced; only accept if it is still on the route.
			var k: int = path.find(_seg_b[a])
			path = path.slice(k) if k >= 0 else PackedInt32Array()
			if path.is_empty():
				_need_plan[a] = 1
				_plan_queue.append(a)
				continue
		_apply_path(a, path)
	_path_budget_used = PATH_BUDGET_PER_FRAME - budget


## Worker-thread A*: results are applied in request order (at most PATHS_PER_FRAME per frame), then new
## searches are started against snapshots of the graph arrays. Agents waiting for a path keep wandering one
## hop at a time (need_plan == 2), exactly as with the sliced search.
func _process_plan_queue_async() -> void:
	var applied: int = 0
	while not _ajobs.is_empty() and applied < PATHS_PER_FRAME:
		var e: Array = _ajobs[0]
		var tid: int = int(e[0])
		if not WorkerThreadPool.is_task_completed(tid):
			break   # strict request order: later results wait for the oldest one
		WorkerThreadPool.wait_for_task_completion(tid)
		_ajobs.remove_at(0)
		var w: RefCounted = e[1]
		var path: PackedInt32Array = w.get(&"path") if int(w.get(&"status")) == 2 else PackedInt32Array()
		_ajob_pool.append(w)
		applied += 1
		_finish_plan(int(e[2]), int(e[3]), int(e[4]), path)
	var started: int = 0
	if _ajobs.size() >= ASTAR_INFLIGHT_MAX or _plan_queue.is_empty():
		_path_budget_used = 0
		return
	var nodes_s: PackedVector3Array = _graph.get(&"nodes")   # COW snapshot
	var adj_s: Array = _graph.get(&"adj")                    # immutable after build
	var comp_s: PackedInt32Array = _graph.get(&"comp") if ("comp" in _graph) else PackedInt32Array()
	var nn: int = nodes_s.size()
	while _ajobs.size() < ASTAR_INFLIGHT_MAX and started < PATHS_PER_FRAME and not _plan_queue.is_empty():
		var i: int = _plan_queue[0]
		_plan_queue.remove_at(0)
		if i >= _n or _need_plan[i] != 1:
			continue
		_need_plan[i] = 0
		if _state[i] != ST_WALK and _state[i] != ST_IDLE and _state[i] != ST_EVAC:
			continue
		_need_plan[i] = 2
		started += 1
		_perf_astar += 1
		var w2: RefCounted = _ajob_pool.pop_back() if not _ajob_pool.is_empty() else PathWorkerScript.new()
		w2.call(&"prepare", nn)   # big scratch arrays are sized here, on the main thread
		var from: int = _seg_b[i]
		var dest: int = _dest[i]
		var t2: int = WorkerThreadPool.add_task(Callable(w2, &"solve").bind(nodes_s, adj_s, comp_s, from, dest, PATH_MAX_EXPAND), false, "crowd_astar")
		_ajobs.append([t2, w2, i, from, dest])
	_path_budget_used = 0   # no main-thread expansions


func _finish_plan(a: int, from: int, dest: int, path: PackedInt32Array) -> void:
	if a >= _n or _need_plan[a] != 2 or _dest[a] != dest:
		return   # agent re-planned / was removed meanwhile: drop the stale result
	_need_plan[a] = 0
	if _state[a] != ST_WALK and _state[a] != ST_IDLE and _state[a] != ST_EVAC:
		return
	if path.size() >= 2 and _seg_b[a] != from:
		# The agent kept walking while the search ran; only accept if it is still on the route.
		var k: int = path.find(_seg_b[a])
		path = path.slice(k) if k >= 0 else PackedInt32Array()
		if path.is_empty():
			_need_plan[a] = 1
			_plan_queue.append(a)
			return
	_apply_path(a, path)


func _apply_path(i: int, path: PackedInt32Array) -> void:
	if path.size() >= 2:
		_path[i] = path
		_path_i[i] = 1
	else:
		_path[i] = PackedInt32Array()
		_path_i[i] = 0


# ------------------------------------------------------------------------------------------------
# Decisions (staggered: each agent every DECIDE_DIV frames)
# ------------------------------------------------------------------------------------------------

func _decide(i: int, _dt: float) -> void:
	var st: int = _state[i]
	var x: float = _px[i]
	var z: float = _pz[i]
	# nearest threat
	var best_d2: float = INF
	var tx: float = 0.0
	var tz: float = 0.0
	var r2: float = THREAT_R * THREAT_R
	for e: Vector3 in _enemy_pos:
		var dx: float = e.x - x
		var dz: float = e.z - z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2 and d2 <= r2:
			best_d2 = d2
			tx = e.x
			tz = e.z
	for p: Vector4 in _panic_pts:
		var dx2: float = p.x - x
		var dz2: float = p.y - z
		var d22: float = dx2 * dx2 + dz2 * dz2
		if d22 <= p.z * p.z and d22 < best_d2:
			best_d2 = d22
			tx = p.x
			tz = p.y
	var threatened: bool = best_d2 < INF
	if threatened:
		_flee_x[i] = tx
		_flee_z[i] = tz
		if st == ST_WALK or st == ST_IDLE or st == ST_CHEER or st == ST_EVAC or st == ST_SIT or st == ST_LAWN or st == ST_CHAT:
			_start_flee(i, Vector3(tx, 0.0, tz))   # sitters / chatters stand up and run too
		elif st == ST_FLEE:
			_timer[i] = maxf(_timer[i], 4.0)
		elif st == ST_COWER:
			_timer[i] = maxf(_timer[i], 2.0)
		return
	if st == ST_FLEE:
		var fdx: float = _flee_x[i] - x
		var fdz: float = _flee_z[i] - z
		if _timer[i] <= 0.0 and fdx * fdx + fdz * fdz > CALM_R * CALM_R:
			_resume_trip(i)
		return
	# Calm: refresh sector membership occasionally, thank nearby players in liberated sectors.
	if (_frame / DECIDE_DIV + i) % 30 < _dec_mult:
		var old_s: int = _sector[i]
		_sector[i] = _sector_index_at(Vector3(x, 0.0, z))
		if st == ST_WALK and _sector[i] != old_s and _mount[i] == MOUNT_NONE and _is_locked_unsafe(i):
			# Strolled into a robot-held sector: friends split up, everyone hurries to the nearest door.
			if _grp_lead[i] >= 0:
				_leave_group(i)
			_resume_trip(i)
			return
	if st == ST_WALK or st == ST_IDLE:
		if _sector_state_by_index(_sector[i]) == &"liberated":
			for pp: Vector3 in _player_pos:
				var pdx: float = pp.x - x
				var pdz: float = pp.z - z
				if pdx * pdx + pdz * pdz < 20.0:
					if _rng.randf() < 0.35:
						_bark(&"civ_grateful", Vector3(x, _py[i] + 1.7, z))
						if st == ST_IDLE:
							_idle_kind[i] = 2
					break
		elif _player_pos.size() > 0 and _rng.randf() < 0.002 * _dec_mult:
			for pp2: Vector3 in _player_pos:
				if Vector2(pp2.x - x, pp2.z - z).length_squared() < 64.0:
					_bark(&"civ_idle", Vector3(x, _py[i] + 1.7, z))
					break
		if st == ST_WALK and _grp_lead[i] < 0 and _rng.randf() < SOCIAL_PASS_P * _dec_mult:
			_try_start_social(i, false)
		elif st == ST_WALK and _grp_lead[i] == i and _rng.randf() < GROUP_CHAT_PASS_P * _dec_mult and not _is_locked_unsafe(i) and _sector[i] >= 0:
			_start_group_chat(i, _rng.randf_range(8.0, 20.0))   # friends stop on the way for a quick chat


func _start_flee(i: int, threat: Vector3) -> void:
	var was_soc: bool = _state[i] == ST_SIT or _state[i] == ST_LAWN or _state[i] == ST_CHAT \
		or _off_x[i] * _off_x[i] + _off_z[i] * _off_z[i] > 4.0
	_end_social_if(i)
	if _grp_lead[i] >= 0:
		_leave_group(i)
	if was_soc:
		_flee_reanchor(i, threat)
	_flee_x[i] = threat.x
	_flee_z[i] = threat.z
	var was: int = _state[i]
	_state[i] = ST_FLEE
	_timer[i] = _rng.randf_range(5.0, 9.0)
	var run: float = _rng.randf_range(4.4, 6.2) if _mount[i] == MOUNT_NONE else _rng.randf_range(6.5, 8.0)
	_speed[i] = run
	_need_plan[i] = 0
	# Turn around on the current segment if the threat lies ahead.
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var pa: Vector3 = nodes[_seg_a[i]]
	var pb: Vector3 = nodes[_seg_b[i]]
	var da: float = Vector2(pa.x - threat.x, pa.z - threat.z).length_squared()
	var db: float = Vector2(pb.x - threat.x, pb.z - threat.z).length_squared()
	if db < da:
		var a: int = _seg_a[i]
		_seg_a[i] = _seg_b[i]
		_seg_b[i] = a
		_seg_t[i] = maxf(0.0, _seg_len[i] - _seg_t[i])
		_lat[i] = -_lat[i]
	if not _plan_flee(i, threat):
		var d_now: float = Vector2(_px[i] - threat.x, _pz[i] - threat.z).length()
		if d_now < CORNER_R:
			_start_cower(i)
			return
	if was != ST_FLEE:
		_emit_reaction(&"flee", Vector3(_px[i], _py[i], _pz[i]))
		if _rng.randf() < 0.25:
			_bark(&"civ_flee", Vector3(_px[i], _py[i] + 1.7, _pz[i]))


## A student off the walkway (bench / lawn / chat circle) would normally walk straight back to where it left
## the path, which can be toward the robot. Re-anchor to a walkway node on the far side (clear straight line)
## so the way back onto the network already leads away.
func _flee_reanchor(i: int, threat: Vector3) -> void:
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var adj: Array = _graph.get(&"adj")
	var p := Vector2(_px[i], _pz[i])
	var t2 := Vector2(threat.x, threat.z)
	var away: Vector2 = (p - t2).normalized()
	if away == Vector2.ZERO:
		return
	var d0: float = p.distance_to(t2)
	var best: int = -1
	var best_d: float = -INF
	for r: float in [10.0, 5.0, 0.0]:
		var q: Vector2 = p + away * r
		var nd: int = int(_graph.call(&"nearest_node", Vector3(q.x, 0.0, q.y), 20.0))
		if nd < 0 or nd == best or (adj[nd] as PackedInt32Array).is_empty():
			continue
		var np := Vector2(nodes[nd].x, nodes[nd].z)
		if np.distance_to(p) > 22.0:
			continue
		if _spots != null and not bool(_spots.line_clear(p, np)):
			continue
		var dn: float = np.distance_to(t2)
		if dn > best_d:
			best_d = dn
			best = nd
	if best < 0 or best_d < d0 - 1.0:
		return   # nothing better: keep the normal way back
	var nb: PackedInt32Array = adj[best]
	var b: int = nb[0]
	var bd: float = -INF
	for c: int in nb:
		var dc: float = Vector2(nodes[c].x - t2.x, nodes[c].z - t2.y).length()
		if dc > bd:
			bd = dc
			b = c
	_set_segment(i, best, b)
	_path[i] = PackedInt32Array()
	_path_i[i] = 0
	_offg[i] = 1   # keep the current spot; the offset fades onto the new anchor


## Greedy flee path from seg_b: each hop picks the neighbour that gains the most distance from the threat
## (small detours allowed, never toward it). Returns false when not even one hop is possible (cornered).
func _plan_flee(i: int, threat: Vector3) -> bool:
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var adj: Array = _graph.get(&"adj")
	var cur: int = _seg_b[i]
	var prev: int = _seg_a[i]
	var path := PackedInt32Array()
	path.append(cur)
	var visited: Dictionary = {cur: true, prev: true}
	var t2 := Vector2(threat.x, threat.z)
	var cur_d: float = Vector2(nodes[cur].x, nodes[cur].z).distance_to(t2)
	for _hop: int in range(14):
		var best: int = -1
		var best_d: float = cur_d - 0.75
		for j: int in (adj[cur] as PackedInt32Array):
			if visited.has(j):
				continue
			var d: float = Vector2(nodes[j].x, nodes[j].z).distance_to(t2)
			if d > best_d:
				best_d = d
				best = j
		if best < 0:
			break
		visited[best] = true
		path.append(best)
		cur = best
		cur_d = best_d
	_path[i] = path
	_path_i[i] = 1
	return path.size() >= 2


func _start_cower(i: int, quiet: bool = false) -> void:
	_end_social_if(i)
	var was: int = _state[i]
	_state[i] = ST_COWER
	_timer[i] = _rng.randf_range(4.0, 7.5)
	_speed[i] = 0.0
	if was != ST_COWER and not quiet:
		_emit_reaction(&"cower", Vector3(_px[i], _py[i], _pz[i]))
		if _rng.randf() < 0.35:
			_bark(&"civ_cower", Vector3(_px[i], _py[i] + 1.2, _pz[i]))


func _after_cower(i: int) -> void:
	var d: float = Vector2(_px[i] - _flee_x[i], _pz[i] - _flee_z[i]).length()
	var still: bool = false
	for e: Vector3 in _enemy_pos:
		if Vector2(e.x - _px[i], e.z - _pz[i]).length() < THREAT_R:
			still = true
			break
	if still and d < CORNER_R * 0.8:
		_timer[i] = _rng.randf_range(2.0, 4.0)
		return
	if still:
		_state[i] = ST_WALK  # allow _start_flee to re-evaluate from scratch
		_start_flee(i, Vector3(_flee_x[i], 0.0, _flee_z[i]))
		if _state[i] == ST_COWER:
			_timer[i] = _rng.randf_range(2.0, 4.0)
		return
	if _mount[i] == MOUNT_NONE and _is_locked_unsafe(i):
		var r: float = _rng.randf()
		if r < LOCKED_STAY_P:
			# Robot-held sector: many stay huddled in the doorway a while longer instead of braving the street again.
			_timer[i] = _rng.randf_range(10.0, 22.0)
			return
		if r < LOCKED_STAY_P + LOCKED_INSIDE_P:
			_make_dormant(i)   # slipped inside the building (keeps locked sectors thin; respawn obeys the density lottery)
			return
	_resume_trip(i)


func _start_evac(i: int) -> void:
	_end_social_if(i)
	_state[i] = ST_EVAC
	_speed[i] = _rng.randf_range(2.4, 3.2) if _mount[i] == MOUNT_NONE else _rng.randf_range(5.0, 6.5)
	# Head for the nearest door in the same component.
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var comp: PackedInt32Array = _graph.get(&"comp")
	var here: Vector3 = nodes[_seg_b[i]]
	var pois: PackedInt32Array = _comp_pois.get(comp[_seg_b[i]], PackedInt32Array())
	var best: int = -1
	var bd: float = INF
	for p: int in pois:
		var d: float = here.distance_squared_to(nodes[p])
		if d < bd:
			bd = d
			best = p
	_path[i] = PackedInt32Array()
	_path_i[i] = 0
	if best >= 0 and best != _seg_b[i]:
		_dest[i] = best
		_need_plan[i] = 1
		_plan_queue.append(i)


## Budget saturated after a liberation: send some far off-campus walkers inside so the freed slots respawn
## in the now denser liberated sector (out of view: > 90 m from every focus point).
func _reallocate_budget() -> void:
	var dormant: int = 0
	for i: int in range(_n):
		if _state[i] == ST_DORMANT:
			dormant += 1
	if dormant > _n / 8:
		return
	for i: int in range(_n):
		if (_state[i] != ST_WALK and _state[i] != ST_IDLE) or _sector[i] >= 0 or _grp_lead[i] >= 0:
			continue
		if _min_focus_dist(Vector3(_px[i], 0.0, _pz[i])) < 80.0:
			continue
		if _rng.randf() < 0.6:
			_make_dormant(i)


func _on_sector_liberated(sidx: int) -> void:
	var cheered: int = 0
	var best_pos := Vector3.INF
	var best_d: float = INF
	for i: int in range(_n):
		var st: int = _state[i]
		if st == ST_DORMANT:
			continue
		if _sector[i] != sidx:
			continue
		if st == ST_FLEE:
			continue
		var soc_st: int = st if (st == ST_SIT or st == ST_LAWN or st == ST_CHAT) else 0
		if soc_st != 0 and (_soc_phase[i] == 1 or st == ST_CHAT):
			# Stand up to cheer, then go back to the bench / lawn / chat circle.
			if st == ST_SIT and _idle_kind[i] == 0:
				_px[i] = _soc_x[i] - sin(_soc_yaw[i]) * 0.6   # step off the bench to its front
				_pz[i] = _soc_z[i] - cos(_soc_yaw[i]) * 0.6
				_py[i] = _ground_y(_px[i], _pz[i], _soc_y[i])
				_soc_phase[i] = 2
			else:
				_soc_phase[i] = 0
			_soc_resume[i] = soc_st
		else:
			_end_social_if(i)   # still walking over: just stand and cheer
		_state[i] = ST_CHEER
		_timer[i] = _rng.randf_range(4.0, 8.5)
		_speed[i] = 0.0
		cheered += 1
		var p := Vector3(_px[i], _py[i], _pz[i])
		var d: float = _dist_to_camera_or_focus(p)
		if d < best_d:
			best_d = d
			best_pos = p
	# chat circles cheer and resume together (followers wait for their leader)
	for j: int in range(_n):
		var L: int = _grp_lead[j]
		if L >= 0 and L != j and _soc_resume[j] == ST_CHAT and _state[L] == ST_CHEER:
			_timer[j] = _timer[L]
	_reallocate_budget()
	if cheered > 0:
		_emit_reaction(&"cheer", best_pos)
		_cheer_bark_queue.append(best_pos + Vector3(0, 1.7, 0))
		if cheered > 6:
			_cheer_bark_queue.append(best_pos + Vector3(1.5, 1.7, 0.5))
	_wake_boost = 4.0


func _tick_cheer_barks(delta: float) -> void:
	if _cheer_bark_queue.is_empty():
		return
	_cheer_bark_timer -= delta
	if _cheer_bark_timer > 0.0:
		return
	var p: Vector3 = _cheer_bark_queue.pop_front()
	_bark(&"civ_cheer", p, true)
	_cheer_bark_timer = 1.8


# ------------------------------------------------------------------------------------------------
# Threat sensing
# ------------------------------------------------------------------------------------------------

func _refresh_threats() -> void:
	_enemy_pos.clear()
	if not is_inside_tree():
		return
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not (n is Node3D) or not n.is_inside_tree():
			continue
		if n.has_method(&"is_dead") and bool(n.call(&"is_dead")):
			continue
		_enemy_pos.append((n as Node3D).global_position)
	_player_pos.clear()
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if p is Node3D and p.is_inside_tree():
			_player_pos.append((p as Node3D).global_position)


func _tick_panic_points(delta: float) -> void:
	var k: int = _panic_pts.size() - 1
	while k >= 0:
		var p: Vector4 = _panic_pts[k]
		p.w -= delta
		if p.w <= 0.0:
			_panic_pts.remove_at(k)
		else:
			_panic_pts[k] = p
		k -= 1


func _add_panic_point(pos: Vector3, radius: float, ttl: float = 5.0) -> void:
	while _panic_pts.size() >= PANIC_MAX:
		_panic_pts.pop_front()
	_panic_pts.append(Vector4(pos.x, pos.z, radius, ttl))


# ------------------------------------------------------------------------------------------------
# Spawning / bubble / density
# ------------------------------------------------------------------------------------------------

func _resize_arrays(n: int) -> void:
	for d: int in range(n, _n):
		_end_social_if(d)   # free the bench seats of slots that are cut
	_px.resize(n); _py.resize(n); _pz.resize(n); _yaw.resize(n)
	_seg_a.resize(n); _seg_b.resize(n); _seg_t.resize(n); _seg_len.resize(n); _lat.resize(n)
	_state.resize(n); _timer.resize(n); _speed.resize(n); _walk_speed.resize(n)
	_path.resize(n); _path_i.resize(n); _dest.resize(n); _need_plan.resize(n)
	_agent_seed.resize(n); _variant.resize(n); _mount.resize(n); _phase.resize(n); _sector.resize(n)
	_flee_x.resize(n); _flee_z.resize(n); _keep.resize(n); _idle_kind.resize(n)
	_grp_lead.resize(n); _grp_id.resize(n); _grp_back.resize(n)
	_soc_x.resize(n); _soc_z.resize(n); _soc_y.resize(n); _soc_yaw.resize(n); _soc_ref.resize(n); _soc_phase.resize(n)
	_soc_resume.resize(n)
	_off_x.resize(n); _off_z.resize(n); _offg.resize(n)
	_grp_lat.resize(n); _grp_rank.resize(n)
	_tier.resize(n); _acc.resize(n)
	if n < _n:
		var q := PackedInt32Array()
		for i: int in _plan_queue:
			if i < n:
				q.append(i)
		_plan_queue = q
	_n = n


func _init_slot(i: int) -> void:
	var s: int = hash([_seed, i, "agent"]) & 0x7fffffff
	_agent_seed[i] = s
	_keep[i] = float(s % 10007) / 10007.0
	_lat[i] = (float((s >> 7) % 1000) / 1000.0 * 2.0 - 1.0) * LAT_MAX
	_phase[i] = float((s >> 3) % 100) / 100.0
	_path[i] = PackedInt32Array()
	_path_i[i] = 0
	_need_plan[i] = 0
	_state[i] = ST_DORMANT
	_sector[i] = -1
	_idle_kind[i] = 0
	_grp_lead[i] = -1
	_grp_id[i] = 0
	_grp_back[i] = 0.0
	_soc_ref[i] = -1
	_soc_phase[i] = 0
	_soc_resume[i] = 0
	_off_x[i] = 0.0
	_off_z[i] = 0.0
	_offg[i] = 0
	var mount: int = MOUNT_NONE
	var variant: int = s % 12
	if _appearance != null:
		var prof: Variant = _appearance.call(&"random_profile", s)
		if typeof(prof) == TYPE_DICTIONARY:
			var m: String = str((prof as Dictionary).get("mount", "none"))
			mount = {"bike": MOUNT_BIKE, "scooter": MOUNT_SCOOTER, "skateboard": MOUNT_BOARD, "board": MOUNT_BOARD}.get(m, MOUNT_NONE)
			if _has_static(_appearance, "lod_variant_for_profile"):
				variant = int(_appearance.call(&"lod_variant_for_profile", prof))
	else:
		var r: int = (s >> 11) % 100
		if r < 10:
			mount = MOUNT_BIKE
		elif r < 18:
			mount = MOUNT_SCOOTER
		elif r < 22:
			mount = MOUNT_BOARD
	_mount[i] = mount
	_variant[i] = clampi(variant, 0, maxi(_lod_variants - 1, 0)) if _lod_variants > 1 else 0
	var ws: float = 1.15 + float((s >> 5) % 100) / 100.0 * 0.45
	if mount == MOUNT_BIKE:
		ws = 4.6 + float((s >> 5) % 100) / 100.0 * 1.2
	elif mount == MOUNT_SCOOTER:
		ws = 4.0 + float((s >> 5) % 100) / 100.0 * 1.0
	elif mount == MOUNT_BOARD:
		ws = 3.2 + float((s >> 5) % 100) / 100.0 * 0.8
	_walk_speed[i] = ws


func _maintain_bubble(count: int = 24) -> void:
	if _focus.is_empty() or _n <= 0:
		return
	var limit: int = mini(_n, count)
	for k: int in range(limit):
		var i: int = (_bubble_start + _bubble_k) % _n
		_bubble_k += 1
		if _state[i] == ST_DORMANT:
			_try_spawn(i, false)
			continue
		var p := Vector3(_px[i], 0.0, _pz[i])
		if _min_focus_dist(p) > DESPAWN_R:
			_make_dormant(i)
			_try_spawn(i, false)


func _make_dormant(i: int) -> void:
	_end_social_if(i)
	if _grp_lead[i] == i:
		# Leader goes inside / out of range: nearby friends go with it, stragglers carry on alone.
		var gid: int = _grp_id[i]
		_grp_lead[i] = -1
		_grp_id[i] = 0
		for j: int in range(_n):
			if j != i and _grp_lead[j] == i and _grp_id[j] == gid:
				if _state[j] != ST_DORMANT and Vector2(_px[j] - _px[i], _pz[j] - _pz[i]).length() < 8.0:
					_make_dormant(j)
				else:
					_leave_group(j)
	elif _grp_lead[i] >= 0:
		_grp_lead[i] = -1
		_grp_id[i] = 0
	_off_x[i] = 0.0
	_off_z[i] = 0.0
	_offg[i] = 0
	_state[i] = ST_DORMANT
	_speed[i] = 0.0
	_need_plan[i] = 0
	_path[i] = PackedInt32Array()


## Spawn slot i somewhere in the focus bubble. initial=true places anywhere (incl. near the camera) and
## seeds chat groups; later spawns prefer doors (POIs) or the bubble's outer ring so nobody pops in view.
func _try_spawn(i: int, initial: bool) -> bool:
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var adj: Array = _graph.get(&"adj")
	if _focus.is_empty():
		_focus.append(Vector3.ZERO)
	var node: int = -1
	for _attempt: int in range(4):
		var f: Vector3 = _focus[_rng.randi_range(0, _focus.size() - 1)]
		var cand: int = -1
		if not initial and _rng.randf() < 0.5 and _poi_nodes.size() > 0:
			# Walk out of a building door inside the bubble.
			for _k: int in range(12):
				var pn: int = _poi_nodes[_rng.randi_range(0, _poi_nodes.size() - 1)]
				if nodes[pn].distance_to(f) < BUBBLE_R:
					cand = pn
					break
		if cand < 0:
			var rmin: float = 0.0 if initial else 70.0
			var ang: float = _rng.randf() * TAU
			var rad: float = sqrt(_rng.randf_range(rmin * rmin, BUBBLE_R * BUBBLE_R))
			var p := Vector3(f.x + cos(ang) * rad, 0.0, f.z + sin(ang) * rad)
			cand = int(_graph.call(&"nearest_node", p, 30.0))
		if cand < 0 or (adj[cand] as PackedInt32Array).is_empty():
			continue
		if _cine_zone_active() and _in_cine_zone(nodes[cand]):
			continue   # no spawns on the cinematic stage
		var sidx: int = _sector_index_at(nodes[cand])
		if _keep[i] > _density_at(sidx, nodes[cand]):
			# Density lottery says "not here" — stay dormant (retried later; liberation raises density).
			_sector[i] = sidx
			return false
		node = cand
		_sector[i] = sidx
		break
	if node < 0:
		return false
	_spawn_at_node(i, node, initial)
	return true


## Shared spawn setup: put slot i on a segment leaving `node` and start its behaviour.
func _spawn_at_node(i: int, node: int, initial: bool) -> void:
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var adj: Array = _graph.get(&"adj")
	var nb: PackedInt32Array = adj[node]
	var other: int = nb[_rng.randi_range(0, nb.size() - 1)]
	_set_segment(i, node, other)
	_request_height(node)
	_seg_t[i] = _rng.randf() * _seg_len[i] if initial else 0.0
	_path[i] = PackedInt32Array()
	_path_i[i] = 0
	_need_plan[i] = 0
	_speed[i] = _walk_speed[i]
	_grp_lead[i] = -1
	_grp_id[i] = 0
	_soc_ref[i] = -1
	_soc_resume[i] = 0
	_off_x[i] = 0.0
	_off_z[i] = 0.0
	_offg[i] = 0
	_place_on_segment(i, nodes)
	var pa: Vector3 = nodes[node]
	var pb: Vector3 = nodes[other]
	_yaw[i] = atan2(-(pb.x - pa.x), -(pb.z - pa.z))
	var st_name: StringName = _sector_state_by_index(_sector[i])
	if initial and _mount[i] == MOUNT_NONE and _rng.randf() < SEED_SOCIAL_P and _seed_social(i):
		return   # already sitting on a bench / lounging on a lawn when the scene starts
	if initial and _mount[i] == MOUNT_NONE and _rng.randf() < 0.18:
		# Chat group / standing around.
		if st_name != &"locked" and _rng.randf() < 0.55:
			_start_idle(i, 1.0)
			if _recruit_group(i) > 0 and _start_group_chat(i, _rng.randf_range(6.0, 30.0)):
				return
		_start_idle(i, _rng.randf_range(8.0, 26.0))
		_idle_kind[i] = 2 if _rng.randf() < 0.6 else 1
		_yaw[i] = _rng.randf() * TAU
		return
	if st_name == &"contested" and not _is_safe(nodes[node]):
		_start_evac(i)
		return
	_resume_trip(i)
	if _mount[i] == MOUNT_NONE and st_name != &"locked" and _rng.randf() < GROUP_P:
		_recruit_group(i)


## Safe zones: HUB plus every Rest Stop entrance (data/reststops/stops.json, optional runtime nodes).
func _load_safe_points() -> void:
	if _safe_loaded:
		return
	_safe_loaded = true
	_safe_pts = PackedVector3Array([HUB_POS])
	if FileAccess.file_exists(REST_STOPS_JSON):
		var txt: String = FileAccess.get_file_as_string(REST_STOPS_JSON)
		var data: Variant = JSON.parse_string(txt)
		var stops: Array = []
		if data is Dictionary:
			stops = (data as Dictionary).get("stops", [])
		elif data is Array:
			stops = data
		for s: Variant in stops:
			if not (s is Dictionary):
				continue
			var e: Variant = (s as Dictionary).get("entrance_xz", null)
			var p := Vector3.INF
			if e is Array and (e as Array).size() >= 2:
				p = Vector3(float(e[0]), 0.0, float(e[1]))
			elif e is Dictionary:
				var ed: Dictionary = e
				p = Vector3(float(ed.get("x", 0.0)), 0.0, float(ed.get("z", ed.get("y", 0.0))))
			if p != Vector3.INF:
				_safe_pts.append(p)
	if _world != null and is_instance_valid(_world) and _safe_pts.size() <= 1:
		var rs: Node = _world.get_node_or_null("Systems/RestStops")
		if rs != null:
			for c: Node in rs.get_children():
				if c is Node3D:
					var gp: Vector3 = (c as Node3D).global_position
					_safe_pts.append(Vector3(gp.x, 0.0, gp.z))


func get_safe_points() -> PackedVector3Array:
	_load_safe_points()
	return _safe_pts


func _is_safe(p: Vector3) -> bool:
	_load_safe_points()
	for s: Vector3 in _safe_pts:
		var dx: float = p.x - s.x
		var dz: float = p.z - s.z
		if dx * dx + dz * dz < SAFE_R * SAFE_R:
			return true
	return false


func _density_at(sidx: int, p: Vector3) -> float:
	var d: float = _density_for_sector(sidx)
	if d < SAFE_DENSITY and _is_safe(p):
		return SAFE_DENSITY
	return d


func _is_locked_unsafe(i: int) -> bool:
	return _sector_state_by_index(_sector[i]) == &"locked" and not _is_safe(Vector3(_px[i], 0.0, _pz[i]))


## Keep at least SAFE_MIN students around each safe point that is inside a focus bubble,
## whatever the sector state (bypasses the density lottery).
func _safe_zone_top_up() -> void:
	if _focus.is_empty() or _graph == null or _n == 0:
		return
	_load_safe_points()
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var adj: Array = _graph.get(&"adj")
	for s: Vector3 in _safe_pts:
		if _min_focus_dist(s) > BUBBLE_R:
			continue
		var cnt: int = 0
		for i: int in range(_n):
			if _state[i] == ST_DORMANT:
				continue
			var dx: float = _px[i] - s.x
			var dz: float = _pz[i] - s.z
			if dx * dx + dz * dz < SAFE_R * SAFE_R:
				cnt += 1
		var need: int = mini(SAFE_MIN - cnt, 8)
		if need <= 0:
			continue
		var start: int = (_frame * 13) % _n
		for k: int in range(_n):
			if need <= 0:
				break
			var i2: int = (start + k) % _n
			if _state[i2] != ST_DORMANT:
				continue
			var node: int = -1
			for _a: int in range(4):
				var ang: float = _rng.randf() * TAU
				var rad: float = sqrt(_rng.randf()) * SAFE_R * 0.9
				var q := Vector3(s.x + cos(ang) * rad, 0.0, s.z + sin(ang) * rad)
				var cand: int = int(_graph.call(&"nearest_node", q, 30.0))
				if cand < 0 or (adj[cand] as PackedInt32Array).is_empty():
					continue
				if _cine_zone_active() and _in_cine_zone(nodes[cand]):
					continue
				if Vector2(nodes[cand].x - s.x, nodes[cand].z - s.z).length() < SAFE_R:
					node = cand
					break
			if node < 0:
				break
			_sector[i2] = _sector_index_at(nodes[node])
			_spawn_at_node(i2, node, false)
			need -= 1


func _density_for_sector(sidx: int) -> float:
	var st: StringName = _sector_state_by_index(sidx)
	match st:
		&"locked":
			return DENSITY_LOCKED
		&"contested":
			return DENSITY_CONTESTED
		&"liberated":
			return DENSITY_LIBERATED
	return DENSITY_UNKNOWN


func _sector_state_by_index(sidx: int) -> StringName:
	if sidx < 0 or sidx >= _sector_ids.size():
		return &""
	return _sector_state.get(_sector_ids[sidx], &"")


func _sector_index_at(p: Vector3) -> int:
	var sid: StringName
	if not _poly_defs.is_empty():
		sid = SectorFallback.call(&"sector_at_in_polys", p, _poly_defs)
	elif _defs_live:
		sid = SectorFallback.call(&"sector_at_in_defs", p, _defs)
	else:
		sid = SectorFallback.call(&"get_static_sector_at", p)
	if sid == &"":
		return -1
	var idx: int = _sector_ids.find(sid)
	if idx < 0:
		_sector_ids.append(sid)
		idx = _sector_ids.size() - 1
	return idx


func _refresh_sector_defs() -> void:
	_defs_timer = 5.0
	var live: Array = []
	var m: Node = get_node_or_null(^"/root/Match") if is_inside_tree() else null
	if m != null and m.has_method(&"get_sector_defs"):
		var v: Variant = m.call(&"get_sector_defs")
		if typeof(v) == TYPE_ARRAY:
			live = v
	_defs_live = not live.is_empty()
	_defs = live
	if _poly_defs.is_empty():
		_poly_defs = SectorFallback.call(&"get_polygon_defs")
	if _sector_ids.is_empty():
		for sid: Variant in SectorFallback.call(&"get_sector_ids"):
			_sector_ids.append(StringName(str(sid)))
	for dv: Variant in live:
		if typeof(dv) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = dv
		var sid2 := StringName(str(d.get("id", "")))
		if sid2 == &"":
			continue
		if not _sector_ids.has(sid2):
			_sector_ids.append(sid2)
		if d.has("state") and not _sector_state.has(sid2):
			_sector_state[sid2] = StringName(str(d["state"]))


func _index_pois() -> void:
	_comp_pois.clear()
	_poi_nodes = PackedInt32Array()
	_poi_kind = PackedByteArray()
	var comp: PackedInt32Array = _graph.get(&"comp")
	var poi: Dictionary = _graph.get(&"poi")
	for k: Variant in poi.keys():
		var e: Dictionary = poi[k]
		var node: int = int(e.get("node", -1))
		if node < 0 or node >= comp.size():
			continue
		_poi_nodes.append(node)
		_poi_kind.append(1 if StringName(str(e.get("kind", ""))) == &"residence" else 0)
		var c: int = comp[node]
		var arr: PackedInt32Array = _comp_pois.get(c, PackedInt32Array())
		arr.append(node)
		_comp_pois[c] = arr


func _budget_from_settings() -> int:
	return int(PRESET_BUDGET.get(_preset_name(), 140))


func _preset_name() -> String:
	var s: Node = get_node_or_null(^"/root/Settings") if is_inside_tree() else null
	if s != null and s.has_method(&"get_value"):
		return str(s.call(&"get_value", "video", "preset", "auto")).to_lower()
	return "auto"


# ------------------------------------------------------------------------------------------------
# Focus
# ------------------------------------------------------------------------------------------------

func _update_focus(force: bool) -> void:
	_focus_timer = 0.5
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		_cam_pos = cam.global_position
	if _focus_explicit and not force:
		return
	if _focus_explicit:
		return
	var pts := PackedVector3Array()
	if _focus_provider.is_valid():
		var v: Variant = _focus_provider.call()
		if typeof(v) == TYPE_PACKED_VECTOR3_ARRAY:
			pts = v
		elif typeof(v) == TYPE_ARRAY:
			for e: Variant in v:
				if typeof(e) == TYPE_VECTOR3:
					pts.append(e)
	if pts.is_empty():
		if cam != null:
			pts.append(cam.global_position)
		for p: Vector3 in _player_pos:
			pts.append(p)
	if pts.is_empty():
		pts.append(Vector3.ZERO)
	_focus = pts


func _min_focus_dist(p: Vector3) -> float:
	var best: float = INF
	for f: Vector3 in _focus:
		best = minf(best, Vector2(f.x - p.x, f.z - p.z).length())
	return best


func _dist_to_camera_or_focus(p: Vector3) -> float:
	if _render_enabled:
		return Vector2(_cam_pos.x - p.x, _cam_pos.z - p.z).length()
	return _min_focus_dist(p)


# ------------------------------------------------------------------------------------------------
# Barks
# ------------------------------------------------------------------------------------------------

func _audio_has_pool(ad: Node, pool: StringName) -> bool:
	# Ask Audio's BarkLibrary first (avoids "unknown bark pool" warnings); unknown library shape -> just try.
	var lib: Variant = ad.call(&"get_module", &"BarkLibrary") if ad.has_method(&"get_module") else null
	if lib is Object and (lib as Object).has_method(&"has_pool"):
		return bool((lib as Object).call(&"has_pool", pool))
	return lib == null and not ad.has_method(&"get_module")


func _bark(pool: StringName, pos: Vector3, force_audible: bool = false) -> void:
	if _cine_suppressed():
		return
	var now: float = _time
	if now < float(_bark_next.get(pool, -1.0)):
		return
	if not force_audible and _dist_to_camera_or_focus(pos) > BARK_HEAR_R:
		return
	_bark_next[pool] = now + float(BARK_COOLDOWN.get(pool, 8.0))
	var text: String = ""
	var line_id: StringName = pool
	var ad: Node = get_node_or_null(^"/root/AudioDirector") if is_inside_tree() else null
	if ad != null and ad.has_method(&"bark") and _audio_has_pool(ad, pool):
		var r: Variant = ad.call(&"bark", pool, &"civilian", pos, {"source": "crowd"})
		if typeof(r) == TYPE_STRING:
			text = r
	var via: String = "audio_director"
	if text.is_empty():
		via = "event_bus"
		var idx: int = CivilianLines.call(&"pick_index", pool, _rng, int(_last_line_idx.get(pool, -1)))
		if idx >= 0:
			_last_line_idx[pool] = idx
			text = String((CivilianLines.call(&"get_pool", pool) as Array)[idx])
			line_id = StringName("%s_%02d" % [pool, idx])
			var eb: Node = get_node_or_null(^"/root/EventBus") if is_inside_tree() else null
			if eb != null and eb.has_signal(&"bark"):
				eb.emit_signal(&"bark", &"civilian", line_id, text, pos)
	_bark_counts[pool] = int(_bark_counts.get(pool, 0)) + 1
	_last_bark = {"pool": pool, "line_id": line_id, "text": text, "pos": pos, "via": via, "time": now}


# ------------------------------------------------------------------------------------------------
# EventBus
# ------------------------------------------------------------------------------------------------

func _connect_event_bus() -> void:
	if _bus_connected or not is_inside_tree():
		return
	var eb: Node = get_node_or_null(^"/root/EventBus")
	if eb == null:
		return
	_bus_connected = true
	var pairs: Array = [
		[&"sector_state_changed", _on_sector_state_changed],
		[&"weapon_fired", _on_weapon_fired],
		[&"emp_detonated", _on_emp_detonated],
		[&"enemy_killed", _on_enemy_killed],
		[&"player_hurt", _on_player_hurt],
		[&"damage_dealt", _on_damage_dealt],
		[&"match_state_changed", _on_match_state_changed],
	]
	for pr: Array in pairs:
		var sig: StringName = pr[0]
		var cb: Callable = pr[1]
		if eb.has_signal(sig) and not eb.is_connected(sig, cb):
			eb.connect(sig, cb)


func _disconnect_event_bus() -> void:
	_bus_connected = false
	var eb: Node = get_node_or_null(^"/root/EventBus")
	if eb == null:
		return
	for sig: StringName in [&"sector_state_changed", &"weapon_fired", &"emp_detonated", &"enemy_killed",
			&"player_hurt", &"damage_dealt", &"match_state_changed"]:
		for c: Dictionary in eb.get_signal_connection_list(sig):
			var cb: Callable = c.get("callable", Callable())
			if cb.get_object() == self:
				eb.disconnect(sig, cb)


func _on_sector_state_changed(sector_id: Variant, state: Variant, _progress: Variant = 0.0) -> void:
	notify_sector_state(sector_id, state)


func _on_weapon_fired(_weapon_id: Variant, muzzle_pos: Variant, _a: Variant = 0, _b: Variant = 0) -> void:
	if typeof(muzzle_pos) == TYPE_VECTOR3:
		_add_panic_point(muzzle_pos, 22.0, 4.0)


func _on_emp_detonated(pos: Variant, radius: Variant) -> void:
	if typeof(pos) == TYPE_VECTOR3:
		_add_panic_point(pos, maxf(float(radius) * 1.6, 20.0), 6.0)


func _on_enemy_killed(_t: Variant, _k: Variant, pos: Variant, _b: Variant = 0, _w: Variant = false) -> void:
	if typeof(pos) == TYPE_VECTOR3:
		_add_panic_point(pos, 18.0, 4.0)


func _on_player_hurt(_peer: Variant, _amount: Variant, from_pos: Variant) -> void:
	if typeof(from_pos) == TYPE_VECTOR3:
		_add_panic_point(from_pos, 24.0, 4.0)


func _on_damage_dealt(_peer: Variant, _target: Variant, _amount: Variant, _crit: Variant, pos: Variant) -> void:
	if typeof(pos) == TYPE_VECTOR3:
		_add_panic_point(pos, 16.0, 3.0)


func _on_match_state_changed(state: Variant) -> void:
	if StringName(str(state)) in [&"lobby", &"results"]:
		calm_crowds()


# ------------------------------------------------------------------------------------------------
# Terrain height
# ------------------------------------------------------------------------------------------------

func _detect_height_mode() -> void:
	_height_mode = 0
	# Best: Map's baked walk graph already carries y = terrain height + paving lift (and bridge decks).
	if String(_graph.get(&"source")) == "campus_path_graph":
		var gn: PackedVector3Array = _graph.get(&"nodes")
		var nonzero: int = 0
		for k0: int in range(0, gn.size(), maxi(1, gn.size() / 200)):
			if absf(gn[k0].y) > 0.01:
				nonzero += 1
		if nonzero > 0:
			for k1: int in range(gn.size()):
				_node_y[k1] = gn[k1].y
			_node_h_state.fill(1)
			_height_mode = 3
			return
	# Preferred: Map's static DEM lookup (cheap bilinear, no physics) -> resolve every graph node once.
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var ls: Variant = load(OSM_LOADER_PATH)
		if ls is Script and _has_static(ls, "get_ground_height"):
			var nodes: PackedVector3Array = _graph.get(&"nodes")
			var ok: bool = true
			for k: int in range(nodes.size()):
				var v: Variant = (ls as Script).call(&"get_ground_height", Vector2(nodes[k].x, nodes[k].z))
				if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
					ok = false
					break
				_node_y[k] = float(v)
			if ok:
				_node_h_state.fill(1)
				_height_mode = 3
				return
	if _world != null:
		for mname: StringName in [&"get_ground_height", &"get_terrain_height_at", &"get_ground_height_at"]:
			if _world.has_method(mname):
				_height_method = mname
				_height_mode = 1
				_height_arg_kind = 0
				for m: Dictionary in _world.get_method_list():
					if StringName(m.get("name", "")) == mname:
						var args: Array = m.get("args", [])
						if args.size() >= 2:
							_height_arg_kind = 2
						elif args.size() == 1 and int((args[0] as Dictionary).get("type", 0)) == TYPE_VECTOR2:
							_height_arg_kind = 1
						break
				return
	if is_inside_tree() and get_world_3d() != null:
		_height_mode = 2


func _request_height(node: int) -> void:
	if _height_mode == 0 or _node_h_state[node] != 0:
		return
	if _height_mode == 1:
		var nodes: PackedVector3Array = _graph.get(&"nodes")
		var p: Vector3 = nodes[node]
		var v: Variant
		match _height_arg_kind:
			1:
				v = _world.call(_height_method, Vector2(p.x, p.z))
			2:
				v = _world.call(_height_method, p.x, p.z)
			_:
				v = _world.call(_height_method, p)
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			_node_y[node] = float(v)
		_node_h_state[node] = 1
		return
	_node_h_state[node] = 2
	_height_queue.append(node)


func _resolve_heights_by_ray() -> void:
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return
	var space: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space == null:
		return
	var nodes: PackedVector3Array = _graph.get(&"nodes")
	var q := PhysicsRayQueryParameters3D.new()
	q.collide_with_areas = false
	var budget: int = mini(HEIGHT_RAYS_PER_TICK, _height_queue.size())
	for k: int in range(budget):
		var node: int = _height_queue[k]
		var p: Vector3 = nodes[node]
		q.from = Vector3(p.x, 250.0, p.z)
		q.to = Vector3(p.x, -60.0, p.z)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.55:
			_node_y[node] = (hit["position"] as Vector3).y
		_node_h_state[node] = 1
	_height_queue = _height_queue.slice(budget)


# ================================================================================================
# Rendering
# ================================================================================================

func _load_appearance() -> void:
	if _appearance != null:
		return
	if ResourceLoader.exists(STUDENT_APPEARANCE_PATH):
		var scr: Variant = load(STUDENT_APPEARANCE_PATH)
		if scr is Script and (scr as Script).can_instantiate() and _has_static(scr, "build_lod_mesh"):
			_appearance = scr
			_rig_split = bool(RigBuilderScript.call(&"prime", scr))   # main thread: caches + shared material


func _init_render() -> void:
	_load_appearance()
	_rig_root = Node3D.new()
	_rig_root.name = "NearRigs"
	add_child(_rig_root)
	_build_multimeshes()


static var _has_static_cache: Dictionary = {}

## Cached: get_script_method_list() builds hundreds of Dictionaries per call (it showed up in spawn/rig spikes).
static func _has_static(scr: Script, fn: String) -> bool:
	if scr == null:
		return false
	var key: String = "%d:%s" % [scr.get_instance_id(), fn]
	var hit: Variant = _has_static_cache.get(key, null)
	if hit != null:
		return bool(hit)
	var found: bool = false
	for m: Dictionary in scr.get_script_method_list():
		if String(m.get("name", "")) == fn:
			found = true
			break
	_has_static_cache[key] = found
	return found


func _build_multimeshes() -> void:
	_aabb_dirty = true
	_near_changed = true
	for m: MultiMeshInstance3D in _mm:
		m.queue_free()
	_mm.clear()
	_mm_buf.clear()
	var meshes: Array[Mesh] = []
	var mat: Material = null
	_fallback_visual = true
	if _appearance != null:
		var cmap: Dictionary = _appearance.get_script_constant_map()
		var lv: Variant = cmap.get("LOD_VARIANTS", cmap.get(&"LOD_VARIANTS", 12))
		var variants: int = int(lv) if lv != null else 12
		variants = clampi(variants, 1, 32)
		var lf: Variant = cmap.get("LOD_FRAMES", cmap.get(&"LOD_FRAMES", 2))
		var frames: int = clampi(int(lf) if lf != null else 2, 2, 8)
		_lod_frames = frames
		var ok: bool = true
		for v: int in range(variants):
			for f: int in range(frames):
				var mv: Variant = _appearance.call(&"build_lod_mesh", v, f)
				if mv is Mesh:
					meshes.append(mv)
				else:
					ok = false
					break
			if not ok:
				break
		if ok and meshes.size() == variants * frames:
			_fallback_visual = false
			_pose_lod = frames >= 5
			_lod_variants = variants
			if _has_static(_appearance, "shared_material"):
				var mm: Variant = _appearance.call(&"shared_material")
				if mm is Material:
					mat = mm
		else:
			meshes.clear()
	if _fallback_visual:
		_lod_variants = 1
		_lod_frames = 2
		_pose_lod = false
		var cap := CapsuleMesh.new()
		cap.radius = 0.24
		cap.height = 1.72
		cap.radial_segments = 8
		cap.rings = 2
		meshes = [cap, cap]
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.85
		mat = sm
	_mm_stride = 16 if _fallback_visual else 12
	for k: int in range(meshes.size()):
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CrowdLOD_%d" % k
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = _fallback_visual
		mm.mesh = meshes[k]
		mmi.multimesh = mm
		if mat != null:
			mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mm.append(mmi)
		_mm_buf.append(PackedFloat32Array())
	_mm_count.resize(_mm.size())
	_mm_count.fill(0)
	_mm_prev_count.resize(_mm.size())
	_mm_prev_count.fill(-1)
	_ensure_render_capacity()


func _ensure_render_capacity() -> void:
	for k: int in range(_mm.size()):
		var mm: MultiMesh = _mm[k].multimesh
		var cap: int = maxi(_max_agents, 1)
		if mm.instance_count != cap:
			mm.instance_count = cap
			mm.visible_instance_count = 0
		var buf: PackedFloat32Array = _mm_buf[k]
		buf.resize(cap * _mm_stride)
		_mm_buf[k] = buf


func _update_render(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		_cam_pos = cam.global_position
	var cx: float = _cam_pos.x
	var cz: float = _cam_pos.z
	var mid2: float = MID_R * MID_R
	var near2: float = NEAR_R * NEAR_R
	# --- choose near agents (reused buffers, partial selection only when crowded) ---
	var tr0: int = Time.get_ticks_usec()
	var create0: int = _fs[FS_RIG_CREATE]
	_cand_d.resize(0)
	_cand_i.resize(0)
	if _appearance != null and not _fallback_visual:
		for i: int in range(_n):
			if _state[i] == ST_DORMANT:
				continue
			var dx: float = _px[i] - cx
			var dz: float = _pz[i] - cz
			var d2: float = dx * dx + dz * dz
			if d2 < near2:
				_cand_d.append(d2)
				_cand_i.append(i)
		var nc: int = _cand_i.size()
		if nc > NEAR_MAX:
			# partial selection sort of the NEAR_MAX closest (nc is small: everything inside NEAR_R)
			for a: int in range(NEAR_MAX):
				var m: int = a
				for b: int in range(a + 1, nc):
					if _cand_d[b] < _cand_d[m]:
						m = b
				if m != a:
					var td: float = _cand_d[a]; _cand_d[a] = _cand_d[m]; _cand_d[m] = td
					var ti: int = _cand_i[a]; _cand_i[a] = _cand_i[m]; _cand_i[m] = ti
			_cand_i.resize(NEAR_MAX)
			_cand_d.resize(NEAR_MAX)
	_update_near_rigs(cam, delta)
	var tr1: int = Time.get_ticks_usec()
	_perf_sec[6] += tr1 - tr0
	_fs[FS_RIG_UPDATE] += (tr1 - tr0) - (_fs[FS_RIG_CREATE] - create0)
	# --- mid LOD multimesh: 30 Hz is plenty beyond NEAR_R (agents there move at 1/4 - 1/8 rate anyway) ---
	_mid_skip = not _mid_skip
	if _mid_skip and _near_changed == false:
		return
	_near_changed = false
	var nb: int = _mm.size()
	for k: int in range(nb):
		_mm_count[k] = 0
	var stride: int = _mm_stride
	# Pass 1: bucket of every visible agent + counting sort -> one linear pass per bucket range.
	_vis_idx.resize(0)
	_vis_bucket.resize(0)
	for i: int in range(_n):
		var st: int = _state[i]
		if st == ST_DORMANT or _near_flag[i] != 0:
			continue
		var dx2: float = _px[i] - cx
		var dz2: float = _pz[i] - cz
		if dx2 * dx2 + dz2 * dz2 > mid2:
			continue
		var frame: int = 0
		var social: bool = st == ST_SIT or st == ST_LAWN or st == ST_CHAT
		if st == ST_WALK or st == ST_FLEE or st == ST_EVAC or (social and _soc_phase[i] == 0):
			frame = 1 if _phase[i] > 0.5 else 0
		elif _pose_lod and (st == ST_SIT or st == ST_LAWN):
			frame = _lod_pose_frame(i)
		var bucket: int = (_variant[i] * _lod_frames + frame) if not _fallback_visual else 0
		bucket = clampi(bucket, 0, nb - 1)
		_vis_idx.append(i)
		_vis_bucket.append(bucket)
		_mm_count[bucket] += 1
	var nv: int = _vis_idx.size()
	_bucket_off.resize(nb + 1)
	var acc: int = 0
	for k: int in range(nb):
		_bucket_off[k] = acc
		acc += _mm_count[k]
	_bucket_off[nb] = acc
	_sorted_idx.resize(nv)
	_bucket_fill.resize(nb)
	for k: int in range(nb):
		_bucket_fill[k] = _bucket_off[k]
	for v: int in range(nv):
		var bk: int = _vis_bucket[v]
		_sorted_idx[_bucket_fill[bk]] = _vis_idx[v]
		_bucket_fill[bk] += 1
	# Pass 2: per bucket, take the buffer out of the array (sole owner -> no copy-on-write), fill, put back.
	for k: int in range(nb):
		if _mm_count[k] == 0:
			continue
		var buf: PackedFloat32Array = _mm_buf[k]
		_mm_buf[k] = PackedFloat32Array()
		var c: int = 0
		for v: int in range(_bucket_off[k], _bucket_off[k + 1]):
			var i: int = _sorted_idx[v]
			var st: int = _state[i]
			var o: int = c * stride
			var yaw: float = _yaw[i]
			var cs: float = cos(yaw)
			var sn: float = sin(yaw)
			var sy: float = 1.0
			var y: float = _py[i]
			var lie: bool = false
			if st == ST_COWER:
				sy = 0.62
			elif st == ST_CHEER:
				y += absf(sin(_time * 7.0 + float(i))) * 0.22
			elif (st == ST_SIT or st == ST_LAWN) and _soc_phase[i] != 0 and not _pose_lod:
				# No baked pose meshes: approximate (squashed sitter / tipped-over lying student).
				if st == ST_LAWN and _idle_kind[i] == 1:
					lie = true
				else:
					sy = 0.72 if (st == ST_SIT and _idle_kind[i] == 0) else 0.5
			if _fallback_visual:
				y += (0.25 if lie else 0.86 * sy)
			if lie:
				var lb: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
				if not _fallback_visual:
					y += 0.12
				buf[o] = lb.x.x; buf[o + 1] = lb.y.x; buf[o + 2] = lb.z.x; buf[o + 3] = _px[i]
				buf[o + 4] = lb.x.y; buf[o + 5] = lb.y.y; buf[o + 6] = lb.z.y; buf[o + 7] = y
				buf[o + 8] = lb.x.z; buf[o + 9] = lb.y.z; buf[o + 10] = lb.z.z; buf[o + 11] = _pz[i]
			else:
				buf[o] = cs; buf[o + 1] = 0.0; buf[o + 2] = sn; buf[o + 3] = _px[i]
				buf[o + 4] = 0.0; buf[o + 5] = sy; buf[o + 6] = 0.0; buf[o + 7] = y
				buf[o + 8] = -sn; buf[o + 9] = 0.0; buf[o + 10] = cs; buf[o + 11] = _pz[i]
			if _fallback_visual:
				var col: Color = _fallback_color(i)
				buf[o + 12] = col.r; buf[o + 13] = col.g; buf[o + 14] = col.b; buf[o + 15] = 1.0
			c += 1
		_mm_buf[k] = buf
	# custom AABB only when the camera has moved far enough (each set is a RenderingServer call per bucket)
	var moved: bool = Vector2(cx - _aabb_centre.x, cz - _aabb_centre.z).length_squared() > AABB_SLACK * AABB_SLACK
	if moved:
		_aabb_centre = Vector3(cx, 0.0, cz)
	var ext: float = MID_R + AABB_SLACK + 5.0
	var aabb := AABB(Vector3(_aabb_centre.x - ext, -50.0, _aabb_centre.z - ext), Vector3(2.0 * ext, 300.0, 2.0 * ext))
	for k2: int in range(nb):
		var cnt: int = _mm_count[k2]
		if cnt > 0 or _mm_prev_count[k2] != 0:
			var mm: MultiMesh = _mm[k2].multimesh
			mm.buffer = _mm_buf[k2]
			mm.visible_instance_count = cnt
			_mm_prev_count[k2] = cnt
		if moved or _aabb_dirty:
			_mm[k2].custom_aabb = aabb
	_aabb_dirty = false
	_perf_sec[7] += Time.get_ticks_usec() - tr1
	_fs[FS_MID] += Time.get_ticks_usec() - tr1

func _fallback_color(i: int) -> Color:
	var palette: Array[Color] = [
		Color("#CFB991"), Color("#C28E0E"), Color(0.08, 0.08, 0.09), Color(0.92, 0.92, 0.9),
		Color(0.5, 0.5, 0.52), Color(0.25, 0.36, 0.55), Color(0.6, 0.15, 0.15), Color(0.2, 0.42, 0.3),
	]
	return palette[_agent_seed[i] % palette.size()]


func _update_near_rigs(cam: Camera3D, delta: float) -> void:
	var builds: int = 0
	if not _rig_jobs.is_empty():
		var th: int = Time.get_ticks_usec()
		_harvest_rig_jobs()
		_fs[FS_RIG_CREATE] += Time.get_ticks_usec() - th
	var prev: PackedInt32Array = _near_agents   # previous frame's set (to hide the ones that drop out)
	var near := PackedInt32Array()
	# reset flags of the previous set only (no full clear)
	for pi: int in prev:
		if pi < _near_flag.size():
			_near_flag[pi] = 0
	if _near_flag.size() != _n:
		_near_flag.resize(_n)
		_near_flag.fill(0)
	var fwd := Vector3(0.0, 0.0, -1.0)
	if cam != null:
		fwd = -cam.global_transform.basis.z
	var fl: float = sqrt(fwd.x * fwd.x + fwd.z * fwd.z)
	var fx: float = fwd.x / fl if fl > 0.001 else 0.0
	var fz: float = fwd.z / fl if fl > 0.001 else -1.0
	var cx: float = _cam_pos.x
	var cz: float = _cam_pos.z
	for ci: int in range(_cand_i.size()):
		var i: int = _cand_i[ci]
		var s: int = _agent_seed[i]
		var rig: Node3D = _rig_cache.get(s, null)
		var fresh: bool = false
		if rig == null or not is_instance_valid(rig):
			var tb: int = Time.get_ticks_usec()
			if rig_async and _rig_split:
				_request_rig(s)   # built on a worker thread; the agent stays in the mid LOD until it's ready
				rig = null
			elif builds < RIG_BUILDS_PER_FRAME:
				rig = _build_rig(s)
				builds += 1
			_fs[FS_RIG_CREATE] += Time.get_ticks_usec() - tb
			if rig == null:
				continue
			_rig_cache[s] = rig
			fresh = true
		_near_flag[i] = 1
		near.append(i)
		_rig_last_used[s] = _frame
		if not rig.visible:
			rig.visible = true
			fresh = true
		# Only touch the transform when the agent actually moved this frame (staggered agents move every 4th).
		if fresh or _acc[i] == 0.0:
			rig.transform = Transform3D(Basis(Vector3.UP, _yaw[i]), Vector3(_px[i], _py[i], _pz[i]))
		var anim: StringName = _anim_for(i)
		var spd: float = _speed[i]
		if fresh or _rig_anim.get(s, &"") != anim or absf(float(_rig_spd.get(s, -1.0)) - spd) > 0.05:
			if _rig_has_set_anim:
				rig.call(&"set_anim", anim, spd)
			_rig_anim[s] = anim
			_rig_spd[s] = spd
		# Animation LOD (StudentRig.set_anim_lod): 0 full < RIG_FULL_R on screen, 1 reduced (~10 Hz), 2 frozen off-screen.
		var dx: float = _px[i] - cx
		var dz: float = _pz[i] - cz
		var d2: float = _cand_d[ci]
		var tier: int = 1
		if d2 > 16.0:
			var dl: float = sqrt(d2)
			if (dx * fx + dz * fz) / dl < RIG_ONSCREEN_DOT:
				tier = 2
			elif d2 < RIG_FULL_R * RIG_FULL_R:
				tier = 0
		else:
			tier = 0
		if _rig_has_lod and int(_rig_lod.get(s, -1)) != tier:
			rig.call(&"set_anim_lod", tier)
			_rig_lod[s] = tier
		if tier != 2 and _rig_has_tick:
			rig.call(&"tick", delta)
	# Hide rigs that are no longer near.
	for pi2: int in prev:
		if pi2 < _n and _near_flag[pi2] == 0:
			_near_changed = true
			var r: Node3D = _rig_cache.get(_agent_seed[pi2], null)
			if r != null and is_instance_valid(r) and r.visible:
				r.visible = false
	if near.size() != prev.size():
		_near_changed = true
	# LRU eviction (rare: only when the cache overflows).
	if _rig_cache.size() > RIG_CACHE_MAX:
		var keys: Array = _rig_cache.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_rig_last_used.get(a, 0)) < int(_rig_last_used.get(b, 0)))
		var excess: int = _rig_cache.size() - RIG_CACHE_MAX
		for k: int in range(excess):
			var key: Variant = keys[k]
			if int(_rig_last_used.get(key, -1)) == _frame:
				continue
			var rr: Node3D = _rig_cache[key]
			if is_instance_valid(rr):
				rr.queue_free()
			_rig_cache.erase(key)
			_rig_last_used.erase(key)
			_rig_anim.erase(key)
			_rig_spd.erase(key)
			_rig_lod.erase(key)
	_near_agents = near


func _request_rig(s: int) -> void:
	if _rig_jobs.has(s) or _rig_jobs.size() >= RIG_ASYNC_MAX:
		return
	if _appearance == null or not _has_static(_appearance, "build_student"):
		return
	if not _rig_split:
		return
	var out: Array = []
	var tid: int = WorkerThreadPool.add_task(_rig_job.bind(s, out), false, "crowd_rig")
	_rig_jobs[s] = [tid, out]


## Worker thread: body ArrayMesh from array data only (CrowdRigBuilder.build_parts). No Node creation, no
## scene-tree access; nodes are assembled on the main thread in _harvest_rig_jobs.
func _rig_job(s: int, out: Array) -> void:
	out.append(RigBuilderScript.call(&"build_parts", _appearance, s))


## Main thread: attach finished worker builds (hidden; the near pass shows/places them).
func _harvest_rig_jobs() -> void:
	var attached: int = 0
	for s: Variant in _rig_jobs.keys():
		var job: Array = _rig_jobs[s]
		var tid: int = int(job[0])
		if not WorkerThreadPool.is_task_completed(tid):
			continue
		if attached >= RIG_ATTACH_PER_FRAME:
			break
		WorkerThreadPool.wait_for_task_completion(tid)
		_rig_jobs.erase(s)
		var out: Array = job[1]
		var n: Variant = out[0] if not out.is_empty() else null
		var old: Node3D = _rig_cache.get(s, null)
		if old != null and is_instance_valid(old):
			continue   # built synchronously meanwhile: drop the parts (mesh only, nothing to free)
		if n is Dictionary:
			n = RigBuilderScript.call(&"assemble", _appearance, n) if not (n as Dictionary).is_empty() else null
		if not (n is Node3D):
			if n is Node:
				(n as Node).free()
			continue
		if old != null and is_instance_valid(old):
			(n as Node).free()
			continue
		var rig: Node3D = n
		rig.visible = false
		_attach_rig(rig)
		_rig_cache[s] = rig
		_rig_last_used[s] = _frame
		attached += 1


func _build_rig(s: int) -> Node3D:
	if _appearance == null or not _has_static(_appearance, "build_student"):
		return null
	var prof: Variant = _appearance.call(&"random_profile", s)
	if typeof(prof) != TYPE_DICTIONARY:
		return null
	var n: Variant = _appearance.call(&"build_student", prof)
	if not (n is Node3D):
		if n is Node:
			(n as Node).free()
		return null
	var rig: Node3D = n
	_attach_rig(rig)
	return rig


func _attach_rig(rig: Node3D) -> void:
	if rig.has_method(&"set_auto_tick"):
		rig.call(&"set_auto_tick", false)   # manager-driven: the rig has no _process at all
	elif "auto_tick" in rig:
		rig.set(&"auto_tick", false)
	_rig_has_set_anim = rig.has_method(&"set_anim")
	_rig_has_tick = rig.has_method(&"tick")
	_rig_has_lod = rig.has_method(&"set_anim_lod")
	_rig_root.add_child(rig)


func _anim_for(i: int) -> StringName:
	var st: int = _state[i]
	var m: int = _mount[i]
	if st == ST_WALK or st == ST_FLEE or st == ST_EVAC:
		match m:
			MOUNT_BIKE:
				return &"ride_bike"
			MOUNT_SCOOTER:
				return &"ride_scooter"
			MOUNT_BOARD:
				return &"ride_board"
		return &"run" if st != ST_WALK else &"walk"
	match st:
		ST_COWER:
			return &"cower"
		ST_CHEER:
			return &"cheer"
		ST_SIT:
			if _soc_phase[i] == 0:
				return &"walk"
			return &"sit_bench" if _idle_kind[i] == 0 else &"sit_ground"
		ST_LAWN:
			if _soc_phase[i] == 0:
				return &"walk"
			return &"lie_lawn" if _idle_kind[i] == 1 else &"sit_ground"
		ST_CHAT:
			return &"walk" if _soc_phase[i] == 0 else &"chat"
		ST_IDLE:
			match _idle_kind[i]:
				1:
					return &"phone"
				2:
					return &"wave" if _sector_state_by_index(_sector[i]) == &"liberated" else &"idle"
	return &"idle"
