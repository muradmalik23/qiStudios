extends Node
## VehicleSpawnDirector: host-side drivable-vehicle spawn points.
## Created by gameplay/mounts/life_mount.gd on every peer. It only acts on the host (multiplayer.is_server()).
## - Spawns one vehicle per spawn point via entities/vehicles/net/VehicleSpawnerSetup.gd (Net spawner path).
## - Respawns destroyed/despawned vehicles after RESPAWN_DELAY_SEC, but never in view of a nearby player (> 35 m) or onto
##   an occupied spot.
## - Spawn points: a fixed list of verified OSM road/mall coordinates (copied from the legacy world list), plus a few
##   generated per sector near its centre (on a road, outside buildings) so every sector has wheels nearby.

const SPAWNER_SETUP_PATH := "res://entities/vehicles/net/VehicleSpawnerSetup.gd"
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const SECTOR_FALLBACK_PATH := "res://entities/npcs/crowd/SectorFallback.gd"
const MATCH_SECTOR_DEFS_PATH := "res://gameplay/match/SectorDefs.gd"

const VEH_SCOOTER := &"veh_spin_scooter"
const VEH_GATOR := &"veh_turbo_gator"
const VEH_INTERCEPTOR := &"veh_pupd_interceptor"
const VEH_SPECIAL := &"veh_boilermaker_special"

const RESPAWN_DELAY_SEC := 60.0
const RESPAWN_PLAYER_CLEAR_M := 35.0
const SPOT_CLEAR_M := 4.0
const START_DELAY_SEC := 1.0
const MAX_START_WAIT_SEC := 20.0

## Verified (legacy PurdueOneToOneWorld) coordinates: road / mall spots with >= 3.2 m clearance.
const FIXED_POINTS: Array[Dictionary] = [
	{"t": VEH_SPECIAL, "xz": Vector2(-54.93, 158.34), "yaw": -0.7301, "tag": "OvalDr"},
	{"t": VEH_INTERCEPTOR, "xz": Vector2(106.10, 360.39), "yaw": 1.5323, "tag": "StateSt"},
	{"t": VEH_INTERCEPTOR, "xz": Vector2(217.46, -198.74), "yaw": -2.4597, "tag": "NorthwesternAve"},
	{"t": VEH_GATOR, "xz": Vector2(5.16, 56.58), "yaw": -2.1588, "tag": "HelloWalk_Hub"},
	{"t": VEH_GATOR, "xz": Vector2(142.34, -140.77), "yaw": 0.6854, "tag": "EngineeringMall"},
	{"t": VEH_GATOR, "xz": Vector2(-157.49, -453.42), "yaw": -1.5950, "tag": "StadiumMackey"},
	{"t": VEH_GATOR, "xz": Vector2(315.12, 262.14), "yaw": -3.1317, "tag": "GrantPMU"},
	{"t": VEH_SCOOTER, "xz": Vector2(14.89, 23.03), "yaw": 0.0209, "tag": "MemorialVista_Hub"},
	{"t": VEH_SCOOTER, "xz": Vector2(27.33, 2.46), "yaw": -3.1343, "tag": "WalcCentennial_Hub"},
	{"t": VEH_SCOOTER, "xz": Vector2(-220.83, -38.08), "yaw": -3.1370, "tag": "LawsonUniversity"},
	{"t": VEH_SCOOTER, "xz": Vector2(-7.87, -63.17), "yaw": 2.1916, "tag": "HovdeOval"},
	{"t": VEH_SCOOTER, "xz": Vector2(312.12, -42.44), "yaw": -3.1338, "tag": "GrantKnoy"},
]

## Per-sector generated spot types (cycled).
const SECTOR_SPOT_TYPES: Array[StringName] = [VEH_GATOR, VEH_SCOOTER]
const SECTOR_COVER_RADIUS_M := 160.0   # a sector already "has wheels" if a fixed point is within this of its centre

signal vehicle_spawned(node: Node, spawn_point_id: int)

var world: Node3D = null
var spawn_points: Array[Dictionary] = []   # {t, pos:Vector3, yaw, tag, node:Node, respawn_at:float}
var _started: bool = false
var _elapsed: float = 0.0
var _spawner_setup: Script = null
var enabled: bool = true
## Spike budget: max vehicles spawned per frame (initial fill + respawns).
const SPAWNS_PER_FRAME: int = 1
var _initial_queue: Array = []
var _unthrottled: bool = false
var _vc_script: Script = null
var _osm_script: Script = null
var _osm_checked: bool = false
var _gate_frames: int = 0
const MAX_BUILD_GATE_FRAMES: int = 90


## True while any vehicle still has staged visual build stages queued (one stage runs per frame).
## The director never spawns on such a frame, so spawn cost and build-stage cost don't stack.
func _builds_pending() -> bool:
	if _vc_script == null:
		_vc_script = load("res://entities/vehicles/VehicleController.gd") as Script
	if _vc_script == null or not _vc_script.has_method(&"staged_builds_pending"):
		return false
	return int(_vc_script.call(&"staged_builds_pending")) > 0


func setup(p_world: Node3D) -> void:
	world = p_world
	if ResourceLoader.exists(SPAWNER_SETUP_PATH):
		_spawner_setup = load(SPAWNER_SETUP_PATH) as Script
	_build_spawn_points()
	_prewarm_vehicle_assets()


## Level-load prewarm (every peer): load the vehicle scenes and warm AssetRegistry's visual
## templates (first-ever glb load + material calibration is 100-250 ms per model), so the
## first spawn of each type during play doesn't hitch.
func _prewarm_vehicle_assets() -> void:
	if _spawner_setup == null:
		return
	var registry: Node = get_node_or_null("/root/AssetRegistry") if is_inside_tree() else null
	if registry == null:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree and (ml as SceneTree).root != null:
			registry = (ml as SceneTree).root.get_node_or_null("AssetRegistry")
	var seen: Dictionary = {}
	for sp: Dictionary in spawn_points:
		var t: StringName = StringName(str(sp.get("t", "")))
		if t == &"" or seen.has(t):
			continue
		seen[t] = true
		if _spawner_setup.has_method(&"scene_path_for"):
			var path: String = str(_spawner_setup.call(&"scene_path_for", t))
			if path != "" and ResourceLoader.exists(path):
				if _spawner_setup.has_method(&"packed_scene_for"):
					_spawner_setup.call(&"packed_scene_for", t)   # keeps the PackedScene cached (no per-spawn reload)
				else:
					load(path)
		if registry != null and registry.has_method(&"instantiate_visual"):
			for asset_id: StringName in [t, StringName("%s_wheel" % String(t))]:
				var n: Variant = registry.call(&"instantiate_visual", asset_id, Callable())
				if n is Node and is_instance_valid(n):
					(n as Node).free()
			# Cold first-of-type build parts (prepare/optimize, material library) on a bare VC.
			var vc_script: Script = load("res://entities/vehicles/VehicleController.gd") as Script
			if vc_script != null and vc_script.can_instantiate():
				var probe: Object = vc_script.new()
				if probe != null and probe.has_method(&"prewarm_visual_for_spec"):
					probe.call(&"prewarm_visual_for_spec", t, registry)
				if probe is Node:
					(probe as Node).free()


func get_spawn_points() -> Array[Dictionary]:
	return spawn_points


func get_spawned_vehicles() -> Array[Node]:
	var out: Array[Node] = []
	for sp: Dictionary in spawn_points:
		var n: Variant = sp.get("node")
		if n is Node and is_instance_valid(n):
			out.append(n)
	return out


## Test hook: advance the respawn clock by `advance_sec` and run one respawn pass immediately.
## Unlike the live path (max SPAWNS_PER_FRAME), the hook spawns every due / queued spot now.
func debug_force_respawn_check(advance_sec: float) -> void:
	_unthrottled = true
	_process(0.0)          # registers newly-dead spots (sets respawn_at)
	_elapsed += advance_sec
	_process(0.0)          # spawns spots whose timer elapsed
	_unthrottled = false


## True once the throttled initial fill (SPAWNS_PER_FRAME per frame) has spawned every spot.
func is_initial_fill_done() -> bool:
	return _started and _initial_queue.is_empty()


func count_alive() -> int:
	var c: int = 0
	for n: Node in get_spawned_vehicles():
		if n.is_queued_for_deletion():
			continue
		if n.has_method(&"is_destroyed") and bool(n.call(&"is_destroyed")):
			continue
		c += 1
	return c


func _is_host() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.is_server()


func _process(delta: float) -> void:
	if not enabled or not _is_host():
		return
	# Online: wait for Net's all_peers_level_ready barrier; Net would only queue spawns until then (and the
	# director would lose track of them and retry -> duplicates).
	if _spawner_setup != null and _spawner_setup.has_method(&"net_spawn_barrier_pending") \
			and bool(_spawner_setup.call(&"net_spawn_barrier_pending", world)):
		return
	_elapsed += delta
	if not _started:
		if _elapsed >= START_DELAY_SEC and (_spawner_ready() or _elapsed >= MAX_START_WAIT_SEC):
			_started = true
			_initial_queue.clear()
			for i: int in spawn_points.size():
				_initial_queue.append(i)
			if not _unthrottled:
				return   # queue this frame, spawn from the next one
		else:
			return
	# Spike budget: initial spawns go out SPAWNS_PER_FRAME per frame (each vehicle then stages its
	# visual build over the next frames, see VehicleController._pump_staged_builds). Throttled
	# spawns also wait until no staged build is pending, so a frame does a spawn OR a build stage.
	var budget: int = 1 << 30 if _unthrottled else SPAWNS_PER_FRAME
	if not _unthrottled and _builds_pending() and _gate_frames < MAX_BUILD_GATE_FRAMES:
		_gate_frames += 1   # safety valve: never stall spawning behind a stuck build queue
		budget = 0
	else:
		_gate_frames = 0
	while budget > 0 and not _initial_queue.is_empty():
		_spawn_at(int(_initial_queue.pop_front()))
		budget -= 1
	if not _initial_queue.is_empty():
		return
	var now: float = _elapsed
	for i: int in spawn_points.size():
		var sp: Dictionary = spawn_points[i]
		var n: Variant = sp.get("node")
		var alive: bool = n is Node and is_instance_valid(n) and not (n as Node).is_queued_for_deletion()
		if alive and (n as Node).has_method(&"is_destroyed") and bool((n as Node).call(&"is_destroyed")):
			alive = false   # wreck still in tree: start respawn clock now (wreck despawns itself)
		if alive:
			continue
		if float(sp.get("respawn_at", -1.0)) < 0.0:
			sp["respawn_at"] = now + RESPAWN_DELAY_SEC
			sp["node"] = null
			if not _unthrottled:
				budget = 0   # a frame that queues a respawn doesn't also spawn
			continue
		if budget > 0 and now >= float(sp["respawn_at"]) and _spot_ok_for_respawn(sp):
			_spawn_at(i)
			budget -= 1   # due spots beyond the budget spawn on the following frames


func _spawner_ready() -> bool:
	if _spawner_setup == null:
		return false
	var net: Node = get_node_or_null("/root/Net")
	if net != null and net.has_method(&"spawn_entity"):
		return true
	# Fallback spawner path: VehicleSpawnerSetup.ensure_spawner already ran in life_mount.
	return world != null and is_instance_valid(world)


func _spawn_at(i: int) -> void:
	var sp: Dictionary = spawn_points[i]
	sp["respawn_at"] = -1.0
	if _spawner_setup == null or world == null or not is_instance_valid(world):
		return
	var pos: Vector3 = sp["pos"]
	pos.y = _ground_y(Vector2(pos.x, pos.z), pos.y) + 0.6
	var xform := Transform3D(Basis(Vector3.UP, float(sp["yaw"])), pos)
	var node: Variant = null
	if _spawner_setup.has_method(&"host_spawn"):
		node = _spawner_setup.call(&"host_spawn", world, sp["t"], xform, {"sp": i})
	if node is Node and is_instance_valid(node):
		var veh := node as Node
		if "spawn_point_id" in veh:
			veh.set(&"spawn_point_id", i)
		sp["node"] = veh
		vehicle_spawned.emit(veh, i)
	else:
		sp["node"] = null
		sp["respawn_at"] = _elapsed + 10.0   # retry later


func _spot_ok_for_respawn(sp: Dictionary) -> bool:
	var pos: Vector3 = sp["pos"]
	var tree := get_tree()
	if tree == null:
		return false
	for p: Node in tree.get_nodes_in_group(&"player"):
		if p is Node3D and (p as Node3D).global_position.distance_to(pos) < RESPAWN_PLAYER_CLEAR_M:
			return false
	for v: Node in tree.get_nodes_in_group(&"vehicles"):
		if v is Node3D and (v as Node3D).global_position.distance_to(pos) < SPOT_CLEAR_M:
			return false
	return true


# ------------------------------------------------------------------------------------------------
# Spawn point construction
# ------------------------------------------------------------------------------------------------

func _build_spawn_points() -> void:
	spawn_points.clear()
	for fp: Dictionary in FIXED_POINTS:
		var xz: Vector2 = fp["xz"]
		spawn_points.append({"t": fp["t"], "pos": Vector3(xz.x, 0.0, xz.y), "yaw": float(fp["yaw"]),
			"tag": String(fp["tag"]), "node": null, "respawn_at": -1.0})
	var sectors: Array[Dictionary] = _get_sector_defs()
	var type_i: int = 0
	for s: Dictionary in sectors:
		var c: Vector3 = s.get("center", Vector3.ZERO)
		if _has_point_near(c, SECTOR_COVER_RADIUS_M):
			continue
		var spot: Dictionary = _find_road_spot_near(c)
		if spot.is_empty():
			continue
		for k: int in 2:
			var off: Vector3 = Basis(Vector3.UP, float(spot["yaw"])) * Vector3(0.0, 0.0, -6.5 * float(k))
			spawn_points.append({"t": SECTOR_SPOT_TYPES[(type_i + k) % SECTOR_SPOT_TYPES.size()],
				"pos": (spot["pos"] as Vector3) + off, "yaw": float(spot["yaw"]),
				"tag": "Sector_%s_%d" % [String(s.get("id", "?")), k], "node": null, "respawn_at": -1.0})
		type_i += 1


func _has_point_near(c: Vector3, r: float) -> bool:
	for sp: Dictionary in spawn_points:
		var p: Vector3 = sp["pos"]
		if Vector2(p.x - c.x, p.z - c.z).length() < r:
			return true
	return false


func _get_sector_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m: Node = get_node_or_null("/root/Match") if is_inside_tree() else null
	if m != null and m.has_method(&"get_sector_defs"):
		var defs: Variant = m.call(&"get_sector_defs")
		if defs is Array:
			for d: Variant in defs:
				if d is Dictionary and (d as Dictionary).has("center"):
					out.append(d)
	if out.is_empty() and ResourceLoader.exists(MATCH_SECTOR_DEFS_PATH):
		var sd: Script = load(MATCH_SECTOR_DEFS_PATH) as Script
		if sd != null and sd.has_method(&"get_all"):
			var all_v: Variant = sd.call(&"get_all")
			if all_v is Array:
				for d: Variant in all_v:
					if d is Dictionary and (d as Dictionary).has("center"):
						out.append(d)
	if out.is_empty() and ResourceLoader.exists(SECTOR_FALLBACK_PATH):
		var sf: Script = load(SECTOR_FALLBACK_PATH) as Script
		if sf != null:
			for mname: StringName in [&"get_sector_defs", &"get_sectors", &"all"]:
				if sf.has_method(mname):
					var r: Variant = sf.call(mname)
					if r is Array:
						for d: Variant in r:
							if d is Dictionary and (d as Dictionary).has("center"):
								out.append(d)
					elif r is Dictionary:
						for k: Variant in (r as Dictionary).keys():
							var d2: Variant = (r as Dictionary)[k]
							if d2 is Dictionary and (d2 as Dictionary).has("center"):
								var dd: Dictionary = (d2 as Dictionary).duplicate()
								dd["id"] = k
								out.append(dd)
					break
	return out


## Lane-aware placement if TrafficManager offers it; else ring-search for a road point outside buildings.
func _find_road_spot_near(c: Vector3) -> Dictionary:
	if world != null and is_instance_valid(world):
		var traffic: Node = world.get_node_or_null("NPCs/TrafficManager")
		if traffic != null and traffic.has_method(&"get_lane_points_near"):
			var pts: Variant = traffic.call(&"get_lane_points_near", c, 140.0)
			if pts is Array and not (pts as Array).is_empty():
				var best: Dictionary = {}
				var best_d: float = INF
				for p: Variant in pts:
					if p is Dictionary and (p as Dictionary).has("pos"):
						var d: float = ((p as Dictionary)["pos"] as Vector3).distance_to(c)
						if d > 35.0 and d < best_d:
							best_d = d
							best = p
				if not best.is_empty():
					return {"pos": best["pos"], "yaw": float(best.get("yaw", 0.0))}
	if not ResourceLoader.exists(OSM_LOADER_PATH):
		return {}
	var osm: Script = load(OSM_LOADER_PATH) as Script
	if osm == null or not osm.has_method(&"is_point_on_any_road"):
		return {}
	if osm.has_method(&"ensure_loaded"):
		osm.call(&"ensure_loaded")
	var r: float = 45.0
	while r <= 150.0:
		for a_i: int in 24:
			var a: float = TAU * float(a_i) / 24.0
			var xz := Vector2(c.x, c.z) + Vector2(cos(a), sin(a)) * r
			if not bool(osm.call(&"is_point_on_any_road", xz, -1.0)):
				continue
			if osm.has_method(&"is_point_inside_any_building") and bool(osm.call(&"is_point_inside_any_building", xz, 4.0)):
				continue
			# Estimate road direction: probe which axis stays on-road longest.
			var best_yaw: float = 0.0
			var best_len: int = -1
			for y_i: int in 8:
				var yaw: float = PI * float(y_i) / 8.0
				var dir := Vector2(-sin(yaw), -cos(yaw))
				var run: int = 0
				for s_i: int in range(1, 6):
					if bool(osm.call(&"is_point_on_any_road", xz + dir * 3.0 * s_i, 0.0)) and bool(osm.call(&"is_point_on_any_road", xz - dir * 3.0 * s_i, 0.0)):
						run += 1
				if run > best_len:
					best_len = run
					best_yaw = yaw
			return {"pos": Vector3(xz.x, 0.0, xz.y), "yaw": best_yaw}
		r += 15.0
	return {}


func _ground_y(xz: Vector2, fallback: float) -> float:
	# Map team: OsmCampusLoader.get_ground_height(xz) = DEM render-terrain height (cheap bilinear lookup).
	if not _osm_checked:
		_osm_checked = true
		if ResourceLoader.exists(OSM_LOADER_PATH):
			_osm_script = load(OSM_LOADER_PATH) as Script
	if _osm_script != null:
		var osm: Script = _osm_script
		if osm.has_method(&"get_ground_height"):
			var gh: Variant = osm.call(&"get_ground_height", xz)
			if (gh is float or gh is int) and is_finite(float(gh)):
				return float(gh)
	if world != null and is_instance_valid(world):
		for mname: StringName in [&"get_ground_height", &"get_terrain_height_at"]:
			if world.has_method(mname):
				var v: Variant = world.call(mname, xz)
				if v is float or v is int:
					return float(v)
	if is_inside_tree() and world != null and world.get_world_3d() != null:
		var space := world.get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 300.0, xz.y), Vector3(xz.x, -100.0, xz.y))
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				return (hit["position"] as Vector3).y
	return fallback
