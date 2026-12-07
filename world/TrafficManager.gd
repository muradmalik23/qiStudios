class_name TrafficManager
extends Node3D
## BOILER DOWN ambient traffic (life CONTRACT Â§3). Cosmetic, client-local, kinematic, deterministic.
##
## Lanes come from the real OSM roads (OsmCampusLoader.get_all_roads()) through LaneGraph:
## right-hand lanes, junction clusters reserved one approach at a time (minor roads stop before
## entering major ones), path-based car following, "don't block the box". Archetypes: CityBus,
## sedan / hatchback / SUV / pickup in real-world paint colours, campus maintenance carts on service
## roads, Starship-style 6-wheel delivery bots on the OSM walkways.
## Combat: robots (group "enemies") within 35 m, set_combat_alert() and EventBus gunfire/explosions make
## traffic brake to a stop with hazards on, then either reverse away from the threat or stay abandoned.
## Traffic resumes after ~10 s of calm. Density follows sector state (liberated full, contested thin,
## locked nearly empty) and the Settings video preset budget.
## Rendering: up to 12 nearest vehicles get full near-LOD rigs (CityBus.tscn for buses, spinning
## wheels); everything else is drawn through one MultiMesh per archetype. No physics, no RPCs.
##
## Traffic signals: every junction cluster carrying an OSM highway=traffic_signals node (data/purdue/roads/graph.json)
## plus the named campus intersections (State/Mitch Daniels, Northwestern, Grant, University x State/Stadium) runs a
## 2-phase cycle (20 s green / 3 s amber / 1.5 s all-red per phase, 49 s total) clocked from Match.match_time
## (falls back to wall clock), so every peer shows the same lights. Cars stop at the stop line on red (and on amber
## when a comfortable stop is possible) and queue behind each other. Procedural mast-arm signal heads (visuals only).
##
## Public API: setup(world, opts), set_max_vehicles(n), get_active_vehicle_count(), get_traffic_snapshot(),
## notify_sector_state(id, state), set_combat_alert(pos, radius), add_exclusion(pos, radius),
## remove_exclusion(id), clear_exclusions(), get_lane_points_near(pos, radius), step_simulation(delta),
## get_signals(), get_signal_count(), get_signal_state(cluster, approach_dir), is_crossing_allowed(junction, walk_dir).

const Kit := preload("res://entities/vehicles/traffic/TrafficMeshKit.gd")
const LaneGraphScript := preload("res://entities/vehicles/traffic/LaneGraph.gd")
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const SECTOR_FALLBACK_PATH := "res://entities/npcs/crowd/SectorFallback.gd"
const SECTOR_DEFS_PATH := "res://gameplay/match/SectorDefs.gd"
const CITYBUS_SCENE_PATH := "res://entities/vehicles/CityBus.tscn"

const SIM_DT := 1.0 / 30.0
const SPAWN_TICK_STEPS := 5
const SPAWN_MAX_PER_TICK := 2
const THREAT_RADIUS := 35.0
const CALM_SEC := 10.0
const NEAR_MAX := 12
const NEAR_DIST := 60.0
const LOD_NEAR_M := 60.0       # full sim rate within this distance of any focus (players / camera)
const LOD_FREEZE_M := 200.0    # beyond: frozen (despawn ring still culls them at 300 m)
const LOD_MID_N := 4           # 60..200 m: every 4th step with 4x dt
const SPAWN_MIN := 55.0
const SPAWN_MAX := 230.0
const DESPAWN_DIST := 300.0
const BOT_SPAWN_MIN := 25.0
const BOT_SPAWN_MAX := 140.0
const BOT_DESPAWN_DIST := 180.0
const ROAD_HORIZON := 70.0
const WALK_HORIZON := 20.0
const LAT_ACCEL := 2.2
const COMFORT_DECEL := 3.0
const MAX_DECEL := 9.0
const PANIC_DECEL := 7.5
const BUDGETS := {"low": 14, "medium": 26, "high": 38, "ultra": 52}
const BOT_BUDGETS := {"low": 3, "medium": 6, "high": 10, "ultra": 14}

const ST_CRUISE := 0
const ST_REACT := 1
const ST_BRAKE := 2
const ST_HOLD := 3
const ST_REVERSE := 4
const ST_DWELL := 5
const STATE_NAMES: Array[StringName] = [&"cruise", &"react", &"brake", &"abandoned", &"reverse", &"bus_stop"]

static var _road_graph_cache: RefCounted = null
static var _walk_graph_cache: RefCounted = null
static var _signal_pts_cache := PackedVector2Array()
static var _signal_pts_loaded: bool = false
static var _junc_polys: Array = []     # [[center:Vector2, ring:PackedVector2Array], ...] signalized/major junction boxes (graph.json)

## --- traffic signals ---
const SIGNAL_GRAPH_JSON := "res://data/purdue/roads/graph.json"
const SIG_GREEN := 0
const SIG_AMBER := 1
const SIG_RED := 2
const SIG_STATE_NAMES: Array[StringName] = [&"green", &"amber", &"red"]
const SIG_GREEN_S := 20.0
const SIG_AMBER_S := 3.0
const SIG_ALLRED_S := 1.5
const SIG_CYCLE := 2.0 * (SIG_GREEN_S + SIG_AMBER_S + SIG_ALLRED_S)   # 49 s
const SIG_SNAP_M := 3.0          # OSM signal node within cluster radius + this -> signalized
const SIG_PED_CLEAR_S := 6.0     # pedestrians may start crossing only with this much green left
## Named signalized intersections (case-insensitive substrings of OSM road names at one junction cluster).
## West of Grant St the old State Street is "Mitch Daniels Boulevard" in OSM.
const SIGNAL_NAME_PAIRS: Array = [
	["state street", "mitch daniels"], ["northwestern", "state street"], ["northwestern", "stadium"],
	["grant", "state street"], ["grant", "stadium"], ["university street", "state street"],
	["university street", "mitch daniels"], ["university street", "stadium"],
]


class Agent extends RefCounted:
	var id: int = 0
	var kind: int = 0
	var walk: bool = false
	var paint: Color = Color.WHITE
	var length: float = 4.5
	var width: float = 1.8
	var vmax: float = 12.0
	var accel: float = 2.5
	var rng := RandomNumberGenerator.new()
	var pts := PackedVector2Array()
	var cum := PackedFloat64Array()
	var vlim := PackedFloat32Array()
	var marks: Array = []          # [s, node, cluster, in_lane]
	var pending_lane: int = -1
	var dead_end: bool = false
	var s: float = 0.0
	var ci: int = 0
	var v: float = 0.0
	var pos := Vector2.ZERO
	var dir := Vector2(0, -1)
	var prev_pos := Vector2.ZERO
	var yaw: float = 0.0
	var prev_yaw: float = 0.0
	var y: float = 0.0
	var prev_y: float = 0.0
	var pitch: float = 0.0
	var state: int = 0
	var react_t: float = 0.0
	var last_threat_t: float = -1.0e9
	var threat_pos := Vector2.ZERO
	var reverse_left: float = 0.0
	var held: int = -1
	var held_exit_s: float = 0.0
	var last_exit_s: float = -1.0e9
	var stop_done_cluster: int = -1
	var stop_timer: float = 0.0
	var stuck_t: float = 0.0
	var hazard: bool = false
	var braking: bool = false
	var steer: float = 0.0
	var wheel_angle: float = 0.0
	var rig: Node3D = null
	var next_stop_s: float = 0.0
	var dwell_t: float = 0.0
	var focus_dist: float = 0.0
	var lod_n: int = 1          # sim rate divider (1 near, LOD_MID_N mid, 0 frozen far)
	var upd_step: int = 0       # _step_i of the last update (render interpolates over lod_n steps)
	var near_d: float = INF     # camera distance for near-rig ranking
	var age: float = 0.0
	var held_lane: int = -1
	var held_left: bool = false
	var q_lane: int = -1
	var sig_commit_c: int = -1


var _world: Node3D = null
var _opts: Dictionary = {}
var _setup_done: bool = false
var _enabled: bool = true
var _visuals: bool = true
var _loader: Script = null
var _road: RefCounted = null
var _walkg: RefCounted = null
var _agents: Array[Agent] = []
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()
var _t: float = 0.0
var _acc: float = 0.0
var _step_i: int = 0
var _max_vehicles: int = 26
var _max_bots: int = 6
var _budget_locked: bool = false
var _focus: PackedVector2Array = PackedVector2Array()
var _focus_provider: Callable = Callable()
var _cam_pos := Vector3.ZERO
var _enemies: PackedVector2Array = PackedVector2Array()
var _alerts: Array = []                 # [Vector2 pos, radius, expire_t]
var _exclusions: Dictionary = {}        # stable id:int -> [Vector2 pos, radius] (insertion-ordered)
var _next_exclusion_id: int = 1
const MAX_EXCLUSIONS := 64              # oldest dropped beyond this
## Density policy (shared with the crowd): the campus never looks dead.
const DENSITY_LOCKED: float = 0.4
const DENSITY_CONTESTED: float = 0.65
const DENSITY_UNKNOWN: float = 0.75
## Safe zones (HUB + Rest Stop entrances): density floor SAFE_DENSITY within SAFE_R regardless of sector state.
const HUB_POS := Vector2(0.0, 10.0)
const SAFE_R: float = 120.0
const SAFE_DENSITY: float = 0.9
const REST_STOPS_JSON := "res://data/reststops/stops.json"
var _safe_pts := PackedVector2Array()
var _safe_loaded: bool = false
## Cinematic pause (CutsceneDirector API): local zone cleared of traffic, or whole sim frozen+hidden.
var _cine_on: bool = false
var _cine_full: bool = false
var _cine_centre := Vector2.ZERO
var _cine_r: float = 60.0
var _holders: Dictionary = {}           # cluster -> Array[int]
var _holder_lane: Dictionary = {}       # cluster -> in_lane of first holder
var _queues: Dictionary = {}            # cluster -> Array[int]
var _agent_by_id: Dictionary = {}
var _hash: Dictionary = {}
var _nb_buf: Array = []                 # reused by _nearby (callers never nest it)
var _gap_buf: Array[Agent] = []
var _render_counts := PackedInt32Array()
var _lamp_t: float = 0.0
var _sector_defs: Array = []
var _sector_script: Script = null
var _sector_script_tried: bool = false
var _sector_states: Dictionary = {}
var _sector_override: Dictionary = {}
var _sector_refresh_t: float = -100.0
var _mmis: Array[MultiMeshInstance3D] = []
var _rig_pool: Dictionary = {}          # kind -> Array[Node3D]
var _rig_root: Node3D = null
var _height_mode: int = 0               # 0 none, 1 Vector3, 2 Vector2, 3 (x, z)
var _height_method: StringName = &""
var _y_offset: float = 0.02
var _last_sfx_t: float = -100.0
var _initial_fill_until: float = 0.0
var _stats := {"spawned": 0, "despawned_far": 0, "despawned_stuck": 0, "despawned_density": 0, "despawned_cinematic": 0, "reversals": 0, "red_runs": 0}
var _connected: bool = false
var _sig_axis: Dictionary = {}          # cluster -> Vector2 (phase 0 runs along this axis)
var _sig_offset: Dictionary = {}        # cluster -> float cycle offset (s)
var _sig_names: Dictionary = {}         # cluster -> PackedStringArray
var _sig_source: Dictionary = {}        # cluster -> "osm" | "named"
const SIG_GROUP_M := 40.0               # signals closer than this (edge to edge) share one controller
var _sig_approaches: Dictionary = {}    # cluster -> Array of [in_lane, phase]
var _perf_frames: int = 0
var _perf_steps: int = 0
var _perf_sim_us: int = 0
var _perf_render_us: int = 0
var _perf_max_us: int = 0
var _perf_samples := PackedInt32Array()
static var _sector_cell_cache: Dictionary = {}    # Vector2i(16 m cell) -> StringName sector id
var _perf_max_info: String = ""       # breakdown of the worst frame (sim/render/steps/spawns/rigs)
var _perf_spawns: int = 0             # spawns in the current frame (for the breakdown)
var _perf_rig_new: int = 0
var _perf_sfx_us: int = 0

var _perf_sec := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])
            # rigs created in the current frame
var _sig_stop_back: Dictionary = {}     # in_lane -> stop line distance (m) back from the lane's junction node
var _sig_list: Array[int] = []
var _sig_t0: float = 0.0
var _sig_force_local: bool = false
var _sig_now: float = 0.0
var _sig_root: Node3D = null
var _sig_lamps: Dictionary = {}         # cluster -> [[red, amber, green] phase 0, [...] phase 1] MeshInstance3D
var _sig_lamp_state: Dictionary = {}    # cluster * 2 + phase -> last shown state


# =================================================================================================
# Lifecycle / setup
# =================================================================================================

func _enter_tree() -> void:
	# Re-parenting: reconnect EventBus if we were set up before and got removed/re-added.
	if _setup_done:
		_connect_bus()


func _exit_tree() -> void:
	_disconnect_bus()


## world: match world root (PurdueOneToOneWorld). opts: {seed:int, max_vehicles:int, focus_provider:Callable,
## visuals:bool=true, bots:bool=true, building_check:bool=true, y_offset:float=0.02}
func setup(world: Node3D, opts: Dictionary = {}) -> void:
	_world = world
	_opts = opts.duplicate()
	_rng.seed = int(opts.get("seed", 0x7AFF1C))
	_visuals = bool(opts.get("visuals", not bool(opts.get("headless", false))))
	_y_offset = float(opts.get("y_offset", 0.02))
	var fp: Variant = opts.get("focus_provider", null)
	_focus_provider = fp if fp is Callable else Callable()
	if opts.has("max_vehicles") and int(opts.get("max_vehicles", 0)) > 0:
		_max_vehicles = int(opts.max_vehicles)
		_budget_locked = true
	else:
		_apply_preset_budget()
	if opts.has("max_bots"):
		_max_bots = maxi(0, int(opts.max_bots))
	if not bool(opts.get("bots", true)):
		_max_bots = 0
	_loader = load(OSM_LOADER_PATH) as Script
	if _loader == null:
		push_warning("TrafficManager: OsmCampusLoader missing; traffic disabled")
		return
	_loader.call("ensure_loaded")
	_road = _get_road_graph(bool(opts.get("building_check", true)))
	if _max_bots > 0:
		_walkg = _get_walk_graph(bool(opts.get("building_check", true)))
	_detect_height_fn()
	_sig_force_local = opts.has("signal_t0")
	_sig_t0 = float(opts.get("signal_t0", fposmod(Time.get_unix_time_from_system(), SIG_CYCLE)))
	_sig_now = _signal_time()
	_build_signals()
	if _visuals:
		_build_render_nodes()
		_build_signal_visuals()
	_connect_bus()
	_refresh_sectors(true)
	# warm the lazy density path (Rest Stops JSON, sector table) here, not on the first spawn tick (~4 ms spike)
	_load_safe_points()
	_density_at(HUB_POS)
	_setup_done = true
	_initial_fill_until = _t + 3.0
	_update_focus()


func _get_road_graph(bcheck: bool) -> RefCounted:
	if _road_graph_cache != null:
		return _road_graph_cache
	var g: RefCounted = LaneGraphScript.new()
	var roads: Array = _loader.call("get_all_roads")
	g.call("build", roads, {"path": false, "building_check": bcheck, "loader": _loader})
	_road_graph_cache = g
	print("TrafficManager: road graph %d nodes, %d lanes, %d junction clusters, %d edges dropped (buildings), %d ms" % [
		(g.get("node_pos") as PackedVector2Array).size(), int(g.call("lane_count")), (g.get("cluster_nodes") as Array).size(),
		int(g.get("dropped_building_edges")), int(g.get("build_ms"))])
	return g


func _get_walk_graph(bcheck: bool) -> RefCounted:
	if _walk_graph_cache != null:
		return _walk_graph_cache
	var g: RefCounted = LaneGraphScript.new()
	var walks: Array = _loader.call("get_all_walkways")
	g.call("build", walks, {"path": true, "building_check": bcheck, "loader": _loader})
	_walk_graph_cache = g
	print("TrafficManager: walk graph %d nodes, %d lanes, %d ms" % [(g.get("node_pos") as PackedVector2Array).size(), int(g.call("lane_count")), int(g.get("build_ms"))])
	return g


static func clear_cache() -> void:
	_road_graph_cache = null
	_walk_graph_cache = null
	_signal_pts_cache = PackedVector2Array()
	_signal_pts_loaded = false
	_junc_polys = []


func _apply_preset_budget() -> void:
	var preset: String = "medium"
	var settings: Node = get_node_or_null("/root/Settings") if is_inside_tree() else null
	if settings != null and settings.has_method("get_value"):
		preset = str(settings.call("get_value", "video", "preset", "medium")).to_lower()
	match preset:
		"low", "potato", "performance":
			preset = "low"
		"high":
			preset = "high"
		"ultra", "epic", "max", "cinematic":
			preset = "ultra"
		_:
			preset = "medium"
	_max_vehicles = int(BUDGETS[preset])
	_max_bots = int(BOT_BUDGETS[preset])


func _detect_height_fn() -> void:
	_height_mode = 0
	# Preferred: static OsmCampusLoader.get_ground_height(Vector2(x, z)) (real DEM, bilinear).
	if _loader != null:
		for m: Dictionary in _loader.get_script_method_list():
			if StringName(m.get("name", "")) == &"get_ground_height":
				_height_mode = 4
				_height_method = &"get_ground_height"
				return
	if _world == null:
		return
	for mname: StringName in [&"get_ground_height", &"get_terrain_height_at"]:
		if not _world.has_method(mname):
			continue
		for m: Dictionary in _world.get_method_list():
			if StringName(m.get("name", "")) != mname:
				continue
			var args: Array = m.get("args", [])
			if args.size() == 1 and int((args[0] as Dictionary).get("type", 0)) == TYPE_VECTOR3:
				_height_mode = 1
			elif args.size() == 1 and int((args[0] as Dictionary).get("type", 0)) == TYPE_VECTOR2:
				_height_mode = 2
			elif args.size() >= 2:
				_height_mode = 3
			if _height_mode != 0:
				_height_method = mname
				return


func _height_at(p: Vector2) -> float:
	var h: Variant = 0.0
	match _height_mode:
		1:
			h = _world.call(_height_method, Vector3(p.x, 0.0, p.y))
		2:
			h = _world.call(_height_method, p)
		3:
			h = _world.call(_height_method, p.x, p.y)
		4:
			h = _loader.call(_height_method, p)
		_:
			return _y_offset
	if typeof(h) == TYPE_FLOAT or typeof(h) == TYPE_INT:
		return float(h) + _y_offset
	return _y_offset


# =================================================================================================
# Public API
# =================================================================================================

func set_max_vehicles(n: int) -> void:
	_max_vehicles = clampi(n, 0, 120)
	_budget_locked = true
	while _road_agent_count() > _max_vehicles:
		var victim: Agent = null
		for ag: Agent in _agents:
			if not ag.walk and (victim == null or ag.focus_dist > victim.focus_dist):
				victim = ag
		if victim == null:
			break
		_despawn(victim)


func get_max_vehicles() -> int:
	return _max_vehicles


func get_active_vehicle_count() -> int:
	return _agents.size()


func get_road_vehicle_count() -> int:
	return _road_agent_count()


func get_traffic_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ag: Agent in _agents:
		out.append({
			"id": ag.id, "kind": Kit.KIND_NAMES[ag.kind], "pos": Vector3(ag.pos.x, ag.y, ag.pos.y), "yaw": ag.yaw,
			"speed": ag.v, "state": STATE_NAMES[ag.state], "hazards": ag.hazard, "braking": ag.braking,
			"near": ag.rig != null, "length": ag.length, "width": ag.width, "dir": Vector3(ag.dir.x, 0.0, ag.dir.y),
			"held_cluster": ag.held, "signal_committed": ag.sig_commit_c,
		})
	return out


func get_traffic_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ag: Agent in _agents:
		out.append(Vector3(ag.pos.x, ag.y, ag.pos.y))
	return out


func notify_sector_state(sector_id: Variant, state: Variant) -> void:
	_sector_override[StringName(str(sector_id))] = StringName(str(state))


func set_combat_alert(pos: Vector3, radius: float = 40.0) -> void:
	_alerts.append([Vector2(pos.x, pos.z), maxf(radius, 1.0), _t + 1.5])
	# sense immediately so reaction does not wait for the next staggered tick
	var p2 := Vector2(pos.x, pos.z)
	for ag: Agent in _agents:
		if ag.pos.distance_to(p2) <= radius:
			_mark_threat(ag, p2)


## Returns a stable id for remove_exclusion(). At most MAX_EXCLUSIONS are kept (oldest dropped).
func add_exclusion(pos: Vector3, radius: float) -> int:
	var id: int = _next_exclusion_id
	_next_exclusion_id += 1
	_exclusions[id] = [Vector2(pos.x, pos.z), maxf(radius, 0.5)]
	while _exclusions.size() > MAX_EXCLUSIONS:
		_exclusions.erase(_exclusions.keys()[0])
	return id


## Removes an exclusion by the id add_exclusion() returned. Returns false if unknown (already removed/dropped).
func remove_exclusion(id: int) -> bool:
	return _exclusions.erase(id)


func get_exclusion_count() -> int:
	return _exclusions.size()


func clear_exclusions() -> void:
	_exclusions.clear()


## Roadside lane samples for placing drivable vehicles: [{pos:Vector3, yaw:float, curb_pos:Vector3, lane:int,
## road:String, oneway:bool}] sorted by distance. yaw follows Godot convention (node faces -Z): travel dir =
## (-sin(yaw), 0, -cos(yaw)). Junction boxes, exclusions, footprints and service alleys < 4 m wide are skipped.
func get_lane_points_near(pos: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _road == null:
		if _loader == null:
			_loader = load(OSM_LOADER_PATH) as Script
		if _loader == null:
			return out
		_loader.call("ensure_loaded")
		_road = _get_road_graph(true)
	var g: RefCounted = _road
	var c := Vector2(pos.x, pos.z)
	var lanes: PackedInt32Array = g.call("lanes_near", c, radius)
	var node_cluster: PackedInt32Array = g.get("node_cluster")
	var cl_center: PackedVector2Array = g.get("cluster_center")
	var cl_radius: PackedFloat32Array = g.get("cluster_radius")
	var lane_a: PackedInt32Array = g.get("lane_a")
	var lane_b: PackedInt32Array = g.get("lane_b")
	var lane_len: PackedFloat32Array = g.get("lane_len")
	var lane_width: PackedFloat32Array = g.get("lane_width")
	var lane_rev: PackedInt32Array = g.get("lane_rev")
	var lane_name: Array[String] = g.get("lane_name")
	var node_pos: PackedVector2Array = g.get("node_pos")
	for l: int in lanes:
		if lane_width[l] < 4.0:
			continue
		var p0: Vector2 = g.call("lane_p0", l)
		var p1: Vector2 = g.call("lane_p1", l)
		var d: Vector2 = (p1 - p0).normalized()
		var rgt: Vector2 = LaneGraphScript.right_of(d)
		var L: float = lane_len[l]
		var sdist: float = 3.0
		while sdist < L - 3.0:
			var p: Vector2 = p0 + d * sdist
			sdist += 6.0
			if p.distance_to(c) > radius:
				continue
			var bad: bool = false
			for nid: int in [lane_a[l], lane_b[l]]:
				var cid: int = node_cluster[nid]
				if cid >= 0 and p.distance_to(cl_center[cid]) < cl_radius[cid] + 2.0:
					bad = true
			if bad or _in_exclusion(p):
				continue
			var base: Vector2 = node_pos[lane_a[l]] + (node_pos[lane_b[l]] - node_pos[lane_a[l]]).normalized() * (sdist - 6.0)
			var curb: Vector2 = base + rgt * maxf(0.0, lane_width[l] * 0.5 - 1.15)
			var h: float = _height_at(p)
			out.append({"pos": Vector3(p.x, h, p.y), "yaw": atan2(-d.x, -d.y), "curb_pos": Vector3(curb.x, h, curb.y),
				"lane": l, "road": lane_name[l], "oneway": lane_rev[l] < 0, "dist": p.distance_to(c)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.dist) < float(b.dist))
	return out


func set_traffic_enabled(on: bool) -> void:
	_enabled = on
	visible = on


func is_traffic_enabled() -> bool:
	return _enabled


## CutsceneDirector API (docs/pve/requests/cinematics_to_life_pause_during_intro.md). on=true with a finite centre:
## ambient vehicles within radius are removed and none spawn/drive in there; far traffic keeps running; no SFX.
## centre = Vector3.INF: the whole simulation freezes and is hidden. on=false restores normal traffic.
func set_cinematic_pause(on: bool, centre: Vector3 = Vector3.INF, radius: float = 60.0) -> void:
	_cine_on = on
	_cine_full = on and not (is_finite(centre.x) and is_finite(centre.z))
	_cine_centre = Vector2(centre.x, centre.z) if on and not _cine_full else Vector2.ZERO
	_cine_r = maxf(radius, 1.0)
	visible = not _cine_full
	if _cine_on and not _cine_full:
		var kill: Array[Agent] = []
		for ag: Agent in _agents:
			if ag.pos.distance_squared_to(_cine_centre) < _cine_r * _cine_r:
				kill.append(ag)
		for ag: Agent in kill:
			_stats.despawned_cinematic += 1
			_despawn(ag)


func is_cinematic_paused() -> bool:
	return _cine_on


func get_lane_graph() -> RefCounted:
	return _road


func get_walk_graph() -> RefCounted:
	return _walkg


func get_stats() -> Dictionary:
	return _stats.duplicate()


## Debug/test helper: spawn a vehicle of `kind` (0..6) on the nearest suitable lane to `pos`.
func debug_spawn_near(kind: int, pos: Vector3, speed: float = -1.0) -> int:
	var g: RefCounted = _walkg if kind == Kit.KIND_BOT else _road
	if g == null:
		return -1
	var c := Vector2(pos.x, pos.z)
	var lanes: PackedInt32Array = g.call("lanes_near", c, 40.0)
	var best: int = -1
	var best_d: float = INF
	var best_t: float = 0.5
	for l: int in lanes:
		if not _lane_ok_for(kind, l, g):
			continue
		var p0: Vector2 = g.call("lane_p0", l)
		var p1: Vector2 = g.call("lane_p1", l)
		var ab: Vector2 = p1 - p0
		var t: float = clampf((c - p0).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.1, 0.9)
		var dd: float = c.distance_to(p0 + ab * t)
		if dd < best_d:
			best_d = dd
			best = l
			best_t = t
	if best < 0:
		return -1
	var ag := _spawn_agent(kind, best, best_t)
	if ag != null and speed >= 0.0:
		ag.v = speed
	return ag.id if ag != null else -1


## Debug CPU accounting of this manager's own _process (sim steps + rendering), since the last reset.
func get_perf_stats() -> Dictionary:
	var n: int = maxi(1, _perf_frames)
	var srt: PackedInt32Array = _perf_samples.duplicate()
	srt.sort()
	var over2: int = 0
	for us: int in srt:
		if us > 2000:
			over2 += 1
	var p99: float = float(srt[mini(srt.size() - 1, int(srt.size() * 0.99))]) / 1000.0 if srt.size() > 0 else 0.0
	return {"frames": _perf_frames, "steps": _perf_steps, "p99_ms": p99, "over2ms": over2, "samples_us": _perf_samples.duplicate(),
		"avg_ms": float(_perf_sim_us + _perf_render_us) / 1000.0 / n,
		"sim_ms": float(_perf_sim_us) / 1000.0 / n, "render_ms": float(_perf_render_us) / 1000.0 / n,
		"max_ms": float(_perf_max_us) / 1000.0, "max_info": _perf_max_info, "agents": _agents.size(), "near_rigs": _near_rig_count(),
		"visuals": _visuals}


func reset_perf_stats() -> void:
	_perf_frames = 0
	_perf_steps = 0
	_perf_sim_us = 0
	_perf_render_us = 0
	_perf_max_us = 0
	_perf_max_info = ""
	_perf_samples.clear()


func _near_rig_count() -> int:
	var n: int = 0
	for ag: Agent in _agents:
		if ag.rig != null:
			n += 1
	return n


func step_simulation(delta: float) -> void:
	if not _setup_done:
		return
	var n: int = maxi(1, int(round(delta / SIM_DT)))
	for i: int in range(n):
		_step(SIM_DT)


func _process(delta: float) -> void:
	if not _setup_done or not _enabled or _cine_full:
		return
	var t_us: int = Time.get_ticks_usec()
	_perf_spawns = 0
	_perf_rig_new = 0
	_perf_sfx_us = 0
	_perf_sec.fill(0)

	_acc += minf(delta, 0.25)
	var steps: int = 0
	while _acc >= SIM_DT and steps < 4:
		_step(SIM_DT)
		_acc -= SIM_DT
		steps += 1
	if steps >= 4:
		_acc = 0.0
	var t_sim: int = Time.get_ticks_usec()
	if _visuals:
		_render(clampf(_acc / SIM_DT, 0.0, 1.0), delta)
		_lamp_t += delta
		if _lamp_t >= 0.5:     # lamps at 2 Hz (state is deterministic from the signal clock)
			_lamp_t = 0.0
			_update_signal_lamps(false)
	var t_end: int = Time.get_ticks_usec()
	_perf_frames += 1
	_perf_steps += steps
	_perf_sim_us += t_sim - t_us
	_perf_render_us += t_end - t_sim
	if _perf_samples.size() < 8192:
		_perf_samples.append(t_end - t_us)
	if t_end - t_us > _perf_max_us:
		_perf_max_us = t_end - t_us
		_perf_max_info = "sim %.2f render %.2f steps %d step_i %d spawns %d new_rigs %d agents %d sfx %.2f" % [
			float(t_sim - t_us) / 1000.0, float(t_end - t_sim) / 1000.0, steps, _step_i, _perf_spawns, _perf_rig_new, _agents.size(), float(_perf_sfx_us) / 1000.0]

		_perf_max_info += " us[foc %d en %d spawn %d despawn %d sect %d hash %d agents %d kill %d]" % [_perf_sec[0], _perf_sec[1], _perf_sec[2], _perf_sec[3], _perf_sec[4], _perf_sec[5], _perf_sec[6], _perf_sec[7]]


# =================================================================================================
# Simulation step
# =================================================================================================

func _step(dt: float) -> void:
	_t += dt
	_step_i += 1
	_sig_now = _signal_time()
	var pt: int = Time.get_ticks_usec()
	var pn: int
	if _step_i % 8 == 0:
		_update_focus()
		if not _alerts.is_empty():
			_prune_alerts()
	pn = Time.get_ticks_usec(); _perf_sec[0] += pn - pt; pt = pn
	if _step_i % 15 == 3:
		_update_enemies()
	pn = Time.get_ticks_usec(); _perf_sec[1] += pn - pt; pt = pn
	if _step_i % SPAWN_TICK_STEPS == 0:
		_spawn_tick()
	pn = Time.get_ticks_usec(); _perf_sec[2] += pn - pt; pt = pn
	if _step_i % 60 == 7:
		_despawn_tick()
	pn = Time.get_ticks_usec(); _perf_sec[3] += pn - pt; pt = pn
	if _t - _sector_refresh_t > 5.0:
		_refresh_sectors(false)
	pn = Time.get_ticks_usec(); _perf_sec[4] += pn - pt; pt = pn
	_rebuild_hash()
	pn = Time.get_ticks_usec(); _perf_sec[5] += pn - pt; pt = pn
	var sense_slot: int = _step_i % 8
	for ag: Agent in _agents:
		_step_agent(ag, sense_slot, dt)
	pn = Time.get_ticks_usec(); _perf_sec[6] += pn - pt; pt = pn
	_step_kill()
	pn = Time.get_ticks_usec(); _perf_sec[7] += pn - pt


func _step_agent(ag: Agent, sense_slot: int, dt: float) -> void:
	if true:
		if ag.id % 8 == sense_slot:
			_sense(ag)
		# distance LOD: junction holders, rigs and combat states always run at full rate
		var n: int = 1
		if ag.rig == null and ag.held < 0 and ag.state == ST_CRUISE:
			if ag.focus_dist > LOD_FREEZE_M:
				n = 0
			elif ag.focus_dist > LOD_NEAR_M:
				n = LOD_MID_N
		if n == 0:
			ag.lod_n = 1
			ag.upd_step = _step_i
			ag.prev_pos = ag.pos
			ag.prev_yaw = ag.yaw
			ag.prev_y = ag.y
			return
		if n > 1 and (_step_i + ag.id) % n != 0:
			return
		ag.lod_n = n
		ag.upd_step = _step_i
		_update_agent(ag, dt * float(n))


func _step_kill() -> void:
	var to_kill: Array[Agent] = []
	for ag: Agent in _agents:
		if ag.dead_end and ag.s >= ag.cum[ag.cum.size() - 1] - 0.5 and ag.v < 0.1:
			to_kill.append(ag)
		elif ag.stuck_t > 60.0 or (ag.stuck_t > 25.0 and ag.focus_dist > 70.0):
			to_kill.append(ag)
			_stats.despawned_stuck += 1
		elif _cine_on and not _cine_full and ag.pos.distance_squared_to(_cine_centre) < _cine_r * _cine_r:
			to_kill.append(ag)     # keep the cutscene stage clear every step (cars drive in between despawn ticks)
			_stats.despawned_cinematic += 1
	for ag: Agent in to_kill:
		_despawn(ag)


func _update_agent(ag: Agent, dt: float) -> void:
	ag.age += dt
	var vt: float = ag.vmax
	var decel_cap: float = MAX_DECEL
	var calm: bool = (_t - ag.last_threat_t) > CALM_SEC
	# --- combat state machine ---
	match ag.state:
		ST_REACT:
			ag.react_t -= dt
			if ag.react_t <= 0.0:
				ag.state = ST_BRAKE
				ag.hazard = true
				_panic_sfx(ag)
		ST_BRAKE:
			vt = 0.0
			decel_cap = PANIC_DECEL
			if absf(ag.v) < 0.05:
				ag.v = 0.0
				ag.state = ST_HOLD
				var ahead: bool = (ag.threat_pos - ag.pos).dot(ag.dir) > 0.0
				if not ag.walk and ag.kind != Kit.KIND_BUS and ahead and ag.rng.randf() < 0.55:
					ag.state = ST_REVERSE
					ag.reverse_left = ag.rng.randf_range(6.0, 12.0)
					_stats.reversals += 1
		ST_HOLD:
			vt = 0.0
	if calm and (ag.state == ST_REACT or ag.state == ST_BRAKE or ag.state == ST_HOLD or ag.state == ST_REVERSE):
		ag.state = ST_CRUISE
		ag.hazard = false
	if ag.state == ST_REVERSE:
		_update_reverse(ag, dt)
		_finish_move(ag, dt)
		return
	if ag.state == ST_HOLD or ag.state == ST_BRAKE:
		_integrate(ag, vt, decel_cap, dt)
		_finish_move(ag, dt)
		return
	# --- normal driving constraints ---
	vt = minf(vt, _path_speed_limit(ag))
	if not ag.walk:
		var s_stop: float = _junction_constraint(ag, dt)
		if s_stop < INF:
			vt = minf(vt, _stop_speed(s_stop - ag.s))
		if ag.kind == Kit.KIND_BUS:
			vt = minf(vt, _bus_stop_constraint(ag, dt))
	var gap: float = _gap_ahead(ag)
	if gap < INF:
		var s0: float = 0.5 if ag.walk else 1.8
		var room: float = gap - s0
		var vf: float = 0.0 if room <= 0.0 else minf(sqrt(2.0 * 4.0 * room), room / 0.9)
		vt = minf(vt, vf)
	if ag.dead_end:
		vt = minf(vt, _stop_speed(ag.cum[ag.cum.size() - 1] - ag.s - 0.5))
	if ag.state == ST_DWELL:
		vt = 0.0
	_integrate(ag, vt, decel_cap, dt)
	if ag.state == ST_CRUISE and absf(ag.v) < 0.05 and _t - ag.last_threat_t > CALM_SEC:
		ag.stuck_t += dt
	else:
		ag.stuck_t = 0.0
	_finish_move(ag, dt)


func _integrate(ag: Agent, vt: float, decel_cap: float, dt: float) -> void:
	var a: float = clampf((vt - ag.v) / dt, -decel_cap, ag.accel)
	ag.braking = a < -1.2 or (vt < 0.1 and ag.v < 0.5)
	ag.v = maxf(0.0, ag.v + a * dt)
	ag.s += ag.v * dt


func _stop_speed(dist: float) -> float:
	if dist <= 0.05:
		return 0.0
	return sqrt(2.0 * COMFORT_DECEL * dist)


func _finish_move(ag: Agent, dt: float) -> void:
	ag.prev_pos = ag.pos
	ag.prev_yaw = ag.yaw
	var ndir: Vector2 = _sample(ag, ag.s)
	if ndir.length_squared() > 0.0:
		var old_dir: Vector2 = ag.dir
		ag.dir = ndir
		var yaw_rate: float = old_dir.angle_to(ndir) / dt
		var target_steer: float = 0.0 if absf(ag.v) < 0.3 else clampf(atan(yaw_rate * ag.length * 0.6 / maxf(absf(ag.v), 0.5)), -0.55, 0.55)
		ag.steer = lerpf(ag.steer, -target_steer, 0.2)
	ag.yaw = atan2(-ag.dir.x, -ag.dir.y)
	ag.prev_y = ag.y
	if _height_mode != 0:
		var hl: float = ag.length * 0.4
		var hf: float = _height_at(ag.pos + ag.dir * hl)
		var hr: float = _height_at(ag.pos - ag.dir * hl)
		ag.y = maxf(_height_at(ag.pos), (hf + hr) * 0.5)
		ag.pitch = atan2(hf - hr, 2.0 * hl)
	ag.wheel_angle = wrapf(ag.wheel_angle + (ag.v if ag.state != ST_REVERSE else -ag.v) * dt / maxf(0.08, float((Kit.DIMS[ag.kind] as Dictionary).r)), -TAU, TAU)
	if ag.held >= 0 and ag.s > ag.held_exit_s:
		_release(ag)
	if ag.state != ST_REVERSE:
		_extend(ag)
	_trim(ag)


# =================================================================================================
# Path buffer
# =================================================================================================

func _graph_of(ag: Agent) -> RefCounted:
	return _walkg if ag.walk else _road


func _push(ag: Agent, p: Vector2, vl: float) -> void:
	var n: int = ag.pts.size()
	if n > 0:
		var d: float = p.distance_to(ag.pts[n - 1])
		if d < 0.05:
			ag.vlim[n - 1] = minf(ag.vlim[n - 1], vl)
			return
		ag.pts.append(p)
		ag.cum.append(ag.cum[n - 1] + d)
	else:
		ag.pts.append(p)
		ag.cum.append(0.0)
	ag.vlim.append(vl)


func _extend(ag: Agent) -> void:
	var g: RefCounted = _graph_of(ag)
	var horizon: float = WALK_HORIZON if ag.walk else ROAD_HORIZON
	var guard: int = 0
	var lane_speed: PackedFloat32Array = g.get("lane_speed")
	var lane_len: PackedFloat32Array = g.get("lane_len")
	var lane_off: PackedFloat32Array = g.get("lane_off")
	var lane_b: PackedInt32Array = g.get("lane_b")
	var node_cluster: PackedInt32Array = g.get("node_cluster")
	while not ag.dead_end and ag.cum[ag.cum.size() - 1] - ag.s < horizon and guard < 12:
		guard += 1
		var L: int = ag.pending_lane
		var nxt: int = _choose_next(ag, L)
		var q1: Vector2 = g.call("lane_p1", L)
		var d_in: Vector2 = g.call("lane_dir", L)
		var spd_in: float = minf(lane_speed[L], ag.vmax)
		if nxt < 0:
			_push(ag, q1 - d_in * 1.0, spd_in)
			ag.dead_end = true
			break
		var r0: Vector2 = g.call("lane_p0", nxt)
		var d_out: Vector2 = g.call("lane_dir", nxt)
		var spd_out: float = minf(lane_speed[nxt], ag.vmax)
		var cosang: float = clampf(d_in.dot(d_out), -1.0, 1.0)
		var theta: float = acos(cosang)
		var node: int = lane_b[L]
		var e: Vector2
		var sp: Vector2
		var c1: Vector2
		var c2: Vector2
		var r_curve: float
		var c_in: float
		var c_out: float
		if cosang < -0.85:
			# U-turn before the node (cul-de-sac / dead end)
			var o: float = maxf(0.6, (lane_off[L] + lane_off[nxt]) * 0.5)
			var back: float = minf(o + 1.0, lane_len[L] * 0.45)
			c_in = back
			c_out = minf(o + 1.0, lane_len[nxt] * 0.45)
			e = q1 - d_in * back
			sp = r0 + d_out * c_out
			c1 = e + d_in * (1.33 * o)
			c2 = sp - d_out * (1.33 * o)
			r_curve = o
		else:
			var base_c: float
			if ag.walk:
				base_c = 0.0 if theta < 0.08 else minf(2.0, 0.6 + 1.6 * theta)
			else:
				base_c = 0.0 if theta < 0.06 else minf(9.0, 2.5 + 5.0 * theta)
			c_in = minf(base_c, lane_len[L] * 0.45)
			c_out = minf(base_c, lane_len[nxt] * 0.45)
			e = q1 - d_in * c_in
			sp = r0 + d_out * c_out
			var k1: float = c_in * 0.55
			var k2: float = c_out * 0.55
			c1 = e + d_in * k1
			c2 = sp - d_out * k2
			r_curve = INF if theta < 0.02 else maxf(0.5, minf(c_in, c_out) / maxf(tan(theta * 0.5), 1e-3))
		var curve_v: float = sqrt(LAT_ACCEL * r_curve) if r_curve < INF else 99.0
		var last: Vector2 = ag.pts[ag.pts.size() - 1]
		if (e - last).dot(d_in) > 0.05:
			_push(ag, e, spd_in)
		var s_e: float = ag.cum[ag.cum.size() - 1]
		var cid: int = node_cluster[node]
		if cid >= 0:
			ag.marks.append([s_e + c_in, node, cid, L])
		var samples: int = 1 if theta < 0.06 else clampi(int(ceil(theta / 0.22)) + 1, 2, 12)
		var vl: float = minf(minf(spd_in, spd_out), curve_v)
		for i: int in range(1, samples + 1):
			var t: float = float(i) / float(samples)
			var u: float = 1.0 - t
			var p: Vector2 = e * (u * u * u) + c1 * (3.0 * u * u * t) + c2 * (3.0 * u * t * t) + sp * (t * t * t)
			_push(ag, p, vl if i < samples else minf(spd_out, vl * 1.3))
		ag.pending_lane = nxt


func _choose_next(ag: Agent, L: int) -> int:
	var g: RefCounted = _graph_of(ag)
	var lane_b: PackedInt32Array = g.get("lane_b")
	var lane_rev: PackedInt32Array = g.get("lane_rev")
	var lane_class: PackedInt32Array = g.get("lane_class")
	var node_out: Array = g.get("node_out")
	var node_deg: PackedInt32Array = g.get("node_deg")
	var outs: PackedInt32Array = node_out[lane_b[L]]
	var d_in: Vector2 = g.call("lane_dir", L)
	var cands: Array[int] = []
	var weights: Array[float] = []
	var total: float = 0.0
	var cur_cls: int = lane_class[L]
	for l: int in outs:
		if l == lane_rev[L]:
			continue
		if not _lane_ok_for(ag.kind, l, g):
			continue
		var d: Vector2 = g.call("lane_dir", l)
		var dot: float = d_in.dot(d)
		if dot < -0.5:
			continue
		var w: float = 0.25 + maxf(0.0, dot) * maxf(0.0, dot) * 2.0
		var cls: int = lane_class[l]
		if ag.kind == Kit.KIND_BUS:
			w *= 1.6 if cls == LaneGraphScript.CLASS_MAJOR else 0.7
		elif ag.kind == Kit.KIND_CART:
			w *= 1.6 if cls == LaneGraphScript.CLASS_SERVICE else 0.6
		elif not ag.walk:
			if cls == LaneGraphScript.CLASS_SERVICE and cur_cls != LaneGraphScript.CLASS_SERVICE:
				w *= 0.2
			elif cls == LaneGraphScript.CLASS_MAJOR:
				w *= 1.3
		if node_deg[lane_b[l]] <= 1:
			w *= 0.15
		cands.append(l)
		weights.append(w)
		total += w
	if cands.is_empty():
		return lane_rev[L]
	var r: float = ag.rng.randf() * total
	for i: int in range(cands.size()):
		r -= weights[i]
		if r <= 0.0:
			return cands[i]
	return cands[cands.size() - 1]


func _lane_ok_for(kind: int, l: int, g: RefCounted) -> bool:
	var cls: int = (g.get("lane_class") as PackedInt32Array)[l]
	var w: float = (g.get("lane_width") as PackedFloat32Array)[l]
	match kind:
		Kit.KIND_BOT:
			return cls == LaneGraphScript.CLASS_PATH
		Kit.KIND_BUS:
			return cls == LaneGraphScript.CLASS_MAJOR or cls == LaneGraphScript.CLASS_MINOR
		Kit.KIND_CART:
			return cls != LaneGraphScript.CLASS_PATH
		_:
			return cls != LaneGraphScript.CLASS_PATH and w >= 3.8


## Moves the cursor to s, updates ag.pos, returns the heading.
func _sample(ag: Agent, s: float) -> Vector2:
	var n: int = ag.pts.size()
	if n == 1:
		ag.pos = ag.pts[0]
		return ag.dir
	var i: int = clampi(ag.ci, 0, n - 2)
	while i < n - 2 and ag.cum[i + 1] < s:
		i += 1
	while i > 0 and ag.cum[i] > s:
		i -= 1
	ag.ci = i
	var a: Vector2 = ag.pts[i]
	var b: Vector2 = ag.pts[i + 1]
	var seg: float = ag.cum[i + 1] - ag.cum[i]
	var t: float = clampf((s - ag.cum[i]) / maxf(seg, 1e-5), 0.0, 1.0)
	ag.pos = a.lerp(b, t)
	return (b - a).normalized()


func _point_at(ag: Agent, s: float, hint: int) -> Vector2:
	var n: int = ag.pts.size()
	var i: int = clampi(hint, 0, n - 2)
	while i < n - 2 and ag.cum[i + 1] < s:
		i += 1
	while i > 0 and ag.cum[i] > s:
		i -= 1
	var seg: float = ag.cum[i + 1] - ag.cum[i]
	var t: float = clampf((s - ag.cum[i]) / maxf(seg, 1e-5), 0.0, 1.0)
	return ag.pts[i].lerp(ag.pts[i + 1], t)


func _trim(ag: Agent) -> void:
	if ag.ci < 12:
		return
	var keep_from: int = 0
	var limit: float = ag.s - 40.0
	while keep_from < ag.ci - 2 and ag.cum[keep_from + 1] < limit:
		keep_from += 1
	if keep_from < 8:
		return
	ag.pts = ag.pts.slice(keep_from)
	ag.cum = ag.cum.slice(keep_from)
	ag.vlim = ag.vlim.slice(keep_from)
	ag.ci -= keep_from
	while not ag.marks.is_empty() and float(ag.marks[0][0]) < ag.s - 60.0:
		ag.marks.pop_front()


func _path_speed_limit(ag: Agent) -> float:
	var v: float = ag.vmax
	var look: float = ag.v * ag.v / (2.0 * COMFORT_DECEL) + 8.0
	var i: int = ag.ci
	var n: int = ag.pts.size()
	while i < n:
		var d: float = ag.cum[i] - ag.s
		if d > look:
			break
		var lim: float = ag.vlim[i]
		if d <= 0.0:
			v = minf(v, lim if i + 1 < n and ag.cum[i + 1] > ag.s else v)
		else:
			v = minf(v, sqrt(lim * lim + 2.0 * COMFORT_DECEL * d))
		i += 1
	if ag.ci + 1 < n:
		v = minf(v, ag.vlim[ag.ci + 1] if ag.cum[ag.ci + 1] - ag.s < 1.0 else v)
	return v


# =================================================================================================
# Junctions
# =================================================================================================

func _junction_constraint(ag: Agent, dt: float) -> float:
	var g: RefCounted = _road
	var cl_radius: PackedFloat32Array = g.get("cluster_radius")
	var cl_major: PackedByteArray = g.get("cluster_major")
	var lane_class: PackedInt32Array = g.get("lane_class")
	var half: float = ag.length * 0.5
	var mi: int = -1
	for i: int in range(ag.marks.size()):
		var m: Array = ag.marks[i]
		var cid: int = m[2]
		if float(m[0]) + cl_radius[cid] + half < ag.s:
			continue
		mi = i
		break
	if mi < 0:
		return INF
	var m0: Array = ag.marks[mi]
	var c: int = m0[2]
	var sig: bool = _sig_axis.has(c)
	var held_here: bool = c == ag.held
	if held_here and not sig:
		return _next_signal_stop(ag, mi, half)
	var rad: float = cl_radius[c]
	var entry: float = float(m0[0]) - rad
	var front: float = ag.s + half
	var dist: float = entry - front
	var line_s: float = entry
	if sig and _sig_stop_back.has(m0[3]):
		line_s = minf(entry, float(m0[0]) - float(_sig_stop_back[m0[3]]))
		if line_s - front - 0.3 < ag.v * ag.v / (2.0 * MAX_DECEL * 0.8):
			line_s = entry    # already past the painted line (spawned / short link): hold at the box edge instead
	var look: float = ag.v * ag.v / (2.0 * COMFORT_DECEL) + 10.0
	if minf(dist, line_s - front) > look:
		return INF
	var exit_s: float = float(m0[0]) + rad + half
	for j: int in range(mi + 1, ag.marks.size()):
		var mj: Array = ag.marks[j]
		if int(mj[2]) != c:
			break
		exit_s = float(mj[0]) + rad + half
	var in_lane: int = m0[3]
	var stop_s: float = line_s - half - 0.6
	if held_here:
		# signalized and already reserved: a red / amber that came up before the stop line still applies
		if dist > -1.0 and _signal_stop_needed(ag, c, in_lane, stop_s):
			_unhold(ag)
			return stop_s
		return INF
	if dist < -1.0:
		# already inside the box without a reservation (spawned / pushed in): claim it to get out
		_hold(ag, c, in_lane, exit_s)
		return INF
	if sig and _signal_stop_needed(ag, c, in_lane, stop_s):
		var q0: Array = _queues.get(c, [])
		q0.erase(ag.id)
		return stop_s
	# stop sign: minor / service approach into a cluster that touches a major road
	if not sig and cl_major[c] == 1 and lane_class[in_lane] != LaneGraphScript.CLASS_MAJOR and ag.stop_done_cluster != c:
		if dist < 2.5 and ag.v < 0.4:
			ag.stop_timer += dt
			if ag.stop_timer >= 0.7:
				ag.stop_done_cluster = c
				ag.stop_timer = 0.0
		else:
			ag.stop_timer = 0.0
		if ag.stop_done_cluster != c:
			return stop_s
	var q: Array = _queues.get(c, [])
	if not q.has(ag.id):
		q.append(ag.id)
		_queues[c] = q
	ag.q_lane = in_lane
	# drop stale queue heads (despawned, reversed away, no longer approaching, or held by a red light)
	while not q.is_empty() and q[0] != ag.id:
		var hid: int = q[0]
		var h: Agent = _agent_by_id.get(hid, null)
		if h == null or h.held == c or not _is_approaching(h, c):
			q.pop_front()
		elif sig and h.sig_commit_c != c and h.q_lane >= 0 and _signal_state(c, _approach_phase(c, h.q_lane)) != SIG_GREEN:
			q.pop_front()
		else:
			break
	var holders: Array = _holders.get(c, [])
	var can: bool = false
	if holders.is_empty():
		can = q.is_empty() or q[0] == ag.id
	elif int(_holder_lane.get(c, -1)) == in_lane:
		can = true
	elif sig:
		can = _signal_can_share(ag, c, in_lane, exit_s, holders)
	if can and not _exit_clear(ag, exit_s, c):
		can = false
	if can:
		_hold(ag, c, in_lane, exit_s)
		return INF
	return stop_s


## While crossing an unsignalized box, look through it to a signal right behind it (short links), so cars do not
## discover a red only after leaving the first junction.
func _next_signal_stop(ag: Agent, mi: int, half: float) -> float:
	var cl_radius: PackedFloat32Array = _road.get("cluster_radius")
	var c0: int = ag.marks[mi][2]
	for j: int in range(mi + 1, ag.marks.size()):
		var mj: Array = ag.marks[j]
		var cj: int = mj[2]
		if cj == c0:
			continue
		if not _sig_axis.has(cj) or cj == ag.held:
			return INF
		var entry: float = float(mj[0]) - cl_radius[cj]
		var front: float = ag.s + half
		var brake: float = ag.v * ag.v / (2.0 * MAX_DECEL * 0.8)
		if entry - front > ag.v * ag.v / (2.0 * COMFORT_DECEL) + 10.0:
			return INF
		var line_s: float = entry
		if _sig_stop_back.has(mj[3]):
			var ls: float = minf(entry, float(mj[0]) - float(_sig_stop_back[mj[3]]))
			if ls - front - 0.3 >= brake:
				line_s = ls
		var stop_s: float = line_s - half - 0.6
		if _signal_stop_needed(ag, cj, int(mj[3]), stop_s):
			return stop_s
		return INF
	return INF


func _is_approaching(h: Agent, c: int) -> bool:
	var cl_radius: PackedFloat32Array = _road.get("cluster_radius")
	for m: Array in h.marks:
		if float(m[0]) + cl_radius[int(m[2])] + h.length * 0.5 < h.s:
			continue
		return int(m[2]) == c and float(m[0]) - h.s < 80.0 and h.state != ST_REVERSE
	return false


func _hold(ag: Agent, c: int, in_lane: int, exit_s: float) -> void:
	if ag.held >= 0 and ag.held != c:
		_release(ag)
	var holders: Array = _holders.get(c, [])
	if holders.is_empty():
		_holder_lane[c] = in_lane
	if not holders.has(ag.id):
		holders.append(ag.id)
	_holders[c] = holders
	var q: Array = _queues.get(c, [])
	q.erase(ag.id)
	_queues[c] = q
	ag.held = c
	ag.held_exit_s = exit_s
	ag.held_lane = in_lane
	ag.held_left = _sig_axis.has(c) and _turn_is_left(ag, in_lane, exit_s)


func _release(ag: Agent) -> void:
	if ag.held < 0:
		return
	var holders: Array = _holders.get(ag.held, [])
	holders.erase(ag.id)
	_holders[ag.held] = holders
	ag.last_exit_s = ag.held_exit_s
	ag.held = -1
	ag.sig_commit_c = -1


## Gives a reservation back without having passed the junction (signal turned red before the stop line).
func _unhold(ag: Agent) -> void:
	if ag.held < 0:
		return
	var holders: Array = _holders.get(ag.held, [])
	holders.erase(ag.id)
	_holders[ag.held] = holders
	ag.held = -1


func _release_all(ag: Agent) -> void:
	_release(ag)
	for c: Variant in _queues.keys():
		(_queues[c] as Array).erase(ag.id)


## "Don't block the box": the path just past the cluster must have room for this vehicle.
func _exit_clear(ag: Agent, exit_s: float, c: int) -> bool:
	if ag.cum[ag.cum.size() - 1] < exit_s + 2.0:
		return true
	var p: Vector2 = _point_at(ag, exit_s + 1.0, ag.ci)
	var cl_center: PackedVector2Array = _road.get("cluster_center")
	var cl_radius: PackedFloat32Array = _road.get("cluster_radius")
	for o: Agent in _nearby(p, 12.0):
		if o == ag or o.walk:
			continue
		if o.pos.distance_to(p) < ag.length * 0.5 + o.length * 0.5 + 0.5 and o.v < 2.0:
			return false
	# a non-holder stalled inside the box (e.g. abandoned during combat) blocks everyone
	var holders: Array = _holders.get(c, [])
	for o: Agent in _nearby(cl_center[c], cl_radius[c] + 3.0):
		if o == ag or o.walk or holders.has(o.id):
			continue
		if o.pos.distance_to(cl_center[c]) < cl_radius[c] - 1.0 and o.state != ST_CRUISE:
			return false
	return true


# =================================================================================================
# Traffic signals
# =================================================================================================

static func _signal_points() -> PackedVector2Array:
	if _signal_pts_loaded:
		return _signal_pts_cache
	_signal_pts_loaded = true
	_signal_pts_cache = PackedVector2Array()
	_junc_polys = []
	if not FileAccess.file_exists(SIGNAL_GRAPH_JSON):
		return _signal_pts_cache
	var f := FileAccess.open(SIGNAL_GRAPH_JSON, FileAccess.READ)
	if f == null:
		return _signal_pts_cache
	var root: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (root is Dictionary):
		return _signal_pts_cache
	for n: Variant in (root as Dictionary).get("nodes", []):
		if n is Dictionary and bool((n as Dictionary).get("signals", false)):
			_signal_pts_cache.append(Vector2(float(n.get("x", 0.0)), float(n.get("z", 0.0))))
	# junction box outlines (the baked road mesh paints the crosswalk + stop bar just outside them)
	for j: Variant in (root as Dictionary).get("junctions", []):
		if not (j is Dictionary) or int((j as Dictionary).get("layer", 0)) != 0:
			continue
		if not (bool(j.get("signals", false)) or bool(j.get("major", false))):
			continue
		var ring := PackedVector2Array()
		for q: Variant in j.get("poly", []):
			if q is Array and (q as Array).size() >= 2:
				ring.append(Vector2(float(q[0]), float(q[1])))
		var ctr: Variant = j.get("center", [])
		if ring.size() >= 4 and ctr is Array and (ctr as Array).size() >= 3:
			_junc_polys.append([Vector2(float(ctr[0]), float(ctr[2])), ring])
	return _signal_pts_cache


## Distance back from `p` (lane end at the junction node) along -d to where the lane leaves the painted junction
## box (graph.json polygon of a junction within `near_r` of `cc`). -1 when no box is known.
static func _box_exit_back(p: Vector2, d: Vector2, cc: Vector2, near_r: float) -> float:
	var best: float = -1.0
	for jp: Array in _junc_polys:
		if (jp[0] as Vector2).distance_to(cc) > near_r:
			continue
		var ring: PackedVector2Array = jp[1]
		for i: int in range(ring.size() - 1):
			var a: Vector2 = ring[i]
			var e: Vector2 = ring[i + 1] - a
			var den: float = (-d).cross(e)
			if absf(den) < 1e-6:
				continue
			var w: Vector2 = a - p
			var t: float = w.cross(e) / den      # along -d
			var u: float = w.cross(-d) / den     # along the edge
			if u >= 0.0 and u <= 1.0 and t >= 0.0 and t <= 45.0:
				best = maxf(best, t)
	return best


func _names_match(names: Dictionary, token: String) -> bool:
	for nm: Variant in names.keys():
		if String(nm).to_lower().contains(token):
			return true
	return false


func _build_signals() -> void:
	_sig_axis.clear()
	_sig_offset.clear()
	_sig_names.clear()
	_sig_source.clear()
	_sig_approaches.clear()
	_sig_stop_back.clear()
	_sig_list.clear()
	if _road == null or not bool(_opts.get("signals", true)):
		return
	var g: RefCounted = _road
	var cc: PackedVector2Array = g.get("cluster_center")
	var cr: PackedFloat32Array = g.get("cluster_radius")
	var node_cluster: PackedInt32Array = g.get("node_cluster")
	var lane_a: PackedInt32Array = g.get("lane_a")
	var lane_b: PackedInt32Array = g.get("lane_b")
	var lane_class: PackedInt32Array = g.get("lane_class")
	var lane_name: Array = g.get("lane_name")
	var inc: Dictionary = {}     # cluster -> PackedInt32Array of lanes entering from outside
	var names: Dictionary = {}   # cluster -> {road name: true}
	for l: int in range(lane_b.size()):
		var c: int = node_cluster[lane_b[l]]
		if c < 0 or node_cluster[lane_a[l]] == c or lane_class[l] == LaneGraphScript.CLASS_PATH:
			continue
		if not inc.has(c):
			inc[c] = PackedInt32Array()
			names[c] = {}
		var arr: PackedInt32Array = inc[c]
		arr.append(l)
		inc[c] = arr
		var nm: String = str(lane_name[l])
		if nm != "":
			(names[c] as Dictionary)[nm] = true
	var chosen: Dictionary = {}
	for p: Vector2 in _signal_points():
		var best: int = -1
		var bd: float = SIG_SNAP_M
		for c: int in inc.keys():
			var d: float = cc[c].distance_to(p) - cr[c]
			if d <= bd:
				bd = d
				best = c
		if best >= 0 and (inc[best] as PackedInt32Array).size() >= 3:
			chosen[best] = "osm"
	for pair: Array in SIGNAL_NAME_PAIRS:
		for c: int in names.keys():
			if chosen.has(c) or (inc[c] as PackedInt32Array).size() < 3:
				continue
			if _names_match(names[c], str(pair[0])) and _names_match(names[c], str(pair[1])):
				chosen[c] = "named"
	var ids: Array = chosen.keys()
	ids.sort()
	for c: int in ids:
		var lanes: PackedInt32Array = inc[c]
		var best_l: int = -1
		for l: int in lanes:
			if best_l < 0 or lane_class[l] < lane_class[best_l] or (lane_class[l] == lane_class[best_l] and l < best_l):
				best_l = l
		_sig_axis[c] = g.call("lane_dir", best_l)
		_sig_offset[c] = fposmod(float(c) * 7.31, SIG_CYCLE)
		# closely spaced signals (split / divided intersections) run as one controller: same axis + offset
		for c0: int in _sig_list:
			if cc[c0].distance_to(cc[c]) - cr[c0] - cr[c] < SIG_GROUP_M:
				_sig_axis[c] = _sig_axis[c0]
				_sig_offset[c] = _sig_offset[c0]
				break
		_sig_source[c] = chosen[c]
		var nms: Array = (names[c] as Dictionary).keys()
		nms.sort()
		_sig_names[c] = PackedStringArray(nms)
		var aps: Array = []
		var sorted_l: Array = Array(lanes)
		sorted_l.sort()
		for l: int in sorted_l:
			var d: Vector2 = g.call("lane_dir", l)
			var dup: bool = false
			for ap: Array in aps:
				if d.dot(g.call("lane_dir", int(ap[0]))) > 0.94:
					dup = true
					break
			if not dup:
				aps.append([l, _approach_phase(c, l)])
		_sig_approaches[c] = aps
		_sig_list.append(c)
		# stop line: behind the crossing roadway + the zebra crosswalk (~0.9 m inset + 3.2 m bars) + ~1 m
		var node_pos: PackedVector2Array = g.get("node_pos")
		var lane_width: PackedFloat32Array = g.get("lane_width")
		for l: int in lanes:
			var d: Vector2 = g.call("lane_dir", l)
			var cross_half: float = 0.0
			for l2: int in lanes:
				var dt: float = absf(d.dot(g.call("lane_dir", l2)))
				if dt < 0.7:
					cross_half = maxf(cross_half, lane_width[l2] * 0.5 / maxf(0.6, sqrt(1.0 - dt * dt)))
			if cross_half <= 0.0:
				cross_half = cr[c]
			_sig_stop_back[l] = cross_half + 5.0 - (cc[c] - node_pos[lane_b[l]]).dot(d)
			# prefer the real painted layout: box edge + 0.6 m inset + crosswalk (2.5-3 m) + 1.2 m + stop bar + ~1 m
			var lane_off: PackedFloat32Array = g.get("lane_off")
			var pe: Vector2 = node_pos[lane_b[l]] + Vector2(-d.y, d.x) * lane_off[l]
			var bx: float = _box_exit_back(pe, d, cc[c], cr[c] + 12.0)
			if bx >= 0.0:
				var cw: float = 3.0 if lane_width[l] >= 7.0 else 2.5
				_sig_stop_back[l] = bx + 0.6 + cw + 1.2 + 0.45 + 1.0
	var n_osm: int = 0
	for c: int in _sig_list:
		if _sig_source[c] == "osm":
			n_osm += 1
	print("TrafficManager: %d signalized junctions (%d from OSM traffic_signals, %d named)" % [_sig_list.size(), n_osm, _sig_list.size() - n_osm])


## Match clock when a match is running (same on every peer), else a local clock seeded from wall time.
func _signal_time() -> float:
	if not _sig_force_local and is_inside_tree():
		var m: Node = get_node_or_null(^"/root/Match")
		if m != null:
			var mt: Variant = m.get(&"match_time")
			if mt != null and (mt is float or mt is int) and float(mt) > 0.0:
				return float(mt)
	return _sig_t0 + _t


## Seconds into the cycle for one phase (0 = start of its green).
func _signal_local(c: int, phase: int) -> float:
	var t: float = fposmod(_sig_now + float(_sig_offset.get(c, 0.0)), SIG_CYCLE)
	if phase == 1:
		t = fposmod(t - SIG_CYCLE * 0.5, SIG_CYCLE)
	return t


func _signal_state(c: int, phase: int) -> int:
	var t: float = _signal_local(c, phase)
	if t < SIG_GREEN_S:
		return SIG_GREEN
	if t < SIG_GREEN_S + SIG_AMBER_S:
		return SIG_AMBER
	return SIG_RED


func _approach_phase(c: int, lane: int) -> int:
	var ax: Vector2 = _sig_axis.get(c, Vector2.RIGHT)
	var d: Vector2 = _road.call("lane_dir", lane)
	return 0 if absf(d.dot(ax)) >= 0.7071 else 1


## True when this car must hold at the stop line: red (if it can still physically stop) or amber (if it can
## stop comfortably). Cars that cannot stop commit and clear the junction (all-red covers them).
func _signal_stop_needed(ag: Agent, c: int, in_lane: int, stop_s: float) -> bool:
	var sst: int = _signal_state(c, _approach_phase(c, in_lane))
	var d_stop: float = stop_s - ag.s
	if ag.sig_commit_c == c and d_stop > -0.3:
		# a car committed on amber but slowed by a queue re-decides on red if it can still stop before the line
		if ag.v < 0.5 or (sst == SIG_RED and ag.v * ag.v / (2.0 * MAX_DECEL * 0.8) <= d_stop + 0.3):
			ag.sig_commit_c = -1
	if sst == SIG_GREEN or ag.sig_commit_c == c:
		return false
	var v2: float = ag.v * ag.v
	var can_stop: bool
	if sst == SIG_AMBER:
		can_stop = v2 / (2.0 * COMFORT_DECEL * 1.6) <= d_stop + 0.3
	else:
		can_stop = v2 / (2.0 * MAX_DECEL * 0.8) <= d_stop + 0.3
	if can_stop:
		return true
	ag.sig_commit_c = c
	if sst == SIG_RED:
		_stats.red_runs += 1
	return false


## Left turn (or U-turn) across the junction, judged from the path just past the cluster.
func _turn_is_left(ag: Agent, in_lane: int, exit_s: float) -> bool:
	if ag.cum[ag.cum.size() - 1] < exit_s + 0.6:
		return true
	var d_in: Vector2 = _road.call("lane_dir", in_lane)
	var p0: Vector2 = _point_at(ag, exit_s - 0.5, ag.ci)
	var p1: Vector2 = _point_at(ag, exit_s + 0.5, ag.ci)
	var d_out: Vector2 = (p1 - p0).normalized()
	return d_out.dot(LaneGraphScript.right_of(d_in)) < -0.5 or d_out.dot(d_in) < -0.5


## Green for both opposing approaches: straight / right-turn traffic from opposite directions may share the box.
func _signal_can_share(ag: Agent, c: int, in_lane: int, exit_s: float, holders: Array) -> bool:
	var left: bool = _turn_is_left(ag, in_lane, exit_s)
	var d_in: Vector2 = _road.call("lane_dir", in_lane)
	for hid: int in holders:
		var h: Agent = _agent_by_id.get(hid, null)
		if h == null or h.held_lane == in_lane:
			continue
		if left or h.held_left or h.held_lane < 0:
			return false
		var dh: Vector2 = _road.call("lane_dir", h.held_lane)
		if d_in.dot(dh) > -0.8:
			return false
	return true


func _build_signal_visuals() -> void:
	if _sig_list.is_empty() or _road == null:
		return
	_sig_root = Node3D.new()
	_sig_root.name = "TrafficSignals"
	_sig_root.top_level = true
	add_child(_sig_root)
	var g: RefCounted = _road
	var cc: PackedVector2Array = g.get("cluster_center")
	var cr: PackedFloat32Array = g.get("cluster_radius")
	var node_pos: PackedVector2Array = g.get("node_pos")
	var lane_b: PackedInt32Array = g.get("lane_b")
	var lane_off: PackedFloat32Array = g.get("lane_off")
	var lane_width: PackedFloat32Array = g.get("lane_width")
	var hy: float = Kit.SIG_HEAD_HALF.y
	for c: int in _sig_list:
		var poles: Array = []
		var heads: Array = [[], []]
		var all_heads: Array = []
		for ap: Array in _sig_approaches[c]:
			var l: int = ap[0]
			var ph: int = ap[1]
			var d: Vector2 = g.call("lane_dir", l)
			var r2: Vector2 = LaneGraphScript.right_of(d)
			var nb: Vector2 = node_pos[lane_b[l]]
			var tc: float = (cc[c] - nb).dot(d)
			var far: Vector2 = nb + d * (tc + cr[c] + 1.0)     # far side of the junction, US style
			var off: float = lane_off[l]
			var curb: float = maxf(lane_width[l] * 0.5, off + 1.7)
			var base2: Vector2 = far + r2 * (curb + 0.9)
			var gy: float = _height_at(base2) if _height_mode != 0 else 0.0
			var arm_y: float = gy + 6.3
			var arm_end2: Vector2 = far + r2 * (off - 1.0)
			poles.append({"base": Vector3(base2.x, gy, base2.y), "top_y": arm_y, "arm_end": Vector3(arm_end2.x, arm_y, arm_end2.y)})
			var face := Vector3(-d.x, 0.0, -d.y)
			var lats: Array[float] = [off]
			if curb - off > 3.4:
				lats.append(off + 2.9)
			for lat: float in lats:
				var hp: Vector2 = far + r2 * lat
				var h := {"pos": Vector3(hp.x, arm_y - 0.12 - hy - 0.18, hp.y), "face": face, "hang_to_y": arm_y}
				(heads[ph] as Array).append(h)
				all_heads.append(h)
			# pole-mounted head at eye height on the same pole
			var pp: Vector2 = base2 - r2 * 0.36
			var hp2 := {"pos": Vector3(pp.x, gy + 3.3, pp.y), "face": face}
			(heads[ph] as Array).append(hp2)
			all_heads.append(hp2)
		if all_heads.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Signal_%d" % c
		mi.mesh = Kit.signal_static_mesh(poles, all_heads)
		_sig_root.add_child(mi)
		var lamps: Array = [[null, null, null], [null, null, null]]
		for ph: int in range(2):
			if (heads[ph] as Array).is_empty():
				continue
			for i: int in range(3):
				var lm := MeshInstance3D.new()
				lm.name = "Lamps_%d_%d_%d" % [c, ph, i]
				lm.mesh = Kit.signal_lamp_mesh(heads[ph], i)
				lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				lm.material_override = Kit.signal_lamp_material(i, false)
				_sig_root.add_child(lm)
				(lamps[ph] as Array)[i] = lm
		_sig_lamps[c] = lamps
	_update_signal_lamps(true)


func _update_signal_lamps(force: bool) -> void:
	for c: int in _sig_lamps.keys():
		var lamps: Array = _sig_lamps[c]
		for ph: int in range(2):
			var st: int = _signal_state(c, ph)
			var key: int = c * 2 + ph
			if not force and int(_sig_lamp_state.get(key, -1)) == st:
				continue
			_sig_lamp_state[key] = st
			var on_i: int = 2 - st    # green -> lamp 2, amber -> 1, red -> 0
			var trio: Array = lamps[ph]
			for i: int in range(3):
				var lm: MeshInstance3D = trio[i]
				if lm != null:
					lm.material_override = Kit.signal_lamp_material(i, i == on_i)


## Signalized junctions: [{cluster, pos:Vector3, radius, names:PackedStringArray, source:"osm"|"named", approaches, axis:Vector2}]
func get_signals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _road == null:
		return out
	var cc: PackedVector2Array = _road.get("cluster_center")
	var cr: PackedFloat32Array = _road.get("cluster_radius")
	for c: int in _sig_list:
		var p: Vector2 = cc[c]
		out.append({"cluster": c, "pos": Vector3(p.x, _height_at(p) if _height_mode != 0 else 0.0, p.y), "radius": cr[c],
			"names": _sig_names[c], "source": _sig_source[c], "approaches": (_sig_approaches[c] as Array).size(), "axis": _sig_axis[c]})
	return out


func get_signal_count() -> int:
	return _sig_list.size()


func is_signalized(cluster: int) -> bool:
	return _sig_axis.has(cluster)


## Nearest signalized junction cluster within `radius` of pos, or -1.
func get_signal_cluster_near(pos: Vector3, radius: float = 40.0) -> int:
	if _road == null:
		return -1
	var cc: PackedVector2Array = _road.get("cluster_center")
	var p := Vector2(pos.x, pos.z)
	var best: int = -1
	var bd: float = radius
	for c: int in _sig_list:
		var d: float = cc[c].distance_to(p)
		if d <= bd:
			bd = d
			best = c
	return best


## Light facing a vehicle arriving at `cluster` travelling along approach_dir (XZ): &"green" / &"amber" / &"red",
## or &"none" when the junction is not signalized.
func get_signal_state(cluster: int, approach_dir: Vector2) -> StringName:
	if not _sig_axis.has(cluster):
		return &"none"
	var ph: int = 0 if absf(approach_dir.normalized().dot(_sig_axis[cluster])) >= 0.7071 else 1
	return SIG_STATE_NAMES[_signal_state(cluster, ph)]


## Phase (0 runs along the junction axis, 1 across it) state and seconds into its cycle.
func get_signal_phase(cluster: int, phase: int) -> Dictionary:
	if not _sig_axis.has(cluster):
		return {}
	return {"state": SIG_STATE_NAMES[_signal_state(cluster, phase)], "t": _signal_local(cluster, phase), "axis": _sig_axis[cluster]}


func get_signal_timing() -> Dictionary:
	return {"cycle": SIG_CYCLE, "green": SIG_GREEN_S, "amber": SIG_AMBER_S, "all_red": SIG_ALLRED_S, "clock": _sig_now}


## Crowd hook. junction: cluster id (int) or a position (Vector3 / Vector2 XZ; nearest signal within 40 m).
## Pedestrians walking along walk_dir may start crossing while the parallel vehicle phase is green with at least
## SIG_PED_CLEAR_S left (they cross the legs of the red phase). walk_dir == ZERO: true if any crosswalk shows WALK.
## Unsignalized junctions always return true.
func is_crossing_allowed(junction: Variant, walk_dir: Vector2 = Vector2.ZERO) -> bool:
	var c: int = -1
	if junction is int:
		c = int(junction)
	elif junction is Vector3:
		c = get_signal_cluster_near(junction as Vector3)
	elif junction is Vector2:
		c = get_signal_cluster_near(Vector3((junction as Vector2).x, 0.0, (junction as Vector2).y))
	if c < 0 or not _sig_axis.has(c):
		return true
	var phases: Array[int] = [0, 1]
	if walk_dir.length_squared() > 1e-6:
		phases = [0 if absf(walk_dir.normalized().dot(_sig_axis[c])) >= 0.7071 else 1]
	for ph: int in phases:
		if _signal_local(c, ph) < SIG_GREEN_S - SIG_PED_CLEAR_S:
			return true
	return false


# =================================================================================================
# Following / spacing
# =================================================================================================

func _rebuild_hash() -> void:
	# reuse the cell arrays (no per-step allocations); drop stale cells now and then
	if _step_i % 300 == 0 or _hash.size() > 512:
		_hash.clear()
	else:
		for arr: Array in _hash.values():
			arr.clear()
	for ag: Agent in _agents:
		var key := Vector2i(floori(ag.pos.x / 12.0), floori(ag.pos.y / 12.0))
		var arr: Variant = _hash.get(key, null)
		if arr == null:
			_hash[key] = [ag]
		else:
			(arr as Array).append(ag)


## Returns a shared buffer: valid until the next _nearby call (never nest).
func _nearby(p: Vector2, r: float) -> Array:
	var out: Array = _nb_buf
	out.clear()
	var c0 := Vector2i(floori((p.x - r) / 12.0), floori((p.y - r) / 12.0))
	var c1 := Vector2i(floori((p.x + r) / 12.0), floori((p.y + r) / 12.0))
	for gx: int in range(c0.x, c1.x + 1):
		for gy: int in range(c0.y, c1.y + 1):
			var arr: Variant = _hash.get(Vector2i(gx, gy), null)
			if arr != null:
				out.append_array(arr as Array)
	return out


## Distance from this vehicle's front bumper to the first other agent footprint on its path ahead.
func _gap_ahead(ag: Agent) -> float:
	var step: float = 0.35 if ag.walk else 1.5
	var rng_m: float = 3.5 if ag.walk else clampf(ag.v * 2.2 + 10.0, 10.0, 40.0)
	var cands: Array = _nearby(ag.pos, rng_m + 8.0)
	var others: Array[Agent] = _gap_buf
	others.clear()
	for o: Agent in cands:
		if o == ag:
			continue
		if o.pos.distance_to(ag.pos) > rng_m + o.length + ag.length:
			continue
		others.append(o)
	if others.is_empty():
		return INF
	var half: float = ag.length * 0.5
	var hint: int = ag.ci
	var k: int = 0
	var dist: float = 0.0
	while dist <= rng_m:
		var sp: float = ag.s + half + dist
		if sp > ag.cum[ag.cum.size() - 1]:
			break
		var p: Vector2 = _point_at(ag, sp, hint)
		for o: Agent in others:
			var rel: Vector2 = p - o.pos
			var orr := Vector2(-o.dir.y, o.dir.x)
			var lx: float = absf(rel.dot(orr))
			var lz: float = absf(rel.dot(o.dir))
			var pad: float = 0.12 if ag.walk else 0.25
			if lx < o.width * 0.5 + ag.width * 0.5 + pad and lz < o.length * 0.5 + ag.width * 0.5 + pad:
				# ignore agents behind our own front axle (e.g. overlapping start) moving away
				if (o.pos - ag.pos).dot(ag.dir) < 0.0:
					continue
				return dist
		k += 1
		dist = float(k) * step
	return INF


# =================================================================================================
# Combat reaction
# =================================================================================================

func _update_enemies() -> void:
	_enemies.clear()
	if not is_inside_tree():
		return
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if n is Node3D and n.is_inside_tree() and not n.is_queued_for_deletion():
			var hp: Variant = n.get("hp")
			if hp != null and (typeof(hp) == TYPE_FLOAT or typeof(hp) == TYPE_INT) and float(hp) <= 0.0:
				continue
			var gp: Vector3 = (n as Node3D).global_position
			_enemies.append(Vector2(gp.x, gp.z))


func _prune_alerts() -> void:
	var keep: Array = []
	for a: Array in _alerts:
		if float(a[2]) > _t:
			keep.append(a)
	_alerts = keep


func _sense(ag: Agent) -> void:
	var r2: float = THREAT_RADIUS * THREAT_RADIUS
	var best: float = INF
	var bp := Vector2.ZERO
	for e: Vector2 in _enemies:
		var d2: float = e.distance_squared_to(ag.pos)
		if d2 < r2 and d2 < best:
			best = d2
			bp = e
	for a: Array in _alerts:
		var ap: Vector2 = a[0]
		var rr: float = float(a[1])
		var d2b: float = ap.distance_squared_to(ag.pos)
		if d2b < rr * rr and d2b < best:
			best = d2b
			bp = ap
	if best < INF:
		_mark_threat(ag, bp)


func _mark_threat(ag: Agent, p: Vector2) -> void:
	if _in_exclusion(ag.pos):
		return
	ag.last_threat_t = _t
	ag.threat_pos = p
	if ag.state == ST_CRUISE or ag.state == ST_DWELL:
		if ag.state == ST_DWELL and ag.rig != null and ag.rig.has_method("set_doors_open"):
			ag.rig.call("set_doors_open", false)
		ag.state = ST_REACT
		ag.react_t = ag.rng.randf_range(0.1, 0.25) if ag.walk else ag.rng.randf_range(0.2, 0.7)


func _update_reverse(ag: Agent, dt: float) -> void:
	var half: float = ag.length * 0.5
	var min_s: float = maxf(ag.cum[0] + half + 0.5, ag.last_exit_s + 0.5)
	var blocked: bool = ag.reverse_left <= 0.0 or ag.s <= min_s
	if not blocked:
		# keep clear of whatever is behind us
		var back_p: Vector2 = _point_at(ag, ag.s - half - 2.0, ag.ci)
		for o: Agent in _nearby(back_p, 8.0):
			if o == ag:
				continue
			var rel: Vector2 = back_p - o.pos
			var orr := Vector2(-o.dir.y, o.dir.x)
			if absf(rel.dot(orr)) < o.width * 0.5 + ag.width * 0.5 + 0.3 and absf(rel.dot(o.dir)) < o.length * 0.5 + 1.8:
				blocked = true
				break
	if blocked:
		ag.v = 0.0
		ag.braking = true
		ag.state = ST_HOLD
		return
	var target: float = 2.6
	ag.v = move_toward(ag.v, target, 2.0 * dt)
	ag.braking = false
	var ds: float = minf(ag.v * dt, ag.s - min_s)
	ag.s -= ds
	ag.reverse_left -= ds


func _panic_sfx(ag: Agent) -> void:
	if _cine_on or ag.walk or _t - _last_sfx_t < 1.2:
		return
	var t0: int = Time.get_ticks_usec()
	_panic_sfx_inner(ag)
	_perf_sfx_us += Time.get_ticks_usec() - t0


func _panic_sfx_inner(ag: Agent) -> void:
	var p3 := Vector3(ag.pos.x, ag.y, ag.pos.y)
	if p3.distance_to(_cam_pos) > 45.0:
		return
	var ad: Node = get_node_or_null("/root/AudioDirector") if is_inside_tree() else null
	if ad == null or not ad.has_method("play_sfx"):
		return
	var sfx: StringName = &"vehicle_horn" if ag.rng.randf() < 0.45 else &"vehicle_brake_screech"
	# only play ids the Audio team has registered (no unknown-id warnings / fallback beeps)
	var reg: Variant = ad.get("registry")
	if not (reg is Object and (reg as Object).has_method("has_id") and bool((reg as Object).call("has_id", sfx))):
		return
	_last_sfx_t = _t
	ad.call("play_sfx", sfx, p3, {"bus": &"Vehicles"})


func _in_exclusion(p: Vector2) -> bool:
	if _cine_on and not _cine_full and p.distance_squared_to(_cine_centre) < _cine_r * _cine_r:
		return true
	for e: Array in _exclusions.values():
		if p.distance_to(e[0] as Vector2) < float(e[1]):
			return true
	return false


# =================================================================================================
# CityBus stops
# =================================================================================================

func _bus_stop_constraint(ag: Agent, dt: float) -> float:
	if ag.state == ST_DWELL:
		ag.dwell_t -= dt
		if ag.dwell_t < 1.6 and ag.rig != null and ag.rig.has_method("set_doors_open"):
			ag.rig.call("set_doors_open", false)
		if ag.dwell_t <= 0.0:
			ag.state = ST_CRUISE
			ag.next_stop_s = ag.s + ag.rng.randf_range(220.0, 380.0)
		return 0.0
	var front: float = ag.s + ag.length * 0.5
	var dist: float = ag.next_stop_s - front
	if dist > 40.0:
		return INF
	# never stop inside/near a junction box or an exclusion (Rest Stops bus bays)
	var cl_radius: PackedFloat32Array = _road.get("cluster_radius")
	for m: Array in ag.marks:
		var ms: float = float(m[0])
		if absf(ms - ag.next_stop_s) < cl_radius[int(m[2])] + 14.0 or absf(ms - (ag.next_stop_s - ag.length)) < cl_radius[int(m[2])] + 4.0:
			ag.next_stop_s += 35.0
			return INF
	if ag.cum[ag.cum.size() - 1] < ag.next_stop_s or _in_exclusion(_point_at(ag, ag.next_stop_s, ag.ci)):
		ag.next_stop_s += 35.0
		return INF
	if dist < 0.6 and ag.v < 0.2:
		ag.state = ST_DWELL
		ag.dwell_t = ag.rng.randf_range(6.0, 9.0)
		if ag.rig != null and ag.rig.has_method("set_doors_open"):
			ag.rig.call("set_doors_open", true)
		return 0.0
	return _stop_speed(dist)


# =================================================================================================
# Spawning / density
# =================================================================================================

func _road_agent_count() -> int:
	var n: int = 0
	for ag: Agent in _agents:
		if not ag.walk:
			n += 1
	return n


func _update_focus() -> void:
	var pts := PackedVector2Array()
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if _focus_provider.is_valid():
		var r: Variant = _focus_provider.call()
		_append_focus(pts, r)
	if pts.is_empty() and is_inside_tree():
		for n: Node in get_tree().get_nodes_in_group(&"player"):
			if n is Node3D:
				var gp: Vector3 = (n as Node3D).global_position
				pts.append(Vector2(gp.x, gp.z))
		if cam != null:
			var cp: Vector3 = cam.global_position
			pts.append(Vector2(cp.x, cp.z))
	if pts.is_empty():
		pts.append(Vector2.ZERO)
	_focus = pts
	if cam != null:
		_cam_pos = cam.global_position
	else:
		_cam_pos = Vector3(pts[0].x, 1.7, pts[0].y)
	for ag: Agent in _agents:
		var best: float = INF
		for f: Vector2 in _focus:
			best = minf(best, f.distance_to(ag.pos))
		ag.focus_dist = best


func _append_focus(pts: PackedVector2Array, r: Variant) -> void:
	match typeof(r):
		TYPE_VECTOR3:
			pts.append(Vector2((r as Vector3).x, (r as Vector3).z))
		TYPE_VECTOR2:
			pts.append(r as Vector2)
		TYPE_PACKED_VECTOR3_ARRAY:
			for v: Vector3 in (r as PackedVector3Array):
				pts.append(Vector2(v.x, v.z))
		TYPE_ARRAY:
			for e: Variant in (r as Array):
				if e is Node3D:
					var gp: Vector3 = (e as Node3D).global_position
					pts.append(Vector2(gp.x, gp.z))
				else:
					_append_focus(pts, e)
		TYPE_OBJECT:
			if r is Node3D:
				var gp2: Vector3 = (r as Node3D).global_position
				pts.append(Vector2(gp2.x, gp2.z))


## Sector source priority: gameplay/match/SectorDefs.gd (polygons, sector_id_at) + /root/Match sector_states
## (only ids the match actually set; empty -> no state) + notify_sector_state/EventBus overrides.
## Fallbacks: crowd SectorFallback.gd / Match.get_sector_defs() centre+radius tables (legacy path).
func _refresh_sectors(force: bool) -> void:
	_sector_refresh_t = _t
	if _sector_script == null and not _sector_script_tried:
		_sector_script_tried = true
		if ResourceLoader.exists(SECTOR_DEFS_PATH):
			var s: Script = load(SECTOR_DEFS_PATH) as Script
			if s != null and _script_has(s, &"sector_id_at"):
				_sector_script = s
	if _sector_script == null:
		_refresh_sectors_legacy(force)
		return
	_sector_states.clear()
	var match_node: Node = get_node_or_null("/root/Match") if is_inside_tree() else null
	if match_node != null:
		var st: Variant = match_node.get("sector_states")
		if st is Dictionary:
			for k: Variant in (st as Dictionary).keys():
				_sector_states[StringName(str(k))] = StringName(str((st as Dictionary)[k]))


func _script_has(s: Script, mname: StringName) -> bool:
	for m: Dictionary in s.get_script_method_list():
		if StringName(m.get("name", "")) == mname:
			return true
	return false


func _density_at(p: Vector2) -> float:
	var d: float = _density_raw(p)
	if d < SAFE_DENSITY and _is_safe(p):
		return SAFE_DENSITY
	return d


func _load_safe_points() -> void:
	if _safe_loaded:
		return
	_safe_loaded = true
	_safe_pts = PackedVector2Array([HUB_POS])
	if not FileAccess.file_exists(REST_STOPS_JSON):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(REST_STOPS_JSON))
	if not (data is Dictionary) or not ((data as Dictionary).get("stops", null) is Array):
		return
	for s: Variant in (data as Dictionary).stops:
		if not (s is Dictionary):
			continue
		var e: Variant = (s as Dictionary).get("entrance_xz", null)
		if e is Array and (e as Array).size() >= 2:
			_safe_pts.append(Vector2(float(e[0]), float(e[1])))


func get_safe_points() -> PackedVector2Array:
	_load_safe_points()
	return _safe_pts


func _is_safe(p: Vector2) -> bool:
	_load_safe_points()
	for s: Vector2 in _safe_pts:
		if p.distance_squared_to(s) < SAFE_R * SAFE_R:
			return true
	return false


func _density_raw(p: Vector2) -> float:
	if _sector_script == null:
		return _density_legacy(p)
	# sector polygons are static: cache the point-in-polygon result per 16 m cell (spawn ticks call this often)
	var cell := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
	var cid: Variant = _sector_cell_cache.get(cell, null)
	if cid == null:
		cid = StringName(str(_sector_script.call("sector_id_at", (Vector2(cell) + Vector2(0.5, 0.5)) * 16.0)))
		if _sector_cell_cache.size() < 20000:
			_sector_cell_cache[cell] = cid
	var id: StringName = cid
	if id == &"":
		return 1.0
	var st: StringName = _sector_override.get(id, _sector_states.get(id, &""))
	return _state_density(st)


func _state_density(st: StringName) -> float:
	match st:
		&"liberated", &"":
			return 1.0
		&"contested":
			return DENSITY_CONTESTED
		&"locked":
			return DENSITY_LOCKED
	return DENSITY_UNKNOWN


func _refresh_sectors_legacy(force: bool) -> void:
	var defs: Array = []
	var match_node: Node = get_node_or_null("/root/Match") if is_inside_tree() else null
	if match_node != null and match_node.has_method("get_sector_defs"):
		var r: Variant = match_node.call("get_sector_defs")
		if r is Array:
			defs = r
	if defs.is_empty() and ResourceLoader.exists(SECTOR_FALLBACK_PATH):
		var scr: Script = load(SECTOR_FALLBACK_PATH) as Script
		if scr != null:
			for mname: String in ["get_sector_defs", "get_sectors", "get_defs", "all"]:
				if scr.has_method(mname):
					var r2: Variant = scr.call(mname)
					if r2 is Array:
						defs = r2
						break
			if defs.is_empty():
				var cm: Dictionary = scr.get_script_constant_map()
				for cname: String in ["SECTORS", "SECTOR_DEFS", "DEFS"]:
					if cm.has(cname) and cm[cname] is Array:
						defs = cm[cname]
						break
	if not defs.is_empty() or force:
		_sector_defs = defs


func _density_legacy(p: Vector2) -> float:
	if _sector_defs.is_empty():
		return 1.0
	var best_id: StringName = &""
	var best_state: StringName = &""
	var best_d: float = INF
	for d: Variant in _sector_defs:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var dd: Dictionary = d
		var c: Variant = dd.get("center", Vector3.ZERO)
		var c2: Vector2 = Vector2((c as Vector3).x, (c as Vector3).z) if c is Vector3 else (c as Vector2 if c is Vector2 else Vector2.ZERO)
		var rad: float = float(dd.get("radius", 150.0))
		var dist: float = p.distance_to(c2)
		if dist <= rad and dist < best_d:
			best_d = dist
			best_id = StringName(str(dd.get("id", "")))
			best_state = StringName(str(dd.get("state", "")))
	if best_d == INF:
		return DENSITY_UNKNOWN
	var st: StringName = _sector_override.get(best_id, best_state)
	match st:
		&"liberated":
			return 1.0
		&"contested":
			return DENSITY_CONTESTED
		&"locked":
			return DENSITY_LOCKED
	return DENSITY_UNKNOWN


func _spawn_tick() -> void:
	if _road == null:
		return
	var initial: bool = _t < _initial_fill_until
	# spread over frames: a tick every SPAWN_TICK_STEPS with few attempts and at most SPAWN_MAX_PER_TICK spawns
	var attempts: int = 4 if initial else (2 if _step_i % 15 == 0 else 1)
	var made: int = 0
	var road_n: int = _road_agent_count()
	var bus_n: int = 0
	for ag: Agent in _agents:
		if ag.kind == Kit.KIND_BUS:
			bus_n += 1
	while road_n < _max_vehicles and attempts > 0 and made < SPAWN_MAX_PER_TICK:
		attempts -= 1
		var kind: int = _pick_kind(bus_n)
		if _try_spawn_road(kind, initial):
			road_n += 1
			made += 1
			if kind == Kit.KIND_BUS:
				bus_n += 1
	if _walkg != null:
		var bots: int = _agents.size() - road_n
		var tries: int = 1
		while bots < _max_bots and tries > 0 and made < SPAWN_MAX_PER_TICK:
			tries -= 1
			if _try_spawn_bot(initial):
				bots += 1


func _pick_kind(bus_n: int) -> int:
	var r: float = _rng.randf() * 100.0
	if r < 8.0 and bus_n < maxi(1, _max_vehicles / 12):
		return Kit.KIND_BUS
	if r < 15.0:
		return Kit.KIND_CART
	if r < 45.0:
		return Kit.KIND_SEDAN
	if r < 63.0:
		return Kit.KIND_HATCH
	if r < 88.0:
		return Kit.KIND_SUV
	return Kit.KIND_PICKUP


func _try_spawn_road(kind: int, initial: bool) -> bool:
	var f: Vector2 = _focus[_rng.randi() % _focus.size()]
	var rmin: float = 12.0 if initial else SPAWN_MIN
	var ang: float = _rng.randf() * TAU
	var dist: float = _rng.randf_range(rmin, SPAWN_MAX)
	var p: Vector2 = f + Vector2(cos(ang), sin(ang)) * dist
	var lanes: PackedInt32Array = _road.call("lanes_near", p, 30.0)
	if lanes.is_empty():
		return false
	var l: int = lanes[_rng.randi() % lanes.size()]
	if not _lane_ok_for(kind, l, _road):
		return false
	var lane_len: PackedFloat32Array = _road.get("lane_len")
	if lane_len[l] < 8.0:
		return false
	var t: float = _rng.randf_range(0.15, 0.85)
	var p0: Vector2 = _road.call("lane_p0", l)
	var p1: Vector2 = _road.call("lane_p1", l)
	var sp: Vector2 = p0.lerp(p1, t)
	if not initial:
		for ff: Vector2 in _focus:
			if ff.distance_to(sp) < rmin:
				return false
	if _in_exclusion(sp) or _near_junction(sp):
		return false
	var clear: float = 16.0 if kind == Kit.KIND_BUS else 11.0
	for o: Agent in _agents:
		if not o.walk and o.pos.distance_to(sp) < clear + o.length * 0.5:
			return false
	if _rng.randf() > _density_at(sp):
		return false
	return _spawn_agent(kind, l, t) != null


func _near_junction(p: Vector2) -> bool:
	var cc: PackedVector2Array = _road.get("cluster_center")
	var cr: PackedFloat32Array = _road.get("cluster_radius")
	for i: int in range(cc.size()):
		# keep spawns behind the stop line (box edge + crosswalk + stop bar ~ 6.7 m) plus half a car
		if absf(cc[i].x - p.x) < 40.0 and absf(cc[i].y - p.y) < 40.0 and cc[i].distance_to(p) < cr[i] + 13.0:
			return true
	return false


func _try_spawn_bot(initial: bool) -> bool:
	var f: Vector2 = _focus[_rng.randi() % _focus.size()]
	var rmin: float = 6.0 if initial else BOT_SPAWN_MIN
	var ang: float = _rng.randf() * TAU
	var p: Vector2 = f + Vector2(cos(ang), sin(ang)) * _rng.randf_range(rmin, BOT_SPAWN_MAX)
	var lanes: PackedInt32Array = _walkg.call("lanes_near", p, 20.0)
	if lanes.is_empty():
		return false
	var l: int = lanes[_rng.randi() % lanes.size()]
	var lane_len: PackedFloat32Array = _walkg.get("lane_len")
	if lane_len[l] < 3.0:
		return false
	var t: float = _rng.randf_range(0.2, 0.8)
	var sp: Vector2 = (_walkg.call("lane_p0", l) as Vector2).lerp(_walkg.call("lane_p1", l) as Vector2, t)
	if _on_road_fast(sp, 0.5):
		return false
	for o: Agent in _agents:
		if o.pos.distance_to(sp) < 5.0:
			return false
	if _rng.randf() > _density_at(sp):
		return false
	return _spawn_agent(Kit.KIND_BOT, l, t) != null


## Cheap "is this on a carriageway" test from the road lane grid (the loader's is_point_on_any_road
## scans road edges and cost up to ~1 ms per call, a frame spike on spawn ticks).
func _on_road_fast(p: Vector2, margin: float) -> bool:
	if _road == null:
		return false
	var lanes: PackedInt32Array = _road.call("lanes_near", p, 12.0)
	if lanes.is_empty():
		return false
	var la: PackedInt32Array = _road.get("lane_a")
	var lb: PackedInt32Array = _road.get("lane_b")
	var np: PackedVector2Array = _road.get("node_pos")
	var lw: PackedFloat32Array = _road.get("lane_width")
	for l: int in lanes:
		var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, np[la[l]], np[lb[l]])
		var hw: float = lw[l] * 0.5 + margin
		if p.distance_squared_to(q) <= hw * hw:
			return true
	return false


func _spawn_agent(kind: int, lane: int, t: float) -> Agent:
	var ag := Agent.new()
	ag.id = _next_id
	_next_id += 1
	ag.kind = kind
	ag.walk = kind == Kit.KIND_BOT
	ag.rng.seed = hash(Vector3i(int(_rng.seed & 0x7FFFFFFF), ag.id, kind))
	var d: Dictionary = Kit.DIMS[kind]
	ag.length = float(d.len)
	ag.width = float(d.wid)
	match kind:
		Kit.KIND_BUS:
			ag.vmax = 11.0
			ag.accel = 1.4
			ag.paint = Color(0.93, 0.93, 0.91)
		Kit.KIND_CART:
			ag.vmax = 6.0
			ag.accel = 1.6
			ag.paint = Kit.pick_paint(ag.rng, Kit.CART_PAINTS)
		Kit.KIND_BOT:
			ag.vmax = ag.rng.randf_range(1.4, 1.9)
			ag.accel = 0.8
			ag.paint = Color(0.95, 0.95, 0.94)
		Kit.KIND_PICKUP, Kit.KIND_SUV:
			ag.vmax = ag.rng.randf_range(11.5, 13.5)
			ag.accel = 2.4
			ag.paint = Kit.pick_paint(ag.rng)
		_:
			ag.vmax = ag.rng.randf_range(11.5, 14.0)
			ag.accel = 2.7
			ag.paint = Kit.pick_paint(ag.rng)
	var g: RefCounted = _walkg if ag.walk else _road
	var p0: Vector2 = g.call("lane_p0", lane)
	var p1: Vector2 = g.call("lane_p1", lane)
	var start: Vector2 = p0.lerp(p1, t)
	var lane_speed: PackedFloat32Array = g.get("lane_speed")
	ag.pending_lane = lane
	_push(ag, start, minf(lane_speed[lane], ag.vmax))
	ag.pos = start
	ag.prev_pos = start
	ag.dir = (p1 - p0).normalized()
	ag.yaw = atan2(-ag.dir.x, -ag.dir.y)
	ag.prev_yaw = ag.yaw
	ag.s = 0.0
	_extend(ag)
	ag.v = minf(ag.vmax, lane_speed[lane]) * 0.6
	ag.y = _height_at(start)
	ag.prev_y = ag.y
	ag.next_stop_s = ag.rng.randf_range(60.0, 220.0)
	_agents.append(ag)
	_agent_by_id[ag.id] = ag
	_perf_spawns += 1
	var best: float = INF
	for f: Vector2 in _focus:
		best = minf(best, f.distance_to(start))
	ag.focus_dist = best
	_stats.spawned += 1
	return ag


func _despawn_tick() -> void:
	var kill: Array[Agent] = []
	for ag: Agent in _agents:
		var lim: float = BOT_DESPAWN_DIST if ag.walk else DESPAWN_DIST
		if ag.focus_dist > lim:
			kill.append(ag)
			_stats.despawned_far += 1
		elif ag.focus_dist > 90.0 and ag.state == ST_CRUISE:
			var dens: float = _density_at(ag.pos)
			if dens < 0.99 and ag.rng.randf() < (1.0 - dens) * 0.12:
				kill.append(ag)
				_stats.despawned_density += 1
	if _cine_on and not _cine_full:
		for ag: Agent in _agents:
			if not kill.has(ag) and ag.pos.distance_squared_to(_cine_centre) < _cine_r * _cine_r:
				kill.append(ag)
				_stats.despawned_cinematic += 1
	for ag: Agent in kill:
		_despawn(ag)


func _despawn(ag: Agent) -> void:
	_release_all(ag)
	if ag.rig != null:
		_return_rig(ag)
	_agents.erase(ag)
	_agent_by_id.erase(ag.id)


# =================================================================================================
# EventBus
# =================================================================================================

func _connect_bus() -> void:
	if _connected or not is_inside_tree():
		return
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb == null:
		return
	_connected = true
	var pairs: Array = [
		[&"sector_state_changed", _on_sector_state_changed],
		[&"weapon_fired", _on_weapon_fired],
		[&"emp_detonated", _on_emp_detonated],
		[&"damage_dealt", _on_damage_dealt],
		[&"settings_changed", _on_settings_changed],
	]
	for pr: Array in pairs:
		if eb.has_signal(pr[0]) and not eb.is_connected(pr[0], pr[1]):
			eb.connect(pr[0], pr[1])
	# any explosion-ish legacy signal: connect a handler matching its arity, pick the first Vector3 arg
	for sig: Dictionary in eb.get_signal_list():
		var nm: String = str(sig.get("name", ""))
		var low: String = nm.to_lower()
		if nm == "emp_detonated" or not (low.contains("explo") or low.contains("detonat") or low.contains("grenade")):
			continue
		var argc: int = (sig.get("args", []) as Array).size()
		var cb: Callable
		match argc:
			1:
				cb = _on_boom1
			2:
				cb = _on_boom2
			3:
				cb = _on_boom3
			4:
				cb = _on_boom4
			5:
				cb = _on_boom5
			_:
				continue
		if not eb.is_connected(StringName(nm), cb):
			eb.connect(StringName(nm), cb)


func _disconnect_bus() -> void:
	if not _connected:
		return
	_connected = false
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb == null:
		return
	for c: Dictionary in get_incoming_connections():
		var s: Signal = c.get("signal")
		var cb: Callable = c.get("callable")
		if s.get_object() == eb and cb.get_object() == self:
			eb.disconnect(s.get_name(), cb)


func _on_sector_state_changed(sector_id: Variant, state: Variant, _progress: Variant = 0.0) -> void:
	notify_sector_state(sector_id, state)


func _on_weapon_fired(_weapon_id: Variant, muzzle_pos: Variant, _a: Variant = null, _b: Variant = null) -> void:
	if muzzle_pos is Vector3:
		set_combat_alert(muzzle_pos, 40.0)


func _on_emp_detonated(world_pos: Variant, radius: Variant) -> void:
	if world_pos is Vector3:
		set_combat_alert(world_pos, maxf(45.0, float(radius) * 1.5))


func _on_damage_dealt(_peer: Variant, _target: Variant, _amount: Variant, _crit: Variant, pos: Variant) -> void:
	if pos is Vector3:
		set_combat_alert(pos, 30.0)


func _on_settings_changed(section: Variant, key: Variant, _value: Variant) -> void:
	if str(section) == "video" and str(key) == "preset" and not _budget_locked:
		_apply_preset_budget()


func _boom(args: Array) -> void:
	var radius: float = 50.0
	for a: Variant in args:
		if typeof(a) == TYPE_FLOAT and float(a) > 1.0:
			radius = maxf(radius, float(a) * 1.5)
	for a: Variant in args:
		if a is Vector3:
			set_combat_alert(a, radius)
			return


func _on_boom1(a: Variant) -> void:
	_boom([a])


func _on_boom2(a: Variant, b: Variant) -> void:
	_boom([a, b])


func _on_boom3(a: Variant, b: Variant, c: Variant) -> void:
	_boom([a, b, c])


func _on_boom4(a: Variant, b: Variant, c: Variant, d: Variant) -> void:
	_boom([a, b, c, d])


func _on_boom5(a: Variant, b: Variant, c: Variant, d: Variant, e: Variant) -> void:
	_boom([a, b, c, d, e])


# =================================================================================================
# Rendering (near rigs + far MultiMesh)
# =================================================================================================

func _build_render_nodes() -> void:
	_rig_root = Node3D.new()
	_rig_root.name = "NearRigs"
	add_child(_rig_root)
	var cap: int = 140
	for k: int in range(Kit.KIND_COUNT):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Kit.far_mesh(k)
		mm.instance_count = cap
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Far_%s" % Kit.KIND_NAMES[k]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 400, 6000))
		add_child(mmi)
		_mmis.append(mmi)


func _render(alpha: float, delta: float) -> void:
	if _step_i % 6 == 0:
		_assign_near()
	var counts: PackedInt32Array = _render_counts
	if counts.size() != Kit.KIND_COUNT:
		counts.resize(Kit.KIND_COUNT)
	counts.fill(0)
	for ag: Agent in _agents:
		var al: float = alpha
		if ag.lod_n > 1:    # mid-LOD agents interpolate across their update period
			al = clampf((float(_step_i - ag.upd_step) + alpha) / float(ag.lod_n), 0.0, 1.0)
		var p: Vector2 = ag.prev_pos.lerp(ag.pos, al)
		var yaw: float = lerp_angle(ag.prev_yaw, ag.yaw, al)
		var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, ag.pitch), Vector3(p.x, lerpf(ag.prev_y, ag.y, al), p.y))
		var flags: float = Kit.flags_value(ag.braking, ag.hazard)
		if ag.rig != null:
			_update_rig(ag, xf, flags)
			continue
		var k: int = ag.kind
		var mm: MultiMesh = _mmis[k].multimesh
		var idx: int = counts[k]
		if idx >= mm.instance_count:
			continue
		mm.set_instance_transform(idx, xf)
		mm.set_instance_custom_data(idx, Color(ag.paint.r, ag.paint.g, ag.paint.b, flags))
		counts[k] = idx + 1
	for k: int in range(Kit.KIND_COUNT):
		_mmis[k].multimesh.visible_instance_count = counts[k]


func _assign_near() -> void:
	var cam2 := Vector2(_cam_pos.x, _cam_pos.z)
	# NEAR_MAX closest by a distance cut (no lambda sort / Dictionary allocations)
	var ranked: PackedFloat64Array = PackedFloat64Array()
	for ag: Agent in _agents:
		var d: float = ag.pos.distance_to(cam2)
		var lim: float = NEAR_DIST * (1.15 if ag.rig != null else 1.0)
		ag.near_d = d if d < lim else INF
		if d < lim:
			ranked.append(d)
	var cut: float = INF
	if ranked.size() > NEAR_MAX:
		ranked.sort()
		cut = ranked[NEAR_MAX - 1]
	for ag: Agent in _agents:
		if ag.rig != null and not (ag.near_d < INF and ag.near_d <= cut):
			_return_rig(ag)
	var built: int = 0
	for ag: Agent in _agents:
		if ag.rig == null and ag.near_d < INF and ag.near_d <= cut:
			if (_rig_pool.get(ag.kind, []) as Array).is_empty():
				if built >= 1:     # at most one new rig node tree per pass; the rest stay MultiMesh until next pass
					continue
				built += 1
			ag.rig = _take_rig(ag)


func _take_rig(ag: Agent) -> Node3D:
	var pool: Array = _rig_pool.get(ag.kind, [])
	var rig: Node3D = null
	if not pool.is_empty():
		rig = pool.pop_back()
	else:
		rig = _make_rig(ag.kind)
		_rig_root.add_child(rig)
		_perf_rig_new += 1
	rig.visible = true
	if ag.kind == Kit.KIND_BUS:
		if rig.has_method("set_destination_sign"):
			var routes: Array[String] = ["12 CAMPUS LOOP", "4B PURDUE WEST", "21 SILVER LOOP", "17 SALISBURY", "13 STADIUM AVE"]
			rig.call("set_destination_sign", routes[ag.id % routes.size()])
		if rig.has_method("set_doors_open"):
			rig.call("set_doors_open", ag.state == ST_DWELL)
	else:
		var body: GeometryInstance3D = rig.get_node_or_null("Body") as GeometryInstance3D
		if body != null:
			body.set_instance_shader_parameter(&"paint_color", ag.paint)
	rig.set_meta(&"flags", -1.0)
	return rig


func _return_rig(ag: Agent) -> void:
	var rig: Node3D = ag.rig
	ag.rig = null
	if rig == null:
		return
	rig.visible = false
	var pool: Array = _rig_pool.get(ag.kind, [])
	pool.append(rig)
	_rig_pool[ag.kind] = pool


func _make_rig(kind: int) -> Node3D:
	if kind == Kit.KIND_BUS:
		var ps: PackedScene = load(CITYBUS_SCENE_PATH) as PackedScene
		if ps != null:
			var bus: Node3D = ps.instantiate() as Node3D
			if bus != null:
				return bus
	var rig := Node3D.new()
	rig.name = "Near_%s" % Kit.KIND_NAMES[kind]
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = Kit.body_mesh(kind)
	rig.add_child(body)
	var d: Dictionary = Kit.DIMS[kind]
	var wm: ArrayMesh = Kit.wheel_mesh(float(d.r), float(d.ww))
	var wi: int = 0
	for wl: Array in Kit.wheel_layout(kind):
		var w := MeshInstance3D.new()
		w.name = "Wheel%d" % wi
		wi += 1
		w.mesh = wm
		w.position = wl[0]
		w.set_meta(&"front", bool(wl[1]))
		w.set_meta(&"right", bool(wl[2]))
		if kind == Kit.KIND_BOT:
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(w)
	# wheel list + packed (right, front) bits cached once: _update_rig must not scan children per frame
	var wheels: Array = []
	var bits: int = 0
	for c: Node in rig.get_children():
		if c.has_meta(&"right"):
			var k2: int = wheels.size()
			wheels.append(c)
			if bool(c.get_meta(&"right")):
				bits |= 1 << (k2 * 2)
			if bool(c.get_meta(&"front")):
				bits |= 1 << (k2 * 2 + 1)
	rig.set_meta(&"wheels", wheels)
	rig.set_meta(&"wheel_bits", bits)
	return rig


func _update_rig(ag: Agent, xf: Transform3D, flags: float) -> void:
	var rig: Node3D = ag.rig
	rig.global_transform = xf if rig.is_inside_tree() else xf
	if not rig.is_inside_tree():
		rig.transform = xf
	if ag.kind == Kit.KIND_BUS:
		if rig.has_method("set_wheel_speed"):
			rig.call("set_wheel_speed", -ag.v if ag.state == ST_REVERSE else ag.v)
		if rig.has_method("set_hazards"):
			rig.call("set_hazards", ag.hazard)
		if rig.has_method("set_brake"):
			rig.call("set_brake", ag.braking)
		var want_open: bool = ag.state == ST_DWELL and ag.v < 0.3
		if bool(rig.get_meta(&"doors", false)) != want_open and rig.has_method("set_doors_open"):
			rig.set_meta(&"doors", want_open)
			rig.call("set_doors_open", want_open)
		return
	if float(rig.get_meta(&"flags", -1.0)) != flags:
		rig.set_meta(&"flags", flags)
		var body: GeometryInstance3D = rig.get_node_or_null("Body") as GeometryInstance3D
		if body != null:
			body.set_instance_shader_parameter(&"state_flags", flags)
	var wheels: Array = rig.get_meta(&"wheels", [])
	var bits: int = int(rig.get_meta(&"wheel_bits", 0))
	for wi: int in range(wheels.size()):
		var w: Node3D = wheels[wi]
		var right: bool = ((bits >> (wi * 2)) & 1) == 1
		var front: bool = ((bits >> (wi * 2 + 1)) & 1) == 1
		var b := Basis.IDENTITY
		if front and ag.kind != Kit.KIND_BOT:
			b = Basis(Vector3.UP, ag.steer)
		if not right:
			b = b * Basis(Vector3.UP, PI)
		b = b * Basis(Vector3.RIGHT, ag.wheel_angle if not right else -ag.wheel_angle)
		w.basis = b
