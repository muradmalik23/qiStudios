class_name PurdueOneToOneWorld
extends Node3D
## Root Playable 1:1 OpenStreetMap Purdue University World Controller (Squad 1F).
##
## Orchestrates:
##   1. Grounded West Lafayette blue-hour storm WorldEnvironment + single-shadow MoonLight
##      registered cleanly with GraphicsPresetManager and strict Forward+ light budget
##      enforcement across all static, chunk-streamed, and interior-streamed subtrees.
##   2. Continuous 1,500m x 1,550m 1:1 OSM campus ground, roads, walkways, plazas, street
##      nameplates, and 5 Purdue fountains/pond via OsmGroundAndRoadsBuilder.
##   3. Dynamic 160m x 160m ChunkStreamer3D streaming 456 real Purdue buildings, street life,
##      and ambient robotics with >= 75m Bell Tower / Memorial Mall safe spawn clearance.
##   4. Zero-compile-coupling dynamic InteriorStreamer3D hook aligning all 8 Division 2
##      procedural interiors to their real 1:1 OSM flagship portals with 16m/24m hysteresis.
##   5. BOILER DOWN match containers (ARCHITECTURE.md §3): Players, Enemies, Pickups, Vehicles,
##      NPCs, Systems + 5 co-op spawn points on the Bell Tower plaza (SpawnPoints/Spawn0..4).
##   6. MATCH_MOUNTS (§8): every team plugs its systems in via `static func mount(world)`;
##      players are spawned by Net's PlayerSpawner (net_mount). A legacy single-player
##      fallback (Players/"1") keeps the scene playable when no spawner is present.
##   Legacy: 12 local drivable vehicles (LEGACY_LOCAL_VEHICLES), 16 BlueLightCallboxes,
##   legacy HUD (LEGACY_HUD). Story NPCs / campaign / mission wiring were removed.

const SchemasScript = preload("res://core/Schemas.gd")
const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const OsmGroundAndRoadsBuilderScript = preload("res://procgen/OsmGroundAndRoadsBuilder.gd")
const ChunkStreamer3DScript = preload("res://world/streaming/ChunkStreamer3D.gd")

# ==============================================================================
# 1. Dynamic Resource Paths (ZERO compile-time coupling to Division 2 / M4)
# ==============================================================================
const PATH_INTERIOR_STREAMER: String = "res://world/streaming/InteriorStreamer3D.gd"
const PATH_PURDUE_INTERIOR_BUILDER: String = "res://procgen/PurdueInteriorBuilder.gd"
const PATH_OSM_BUILDING_EXTRUDER: String = "res://procgen/OsmBuildingExtruder.gd"
const PATH_OSM_STREET_LIFE: String = "res://procgen/OsmStreetLifePopulator.gd"

const PATH_PLAYER: String = "res://entities/player/Player.tscn"
const PATH_PROJECTILE_MANAGER: String = "res://entities/projectiles/ProjectileManager.gd"
const PATH_WEATHER_CTRL: String = "res://world/WeatherTimeController.gd"
const PATH_ATMOSPHERE_FX: String = "res://procgen/AtmosphereFXBuilder.gd"
const PATH_PANOPTICON_CTRL: String = "res://world/PanopticonEyeController.gd"
const PATH_CUTSCENE_DIRECTOR: String = "res://world/CutsceneDirector.gd"
const PATH_WAYPOINT_BEACON: String = "res://world/WaypointBeacon3D.gd"

const PATH_CALLBOX: String = "res://entities/interactables/BlueLightCallbox.tscn"
const PATH_HUD: String = "res://ui/HUD.tscn"

# ==============================================================================
# 1b. BOILER DOWN match wiring (ARCHITECTURE.md §3 / §8)
# ==============================================================================
## Legacy local (non-networked) vehicles. OFF: life_mount (NPC & Vehicles / Life team) now
## spawns vehicles through Net's VehicleSpawner (docs/pve/requests/life_to_foundation_vehicle_handover.md).
## The world never mounts TrafficManager / PedestrianCrowdManager either.
const LEGACY_LOCAL_VEHICLES: bool = false
## Legacy ui/HUD.tscn. Only mounted when the HUD team's hud_mount is absent (hud_mount mounts
## ui/hud/PveHUD.tscn on every peer; the legacy HUDController no longer parses after the
## Schemas slimming). Set false to never mount it.
const LEGACY_HUD: bool = true
const PATH_HUD_MOUNT: String = "res://gameplay/mounts/hud_mount.gd"

## Mount scripts (each: `extends RefCounted` + `static func mount(world: Node3D) -> void`),
## loaded if present and called in this order on host AND clients after the base world is built.
const MATCH_MOUNTS: Array[String] = [
	"res://gameplay/mounts/net_mount.gd",
	"res://gameplay/mounts/hud_mount.gd",
	"res://gameplay/mounts/match_mount.gd",
	"res://gameplay/mounts/reststop_mount.gd",
	"res://gameplay/mounts/enemy_mount.gd",
	"res://gameplay/mounts/life_mount.gd",
	"res://gameplay/mounts/audio_mount.gd",
	"res://gameplay/mounts/cinematic_mount.gd",
]

## Co-op spawn points on the Bell Tower plaza (Bell Tower = Schemas.POS_BELL_TOWER = origin).
## Same open walkway band the legacy single-player spawn (0, 0.3, 42) used: 42 m south of the
## tower, 3 m apart, >= 19 m from Sinninger Pond (-7.79, 23.08), clear of the BELL callbox
## (3.2, 12.05) and the HelloWalk TurboGator (5.16, 56.58). Each faces the tower (see
## get_player_spawn_transform). Index 0 = host / legacy fallback player.
const PLAYER_SPAWN_POINTS: Array[Vector3] = [
	Vector3(0.0, 0.3, 42.0),
	Vector3(-3.0, 0.3, 42.0),
	Vector3(3.0, 0.3, 42.0),
	Vector3(-6.0, 0.3, 42.0),
	Vector3(6.0, 0.3, 42.0),
]
const PLAYER_SPAWN_LOOK_AT: Vector3 = Vector3(0.0, 0.0, 0.0)
## Optional Map-team POI file; its "spawn" entry overrides PLAYER_SPAWN_POINTS when present.
const PATH_POI_JSON: String = "res://data/purdue/poi.json"
## Height above OsmCampusLoader.get_ground_height() for snapped spawn points.
const PLAYER_SPAWN_GROUND_CLEARANCE: float = 0.3

signal mounts_done

var _spawn_positions_cache: Array[Vector3] = []

# ==============================================================================
# 2. Canonical 1:1 Spawn, Streaming & Lighting Budget Constants
# ==============================================================================
const DEFAULT_PLAYER_SPAWN_POS: Vector3 = Vector3(0.0, 0.3, 42.0)
const DEFAULT_PLAYER_SPAWN_YAW: float = 0.0
const PLAYER_SAFE_RADIUS_M: float = 75.0
const CHUNK_SAFE_RADIUS_M: float = 80.0
const PANOPTICON_EYE_POS: Vector3 = Vector3(0.0, 50.0, 0.0)
const INTERIOR_ENTER_DIST_M: float = 16.0
const INTERIOR_EXIT_DIST_M: float = 24.0

const _MOON_BASE_VOL_FOG_ENERGY: float = 0.42
const _CITY_RIM_BASE_VOL_FOG_ENERGY: float = 0.10
const _REFLECTION_PROBE_CULL_MASK: int = 0x7FFFF
const _FOUNTAIN_MIN_CLEARANCE_M: float = 14.0

const _FOUNTAIN_BASIN_CENTERS_XZ: Array[Vector2] = [
	Vector2(23.40, -151.36),   # Engineering Fountain
	Vector2(-150.16, 252.41),  # Loeb Fountain
	Vector2(-53.60, 222.67),   # John Purdue Memorial Fountain
	Vector2(264.34, 85.76),    # De Bedout Fountain
	Vector2(-7.79, 23.08),     # Sinninger Pond
]

const _REFLECTION_PROBE_SPECS: Array[Dictionary] = [
	{
		"name": "Probe_BellTowerMemorialVista",
		"pos": Vector3(0.0, 12.0, 20.0),
		"size": Vector3(110.0, 32.0, 110.0),
		"origin_offset": Vector3(0.0, -7.5, 0.0),
	},
	{
		"name": "Probe_EngFountainPurdueMall",
		"pos": Vector3(23.4, 12.0, -151.36),
		"size": Vector3(110.0, 28.0, 110.0),
		"origin_offset": Vector3(0.0, -7.5, 0.0),
	},
	{
		"name": "Probe_WalcCentennialCorridor",
		"pos": Vector3(35.0, 12.0, -45.0),
		"size": Vector3(96.0, 28.0, 120.0),
		"origin_offset": Vector3(0.0, -7.0, 0.0),
	},
	{
		"name": "Probe_PmuStateGrantCorner",
		"pos": Vector3(225.0, 12.0, 240.0),
		"size": Vector3(130.0, 28.0, 120.0),
		"origin_offset": Vector3(0.0, -7.0, 0.0),
	},
]

const _PORTAL_ALIGNMENT_DEFS: Array[Dictionary] = [
	{"building_id": &"bhee", "osm_code": "BHEE", "preferred_normal": Vector3(-1.0, 0.0, 0.0)},
	{"building_id": &"msee_knoy", "osm_code": "KNOY", "preferred_normal": Vector3(-1.0, 0.0, 0.0)},
	{"building_id": &"walc", "osm_code": "WALC", "preferred_normal": Vector3(-1.0, 0.0, 0.0)},
	{"building_id": &"lawson", "osm_code": "LWSN", "preferred_normal": Vector3(1.0, 0.0, 0.0)},
	{"building_id": &"hovde", "osm_code": "HOVD", "preferred_normal": Vector3(0.0, 0.0, 1.0)},
	{"building_id": &"elliott", "osm_code": "ELLT", "preferred_normal": Vector3(1.0, 0.0, 0.0)},
	{"building_id": &"pmu", "osm_code": "PMU", "preferred_normal": Vector3(0.0, 0.0, 1.0)},
	{"building_id": &"bell_tower_anvil", "osm_code": "BELL", "preferred_normal": Vector3(0.0, 0.0, 1.0)},
]

# Verified 1:1 OSM unobstructed road & mall vehicle coordinates (margin >= 3.2m, fountain >= 14.0m)
const _VEHICLE_SPAWN_SPECS: Array[Dictionary] = [
	{
		"spec_id": SchemasScript.VEH_BOILERMAKER_SPECIAL,
		"name": "BoilermakerSpecial_OvalDr",
		"xz": Vector2(-54.93, 158.34),
		"y": 0.55,
		"yaw_rad": -0.7301,
	},
	{
		"spec_id": SchemasScript.VEH_PUPD_INTERCEPTOR,
		"name": "InterceptorEV_StateSt",
		"xz": Vector2(106.10, 360.39),
		"y": 0.50,
		"yaw_rad": 1.5323,
	},
	{
		"spec_id": SchemasScript.VEH_PUPD_INTERCEPTOR,
		"name": "InterceptorEV_NorthwesternAve",
		"xz": Vector2(217.46, -198.74),
		"y": 0.50,
		"yaw_rad": -2.4597,
	},
	{
		"spec_id": SchemasScript.VEH_TURBO_GATOR,
		"name": "TurboGator_HelloWalk",
		"xz": Vector2(5.16, 56.58),
		"y": 0.48,
		"yaw_rad": -2.1588,
	},
	{
		"spec_id": SchemasScript.VEH_TURBO_GATOR,
		"name": "TurboGator_EngineeringMall",
		"xz": Vector2(142.34, -140.77),
		"y": 0.48,
		"yaw_rad": 0.6854,
	},
	{
		"spec_id": SchemasScript.VEH_TURBO_GATOR,
		"name": "TurboGator_StadiumMackey",
		"xz": Vector2(-157.49, -453.42),
		"y": 0.48,
		"yaw_rad": -1.5950,
	},
	{
		"spec_id": SchemasScript.VEH_TURBO_GATOR,
		"name": "TurboGator_GrantPMU",
		"xz": Vector2(315.12, 262.14),
		"y": 0.48,
		"yaw_rad": -3.1317,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "SpinScooter_MemorialVista",
		"xz": Vector2(14.89, 23.03),
		"y": 0.42,
		"yaw_rad": 0.0209,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "SpinScooter_WalcCentennial",
		"xz": Vector2(27.33, 2.46),
		"y": 0.42,
		"yaw_rad": -3.1343,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "SpinScooter_LawsonUniversity",
		"xz": Vector2(-220.83, -38.08),
		"y": 0.42,
		"yaw_rad": -3.1370,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "SpinScooter_HovdeOval",
		"xz": Vector2(-7.87, -63.17),
		"y": 0.42,
		"yaw_rad": 2.1916,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "SpinScooter_GrantKnoy",
		"xz": Vector2(312.12, -42.44),
		"y": 0.42,
		"yaw_rad": -3.1338,
	},
]

# Verified 1:1 OSM walkway/plaza coordinates for all 16 landmark BlueLightCallboxes
const _CALLBOX_SPAWN_SPECS: Array[Dictionary] = [
	{"landmark": "BELL", "xz": Vector2(3.20, 12.05)},
	{"landmark": "WALC", "xz": Vector2(108.41, -20.21)},
	{"landmark": "BHEE", "xz": Vector2(205.86, -180.12)},
	{"landmark": "MSEE", "xz": Vector2(148.64, -194.04)},
	{"landmark": "KNOY", "xz": Vector2(245.42, -4.34)},
	{"landmark": "PMU", "xz": Vector2(264.95, 304.10)},
	{"landmark": "STEW", "xz": Vector2(111.09, 189.89)},
	{"landmark": "HOVD", "xz": Vector2(-8.07, -68.56)},
	{"landmark": "ELLT", "xz": Vector2(-50.38, -33.28)},
	{"landmark": "LWSN", "xz": Vector2(-231.13, -8.75)},
	{"landmark": "ARMS", "xz": Vector2(-81.90, -441.26)},
	{"landmark": "MACK", "xz": Vector2(-178.14, -727.14)},
	{"landmark": "CREC", "xz": Vector2(-708.45, -20.41)},
	{"landmark": "CQS", "xz": Vector2(-329.34, -483.94)},
	{"landmark": "BRCK", "xz": Vector2(-894.85, 571.03)},
	{"landmark": "LOEB", "xz": Vector2(-132.00, 252.40)},
]

# ==============================================================================
# 3. Scene Containers & Runtime State
# ==============================================================================
var _world_env: WorldEnvironment = null
var _moon_light: DirectionalLight3D = null
var _city_rim_light: DirectionalLight3D = null
var _reflection_probes_root: Node3D = null
var _campus_root: Node3D = null
var _vehicles_root: Node3D = null
var _enemies_root: Node3D = null
var _world_systems: Node3D = null
var _interactables_root: Node3D = null
var _callboxes_root: Node3D = null
var _ui_root: Node = null

# BOILER DOWN match containers (ARCHITECTURE.md §3). _enemies_root/_vehicles_root/_world_systems
# above point at Enemies/Vehicles/Systems.
var _players_root: Node3D = null
var _pickups_root: Node3D = null
var _npcs_root: Node3D = null
var _spawn_points_root: Node3D = null

## True once every MATCH_MOUNTS entry has been attempted (see signal mounts_done).
var mounts_complete: bool = false
## Enemies are host-owned: clients never spawn enemies locally (spawn_enemy no-ops, chunk patrols off).
var host_owned_enemies: bool = true
var _mount_results: Dictionary = {}
var _local_player_poll_accum: float = 0.0

var _ground_root: Node3D = null
var _campus_apron_body: StaticBody3D = null
var _chunk_streamer: ChunkStreamer3DScript = null
var _interior_streamer: Node3D = null
var _bell_tower_hero: Node3D = null

var _player: Node3D = null
var _hud: Node = null
var _projectile_manager: Node3D = null
var _weather_controller: Node3D = null
var _atmosphere_fx_script: Script = null
var _atmosphere_fx_root: Node3D = null
var _panopticon_controller: Node3D = null
var _cutscene_director: Node = null
var _waypoint_beacon: Node3D = null

var _portal_alignment_table: Dictionary = {}
var _reflection_probes: Array[ReflectionProbe] = []
var _vehicles: Array[Node3D] = []
var _callboxes: Array[Node3D] = []

var _signal_disconnectors: Array[Callable] = []
var _registered_with_gpm: bool = false
var _apron_exception_active: bool = false
var _chunk_shell_exceptions: Array[Dictionary] = []
var _suppress_chunk_exterior_shells: bool = false
var _probe_rebake_stage: int = 0
var _last_probe_weather_id: StringName = &""
var _last_probe_rain_wetness: float = -1.0


# ==============================================================================
# 4. Lifecycle
# ==============================================================================

func _ready() -> void:
	if not is_in_group(&"main_world"):
		add_to_group(&"main_world")
	if not is_in_group(&"purdue_1to1_world"):
		add_to_group(&"purdue_1to1_world")

	OsmCampusLoaderScript.ensure_loaded()
	_resolve_scene_containers()
	_setup_environment_and_lighting()
	_mount_reflection_probes()
	_initialize_shader_globals()
	_build_portal_alignment_table()
	_mount_base_ground()
	_mount_projectile_manager()
	_mount_world_systems()
	_mount_chunk_streamer()
	_mount_interior_streamer()
	if LEGACY_LOCAL_VEHICLES:
		_mount_vehicles()
	_mount_interactables()
	if LEGACY_HUD and not ResourceLoader.exists(PATH_HUD_MOUNT):
		_mount_hud()
	_mount_cutscene_and_waypoint_systems()
	_wire_event_bus()
	_apply_runtime_shadow_hygiene()
	_enforce_light_budget_recursive(self)
	_run_match_mounts()
	# Net's PlayerSpawner may spawn on this frame or the next; check for the legacy fallback after.
	call_deferred(&"_ensure_fallback_local_player")


func _physics_process(_delta: float) -> void:
	_update_portal_aligned_interiors()


func _process(delta: float) -> void:
	_local_player_poll_accum += delta
	if _local_player_poll_accum >= 0.25 or not is_instance_valid(_player):
		_local_player_poll_accum = 0.0
		_refresh_local_player()
	_step_reflection_probe_rebake()
	_update_portal_aligned_interiors()
	if (
		is_instance_valid(_atmosphere_fx_script)
		and is_instance_valid(_atmosphere_fx_root)
		and _atmosphere_fx_script.has_method(&"set_rain_anchor")
	):
		_atmosphere_fx_script.call(&"set_rain_anchor", _atmosphere_fx_root, _resolve_rain_anchor_pos())


func _exit_tree() -> void:
	_clear_apron_collision_exception()
	_clear_chunk_exterior_shell_exceptions()

	for disconnect_cb: Callable in _signal_disconnectors:
		if disconnect_cb.is_valid():
			disconnect_cb.call()
	_signal_disconnectors.clear()

	if _registered_with_gpm:
		var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
		if is_instance_valid(gpm) and gpm.has_method(&"unregister_world_environment"):
			var cur_we_var: Variant = gpm.get(&"world_environment")
			var cur_we: WorldEnvironment = (
				cur_we_var as WorldEnvironment
				if (is_instance_valid(cur_we_var) and cur_we_var is WorldEnvironment)
				else null
			)
			if cur_we == null or cur_we == _world_env:
				gpm.call(&"unregister_world_environment")
		_registered_with_gpm = false

	if is_instance_valid(_interior_streamer) and _interior_streamer is Node3D:
		if _interior_streamer.has_method(&"unload_all"):
			_interior_streamer.call(&"unload_all")

	if is_instance_valid(_chunk_streamer) and _chunk_streamer is ChunkStreamer3DScript:
		_chunk_streamer.unload_all_chunks(true)

	var other_world_alive: bool = false
	if is_inside_tree():
		var st: SceneTree = get_tree()
		if st != null:
			var worlds: Array[Node] = st.get_nodes_in_group(&"purdue_1to1_world")
			for w: Node in worlds:
				if w != self and is_instance_valid(w) and not w.is_queued_for_deletion():
					other_world_alive = true
					break

	if not other_world_alive:
		OsmGroundAndRoadsBuilderScript.clear_cache()
		OsmCampusLoaderScript.clear_cache()
		_call_static_clear_cache(PATH_OSM_BUILDING_EXTRUDER)
		_call_static_clear_cache(PATH_OSM_STREET_LIFE)
		_call_static_clear_cache(PATH_PURDUE_INTERIOR_BUILDER)

	_probe_rebake_stage = 0
	_last_probe_weather_id = &""
	_last_probe_rain_wetness = -1.0

	_portal_alignment_table.clear()
	_reflection_probes.clear()
	_vehicles.clear()
	_callboxes.clear()
	_mount_results.clear()

	_ground_root = null
	_campus_apron_body = null
	_chunk_streamer = null
	_interior_streamer = null
	_bell_tower_hero = null
	_player = null
	_hud = null
	_projectile_manager = null
	_weather_controller = null
	_atmosphere_fx_script = null
	_atmosphere_fx_root = null
	_panopticon_controller = null
	_cutscene_director = null
	_waypoint_beacon = null
	_world_env = null
	_moon_light = null
	_city_rim_light = null
	_reflection_probes_root = null
	_campus_root = null
	_vehicles_root = null
	_enemies_root = null
	_world_systems = null
	_interactables_root = null
	_callboxes_root = null
	_ui_root = null
	_players_root = null
	_pickups_root = null
	_npcs_root = null
	_spawn_points_root = null


# ==============================================================================
# 5. Scene Container Resolution
# ==============================================================================

func _resolve_scene_containers() -> void:
	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _world_env == null:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	_moon_light = get_node_or_null("MoonLight") as DirectionalLight3D
	if _moon_light == null:
		_moon_light = DirectionalLight3D.new()
		_moon_light.name = "MoonLight"
		add_child(_moon_light)

	_city_rim_light = get_node_or_null("CityHorizonRim") as DirectionalLight3D
	if _city_rim_light == null:
		_city_rim_light = DirectionalLight3D.new()
		_city_rim_light.name = "CityHorizonRim"
		add_child(_city_rim_light)

	_reflection_probes_root = _ensure_node3d(self, "ReflectionProbesRoot")
	_campus_root = _ensure_node3d(self, "CampusRoot")

	# BOILER DOWN networked containers (ARCHITECTURE.md §3): direct children of the world root,
	# identical names on every peer so MultiplayerSpawner paths resolve deterministically.
	_players_root = _ensure_node3d(self, "Players")
	_enemies_root = _ensure_node3d(self, "Enemies")
	_pickups_root = _ensure_node3d(self, "Pickups")
	_vehicles_root = _ensure_node3d(self, "Vehicles")
	_npcs_root = _ensure_node3d(self, "NPCs")
	_world_systems = _ensure_node3d(self, "Systems")
	_ensure_spawn_point_markers()

	_interactables_root = _ensure_node3d(self, "InteractablesRoot")
	_callboxes_root = _ensure_node3d(_interactables_root, "Callboxes")

	_ui_root = get_node_or_null("UIRoot")
	if _ui_root == null:
		_ui_root = Node.new()
		_ui_root.name = "UIRoot"
		add_child(_ui_root)


func _ensure_node3d(parent: Node, node_name: String) -> Node3D:
	var existing: Node3D = parent.get_node_or_null(node_name) as Node3D
	if existing != null:
		return existing
	var created: Node3D = Node3D.new()
	created.name = node_name
	parent.add_child(created)
	return created


func _ensure_spawn_point_markers() -> void:
	_spawn_points_root = _ensure_node3d(self, "SpawnPoints")
	for i: int in range(_get_spawn_positions().size()):
		var marker_name: String = "Spawn%d" % i
		var marker: Marker3D = _spawn_points_root.get_node_or_null(marker_name) as Marker3D
		if marker == null:
			marker = Marker3D.new()
			marker.name = marker_name
			_spawn_points_root.add_child(marker)
		marker.transform = get_player_spawn_transform(i)
		marker.set_meta(&"spawn_index", i)
		if not marker.is_in_group(&"player_spawn"):
			marker.add_to_group(&"player_spawn")


# ==============================================================================
# 6. Environment, Lighting, Reflection Probes & Strict Light Budget Hygiene
# ==============================================================================

func _setup_environment_and_lighting() -> void:
	_moon_light.rotation = Vector3(deg_to_rad(-44.0), deg_to_rad(-30.5), 0.0)
	_moon_light.light_color = Color(0.74, 0.81, 0.94, 1.0)
	_moon_light.light_energy = 1.11
	_moon_light.light_volumetric_fog_energy = _MOON_BASE_VOL_FOG_ENERGY
	_moon_light.shadow_enabled = true
	_moon_light.shadow_bias = 0.06
	_moon_light.shadow_normal_bias = 1.5

	_city_rim_light.rotation = Vector3(deg_to_rad(-12.0), deg_to_rad(148.0), 0.0)
	_city_rim_light.light_color = Color(0.95, 0.78, 0.56, 1.0)
	_city_rim_light.light_energy = 0.24
	_city_rim_light.light_volumetric_fog_energy = _CITY_RIM_BASE_VOL_FOG_ENERGY
	_city_rim_light.light_specular = 0.0
	_city_rim_light.shadow_enabled = false

	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if is_instance_valid(gpm) and gpm.has_method(&"create_default_night_environment"):
		var built_env_var: Variant = gpm.call(&"create_default_night_environment")
		if is_instance_valid(built_env_var) and built_env_var is Environment:
			_world_env.environment = built_env_var as Environment

	if _world_env.environment == null:
		var fallback_env: Environment = Environment.new()
		var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.032, 0.044, 0.068, 1.0)
		sky_mat.sky_horizon_color = Color(0.115, 0.132, 0.162, 1.0)
		sky_mat.ground_bottom_color = Color(0.018, 0.022, 0.036, 1.0)
		sky_mat.ground_horizon_color = Color(0.078, 0.090, 0.112, 1.0)
		sky_mat.sky_energy_multiplier = 1.00
		var sky: Sky = Sky.new()
		sky.sky_material = sky_mat
		fallback_env.background_mode = Environment.BG_SKY
		fallback_env.sky = sky
		fallback_env.tonemap_mode = Environment.TONE_MAPPER_AGX
		fallback_env.adjustment_enabled = true
		fallback_env.adjustment_brightness = 1.00
		fallback_env.adjustment_contrast = 1.03
		fallback_env.adjustment_saturation = 0.94
		_world_env.environment = fallback_env

	if is_instance_valid(gpm) and gpm.has_method(&"register_world_environment"):
		gpm.call(&"register_world_environment", _world_env, _moon_light, true)
		_registered_with_gpm = true

	_apply_directional_vol_fog_for_preset(_resolve_current_preset_int())


func _mount_reflection_probes() -> void:
	if not is_instance_valid(_reflection_probes_root):
		return
	_reflection_probes.clear()
	for spec: Dictionary in _REFLECTION_PROBE_SPECS:
		var probe_name: String = String(spec["name"])
		var probe: ReflectionProbe = _reflection_probes_root.get_node_or_null(probe_name) as ReflectionProbe
		if probe == null:
			probe = ReflectionProbe.new()
			probe.name = probe_name
			_reflection_probes_root.add_child(probe)
		probe.position = spec["pos"] as Vector3
		probe.size = spec["size"] as Vector3
		probe.origin_offset = spec["origin_offset"] as Vector3
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.interior = false
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		probe.enable_shadows = false
		probe.intensity = 0.72
		probe.blend_distance = 6.0
		probe.max_distance = 120.0
		probe.cull_mask = _REFLECTION_PROBE_CULL_MASK
		_reflection_probes.append(probe)


func _schedule_reflection_probe_rebake() -> void:
	if _reflection_probes.is_empty():
		return
	_probe_rebake_stage = 1


func _step_reflection_probe_rebake() -> void:
	if _probe_rebake_stage == 0:
		return
	if _reflection_probes.is_empty():
		_probe_rebake_stage = 0
		return
	if _probe_rebake_stage == 1:
		for probe: ReflectionProbe in _reflection_probes:
			if is_instance_valid(probe):
				probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		_probe_rebake_stage = 2
	else:
		for probe: ReflectionProbe in _reflection_probes:
			if is_instance_valid(probe):
				probe.update_mode = ReflectionProbe.UPDATE_ONCE
		_probe_rebake_stage = 0


func _initialize_shader_globals() -> void:
	_set_shader_global_safe(&"global_rain_wetness", 0.65)
	_set_shader_global_safe(&"global_corruption_pulse", 0.0)
	_set_shader_global_safe(&"global_panopticon_origin", PANOPTICON_EYE_POS)
	_set_shader_global_safe(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))


func _set_shader_global_safe(param_name: StringName, value: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/" + String(param_name)):
		RenderingServer.global_shader_parameter_set(param_name, value)


func _is_panopticon_searchlight(spot: SpotLight3D) -> bool:
	if not is_instance_valid(spot):
		return false
	if String(spot.name) == "PanopticonSpotLight":
		return true
	if is_instance_valid(_panopticon_controller) and _panopticon_controller.is_ancestor_of(spot):
		return true
	var cur: Node = spot.get_parent()
	while cur != null:
		if String(cur.name) == "PanopticonEyeController":
			return true
		cur = cur.get_parent()
	return false


func _enforce_light_budget_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is Light3D:
			var light: Light3D = cur as Light3D
			if light == _moon_light:
				light.shadow_enabled = true
			else:
				light.shadow_enabled = false
				if light is OmniLight3D:
					var omni: OmniLight3D = light as OmniLight3D
					omni.distance_fade_enabled = true
					var fb: float = omni.distance_fade_begin
					omni.distance_fade_begin = minf(fb if fb > 0.0 else 50.0, 50.0)
					var fl: float = omni.distance_fade_length
					omni.distance_fade_length = minf(fl if fl > 0.0 else 20.0, 20.0)
				elif light is SpotLight3D:
					var spot: SpotLight3D = light as SpotLight3D
					if not _is_panopticon_searchlight(spot):
						spot.distance_fade_enabled = true
						var sb: float = spot.distance_fade_begin
						spot.distance_fade_begin = minf(sb if sb > 0.0 else 50.0, 50.0)
						var sl: float = spot.distance_fade_length
						spot.distance_fade_length = minf(sl if sl > 0.0 else 20.0, 20.0)
		for ch: Node in cur.get_children():
			stack.append(ch)


func _apply_runtime_shadow_hygiene() -> void:
	var shadow_off_roots: Array[Node] = [
		_interactables_root,
		_world_systems,
	]
	for root: Node in shadow_off_roots:
		if not is_instance_valid(root):
			continue
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if not is_instance_valid(cur):
				continue
			if cur is GeometryInstance3D:
				(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for ch: Node in cur.get_children():
				stack.append(ch)

	for veh: Node3D in _vehicles:
		if not is_instance_valid(veh):
			continue
		if ("vehicle_spec_id" in veh) and veh.get("vehicle_spec_id") == SchemasScript.VEH_SPIN_SCOOTER:
			var vstack: Array[Node] = [veh]
			while not vstack.is_empty():
				var vcur: Node = vstack.pop_back()
				if not is_instance_valid(vcur):
					continue
				if vcur is GeometryInstance3D:
					(vcur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for vch: Node in vcur.get_children():
					vstack.append(vch)


# ==============================================================================
# 7. Base Ground, Player Spawn, WorldSystems, ChunkStreamer3D & InteriorStreamer3D
# ==============================================================================

func _mount_base_ground() -> void:
	if not is_instance_valid(_campus_root):
		return
	_ground_root = OsmGroundAndRoadsBuilderScript.build_campus_ground_and_roads()
	if is_instance_valid(_ground_root):
		_campus_root.add_child(_ground_root)
		_campus_apron_body = _ground_root.get_node_or_null("CampusApronStaticBody") as StaticBody3D


func _mount_projectile_manager() -> void:
	var pm: Node = _instantiate_script_node(PATH_PROJECTILE_MANAGER, "ProjectileManager", _world_systems)
	if is_instance_valid(pm) and pm is Node3D:
		_projectile_manager = pm as Node3D
		_projectile_manager.position = Vector3.ZERO
		if not _projectile_manager.is_in_group(&"projectile_manager"):
			_projectile_manager.add_to_group(&"projectile_manager")


func get_player_spawn_transform(index: int) -> Transform3D:
	## Public (Net's PlayerSpawner): spawn transform for player slot `index` (wraps around).
	## Basis faces the Bell Tower plaza (character forward = -Z).
	var positions: Array[Vector3] = _get_spawn_positions()
	var count: int = positions.size()
	if count <= 0:
		return Transform3D(Basis.IDENTITY, DEFAULT_PLAYER_SPAWN_POS)
	var slot: int = posmod(index, count)
	var pos: Vector3 = positions[slot]
	var to_target: Vector3 = Vector3(PLAYER_SPAWN_LOOK_AT.x - pos.x, 0.0, PLAYER_SPAWN_LOOK_AT.z - pos.z)
	var yaw: float = DEFAULT_PLAYER_SPAWN_YAW
	if to_target.length_squared() > 1e-6:
		yaw = atan2(-to_target.x, -to_target.z)
	return Transform3D(Basis(Vector3.UP, yaw), pos)


func get_player_spawn_points() -> Array:
	## Public (net_mount): Array of Transform3D, one per co-op slot.
	var out: Array = []
	for i: int in range(_get_spawn_positions().size()):
		out.append(get_player_spawn_transform(i))
	return out


func _get_spawn_positions() -> Array[Vector3]:
	## Cached spawn slots: data/purdue/poi.json "spawn" (Map team, optional) else
	## PLAYER_SPAWN_POINTS; Y snapped to OsmCampusLoader.get_ground_height when available.
	if not _spawn_positions_cache.is_empty():
		return _spawn_positions_cache
	var base: Array[Vector3] = _read_poi_spawn_points()
	if base.is_empty():
		base = PLAYER_SPAWN_POINTS.duplicate()
	var out: Array[Vector3] = []
	for p: Vector3 in base:
		out.append(_snap_spawn_y(p))
	_spawn_positions_cache = out
	return _spawn_positions_cache


func _snap_spawn_y(pos: Vector3) -> Vector3:
	if not _script_declares_method(OsmCampusLoaderScript, &"get_ground_height"):
		return pos
	var loader_script: GDScript = OsmCampusLoaderScript as GDScript
	var h: Variant = loader_script.call(&"get_ground_height", Vector2(pos.x, pos.z))
	if (h is float or h is int) and is_finite(float(h)):
		return Vector3(pos.x, float(h) + PLAYER_SPAWN_GROUND_CLEARANCE, pos.z)
	return pos


## Public terrain queries (map_to_foundation_export_and_spawn §4). Used by Match and Life.
func get_ground_height(xz: Vector2) -> float:
	if not _script_declares_method(OsmCampusLoaderScript, &"get_ground_height"):
		return 0.0
	var loader_script: GDScript = OsmCampusLoaderScript as GDScript
	var h: Variant = loader_script.call(&"get_ground_height", xz)
	if (h is float or h is int) and is_finite(float(h)):
		return float(h)
	return 0.0


## Accepts either get_terrain_height(Vector2(x, z)) (MatchUtil/RestStopGeo) or get_terrain_height(x, z).
func get_terrain_height(xz_or_x: Variant, z: Variant = null) -> float:
	if xz_or_x is Vector2:
		return get_ground_height(xz_or_x as Vector2)
	if xz_or_x is Vector3:
		var v3: Vector3 = xz_or_x as Vector3
		return get_ground_height(Vector2(v3.x, v3.z))
	if (xz_or_x is float or xz_or_x is int) and (z is float or z is int):
		return get_ground_height(Vector2(float(xz_or_x), float(z)))
	return 0.0


func _read_poi_spawn_points() -> Array[Vector3]:
	## Tolerant reader for res://data/purdue/poi.json "spawn": accepts a single point or an
	## array of points; each point may be [x, z], [x, y, z] or {x, (y), z}. A single point is
	## expanded into the PLAYER_SPAWN_POINTS line layout around it.
	var out: Array[Vector3] = []
	if not FileAccess.file_exists(PATH_POI_JSON):
		return out
	var text: String = FileAccess.get_file_as_string(PATH_POI_JSON)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return out
	var raw: Variant = (parsed as Dictionary).get("spawn", null)
	if raw == null:
		return out
	var single: Variant = _poi_point_to_vec3(raw)
	if single is Vector3:
		var anchor: Vector3 = single
		var ref: Vector3 = PLAYER_SPAWN_POINTS[0] if not PLAYER_SPAWN_POINTS.is_empty() else Vector3.ZERO
		for p: Vector3 in PLAYER_SPAWN_POINTS:
			out.append(anchor + (p - ref))
		return out
	if raw is Array:
		for item: Variant in raw:
			var v: Variant = _poi_point_to_vec3(item)
			if v is Vector3:
				out.append(v)
	return out


func _poi_point_to_vec3(item: Variant) -> Variant:
	if item is Dictionary:
		var d: Dictionary = item
		if d.has("x") and d.has("z"):
			return Vector3(float(d["x"]), float(d.get("y", 0.3)), float(d["z"]))
		if d.has("pos"):
			return _poi_point_to_vec3(d["pos"])
		return null
	if item is Array:
		var a: Array = item
		if a.size() == 2 and (a[0] is float or a[0] is int) and (a[1] is float or a[1] is int):
			return Vector3(float(a[0]), 0.3, float(a[1]))
		if a.size() == 3 and (a[0] is float or a[0] is int) and (a[1] is float or a[1] is int) and (a[2] is float or a[2] is int):
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return null


func _has_spawned_player() -> bool:
	if not is_instance_valid(_players_root):
		return false
	for ch: Node in _players_root.get_children():
		if is_instance_valid(ch) and ch.is_in_group(&"player") and not ch.is_queued_for_deletion():
			return true
	return false


func _net_mount_present() -> bool:
	return get_node_or_null("/root/Net") != null and ResourceLoader.exists(MATCH_MOUNTS[0])


func _is_networked_session() -> bool:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		return true
	return false


func _ensure_fallback_local_player() -> void:
	## Legacy single-player fallback. Net's net_mount spawns Players/<peer_id> for every peer
	## (offline peer 1 included); this only fires when nothing spawned a player.
	if not is_inside_tree() or not multiplayer.is_server():
		return
	if _has_spawned_player():
		_refresh_local_player()
		return
	if _net_mount_present():
		# Net owns player spawning (Players/<peer_id> for every peer, offline peer 1 included).
		# Never spawn a legacy player alongside it, even if Net takes many frames.
		return
	_spawn_legacy_local_player()


func _spawn_legacy_local_player() -> Node3D:
	if not is_instance_valid(_players_root):
		return null
	var player_node: Node = _instantiate_packed_scene(PATH_PLAYER)
	if not (is_instance_valid(player_node) and player_node is Node3D):
		if is_instance_valid(player_node):
			player_node.free()
		push_warning("[World] legacy fallback player could not be instantiated: %s" % PATH_PLAYER)
		return null
	var p: Node3D = player_node as Node3D
	var peer_id: int = multiplayer.get_unique_id() if is_inside_tree() else 1
	p.name = str(peer_id)
	if "peer_id" in p:
		p.set("peer_id", peer_id)
	p.transform = get_player_spawn_transform(0)
	_players_root.add_child(p)
	if not p.is_in_group(&"player"):
		p.add_to_group(&"player")
	print("[World] legacy fallback player spawned as Players/%s at %s" % [p.name, str(p.global_position)])
	_bind_local_player(p)
	var bus: Node = get_node_or_null("/root/EventBus")
	if is_instance_valid(bus):
		if bus.has_signal(&"player_spawned"):
			bus.emit_signal(&"player_spawned", peer_id, p)
		if bus.has_signal(&"local_player_ready"):
			bus.emit_signal(&"local_player_ready", p)
	return p


func _find_local_player() -> Node3D:
	if not is_instance_valid(_players_root) or not is_inside_tree():
		return null
	var uid: int = multiplayer.get_unique_id()
	var by_name: Node = _players_root.get_node_or_null(str(uid))
	if is_instance_valid(by_name) and by_name is Node3D and not by_name.is_queued_for_deletion():
		return by_name as Node3D
	var only_candidate: Node3D = null
	var candidates: int = 0
	for ch: Node in _players_root.get_children():
		if not (is_instance_valid(ch) and ch is Node3D and ch.is_in_group(&"player")):
			continue
		if ch.is_queued_for_deletion():
			continue
		if ch.has_method(&"is_local") and bool(ch.call(&"is_local")):
			return ch as Node3D
		if "peer_id" in ch and int(ch.get("peer_id")) == uid:
			return ch as Node3D
		candidates += 1
		only_candidate = ch as Node3D
	if candidates == 1 and not _is_networked_session():
		return only_candidate
	return null


func _refresh_local_player() -> void:
	var found: Node3D = _find_local_player()
	if found != null and found != _player:
		_bind_local_player(found)
	elif found == null and _player != null and not is_instance_valid(_player):
		_player = null


func _on_local_player_ready(node: Node) -> void:
	if is_instance_valid(node) and node is Node3D:
		_bind_local_player(node as Node3D)


func _bind_local_player(p: Node3D) -> void:
	## Hooks the local player into streaming / legacy systems (camera follows via the player scene).
	if not is_instance_valid(p) or p == _player:
		return
	_clear_apron_collision_exception()
	_clear_chunk_exterior_shell_exceptions()
	_player = p
	if is_instance_valid(_chunk_streamer) and _chunk_streamer.has_method(&"set_focus_target"):
		_chunk_streamer.call(&"set_focus_target", _player)
	if is_instance_valid(_interior_streamer) and _interior_streamer.has_method(&"set_follow_target"):
		_interior_streamer.call(&"set_follow_target", _player)
	_bind_panopticon_dependencies()
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"setup"):
		_waypoint_beacon.call(&"setup", self, _player)
	if is_instance_valid(_cutscene_director):
		# Prefer set_player (keeps any HUD the Cinematics/HUD mounts handed it); never auto-plays.
		if _cutscene_director.has_method(&"set_player"):
			_cutscene_director.call(&"set_player", _player)
		elif _cutscene_director.has_method(&"setup"):
			_cutscene_director.call(&"setup", self, _player, _hud)


func _mount_world_systems() -> void:
	# 1. WeatherTimeController
	var weather_node: Node = _instantiate_script_node(PATH_WEATHER_CTRL, "WeatherTimeController", _world_systems)
	if is_instance_valid(weather_node) and weather_node is Node3D:
		_weather_controller = weather_node as Node3D
		if _weather_controller.has_method(&"bind_environment"):
			_weather_controller.call(&"bind_environment", _world_env)
		elif _weather_controller.has_method(&"set_world_environment"):
			_weather_controller.call(&"set_world_environment", _world_env)
		elif "world_environment" in _weather_controller:
			_weather_controller.set("world_environment", _world_env)
		if is_instance_valid(_moon_light) and _weather_controller.has_method(&"bind_directional_light"):
			_weather_controller.call(&"bind_directional_light", _moon_light)

	# 2. AtmosphereFXBuilder (1:1 Purdue rain rig + Engineering Fountain cryo plumes)
	_atmosphere_fx_script = _load_script(PATH_ATMOSPHERE_FX)
	if is_instance_valid(_atmosphere_fx_script):
		if is_instance_valid(_ground_root) and _atmosphere_fx_script.has_method(&"upgrade_fountain_cryo_fog_volume"):
			_atmosphere_fx_script.call(&"upgrade_fountain_cryo_fog_volume", _ground_root)
		if _atmosphere_fx_script.has_method(&"build_atmosphere_fx"):
			var built_atmo: Variant = _atmosphere_fx_script.call(
				&"build_atmosphere_fx",
				_world_systems,
				_resolve_current_preset_int(),
				false
			)
			if is_instance_valid(built_atmo) and built_atmo is Node3D:
				_atmosphere_fx_root = built_atmo as Node3D
				_adapt_atmosphere_fx_for_1to1(_atmosphere_fx_root)
				if _atmosphere_fx_script.has_method(&"set_rain_anchor"):
					_atmosphere_fx_script.call(&"set_rain_anchor", _atmosphere_fx_root, _resolve_rain_anchor_pos())
	if (
		is_instance_valid(_weather_controller)
		and is_instance_valid(_atmosphere_fx_root)
		and _weather_controller.has_method(&"bind_atmosphere_fx")
	):
		_weather_controller.call(&"bind_atmosphere_fx", _atmosphere_fx_root)

	# 3. PanopticonEyeController at 1:1 Bell Tower belfry/eye height (0.0, 50.0, 0.0)
	var eye_script: Script = _load_script(PATH_PANOPTICON_CTRL)
	if is_instance_valid(eye_script) and eye_script.can_instantiate():
		var eye_var: Variant = eye_script.call(&"new")
		if is_instance_valid(eye_var) and eye_var is Node3D:
			_panopticon_controller = eye_var as Node3D
			_panopticon_controller.name = "PanopticonEyeController"
			_panopticon_controller.position = PANOPTICON_EYE_POS
			_world_systems.add_child(_panopticon_controller)
			_bind_panopticon_dependencies()
		elif is_instance_valid(eye_var) and eye_var is Node:
			(eye_var as Node).free()


func _adapt_atmosphere_fx_for_1to1(atmo_root: Node3D) -> void:
	if not is_instance_valid(atmo_root):
		return
	# Remove legacy 800m-coordinate portico/grate/accent rigs so zero legacy lights or meshes clip 1:1 buildings.
	# FountainCryoFX (legacy cyan LN2 plumes) is removed too: re-anchoring it produced mist blobs over the Mall
	# (docs/pve/requests/map_to_foundation_fountain_cryo_fx.md).
	var legacy_children: Array[String] = [
		"FountainCryoFX",
		"LightingRig",
		"SteamTunnelGrateFX",
		"StormDrainSteamFX",
		"PorticoMistHalos",
	]
	for child_name: String in legacy_children:
		var legacy_node: Node = atmo_root.get_node_or_null(child_name)
		if is_instance_valid(legacy_node):
			atmo_root.remove_child(legacy_node)
			legacy_node.free()


func _bind_panopticon_dependencies() -> void:
	if not is_instance_valid(_panopticon_controller):
		return
	if is_instance_valid(_player):
		if _panopticon_controller.has_method(&"set_target_player"):
			_panopticon_controller.call(&"set_target_player", _player)
		elif _panopticon_controller.has_method(&"set_player"):
			_panopticon_controller.call(&"set_player", _player)
		elif "target_player" in _panopticon_controller:
			_panopticon_controller.set("target_player", _player)
	if is_instance_valid(_bell_tower_hero) and _panopticon_controller.has_method(&"bind_bell_tower"):
		_panopticon_controller.call(&"bind_bell_tower", _bell_tower_hero)


func _mount_chunk_streamer() -> void:
	if not is_instance_valid(_campus_root):
		return
	_chunk_streamer = ChunkStreamer3DScript.new()
	_chunk_streamer.name = "ChunkStreamer3D"

	var cb_loaded: Callable = Callable(self, &"_on_chunk_loaded")
	_chunk_streamer.chunk_loaded.connect(cb_loaded)
	var streamer_ref: ChunkStreamer3DScript = _chunk_streamer
	_signal_disconnectors.append(func() -> void:
		if is_instance_valid(streamer_ref) and streamer_ref.chunk_loaded.is_connected(cb_loaded):
			streamer_ref.chunk_loaded.disconnect(cb_loaded)
	)

	var cb_evicted: Callable = Callable(self, &"_on_chunk_evicted")
	_chunk_streamer.chunk_evicted.connect(cb_evicted)
	_signal_disconnectors.append(func() -> void:
		if is_instance_valid(streamer_ref) and streamer_ref.chunk_evicted.is_connected(cb_evicted):
			streamer_ref.chunk_evicted.disconnect(cb_evicted)
	)

	_campus_root.add_child(_chunk_streamer)
	# Enemies are host-owned and replicated via Net (ARCHITECTURE §3). The chunk streamer's
	# legacy patrol spawner instantiates enemies directly (unreplicated), so it is disabled on
	# every peer; enemy population is owned by the Enemies team's enemy_service (enemy_mount).
	var allow_patrols: bool = false
	if "spawn_patrols" in _chunk_streamer:
		_chunk_streamer.set("spawn_patrols", allow_patrols)
	_chunk_streamer.setup(
		_player,
		_enemies_root,
		{
			"spawn_safe_origin": DEFAULT_PLAYER_SPAWN_POS,
			"spawn_safe_radius_m": CHUNK_SAFE_RADIUS_M,
			"enable_patrol_spawning": allow_patrols,
		}
	)
	# Focus follows the local player once Net (or the fallback) spawns it; prime at spawn slot 0.
	var prime_pos: Vector3 = (
		_player.global_position
		if (is_instance_valid(_player) and _player.is_inside_tree())
		else get_player_spawn_transform(0).origin
	)
	_chunk_streamer.prime_at_position(prime_pos, true)


func _on_chunk_loaded(_chunk: Vector2i, chunk_root: Node3D) -> void:
	if not is_instance_valid(chunk_root):
		return
	_enforce_light_budget_recursive(chunk_root)

	var bell_hero: Node = chunk_root.find_child("BellTowerHero", true, false)
	if is_instance_valid(bell_hero) and bell_hero is Node3D:
		_bell_tower_hero = bell_hero as Node3D
		if is_instance_valid(_panopticon_controller) and _panopticon_controller.has_method(&"bind_bell_tower"):
			_panopticon_controller.call(&"bind_bell_tower", _bell_tower_hero)

	if _suppress_chunk_exterior_shells:
		_sync_chunk_exterior_shell_exceptions(true)


func _on_chunk_evicted(_chunk: Vector2i) -> void:
	if _bell_tower_hero != null and not is_instance_valid(_bell_tower_hero):
		_bell_tower_hero = null
	if not _chunk_shell_exceptions.is_empty():
		_sync_chunk_exterior_shell_exceptions(_suppress_chunk_exterior_shells)


# ==============================================================================
# 8. Dynamic InteriorStreamer3D Portal-Aligned Hook (16m Enter / 24m Exit)
# ==============================================================================

func _build_portal_alignment_table() -> void:
	_portal_alignment_table.clear()
	for def_entry: Dictionary in _PORTAL_ALIGNMENT_DEFS:
		var bid: StringName = def_entry["building_id"] as StringName
		var osm_code: String = String(def_entry["osm_code"])
		var pref_norm: Vector3 = def_entry["preferred_normal"] as Vector3
		var chosen_portal: Dictionary = _select_preferred_osm_portal(osm_code, pref_norm)
		if chosen_portal.is_empty():
			continue

		var wp_var: Variant = chosen_portal.get("world_pos", Vector3.ZERO)
		var world_pos: Vector3 = wp_var as Vector3 if (wp_var is Vector3) else Vector3.ZERO
		var wn_var: Variant = chosen_portal.get("outward_normal", Vector3(0.0, 0.0, 1.0))
		var outward_normal: Vector3 = wn_var as Vector3 if (wn_var is Vector3) else Vector3(0.0, 0.0, 1.0)
		var yaw_var: Variant = chosen_portal.get("yaw_rad", atan2(outward_normal.x, outward_normal.z))
		var yaw_rad: float = float(yaw_var) if (yaw_var is float or yaw_var is int) else 0.0

		_portal_alignment_table[bid] = {
			"building_id": bid,
			"osm_code": osm_code,
			"osm_portal": chosen_portal,
			"world_pos": world_pos,
			"outward_normal": outward_normal,
			"yaw_rad": yaw_rad,
		}


func _select_preferred_osm_portal(osm_code: String, preferred_normal: Vector3) -> Dictionary:
	var portals: Array[Dictionary] = OsmCampusLoaderScript.get_flagship_portals(osm_code)
	if portals.is_empty():
		return {}
	var pref_h: Vector3 = Vector3(preferred_normal.x, 0.0, preferred_normal.z)
	if pref_h.length_squared() <= 1e-8:
		pref_h = Vector3(0.0, 0.0, 1.0)
	else:
		pref_h = pref_h.normalized()

	var best_portal: Dictionary = portals[0]
	var best_dot: float = -INF
	for portal: Dictionary in portals:
		var wn_var: Variant = portal.get("outward_normal", Vector3(0.0, 0.0, 1.0))
		var wn: Vector3 = wn_var as Vector3 if (wn_var is Vector3) else Vector3(0.0, 0.0, 1.0)
		var wn_h: Vector3 = Vector3(wn.x, 0.0, wn.z)
		if wn_h.length_squared() <= 1e-8:
			continue
		wn_h = wn_h.normalized()
		var d: float = wn_h.dot(pref_h)
		if d > best_dot:
			best_dot = d
			best_portal = portal
	return best_portal


func _mount_interior_streamer() -> void:
	if not is_instance_valid(_campus_root):
		return
	if not ResourceLoader.exists(PATH_INTERIOR_STREAMER):
		return
	var streamer_scr: Script = _load_script(PATH_INTERIOR_STREAMER)
	if not is_instance_valid(streamer_scr) or not streamer_scr.can_instantiate():
		return

	var inst_var: Variant = streamer_scr.call(&"new")
	if not (is_instance_valid(inst_var) and inst_var is Node3D):
		if is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()
		return

	_interior_streamer = inst_var as Node3D
	_interior_streamer.name = "InteriorStreamer3D"
	if "auto_stream_follow_target" in _interior_streamer:
		_interior_streamer.set("auto_stream_follow_target", false)
	if "auto_mount_tier0_on_ready" in _interior_streamer:
		_interior_streamer.set("auto_mount_tier0_on_ready", false)
	if "streaming_mode" in _interior_streamer:
		_interior_streamer.set("streaming_mode", &"standalone")

	_campus_root.add_child(_interior_streamer)

	if _interior_streamer.has_method(&"bind_world_environment"):
		_interior_streamer.call(&"bind_world_environment", _world_env)
	if _interior_streamer.has_method(&"bind_weather_controller"):
		_interior_streamer.call(&"bind_weather_controller", _weather_controller)
	if _interior_streamer.has_method(&"set_follow_target"):
		_interior_streamer.call(&"set_follow_target", _player)

	if _interior_streamer.has_signal(&"building_tier_changed"):
		var cb_tier: Callable = Callable(self, &"_on_interior_building_tier_changed")
		if not _interior_streamer.is_connected(&"building_tier_changed", cb_tier):
			_interior_streamer.connect(&"building_tier_changed", cb_tier)
			var is_node_ref: Node3D = _interior_streamer
			_signal_disconnectors.append(func() -> void:
				if is_instance_valid(is_node_ref) and is_node_ref.is_connected(&"building_tier_changed", cb_tier):
					is_node_ref.disconnect(&"building_tier_changed", cb_tier)
			)

	_update_portal_aligned_interiors()


static func compute_portal_aligned_transform(
	local_pos: Vector3,
	local_outward_normal: Vector3,
	osm_world_pos: Vector3,
	osm_outward_normal: Vector3,
	floor_y_offset: float = 0.0
) -> Transform3D:
	var ln_h: Vector3 = Vector3(local_outward_normal.x, 0.0, local_outward_normal.z)
	if ln_h.length_squared() <= 1e-8:
		ln_h = Vector3(0.0, 0.0, 1.0)
	else:
		ln_h = ln_h.normalized()

	var wn_h: Vector3 = Vector3(osm_outward_normal.x, 0.0, osm_outward_normal.z)
	if wn_h.length_squared() <= 1e-8:
		wn_h = Vector3(0.0, 0.0, 1.0)
	else:
		wn_h = wn_h.normalized()

	var yaw_local: float = atan2(ln_h.x, ln_h.z)
	var yaw_world: float = atan2(wn_h.x, wn_h.z)
	var delta_yaw: float = wrapf(yaw_world - yaw_local, -PI, PI)
	var rot_basis: Basis = Basis(Vector3.UP, delta_yaw)
	var target_world_pos: Vector3 = osm_world_pos + Vector3(0.0, floor_y_offset, 0.0)
	var root_origin: Vector3 = target_world_pos - (rot_basis * local_pos)
	return Transform3D(rot_basis, root_origin)


func _extract_primary_local_portal(mounted: Node3D) -> Dictionary:
	var fallback_result: Dictionary = {
		"local_pos": Vector3.ZERO,
		"local_normal": Vector3(0.0, 0.0, 1.0),
	}
	if not is_instance_valid(mounted):
		return fallback_result

	if mounted.has_meta(&"portal_specs"):
		var specs_var: Variant = mounted.get_meta(&"portal_specs")
		if specs_var is Array:
			var specs_arr: Array = specs_var as Array
			var chosen_spec: Dictionary = {}
			for item_var: Variant in specs_arr:
				if item_var is Dictionary:
					var d: Dictionary = item_var as Dictionary
					if String(d.get("portal_id", "")) == "Portal_Main":
						chosen_spec = d
						break
			if chosen_spec.is_empty():
				for item_var2: Variant in specs_arr:
					if item_var2 is Dictionary:
						var d2: Dictionary = item_var2 as Dictionary
						var lp_v2: Variant = d2.get("local_pos", Vector3.ZERO)
						var lp2: Vector3 = lp_v2 as Vector3 if (lp_v2 is Vector3) else Vector3.ZERO
						if absf(lp2.y) < 1.0:
							chosen_spec = d2
							break
			if chosen_spec.is_empty() and not specs_arr.is_empty() and (specs_arr[0] is Dictionary):
				chosen_spec = specs_arr[0] as Dictionary

			if not chosen_spec.is_empty():
				var lp_var: Variant = chosen_spec.get("local_pos", Vector3.ZERO)
				var lp: Vector3 = lp_var as Vector3 if (lp_var is Vector3) else Vector3.ZERO
				var ln_var: Variant = chosen_spec.get(
					"local_normal",
					chosen_spec.get("outward_normal", Vector3(0.0, 0.0, 1.0))
				)
				var ln_raw: Vector3 = ln_var as Vector3 if (ln_var is Vector3) else Vector3(0.0, 0.0, 1.0)
				var ln_horiz: Vector3 = Vector3(ln_raw.x, 0.0, ln_raw.z)
				var ln_final: Vector3 = (
					ln_horiz.normalized()
					if ln_horiz.length_squared() > 1e-8
					else Vector3(0.0, 0.0, 1.0)
				)
				return {
					"local_pos": lp,
					"local_normal": ln_final,
				}

	var sockets_root: Node = mounted.get_node_or_null("Sockets")
	if is_instance_valid(sockets_root):
		var marker: Node3D = sockets_root.get_node_or_null("Portal_Main") as Node3D
		if marker == null:
			for ch: Node in sockets_root.get_children():
				if is_instance_valid(ch) and ch is Marker3D:
					marker = ch as Node3D
					break
		if is_instance_valid(marker):
			var out_z: Vector3 = -marker.transform.basis.z
			var out_h: Vector3 = Vector3(out_z.x, 0.0, out_z.z)
			var norm_out: Vector3 = (
				out_h.normalized()
				if out_h.length_squared() > 1e-8
				else Vector3(0.0, 0.0, 1.0)
			)
			return {
				"local_pos": marker.position,
				"local_normal": norm_out,
			}

	return fallback_result


func _align_mounted_interior(building_id: StringName) -> void:
	if not is_instance_valid(_interior_streamer) or not _portal_alignment_table.has(building_id):
		return
	if not _interior_streamer.has_method(&"get_mounted_interior"):
		return
	var mounted_var: Variant = _interior_streamer.call(&"get_mounted_interior", building_id)
	if not (is_instance_valid(mounted_var) and mounted_var is Node3D):
		return

	var mounted: Node3D = mounted_var as Node3D
	var align_info: Dictionary = _portal_alignment_table[building_id] as Dictionary
	var osm_portal: Dictionary = align_info["osm_portal"] as Dictionary
	var osm_world_pos: Vector3 = align_info["world_pos"] as Vector3
	var osm_outward_normal: Vector3 = align_info["outward_normal"] as Vector3

	var local_portal: Dictionary = _extract_primary_local_portal(mounted)
	var local_pos: Vector3 = local_portal["local_pos"] as Vector3
	var local_normal: Vector3 = local_portal["local_normal"] as Vector3

	var aligned_xform: Transform3D = compute_portal_aligned_transform(
		local_pos,
		local_normal,
		osm_world_pos,
		osm_outward_normal,
		0.0
	)
	if mounted.is_inside_tree():
		mounted.global_transform = aligned_xform
	else:
		mounted.transform = aligned_xform

	mounted.set_meta(&"aligned_osm_portal", osm_portal)
	mounted.set_meta(&"aligned_local_portal_pos", local_pos)
	mounted.set_meta(&"aligned_local_portal_normal", local_normal)

	_enforce_light_budget_recursive(mounted)


func _on_interior_building_tier_changed(
	building_id: StringName,
	_old_tier: int,
	new_tier: int
) -> void:
	if new_tier >= 0:
		_align_mounted_interior(building_id)


func update_interior_streaming(observer_pos: Variant = null) -> void:
	_update_portal_aligned_interiors(observer_pos)


func _update_portal_aligned_interiors(explicit_observer_pos: Variant = null) -> void:
	if not (is_instance_valid(_interior_streamer) and _interior_streamer is Node3D):
		_clear_apron_collision_exception()
		_clear_chunk_exterior_shell_exceptions()
		return
	if not _interior_streamer.has_method(&"get_building_tier") or not _interior_streamer.has_method(&"set_building_tier"):
		return

	# Unload all flagship interiors whenever the player is driving a vehicle.
	if _is_player_in_vehicle():
		for key_var: Variant in _portal_alignment_table.keys():
			var bid_veh: StringName = key_var as StringName
			var tier_veh_var: Variant = _interior_streamer.call(&"get_building_tier", bid_veh)
			if (tier_veh_var is int) and int(tier_veh_var) >= 0:
				_interior_streamer.call(&"set_building_tier", bid_veh, -1)
		if _interior_streamer.has_method(&"_apply_indoor_transition"):
			_interior_streamer.call(&"_apply_indoor_transition", &"")
		_clear_apron_collision_exception()
		_clear_chunk_exterior_shell_exceptions()
		return

	var has_obs: bool = false
	var obs_pos: Vector3 = Vector3.ZERO
	if typeof(explicit_observer_pos) == TYPE_VECTOR3:
		var cand_obs: Vector3 = explicit_observer_pos as Vector3
		if cand_obs.is_finite():
			obs_pos = cand_obs
			has_obs = true
	elif is_instance_valid(_player):
		var p_pos: Vector3 = _player.global_position if _player.is_inside_tree() else _player.position
		if p_pos.is_finite():
			obs_pos = p_pos
			has_obs = true

	if not has_obs:
		return

	var active_indoor_bid: StringName = &""
	var inside_basement_interior: bool = false

	for key_var2: Variant in _portal_alignment_table.keys():
		var bid: StringName = key_var2 as StringName
		var entry: Dictionary = _portal_alignment_table[bid] as Dictionary
		var portal_pos: Vector3 = entry["world_pos"] as Vector3
		var dy: float = absf(obs_pos.y - portal_pos.y)
		var dist_m: float = (
			Vector2(obs_pos.x - portal_pos.x, obs_pos.z - portal_pos.z).length()
			if dy <= 6.0
			else obs_pos.distance_to(portal_pos)
		)

		var cur_tier_var: Variant = _interior_streamer.call(&"get_building_tier", bid)
		var cur_tier: int = int(cur_tier_var) if (cur_tier_var is int) else -1

		if cur_tier < 0:
			if dist_m <= INTERIOR_ENTER_DIST_M:
				_interior_streamer.call(&"set_building_tier", bid, 2)
				_align_mounted_interior(bid)
				cur_tier = 2
		else:
			_align_mounted_interior(bid)

		if cur_tier >= 0 and _interior_streamer.has_method(&"get_mounted_interior"):
			var mounted_var: Variant = _interior_streamer.call(&"get_mounted_interior", bid)
			if is_instance_valid(mounted_var) and mounted_var is Node3D:
				var mounted: Node3D = mounted_var as Node3D
				var m_xform: Transform3D = (
					mounted.global_transform
					if mounted.is_inside_tree()
					else mounted.transform
				)
				var local_pt: Vector3 = m_xform.affine_inverse() * obs_pos
				var raw_bounds_var: Variant = (
					mounted.get_meta(&"interior_bounds_local")
					if mounted.has_meta(&"interior_bounds_local")
					else AABB(Vector3(-24.0, -6.0, -24.0), Vector3(48.0, 20.0, 48.0))
				)
				var base_bounds: AABB = (
					(raw_bounds_var as AABB).abs()
					if (raw_bounds_var is AABB)
					else AABB(Vector3(-24.0, -6.0, -24.0), Vector3(48.0, 20.0, 48.0))
				)
				var grown_bounds: AABB = base_bounds.grow(2.0)
				var is_inside_grown: bool = grown_bounds.has_point(local_pt)

				if not is_inside_grown and dist_m > INTERIOR_EXIT_DIST_M:
					_interior_streamer.call(&"set_building_tier", bid, -1)
				else:
					var is_inside_indoor: bool = _is_local_point_inside_mounted_interior(mounted, base_bounds, local_pt)
					if is_inside_indoor and active_indoor_bid == &"":
						active_indoor_bid = bid
					var has_bsmt: bool = (
						bool(mounted.get_meta(&"has_basement"))
						if mounted.has_meta(&"has_basement")
						else false
					)
					var has_subfloor: bool = has_bsmt or (base_bounds.position.y < -0.60)
					if has_subfloor and (is_inside_indoor or (is_inside_grown and obs_pos.y < -0.20)):
						inside_basement_interior = true

	if _interior_streamer.has_method(&"_apply_indoor_transition"):
		_interior_streamer.call(&"_apply_indoor_transition", active_indoor_bid)

	_sync_apron_basement_exception(inside_basement_interior, obs_pos.y)
	_sync_chunk_exterior_shell_exceptions(active_indoor_bid != &"" or inside_basement_interior)


func _is_local_point_inside_mounted_interior(
	mounted: Node3D,
	base_bounds: AABB,
	local_pt: Vector3
) -> bool:
	if not is_instance_valid(mounted) or not local_pt.is_finite():
		return false

	# Check doorway threshold corridor aligned with primary portal so entry/exit handoff is seamless.
	if mounted.has_meta(&"aligned_local_portal_pos") and mounted.has_meta(&"aligned_local_portal_normal"):
		var lp_var: Variant = mounted.get_meta(&"aligned_local_portal_pos")
		var ln_var: Variant = mounted.get_meta(&"aligned_local_portal_normal")
		if lp_var is Vector3 and ln_var is Vector3:
			var lp: Vector3 = lp_var as Vector3
			var ln: Vector3 = ln_var as Vector3
			var n2: Vector2 = Vector2(ln.x, ln.z)
			if n2.length_squared() > 1e-6:
				n2 = n2.normalized()
				var t2: Vector2 = Vector2(-n2.y, n2.x)
				var rel2: Vector2 = Vector2(local_pt.x - lp.x, local_pt.z - lp.z)
				var along_out: float = rel2.dot(n2)
				var along_tan: float = absf(rel2.dot(t2))
				var rel_y: float = local_pt.y - lp.y
				if along_tan <= 1.55 and along_out >= -1.40 and along_out <= 1.25 and rel_y >= -0.45 and rel_y <= 3.40:
					return true

	if mounted.has_meta(&"indoor_volumes_local"):
		var vols_var: Variant = mounted.get_meta(&"indoor_volumes_local")
		if vols_var is Array:
			var vols_arr: Array = vols_var as Array
			var checked_any: bool = false
			for item_var: Variant in vols_arr:
				if item_var is AABB:
					checked_any = true
					if (item_var as AABB).abs().has_point(local_pt):
						return true
			if checked_any:
				return false

	return base_bounds.has_point(local_pt)


func _is_player_in_vehicle() -> bool:
	if is_instance_valid(_player):
		if _player.has_method(&"is_in_vehicle"):
			if bool(_player.call(&"is_in_vehicle")):
				return true
		if "_in_vehicle_seat" in _player and bool(_player.get("_in_vehicle_seat")):
			return true
	# GameState is intentionally NOT consulted (Combat API is the source of truth).
	return false


func _sync_apron_basement_exception(inside_basement_interior: bool, observer_y: float) -> void:
	var player_ok: bool = is_instance_valid(_player) and _player is PhysicsBody3D
	if not player_ok or not is_instance_valid(_campus_apron_body):
		_clear_apron_collision_exception()
		return
	var player_body: PhysicsBody3D = _player as PhysicsBody3D
	var player_y: float = (
		_player.global_position.y
		if _player.is_inside_tree()
		else observer_y
	)
	if inside_basement_interior:
		if not _apron_exception_active:
			player_body.add_collision_exception_with(_campus_apron_body)
			_apron_exception_active = true
	elif _apron_exception_active and player_y >= -0.15:
		player_body.remove_collision_exception_with(_campus_apron_body)
		_apron_exception_active = false


func _clear_apron_collision_exception() -> void:
	if _apron_exception_active:
		var player_valid: bool = is_instance_valid(_player) and _player is PhysicsBody3D
		if player_valid and is_instance_valid(_campus_apron_body):
			(_player as PhysicsBody3D).remove_collision_exception_with(_campus_apron_body)
		_apron_exception_active = false


func _sync_chunk_exterior_shell_exceptions(should_suppress: bool) -> void:
	_suppress_chunk_exterior_shells = should_suppress
	if not should_suppress:
		if not _chunk_shell_exceptions.is_empty():
			_clear_chunk_exterior_shell_exceptions()
		return

	var player_ok: bool = is_instance_valid(_player) and _player is PhysicsBody3D
	if not player_ok or not is_instance_valid(_chunk_streamer):
		if not _chunk_shell_exceptions.is_empty():
			_clear_chunk_exterior_shell_exceptions()
		return

	var player_body: PhysicsBody3D = _player as PhysicsBody3D
	var desired_bodies: Array[PhysicsBody3D] = []
	var loaded_chunks: Array[Vector2i] = _chunk_streamer.get_loaded_chunks()
	for chunk_key: Vector2i in loaded_chunks:
		var chunk_node: Node3D = _chunk_streamer.get_chunk_node(chunk_key)
		if not is_instance_valid(chunk_node):
			continue
		var bldg_body: Node = chunk_node.get_node_or_null("ChunkBuildings/BuildingsStaticBody")
		if not (is_instance_valid(bldg_body) and bldg_body is PhysicsBody3D):
			bldg_body = chunk_node.find_child("BuildingsStaticBody", true, false)
		if is_instance_valid(bldg_body) and bldg_body is PhysicsBody3D:
			desired_bodies.append(bldg_body as PhysicsBody3D)

	var remaining: Array[Dictionary] = []
	for ex: Dictionary in _chunk_shell_exceptions:
		var a_ref: WeakRef = ex.get("actor_ref", null) as WeakRef
		var b_ref: WeakRef = ex.get("body_ref", null) as WeakRef
		var a_var: Variant = a_ref.get_ref() if a_ref != null else null
		var b_var: Variant = b_ref.get_ref() if b_ref != null else null
		var keep: bool = (
			is_instance_valid(a_var)
			and a_var == player_body
			and is_instance_valid(b_var)
			and b_var is PhysicsBody3D
			and desired_bodies.has(b_var as PhysicsBody3D)
		)
		if keep:
			remaining.append(ex)
		else:
			_remove_single_shell_exception(ex)
	_chunk_shell_exceptions = remaining

	for target_body: PhysicsBody3D in desired_bodies:
		if not is_instance_valid(target_body) or target_body == player_body:
			continue
		var already_added: bool = false
		for ex2: Dictionary in _chunk_shell_exceptions:
			var b_ref2: WeakRef = ex2.get("body_ref", null) as WeakRef
			if b_ref2 != null and b_ref2.get_ref() == target_body:
				already_added = true
				break
		if not already_added:
			player_body.add_collision_exception_with(target_body)
			_chunk_shell_exceptions.append({
				"actor_ref": weakref(player_body),
				"body_ref": weakref(target_body),
				"actor_rid": player_body.get_rid(),
				"body_rid": target_body.get_rid(),
			})


func _remove_single_shell_exception(ex: Dictionary) -> void:
	var a_ref: WeakRef = ex.get("actor_ref", null) as WeakRef
	var b_ref: WeakRef = ex.get("body_ref", null) as WeakRef
	var a_var: Variant = a_ref.get_ref() if a_ref != null else null
	var b_var: Variant = b_ref.get_ref() if b_ref != null else null
	var a_ok: bool = is_instance_valid(a_var) and a_var is PhysicsBody3D
	var b_ok: bool = is_instance_valid(b_var) and b_var is Node
	if a_ok and b_ok:
		(a_var as PhysicsBody3D).remove_collision_exception_with(b_var as Node)
		return
	var a_rid: RID = ex.get("actor_rid", RID()) as RID
	var b_rid: RID = ex.get("body_rid", RID()) as RID
	if a_rid.is_valid() and b_rid.is_valid():
		PhysicsServer3D.body_remove_collision_exception(a_rid, b_rid)


func _clear_chunk_exterior_shell_exceptions() -> void:
	_suppress_chunk_exterior_shells = false
	for ex: Dictionary in _chunk_shell_exceptions:
		_remove_single_shell_exception(ex)
	_chunk_shell_exceptions.clear()


# ==============================================================================
# 9. Legacy Local Vehicles (LEGACY_LOCAL_VEHICLES, off) & 16 BlueLight Callboxes
# ==============================================================================

func _is_clear_of_fountains(xz: Vector2, min_clearance_m: float = _FOUNTAIN_MIN_CLEARANCE_M) -> bool:
	for center_xz: Vector2 in _FOUNTAIN_BASIN_CENTERS_XZ:
		if xz.distance_to(center_xz) < min_clearance_m:
			return false
	return true


func _resolve_safe_outdoor_xz(
	preferred_xz: Vector2,
	min_bldg_margin: float,
	require_off_road: bool = false
) -> Vector2:
	if (
		not OsmCampusLoaderScript.is_point_inside_any_building(preferred_xz, min_bldg_margin)
		and _is_clear_of_fountains(preferred_xz, _FOUNTAIN_MIN_CLEARANCE_M)
		and (not require_off_road or not OsmCampusLoaderScript.is_point_on_any_road(preferred_xz, 0.5))
	):
		return preferred_xz

	for ring_idx: int in range(1, 15):
		var radius: float = float(ring_idx) * 2.0
		for ang_idx: int in range(16):
			var theta: float = TAU * float(ang_idx) / 16.0
			var cand: Vector2 = preferred_xz + Vector2(cos(theta), sin(theta)) * radius
			if OsmCampusLoaderScript.is_point_inside_any_building(cand, min_bldg_margin):
				continue
			if not _is_clear_of_fountains(cand, _FOUNTAIN_MIN_CLEARANCE_M):
				continue
			if require_off_road and OsmCampusLoaderScript.is_point_on_any_road(cand, 0.5):
				continue
			return cand

	return preferred_xz


func _resolve_portal_npc_placement(
	osm_code: String,
	portal_index: int,
	standoff_m: float,
	lateral_m: float,
	fallback_xz: Vector2,
	fallback_yaw_rad: float
) -> Dictionary:
	var portal: Dictionary = {}
	var portals: Array[Dictionary] = OsmCampusLoaderScript.get_flagship_portals(osm_code)
	if portal_index >= 0 and portal_index < portals.size():
		portal = portals[portal_index]
	else:
		for key_var: Variant in _portal_alignment_table.keys():
			var entry: Dictionary = _portal_alignment_table[key_var] as Dictionary
			if String(entry.get("osm_code", "")) == osm_code:
				portal = entry["osm_portal"] as Dictionary
				break
		if portal.is_empty() and not portals.is_empty():
			portal = portals[0]

	if portal.is_empty():
		var safe_fb: Vector2 = _resolve_safe_outdoor_xz(fallback_xz, 2.5, true)
		return {"xz": safe_fb, "yaw_rad": fallback_yaw_rad}

	var wp_var: Variant = portal.get("world_pos", Vector3.ZERO)
	var wp: Vector3 = wp_var as Vector3 if (wp_var is Vector3) else Vector3.ZERO
	var wn_var: Variant = portal.get("outward_normal", Vector3(0.0, 0.0, 1.0))
	var wn: Vector3 = wn_var as Vector3 if (wn_var is Vector3) else Vector3(0.0, 0.0, 1.0)
	var n2: Vector2 = Vector2(wn.x, wn.z)
	if n2.length_squared() <= 1e-8:
		n2 = Vector2(0.0, 1.0)
	else:
		n2 = n2.normalized()
	var r2: Vector2 = Vector2(-n2.y, n2.x)
	var p2: Vector2 = Vector2(wp.x, wp.z)

	var preferred: Vector2 = p2 + n2 * standoff_m + r2 * lateral_m
	var resolved_xz: Vector2 = _resolve_safe_outdoor_xz(preferred, 2.5, true)
	# Character forward in Godot is -Z: atan2(-dir.x, -dir.z) faces outward along n2.
	var yaw_rad: float = atan2(-n2.x, -n2.y)
	return {"xz": resolved_xz, "yaw_rad": yaw_rad}


func _mount_vehicles() -> void:
	if not is_instance_valid(_vehicles_root):
		return
	_vehicles.clear()
	for spec: Dictionary in _VEHICLE_SPAWN_SPECS:
		var spec_id: StringName = spec["spec_id"] as StringName
		var scene_path: String = String(SchemasScript.VEHICLE_SCENE_PATHS.get(spec_id, ""))
		if scene_path.is_empty():
			continue
		var veh_node: Node = _instantiate_packed_scene(scene_path)
		if not (is_instance_valid(veh_node) and veh_node is Node3D):
			if is_instance_valid(veh_node):
				veh_node.free()
			continue
		var veh: Node3D = veh_node as Node3D
		var safe_xz: Vector2 = _resolve_safe_outdoor_xz(spec["xz"] as Vector2, 3.2, false)
		var spawn_y: float = float(spec["y"])
		var yaw_rad: float = float(spec["yaw_rad"])
		veh.name = String(spec["name"])
		veh.position = Vector3(safe_xz.x, spawn_y, safe_xz.y)
		veh.rotation = Vector3(0.0, yaw_rad, 0.0)
		if "vehicle_spec_id" in veh:
			veh.set("vehicle_spec_id", spec_id)
		_vehicles_root.add_child(veh)
		_vehicles.append(veh)


func _mount_interactables() -> void:
	# Blue-Light callboxes stay (Rest Stops team repurposes them for paid respawns).
	_mount_callboxes()


func _mount_callboxes() -> void:
	if not is_instance_valid(_callboxes_root):
		return
	if not ResourceLoader.exists(PATH_CALLBOX):
		return
	var res: Resource = ResourceLoader.load(PATH_CALLBOX)
	if not (is_instance_valid(res) and res is PackedScene):
		return
	var scene: PackedScene = res as PackedScene

	_callboxes.clear()
	for i: int in range(_CALLBOX_SPAWN_SPECS.size()):
		var cspec: Dictionary = _CALLBOX_SPAWN_SPECS[i]
		var inst: Node = scene.instantiate()
		if not (is_instance_valid(inst) and inst is Node3D):
			if is_instance_valid(inst):
				inst.free()
			continue
		var cb: Node3D = inst as Node3D
		var safe_xz: Vector2 = _resolve_safe_outdoor_xz(cspec["xz"] as Vector2, 2.5, true)
		var cb_id: StringName = StringName("CALLBOX_%02d" % i)
		cb.name = "BlueLightCallbox_%02d" % i
		cb.position = Vector3(safe_xz.x, 0.024, safe_xz.y)
		if "callbox_id" in cb:
			cb.set("callbox_id", cb_id)
		_callboxes_root.add_child(cb)
		if not cb.is_in_group(&"callboxes"):
			cb.add_to_group(&"callboxes")
		if not cb.is_in_group(&"interactable"):
			cb.add_to_group(&"interactable")
		_callboxes.append(cb)


# ==============================================================================
# 10. UI, CutsceneDirector, WaypointBeacon3D, EventBus & Autoload Registration
# ==============================================================================

func _mount_hud() -> void:
	if not is_instance_valid(_ui_root):
		return
	var hud_node: Node = _instantiate_packed_scene(PATH_HUD)
	if not is_instance_valid(hud_node):
		return
	hud_node.name = "HUD"
	_ui_root.add_child(hud_node)
	_hud = hud_node


func _mount_cutscene_and_waypoint_systems() -> void:
	var cd_node: Node = _instantiate_script_node(PATH_CUTSCENE_DIRECTOR, "CutsceneDirector", self)
	if is_instance_valid(cd_node):
		_cutscene_director = cd_node
		if _cutscene_director.has_method(&"setup"):
			_cutscene_director.call(&"setup", self, _player, _hud)
		if _cutscene_director.has_signal(&"cutscene_started"):
			var cb_cs_start: Callable = Callable(self, &"_on_cutscene_started")
			if not _cutscene_director.is_connected(&"cutscene_started", cb_cs_start):
				_cutscene_director.connect(&"cutscene_started", cb_cs_start)
				_signal_disconnectors.append(func() -> void:
					if is_instance_valid(cd_node) and cd_node.is_connected(&"cutscene_started", cb_cs_start):
						cd_node.disconnect(&"cutscene_started", cb_cs_start)
				)
		if _cutscene_director.has_signal(&"cutscene_finished"):
			var cb_cs_end: Callable = Callable(self, &"_on_cutscene_finished")
			if not _cutscene_director.is_connected(&"cutscene_finished", cb_cs_end):
				_cutscene_director.connect(&"cutscene_finished", cb_cs_end)
				_signal_disconnectors.append(func() -> void:
					if is_instance_valid(cd_node) and cd_node.is_connected(&"cutscene_finished", cb_cs_end):
						cd_node.disconnect(&"cutscene_finished", cb_cs_end)
				)

	var wb_node: Node = _instantiate_script_node(PATH_WAYPOINT_BEACON, "WaypointBeacon3D", self)
	if is_instance_valid(wb_node) and wb_node is Node3D:
		_waypoint_beacon = wb_node as Node3D
		if _waypoint_beacon.has_method(&"setup"):
			_waypoint_beacon.call(&"setup", self, _player)


func _on_cutscene_started(_cutscene_id: StringName) -> void:
	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", true)
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"set_suppressed"):
		_waypoint_beacon.call(&"set_suppressed", true)


func _on_cutscene_finished(_cutscene_id: StringName, _was_skipped: bool) -> void:
	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", false)
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"set_suppressed"):
		_waypoint_beacon.call(&"set_suppressed", false)


func _wire_event_bus() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if not is_instance_valid(bus):
		return
	_connect_bus_signal(bus, &"weather_state_changed", Callable(self, &"_on_weather_state_changed"))
	_connect_bus_signal(bus, &"graphics_preset_changed", Callable(self, &"_on_graphics_preset_changed"))
	_connect_bus_signal(bus, &"local_player_ready", Callable(self, &"_on_local_player_ready"))


func _connect_bus_signal(bus: Node, sig: StringName, cb: Callable) -> void:
	if not bus.has_signal(sig) or bus.is_connected(sig, cb):
		return
	bus.connect(sig, cb)
	_signal_disconnectors.append(func() -> void:
		if is_instance_valid(bus) and bus.is_connected(sig, cb):
			bus.disconnect(sig, cb)
	)


# ==============================================================================
# 10b. MATCH_MOUNTS loader (ARCHITECTURE.md §8)
# ==============================================================================

func _run_match_mounts() -> void:
	## Loads each MATCH_MOUNTS script (if present) and calls its static mount(world).
	## Runs on host and clients. A broken/missing mount is logged and skipped; the rest still run.
	mounts_complete = false
	_mount_results.clear()
	for path: String in MATCH_MOUNTS:
		_mount_results[path] = _run_single_mount(path)
	mounts_complete = true
	mounts_done.emit()


func _run_single_mount(path: String) -> StringName:
	if not ResourceLoader.exists(path):
		print("[World] mount missing %s" % path)
		return &"missing"
	var res: Resource = ResourceLoader.load(path)
	var scr: Script = res as Script if (is_instance_valid(res) and res is Script) else null
	if scr == null:
		push_warning("[World] mount failed to load %s" % path)
		print("[World] mount FAILED (load) %s" % path)
		return &"load_failed"
	if not _script_declares_method(scr, &"mount"):
		push_warning("[World] mount script has no static mount(world): %s" % path)
		print("[World] mount FAILED (no mount method) %s" % path)
		return &"no_method"
	# GDScript has no try/catch: a runtime error inside mount() aborts only that call and
	# returns here, so the remaining mounts still run.
	scr.call(&"mount", self)
	print("[World] mounted %s" % path)
	return &"ok"


func _script_declares_method(scr: Script, method_name: StringName) -> bool:
	if not is_instance_valid(scr):
		return false
	if scr.has_method(method_name):
		return true
	for m_info: Dictionary in scr.get_script_method_list():
		if StringName(String(m_info.get("name", ""))) == method_name:
			return true
	return false


func get_mount_results() -> Dictionary:
	## path -> &"ok" | &"missing" | &"load_failed" | &"no_method"
	return _mount_results.duplicate()


func _on_weather_state_changed(weather_id: StringName, rain_wetness: float) -> void:
	var clamped_wet: float = _last_probe_rain_wetness
	if is_finite(rain_wetness):
		clamped_wet = clampf(rain_wetness, 0.0, 1.0)
		_set_shader_global_safe(&"global_rain_wetness", clamped_wet)
	if weather_id != _last_probe_weather_id or absf(clamped_wet - _last_probe_rain_wetness) >= 0.15:
		_last_probe_weather_id = weather_id
		_last_probe_rain_wetness = clamped_wet
		_schedule_reflection_probe_rebake()


func _on_graphics_preset_changed(preset_name: StringName) -> void:
	var preset_int: int = _preset_name_to_int(preset_name)
	_apply_directional_vol_fog_for_preset(preset_int)
	if (
		is_instance_valid(_atmosphere_fx_script)
		and is_instance_valid(_atmosphere_fx_root)
		and _atmosphere_fx_script.has_method(&"apply_graphics_preset")
	):
		_atmosphere_fx_script.call(&"apply_graphics_preset", _atmosphere_fx_root, preset_int)
	if is_instance_valid(_weather_controller) and _weather_controller.has_method(&"sync_external_rain_rig"):
		_weather_controller.call(&"sync_external_rain_rig")
	_schedule_reflection_probe_rebake()


# ==============================================================================
# 11. Public Duck-Typed World API & Spatial Predicates
# ==============================================================================

func get_player() -> Node3D:
	return _player if is_instance_valid(_player) else null


func get_hud() -> Node:
	return _hud if is_instance_valid(_hud) else null


func get_chunk_streamer() -> ChunkStreamer3DScript:
	return _chunk_streamer if is_instance_valid(_chunk_streamer) else null


func get_interior_streamer() -> Node3D:
	return _interior_streamer if is_instance_valid(_interior_streamer) else null


func get_ground_root() -> Node3D:
	return _ground_root if is_instance_valid(_ground_root) else null


func get_portal_alignment_table() -> Dictionary:
	return _portal_alignment_table.duplicate(false)


func is_apron_basement_exception_active() -> bool:
	return _apron_exception_active


func get_campus_apron_body() -> StaticBody3D:
	return _campus_apron_body if is_instance_valid(_campus_apron_body) else null


func get_outpost_specs() -> Array[Dictionary]:
	var pop_scr: Script = _load_script(PATH_OSM_STREET_LIFE)
	if is_instance_valid(pop_scr) and pop_scr.has_method(&"get_outpost_specs"):
		var raw_specs: Variant = pop_scr.call(&"get_outpost_specs")
		if raw_specs is Array:
			var typed_specs: Array[Dictionary] = []
			for item_var: Variant in (raw_specs as Array):
				if item_var is Dictionary:
					typed_specs.append((item_var as Dictionary).duplicate(true))
			return typed_specs
	var empty_specs: Array[Dictionary] = []
	return empty_specs


func get_vehicles() -> Array[Node3D]:
	return _filter_valid_nodes(_vehicles)


func get_callboxes() -> Array[Node3D]:
	return _filter_valid_nodes(_callboxes)


## Story NPCs were removed in the PvE pivot; kept as empty shims for old callers.
func get_mentor_npcs() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func get_story_allies() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func get_players_root() -> Node3D:
	return _players_root if is_instance_valid(_players_root) else null


func get_enemies_root() -> Node3D:
	return _enemies_root if is_instance_valid(_enemies_root) else null


func get_pickups_root() -> Node3D:
	return _pickups_root if is_instance_valid(_pickups_root) else null


func get_vehicles_root() -> Node3D:
	return _vehicles_root if is_instance_valid(_vehicles_root) else null


func get_npcs_root() -> Node3D:
	return _npcs_root if is_instance_valid(_npcs_root) else null


func get_systems_root() -> Node3D:
	return _world_systems if is_instance_valid(_world_systems) else null


func get_spawn_points_root() -> Node3D:
	return _spawn_points_root if is_instance_valid(_spawn_points_root) else null


func get_world_environment() -> WorldEnvironment:
	return _world_env if is_instance_valid(_world_env) else null


func get_directional_light() -> DirectionalLight3D:
	return _moon_light if is_instance_valid(_moon_light) else null


func get_weather_controller() -> Node3D:
	return _weather_controller if is_instance_valid(_weather_controller) else null


func get_atmosphere_fx_root() -> Node3D:
	return _atmosphere_fx_root if is_instance_valid(_atmosphere_fx_root) else null


func get_reflection_probes() -> Array[ReflectionProbe]:
	var out: Array[ReflectionProbe] = []
	for probe: ReflectionProbe in _reflection_probes:
		if is_instance_valid(probe):
			out.append(probe)
	return out


func get_panopticon_controller() -> Node3D:
	return _panopticon_controller if is_instance_valid(_panopticon_controller) else null


func get_projectile_manager() -> Node3D:
	return _projectile_manager if is_instance_valid(_projectile_manager) else null


func get_cutscene_director() -> Node:
	return _cutscene_director if is_instance_valid(_cutscene_director) else null


func get_waypoint_beacon() -> Node3D:
	return _waypoint_beacon if is_instance_valid(_waypoint_beacon) else null


func get_garage() -> Node3D:
	return null


func get_tunnel_hatches() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func get_mission_coronas() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func get_audio_logs() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func get_terminals() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func get_couplers() -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	return empty_list


func spawn_enemy(enemy_id: StringName, world_pos: Vector3, opts: Dictionary = {}) -> Node3D:
	## Host-only. Routes through the Enemies team's enemy_service (group "enemy_service"),
	## which spawns via Net.spawn_entity so clients replicate it. No direct instantiate path.
	if not world_pos.is_finite() or not is_inside_tree():
		return null
	if not multiplayer.is_server():
		return null  # Enemies are host-authoritative; clients receive them via Net's EnemySpawner.
	var svc: Node = get_tree().get_first_node_in_group(&"enemy_service")
	if not is_instance_valid(svc) or not svc.has_method(&"spawn_enemy"):
		push_warning("[World] spawn_enemy(%s): no enemy_service; enemy not spawned" % enemy_id)
		return null
	var res: Variant = svc.call(&"spawn_enemy", enemy_id, world_pos, opts)
	return res as Node3D if res is Node3D else null


func is_in_cryo_fog(world_pos: Vector3) -> bool:
	return OsmGroundAndRoadsBuilderScript.is_in_cryo_fog(world_pos)


func is_in_steam_tunnels(world_pos: Vector3) -> bool:
	return world_pos.is_finite() and world_pos.y < -3.0


func is_in_memorial_mall_grass(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if world_pos.y < -2.0 or world_pos.y > 3.5:
		return false
	var xz: Vector2 = Vector2(world_pos.x, world_pos.z)
	if OsmCampusLoaderScript.is_point_on_any_road(xz, 0.5):
		return false
	var mm_plaza: Dictionary = OsmCampusLoaderScript.get_plaza_by_name("memorial mall")
	if not mm_plaza.is_empty():
		var aabb_var: Variant = mm_plaza.get("aabb_xz", Rect2())
		if aabb_var is Rect2 and not (aabb_var as Rect2).has_point(xz):
			return false
		var outer_var: Variant = mm_plaza.get("outer_ring", PackedVector2Array())
		var holes_var: Variant = mm_plaza.get("hole_rings", [])
		if outer_var is PackedVector2Array:
			var holes_arr: Array = holes_var as Array if (holes_var is Array) else []
			if not OsmCampusLoaderScript.is_point_inside_polygon_xz(xz, outer_var as PackedVector2Array, holes_arr):
				return false
			# Exclude paved desire-path walkways crossing Memorial Mall lawn
			var c_data: Dictionary = OsmCampusLoaderScript.get_chunk_data(OsmCampusLoaderScript.world_to_chunk(xz))
			var ww_var: Variant = c_data.get("walkways", [])
			if ww_var is Array:
				for ww_item: Variant in (ww_var as Array):
					if ww_item is Dictionary:
						var ww_dict: Dictionary = ww_item as Dictionary
						var pts_var: Variant = ww_dict.get("points", PackedVector2Array())
						var w_var: Variant = ww_dict.get("width_m", 2.4)
						var half_w: float = 0.5 * (float(w_var) if (w_var is float or w_var is int) else 2.4) + 0.35
						if pts_var is PackedVector2Array:
							var pts: PackedVector2Array = pts_var as PackedVector2Array
							for pi: int in range(pts.size() - 1):
								var seg_pt: Vector2 = Geometry2D.get_closest_point_to_segment(xz, pts[pi], pts[pi + 1])
								if xz.distance_squared_to(seg_pt) <= half_w * half_w:
									return false
			return true

	return (
		world_pos.x >= -60.0
		and world_pos.x <= 16.0
		and world_pos.z >= 154.0
		and world_pos.z <= 338.0
	)


# ==============================================================================
# 12. Internal Dynamic Load, Preset & Anchor Helpers
# ==============================================================================

func _resolve_rain_anchor_pos() -> Vector3:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera3D = vp.get_camera_3d()
			if is_instance_valid(cam) and cam.is_inside_tree() and cam.global_position.is_finite():
				return cam.global_position

	if is_instance_valid(_player) and _player.is_inside_tree():
		if "_in_vehicle_seat" in _player and bool(_player.get("_in_vehicle_seat")):
			var active_veh: Variant = _player.get("_active_vehicle")
			if is_instance_valid(active_veh) and active_veh is Node3D:
				var veh_node: Node3D = active_veh as Node3D
				if veh_node.is_inside_tree() and veh_node.global_position.is_finite():
					return veh_node.global_position
		if _player.global_position.is_finite():
			return _player.global_position

	return DEFAULT_PLAYER_SPAWN_POS


func _preset_name_to_int(preset_name: StringName) -> int:
	if preset_name == SchemasScript.PRESET_HIGH:
		return 1
	if preset_name == SchemasScript.PRESET_LAPTOP:
		return 2
	return 0


func _resolve_current_preset_int() -> int:
	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if is_instance_valid(gpm):
		if "current_preset_name" in gpm:
			var pname_var: Variant = gpm.get("current_preset_name")
			if pname_var is StringName and (pname_var as StringName) != &"":
				return _preset_name_to_int(pname_var as StringName)
		if "current_preset" in gpm:
			var p_var: Variant = gpm.get("current_preset")
			if p_var is int:
				var pv: int = int(p_var)
				if pv >= 0 and pv <= 2:
					return pv
	var gs: Node = get_node_or_null("/root/GameState")
	if is_instance_valid(gs) and ("graphics_preset" in gs):
		var gs_preset: Variant = gs.get("graphics_preset")
		if gs_preset is StringName and (gs_preset as StringName) != &"":
			return _preset_name_to_int(gs_preset as StringName)
	return 0


func _apply_directional_vol_fog_for_preset(preset_int: int) -> void:
	var vol_scale: float = 1.0
	if preset_int == 1:
		vol_scale = 0.78
	elif preset_int == 2:
		vol_scale = 0.0
	if is_instance_valid(_moon_light):
		_moon_light.light_volumetric_fog_energy = _MOON_BASE_VOL_FOG_ENERGY * vol_scale
	if is_instance_valid(_city_rim_light):
		_city_rim_light.light_volumetric_fog_energy = _CITY_RIM_BASE_VOL_FOG_ENERGY * vol_scale


func _is_visual_capture_harness_active() -> bool:
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var root_node: Node = get_tree().root
		if root_node.find_child("VisualCaptureHarness", true, false) != null:
			return true
		var cur_p: Node = get_parent()
		while cur_p != null:
			if String(cur_p.name).contains("VisualCaptureHarness"):
				return true
			var scr_var: Variant = cur_p.get_script()
			if is_instance_valid(scr_var) and scr_var is Script:
				if (scr_var as Script).resource_path.ends_with("VisualCaptureHarness.gd"):
					return true
			cur_p = cur_p.get_parent()

	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for raw_arg: String in args:
		var low: String = raw_arg.strip_edges().to_lower()
		if low.contains("visualcaptureharness") or low.begins_with("--output-dir"):
			return true
	return false


func _load_script(path: String) -> Script:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if is_instance_valid(res) and res is Script:
		return res as Script
	return null


func _instantiate_packed_scene(path: String) -> Node:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (is_instance_valid(res) and res is PackedScene):
		return null
	return (res as PackedScene).instantiate()


func _instantiate_script_node(path: String, node_name: String, parent: Node) -> Node:
	if not is_instance_valid(parent):
		return null
	var scr: Script = _load_script(path)
	if not is_instance_valid(scr) or not scr.can_instantiate():
		return null
	var inst: Variant = scr.call(&"new")
	if is_instance_valid(inst) and inst is Node:
		var node: Node = inst as Node
		node.name = node_name
		parent.add_child(node)
		return node
	return null


func _call_static_clear_cache(path: String) -> void:
	var scr: Script = _load_script(path)
	if not is_instance_valid(scr):
		return
	var methods: Array[Dictionary] = scr.get_script_method_list()
	for m_info: Dictionary in methods:
		if String(m_info.get("name", "")) == "clear_cache":
			var flags_var: Variant = m_info.get("flags", 0)
			var flags: int = int(flags_var) if (flags_var is int) else 0
			if (flags & METHOD_FLAG_STATIC) != 0 or scr.has_method(&"clear_cache"):
				scr.call(&"clear_cache")
			return


func _filter_valid_nodes(source: Array[Node3D]) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node3D in source:
		if is_instance_valid(n):
			out.append(n)
	return out
