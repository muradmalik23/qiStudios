extends Node3D
## BOILER DOWN EnemyService: host spawn API for WaveDirector / BossEncounter / bosses (adds).
## Added under the world by gameplay/mounts/enemy_mount.gd on every peer; spawning is host-only.
## Groups: "enemy_service", "enemy_spawn_api" (Match EnemyApi looks for the latter).
##
##   spawn_enemy(type, pos, opts={}) -> Node    host only; null if over cap / unknown / client
##   spawn_boss(boss_id, pos=Vector3.INF, opts={}) -> Node   (INF = arena center)
##   spawn_adds(type, base_count, center, radius, opts={}) -> Array   (count x GDD §8 BOSS_ADDS)
##   apply_player_scaling(n)   override player count used for scaling (0 = auto)
##   get_alive_enemies() / alive_count(type) / can_spawn(type) / get_cost(type)
##   get_types() / get_regular_types() / get_boss_ids() / get_scaling(players=-1)
##   get_arena(boss_id) -> {center:Vector3, radius:float, landmark:String, source:String, spawn:Vector3, yaw:float,
##                          landmark_pos:Vector3 (poi.json landmark point, if any)}
##   ground_at(pos) -> Vector3 (lowest walkable surface near terrain height; never roofs)
##   prewarm(camera=null, opts={}) (await, every peer) / queue_spawn(type, pos, opts={}, cb) -> ticket  (see below)
## opts keys: boss, hp_mult, wd_target_pos, raid_stop_id, elite, yaw, force (ignore caps), x (Dictionary for subclass)

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const POI_PATH := "res://data/purdue/poi.json"
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"

var forced_player_count: int = 0
var _poi_cache: Variant = null
var _spawn_seq: int = 0


func _init() -> void:
	name = "EnemyService"


func _enter_tree() -> void:
	add_to_group(&"enemy_service")
	add_to_group(&"enemy_spawn_api")


func is_host() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	return mp == null or mp.multiplayer_peer == null or mp.is_server()


func _net() -> Node:
	return get_node_or_null("/root/Net") if is_inside_tree() else null


# ---- scaling -------------------------------------------------------------------------

func apply_player_scaling(player_count: int) -> void:
	forced_player_count = clampi(player_count, 0, 5)


func get_player_count() -> int:
	if forced_player_count > 0:
		return forced_player_count
	var net: Node = _net()
	if net != null and "players" in net:
		var pl: Variant = net.get("players")
		if pl is Dictionary and not (pl as Dictionary).is_empty():
			return clampi((pl as Dictionary).size(), 1, 5)
	if is_inside_tree():
		return clampi(get_tree().get_nodes_in_group(&"player").size(), 1, 5)
	return 1


func get_scaling(players: int = -1) -> Dictionary:
	return EnemyRegistry.scaling(players if players > 0 else get_player_count())


func get_cost(type_id: StringName) -> int:
	return EnemyRegistry.get_cost(type_id)


func get_types() -> Array[StringName]:
	var out: Array[StringName] = EnemyRegistry.regular_types()
	out.append_array(EnemyRegistry.boss_ids())
	return out


func get_regular_types() -> Array[StringName]:
	return EnemyRegistry.regular_types()


func get_boss_ids() -> Array[StringName]:
	return EnemyRegistry.boss_ids()


## Types whose scripts/scenes exist right now (WaveDirector can filter its table with this).
func get_available_types() -> Array[StringName]:
	var out: Array[StringName] = []
	for t: StringName in get_types():
		if EnemyRegistry.exists(t):
			out.append(t)
	return out


# ---- bookkeeping ---------------------------------------------------------------------

func get_alive_enemies() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not ("is_dead" in n and bool(n.get("is_dead"))):
			out.append(n)
	return out


func alive_count(type_id: StringName = &"") -> int:
	var want: StringName = EnemyRegistry.canonical(type_id) if type_id != &"" else &""
	var c: int = 0
	for n: Node in get_alive_enemies():
		if want == &"":
			if not ("is_boss" in n and bool(n.get("is_boss"))):
				c += 1
			continue
		var rid: StringName = StringName(n.call(&"get_registry_id")) if n.has_method(&"get_registry_id") else &""
		if EnemyRegistry.canonical(rid) == want:
			c += 1
	return c


func can_spawn(type_id: StringName) -> bool:
	var id: StringName = EnemyRegistry.resolve_available(type_id)
	if id == &"":
		return false
	if EnemyRegistry.is_boss(id):
		return true
	var cap: int = EnemyRegistry.get_cap(id)
	if cap > 0 and alive_count(id) >= cap:
		return false
	return alive_count() < EnemyRegistry.max_alive(get_player_count())


# ---- spawning (host) -----------------------------------------------------------------

func spawn_enemy(type_id: StringName, pos: Vector3, opts: Dictionary = {}) -> Node:
	if not is_host():
		push_warning("EnemyService.spawn_enemy: host only")
		return null
	var id: StringName = EnemyRegistry.resolve_available(type_id)
	if id == &"":
		push_warning("EnemyService.spawn_enemy: unknown/missing type '%s'" % type_id)
		return null
	var boss: bool = EnemyRegistry.is_boss(id) or bool(opts.get("boss", false))
	if not bool(opts.get("force", false)) and not boss and not can_spawn(id):
		return null
	if not pos.is_finite():
		return null
	if EnemyRegistry.is_boss(id):
		var rl: Array = _arena_relocate(id, pos, opts)
		pos = rl[0]
		opts = rl[1]
	var players: int = get_player_count()
	var m: float = float(opts.get("hp_mult", EnemyRegistry.hp_mult(id, players)))
	var data: Dictionary = {
		"t": String(id),
		"p": pos,
		"boss": boss,
		"m": m,
		"y": float(opts.get("yaw", randf() * TAU)),
	}
	for k: String in ["wd_target_pos", "raid_stop_id", "elite"]:
		if opts.has(k):
			data[k] = opts[k]
	var x: Variant = opts.get("x", null)
	if x is Dictionary and not (x as Dictionary).is_empty():
		data["x"] = x
	var node: Node = null
	var net: Node = _net()
	if net != null and net.has_method(&"spawn_entity") and net.has_method(&"get_spawnable") and net.call(&"get_spawnable", &"enemy", id) != null:
		node = net.call(&"spawn_entity", &"enemy", data)
		# Online pre-barrier spawns are QUEUED by Net (returns null, data.id assigned): never double-spawn locally.
		if node == null and net.has_method(&"is_online") and bool(net.call(&"is_online")):
			return null
	if node == null:
		node = _spawn_local(id, data)
	return node


## Offline/test fallback (no Net spawner bound): instance + apply_spawn_data + add to World/Enemies.
func _spawn_local(id: StringName, data: Dictionary) -> Node:
	if _has_remote_peers():
		push_warning("EnemyService: Net spawner missing while online; refusing local spawn of %s" % id)
		return null
	var node: Node = EnemyRegistry.instantiate(id)
	if node == null:
		return null
	_spawn_seq += 1
	data["id"] = int(data.get("id", 100000 + _spawn_seq))
	node.name = ("%s_%d" % [String(id), int(data["id"])]).validate_node_name()
	if node is Node3D:
		(node as Node3D).position = data["p"]
	node.set_meta(&"net_spawn_data", data)
	if node.has_method(&"apply_spawn_data"):
		node.call(&"apply_spawn_data", data)
	_enemy_parent().add_child(node, true)
	return node


func _has_remote_peers() -> bool:
	if not is_inside_tree() or multiplayer == null or multiplayer.multiplayer_peer == null:
		return false
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return not multiplayer.get_peers().is_empty()


func _enemy_parent() -> Node:
	var p: Node = get_parent()
	if p != null:
		var e: Node = p.get_node_or_null("Enemies")
		if e != null:
			return e
		return p
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


func spawn_boss(boss_id: StringName, pos: Vector3 = Vector3.INF, opts: Dictionary = {}) -> Node:
	var id: StringName = EnemyRegistry.canonical(boss_id)
	var arena: Dictionary = get_arena(id)
	var at: Vector3 = pos if pos.is_finite() else ground_at(arena.get("spawn", arena.get("center", Vector3.ZERO)))
	var o: Dictionary = opts.duplicate()
	o["boss"] = true
	o["force"] = true
	var x: Dictionary = (o.get("x", {}) as Dictionary).duplicate() if o.get("x", {}) is Dictionary else {}
	if not (x.get("arena_center") is Vector3):
		x["arena_center"] = ground_at(arena.get("center", at))
	if not x.has("arena_radius"):
		x["arena_radius"] = float(arena.get("radius", 40.0))
	o["x"] = x
	if not o.has("yaw"):
		o["yaw"] = float(arena.get("yaw", 0.0))
	return spawn_enemy(id, at, o)


## Match (BossEncounter -> WaveDirector -> EnemyApi.spawn) spawns bosses through spawn_enemy at ITS landmark
## point (SectorDefs/MatchRoute), which sits inside the building footprint (roof / in-wall spawns). A boss
## spawned without x.arena_center within LANDMARK_SNAP_R of its landmark or arena is moved onto our
## open-ground arena (get_arena: spawn point, arena_center, radius, yaw). opts.no_arena_snap = true opts out.
const LANDMARK_SNAP_R: float = 160.0


func _arena_relocate(id: StringName, pos: Vector3, opts: Dictionary) -> Array:
	if bool(opts.get("no_arena_snap", false)):
		return [pos, opts]
	var xin: Variant = opts.get("x", null)
	if xin is Dictionary and ((xin as Dictionary).get("arena_center") is Vector3):
		return [pos, opts]
	var arena: Dictionary = get_arena(id)
	var center: Vector3 = arena.get("center", pos)
	var d_c: float = Vector2(pos.x - center.x, pos.z - center.z).length()
	if d_c <= 0.5 * float(arena.get("radius", 40.0)):
		return [pos, opts]   # already on the arena (e.g. Hydra fountain plaza, Carillon tower)
	var near: bool = d_c <= LANDMARK_SNAP_R
	var lp: Variant = arena.get("landmark_pos", null)
	if not near and lp is Vector3:
		near = Vector2(pos.x - (lp as Vector3).x, pos.z - (lp as Vector3).z).length() <= LANDMARK_SNAP_R
	if not near:
		return [pos, opts]
	var o: Dictionary = opts.duplicate()
	var x: Dictionary = (xin as Dictionary).duplicate() if xin is Dictionary else {}
	x["arena_center"] = ground_at(center)
	if not x.has("arena_radius"):
		x["arena_radius"] = float(arena.get("radius", 40.0))
	o["x"] = x
	if not o.has("yaw"):
		o["yaw"] = float(arena.get("yaw", 0.0))
	var at: Vector3 = ground_at(arena.get("spawn", center))
	print("[EnemyService] boss %s: landmark spawn %s -> arena %s (centre %s, r %.0f, %s)" % [
		String(id), str(pos), str(at), str(x["arena_center"]), float(x["arena_radius"]), String(arena.get("source", ""))])
	return [at, o]


## Boss adds: base_count scaled by GDD §8 BOSS_ADDS, ringed around center. Ignores caps but respects MAX_ALIVE+10.
func spawn_adds(type_id: StringName, base_count: int, center: Vector3, radius: float, opts: Dictionary = {}) -> Array:
	var out: Array = []
	var n: int = maxi(1, roundi(float(base_count) * EnemyRegistry.boss_adds_mult(get_player_count())))
	var hard_cap: int = EnemyRegistry.max_alive(get_player_count()) + 10
	var o: Dictionary = opts.duplicate()
	o["force"] = true
	var phase0: float = randf() * TAU
	for i in n:
		if alive_count() >= hard_cap:
			break
		var a: float = phase0 + TAU * float(i) / float(n)
		var p: Vector3 = ground_at(center + Vector3(cos(a), 0.0, sin(a)) * radius)
		var e: Node = spawn_enemy(type_id, p + Vector3(0.0, 0.5, 0.0), o)
		if e != null:
			out.append(e)
	return out


# ---- arenas / ground -----------------------------------------------------------------

## Arena for a boss. Centre priority: Map-canonical poi.json entry "<boss>_arena"/"<boss>" > ARENA_FALLBACK
## arena_center (curated open ground) > poi.json landmark point (inside the building!) > ARENA_FALLBACK center.
func get_arena(boss_id: StringName) -> Dictionary:
	var id: StringName = EnemyRegistry.canonical(boss_id)
	var fb: Dictionary = EnemyRegistry.ARENA_FALLBACK.get(id, {"center": Vector3.ZERO, "radius": 40.0, "poi": []})
	var landmark: String = String(EnemyRegistry.BOSSES.get(id, {}).get("landmark", ""))
	var base_c: Vector3 = fb.get("center", Vector3.ZERO)
	var out: Dictionary = {"center": base_c, "radius": float(fb.get("radius", 40.0)), "landmark": landmark,
		"source": "fallback", "yaw": float(fb.get("yaw", 0.0))}
	var lm_keys: Array = []
	for k: Variant in fb.get("poi", []):
		lm_keys.append(String(k).to_lower())
	var lm: Variant = _poi_lookup(lm_keys) if not lm_keys.is_empty() else null
	if lm is Dictionary:
		out["landmark_pos"] = (lm as Dictionary)["center"]
	var canon: Variant = _poi_lookup([String(id).to_lower(), String(id).to_lower() + "_arena"])
	var ref: Vector3 = fb.get("arena_center", base_c)
	if canon is Dictionary:
		out["center"] = (canon as Dictionary)["center"]
		out["source"] = "poi.json:arena"
		if (canon as Dictionary).has("radius"):
			out["radius"] = clampf(float(canon["radius"]), 25.0, 60.0)
	elif fb.get("arena_center") is Vector3:
		out["center"] = fb["arena_center"]
		out["source"] = "arena_center"
	elif lm is Dictionary:
		out["center"] = (lm as Dictionary)["center"]
		ref = out["center"]
		out["source"] = "poi.json"
		if (lm as Dictionary).has("radius"):
			out["radius"] = clampf(float(lm["radius"]), 25.0, 60.0)
	var c: Vector3 = out["center"]
	if fb.get("spawn") is Vector3:
		var off: Vector3 = (fb["spawn"] as Vector3) - ref
		out["spawn"] = c + Vector3(off.x, 0.0, off.z)
	else:
		out["spawn"] = c
	return out


## Searches poi.json for an entry keyed / id'd by one of `want` (lowercase). -> {center, radius?} or null.
func _poi_lookup(want_in: Array) -> Variant:
	if _poi_cache == null:
		_poi_cache = {}
		if FileAccess.file_exists(POI_PATH):
			var txt: String = FileAccess.get_file_as_string(POI_PATH)
			var parsed: Variant = JSON.parse_string(txt)
			if parsed != null:
				_poi_cache = parsed
	var want: Array[String] = []
	for k: Variant in want_in:
		want.append(String(k).to_lower())
	return _poi_search(_poi_cache, want, 0)


func _poi_search(v: Variant, want: Array[String], depth: int) -> Variant:
	if depth > 5:
		return null
	if v is Dictionary:
		var d: Dictionary = v
		for k: Variant in d.keys():
			var ks: String = String(k).to_lower()
			if ks in want and d[k] is Dictionary:
				var c: Variant = _poi_center(d[k])
				if c != null:
					return c
		for idk: String in ["id", "key", "slug", "boss", "name"]:
			if d.has(idk) and String(d[idk]).to_lower().replace(" ", "_").replace("-", "_") in want:
				var c2: Variant = _poi_center(d)
				if c2 != null:
					return c2
		for k2: Variant in d.keys():
			var r: Variant = _poi_search(d[k2], want, depth + 1)
			if r != null:
				return r
	elif v is Array:
		for e: Variant in v:
			var r2: Variant = _poi_search(e, want, depth + 1)
			if r2 != null:
				return r2
	return null


func _poi_center(d: Dictionary) -> Variant:
	var c: Variant = null
	for key: String in ["arena_center", "center", "pos", "position", "world", "xyz"]:
		if d.has(key):
			c = _to_vec3(d[key])
			if c != null:
				break
	if c == null and d.has("x") and d.has("z"):
		c = Vector3(float(d["x"]), float(d.get("y", 0.0)), float(d["z"]))
	if c == null:
		return null
	var out: Dictionary = {"center": c}
	for rk: String in ["arena_radius", "radius", "r"]:
		if d.has(rk):
			out["radius"] = float(d[rk])
			break
	return out


func _to_vec3(v: Variant) -> Variant:
	if v is Vector3:
		return v
	if v is Array:
		var a: Array = v
		if a.size() >= 3:
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
		if a.size() == 2:
			return Vector3(float(a[0]), 0.0, float(a[1]))
	if v is Dictionary and (v as Dictionary).has("x") and (v as Dictionary).has("z"):
		return Vector3(float(v["x"]), float(v.get("y", 0.0)), float(v["z"]))
	return null


## Ground point under pos: the LOWEST walkable surface near terrain height. Terrain height comes from
## OsmCampusLoader.get_ground_height (TerrainData, ignores buildings); a WORLD_STATIC ray from terrain+3 down to
## terrain-8 refines it. Hits more than GROUND_MAX_ABOVE above terrain (roofs, tower decks, canopies) are skipped
## by re-casting from just below them; if nothing walkable is found the terrain height is used. Without terrain
## data: one tall ray (+-250 m) around pos.y, else pos.
const GROUND_MAX_ABOVE: float = 2.5
var _osm_loader: Script = null
var _osm_loader_checked: bool = false


func _terrain_height(x: float, z: float) -> float:
	if not _osm_loader_checked:
		_osm_loader_checked = true
		if ResourceLoader.exists(OSM_LOADER_PATH):
			var ls: Script = load(OSM_LOADER_PATH) as Script
			if ls != null and _script_has_method(ls, &"get_ground_height"):
				_osm_loader = ls
	if _osm_loader == null:
		return NAN
	var h: Variant = _osm_loader.call(&"get_ground_height", Vector2(x, z))
	if (h is float or h is int) and is_finite(float(h)):
		return float(h)
	return NAN


func ground_at(pos: Vector3) -> Vector3:
	if not pos.is_finite():
		return Vector3.ZERO
	var terrain_h: float = _terrain_height(pos.x, pos.z)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state if is_inside_tree() else null
	if is_finite(terrain_h):
		if space != null:
			var top: float = terrain_h + 3.0
			var bottom: float = terrain_h - 8.0
			for _i in 4:
				if top <= bottom:
					break
				var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, top, pos.z), Vector3(pos.x, bottom, pos.z), 1)
				var hit: Dictionary = space.intersect_ray(q)
				if hit.is_empty():
					break
				var hp: Vector3 = hit["position"]
				if hp.y <= terrain_h + GROUND_MAX_ABOVE:
					return hp
				top = hp.y - 0.05
		return Vector3(pos.x, terrain_h, pos.z)
	if space != null:
		var q2 := PhysicsRayQueryParameters3D.create(Vector3(pos.x, pos.y + 250.0, pos.z), Vector3(pos.x, pos.y - 250.0, pos.z), 1)
		var hit2: Dictionary = space.intersect_ray(q2)
		if not hit2.is_empty():
			return hit2["position"]
	return pos


static func _script_has_method(s: Script, m: StringName) -> bool:
	for d: Dictionary in s.get_script_method_list():
		if StringName(d.get("name", "")) == m:
			return true
	return false


## ---- prewarm + spawn queue (P0 spawn hitch) ---------------------------------------------
## prewarm(camera=null, opts={}) -> Dictionary   (await) every peer; once per service unless opts.force.
##     Instances every enemy/boss type + enemy FX inert in front of the active camera for 3 frames so
##     their GPU pipelines compile at load instead of on the first wave. Starts only once a camera AND a
##     player exist + settle_sec. opts: bosses (false), types ([] = all robots + FX; e.g. [&"carillon_overlord"]
##     to warm one boss before its arena), camera_wait_frames (1200), settle_sec (2.0), wait_player (true),
##     hold_frames (3), budget_ms (4.0 per frame), max_wall_ms (5000), force. Emits prewarm_done(stats).
##     Kill switches (absolute): --no_enemy_prewarm, env QI_NO_ENEMY_PREWARM=1, setting qi/enemies/prewarm_disabled.
##     Order: FX kit -> robots by wave frequency (plain, elite/hit-flash, death-char). What the cap cuts off is
##     trickled afterwards (opts.trickle, default true): one variant per trickle_interval_sec (3 s) only while
##     prewarm_is_calm() AND (local player + camera < 1.5 m/s for 1 s, or a modal UI open); prewarm_trickle_done(stats).
##     Intro window: if the intro cinematic is playing (world loaded) the cap becomes its remaining time (<= 20 s),
##     falling back to the 5 s base cap as soon as the intro ends/is skipped.
## queue_spawn(type, pos, opts={}, callback=Callable()) -> int ticket (-1 on client)
##     host-only budgeted spawn: at most spawn_budget_per_frame spawns / spawn_budget_ms per frame
##     (always >= 1). callback.call(node_or_null, ticket) after each spawn_enemy.
## pending_spawn_count() / cancel_queued(ticket=-1)
signal prewarm_done(stats: Dictionary)

const PREWARM_PATH := "res://entities/enemies/EnemyPrewarm.gd"

var prewarm_state: StringName = &"none"  # none | waiting | running | done
var prewarm_stats: Dictionary = {}
var spawn_budget_per_frame: int = 3
var spawn_budget_ms: float = 4.0
var _spawn_queue: Array[Dictionary] = []
var _spawn_ticket: int = 0
var spawned_per_frame_log: Array[int] = []  # test hook: spawns done in each drained frame (last 64)


## Non-empty reason => prewarm is disabled (bisect kill switches).
static func prewarm_kill_switch() -> String:
	if OS.get_cmdline_user_args().has("--no_enemy_prewarm") or OS.get_cmdline_args().has("--no_enemy_prewarm"):
		return "cli --no_enemy_prewarm"
	var ev: String = OS.get_environment("QI_NO_ENEMY_PREWARM").strip_edges().to_lower()
	if ev != "" and ev != "0" and ev != "false":
		return "env QI_NO_ENEMY_PREWARM"
	if bool(ProjectSettings.get_setting("qi/enemies/prewarm_disabled", false)):
		return "setting qi/enemies/prewarm_disabled"
	return ""


func prewarm(camera: Camera3D = null, opts: Dictionary = {}) -> Dictionary:
	if not is_inside_tree():
		return {"ok": false, "reason": "not_in_tree"}
	var kill: String = prewarm_kill_switch()
	if kill != "":
		print("[EnemyPrewarm] disabled by %s" % kill)
		return {"ok": false, "reason": "disabled", "by": kill}
	var force: bool = bool(opts.get("force", false)) or opts.has("types")
	if prewarm_state == &"done" and not force:
		return prewarm_stats
	if prewarm_state == &"waiting" or prewarm_state == &"running":
		var r: Variant = await prewarm_done
		return r if r is Dictionary else prewarm_stats
	var was_done: bool = prewarm_state == &"done"
	prewarm_state = &"waiting"
	var tree: SceneTree = get_tree()
	var headless: bool = DisplayServer.get_name() == "headless"
	var wait_frames: int = int(opts.get("camera_wait_frames", 1200))
	var cam: Camera3D = camera
	var f: int = 0
	while not headless and (cam == null or not is_instance_valid(cam) or not cam.is_inside_tree()):
		cam = get_viewport().get_camera_3d() if get_viewport() != null else null
		if cam != null:
			break
		if f >= wait_frames:
			prewarm_state = &"none"
			var miss: Dictionary = {"ok": false, "reason": "no_camera"}
			prewarm_done.emit(miss)
			return miss
		f += 1
		await tree.process_frame
		if not is_inside_tree():
			prewarm_state = &"none"
			return {"ok": false, "reason": "left_tree"}
	# Never during world load / streaming burst: wait for a player (net/world spawned it), then settle.
	if bool(opts.get("wait_player", true)):
		while tree.get_nodes_in_group(&"player").is_empty() and f < wait_frames:
			f += 1
			await tree.process_frame
			if not is_inside_tree():
				prewarm_state = &"none"
				return {"ok": false, "reason": "left_tree"}
	var settle: float = float(opts.get("settle_sec", 2.0))
	if settle > 0.0:
		await tree.create_timer(settle, true, false, true).timeout
		if not is_inside_tree():
			prewarm_state = &"none"
			return {"ok": false, "reason": "left_tree"}
	if not headless and (cam == null or not is_instance_valid(cam) or not cam.is_inside_tree()):
		cam = get_viewport().get_camera_3d()
	var cap_ms: float = float(opts.get("max_wall_ms", 5000.0))
	var base_cap: float = cap_ms
	var intro_rem: float = -1.0 if opts.has("types") or opts.has("max_wall_ms") else intro_remaining_sec()
	if intro_rem > 0.0:
		# The world is already loaded behind the intro: use its remaining time (<= 20 s), still 4 ms slices.
		cap_ms = clampf((intro_rem - 0.5) * 1000.0, base_cap, INTRO_CAP_MS)
		print("[EnemyPrewarm] intro playing (%.1fs left): cap %.0f ms (base %.0f ms once the intro ends)" % [intro_rem, cap_ms, base_cap])
	prewarm_state = &"running"
	var pw: Node3D = (load(PREWARM_PATH) as GDScript).new()
	pw.set(&"camera", cam)
	pw.set(&"include_bosses", bool(opts.get("bosses", false)))
	pw.set(&"only_types", opts.get("types", []) if opts.get("types", []) is Array else [])
	pw.set(&"build_budget_ms", float(opts.get("budget_ms", 4.0)))
	pw.set(&"max_wall_ms", cap_ms)
	if cap_ms > base_cap:
		pw.set(&"base_cap_ms", base_cap)
		pw.set(&"extend_while", func() -> bool: return intro_remaining_sec() > 0.0)
	pw.set(&"hold_frames", int(opts.get("hold_frames", 3)))
	add_child(pw)
	var stats: Dictionary = await pw.call(&"run")
	if is_instance_valid(pw) and not pw.is_queued_for_deletion():
		pw.queue_free()
	stats["waited_frames"] = f
	stats["intro_sec"] = intro_rem
	if opts.has("types") and not was_done:
		prewarm_state = &"none"  # a targeted (e.g. boss) warm does not count as the full prewarm
	else:
		prewarm_stats = stats
		prewarm_state = &"done"
	if not opts.has("types") and bool(opts.get("trickle", true)) and bool(stats.get("ok", false)) \
			and (not (stats.get("remaining", []) as Array).is_empty() or not bool(stats.get("fx_done", true))):
		_trickle_run.call_deferred((stats.get("remaining", []) as Array).duplicate(), not bool(stats.get("fx_done", true)), cam)
	prewarm_done.emit(stats)
	return stats


## ---- calm-time trickle: whatever the 5 s cap cut off is warmed one variant per trickle_interval_sec,
## only while calm (no live enemy within trickle_calm_radius of the local player, no boss alive, no other
## prewarm running). Combat pauses it; it stops once everything is warm and prints one summary line.
signal prewarm_trickle_done(stats: Dictionary)

var trickle_interval_sec: float = 3.0
var trickle_calm_radius: float = 80.0
var prewarm_trickle_state: StringName = &"idle"  # idle | running | done | stopped
var prewarm_trickle_stats: Dictionary = {}
var _trickle_left: Array = []


func prewarm_trickle_remaining() -> int:
	return _trickle_left.size()


func _local_player() -> Node3D:
	var first: Node3D = null
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if not (p is Node3D) or not p.is_inside_tree():
			continue
		if first == null:
			first = p as Node3D
		if p.is_multiplayer_authority():
			return p as Node3D
	return first


## True when it is safe to spend a frame slice on warming: no boss alive, no live enemy near the local player.
func prewarm_is_calm() -> bool:
	if prewarm_state == &"running" or prewarm_state == &"waiting":
		return false
	var me: Node3D = _local_player()
	var r2: float = trickle_calm_radius * trickle_calm_radius
	for e: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not (e is Node3D) or not e.is_inside_tree() or _as_dead(e):
			continue
		if "is_boss" in e and bool(e.get("is_boss")):
			return false
		if me != null and me.global_position.distance_squared_to((e as Node3D).global_position) < r2:
			return false
	return true


func _trickle_run(items: Array, fx_needed: bool, cam: Camera3D) -> void:
	if prewarm_trickle_state == &"running":
		return
	prewarm_trickle_state = &"running"
	_trickle_left = items
	var tree: SceneTree = get_tree()
	var t0: int = Time.get_ticks_msec()
	var last_build: int = t0
	var warmed: int = 0
	var pauses: int = 0
	var pipes: int = 0
	var max_slice: float = 0.0
	var fx_left: bool = fx_needed
	var still: float = 0.0
	var prev_t: int = Time.get_ticks_usec()
	_trickle_prev_valid = false
	print("[EnemyPrewarm] trickle start: %d variants%s left, <= 1 per %.1fs while calm and stationary (< %.1f m/s for %.1fs) or a modal is open" % [
		_trickle_left.size(), " + FX" if fx_left else "", trickle_interval_sec, trickle_still_speed, trickle_still_sec])
	while fx_left or not _trickle_left.is_empty():
		await tree.create_timer(minf(TRICKLE_POLL_SEC, trickle_interval_sec), true, false, true).timeout
		if not is_inside_tree():
			return
		if prewarm_kill_switch() != "":
			prewarm_trickle_state = &"stopped"
			return
		var now_us: int = Time.get_ticks_usec()
		var dt: float = maxf(0.001, float(now_us - prev_t) / 1000000.0)
		prev_t = now_us
		still = still + dt if _trickle_stationary(dt) else 0.0
		if float(Time.get_ticks_msec() - last_build) / 1000.0 < trickle_interval_sec:
			continue
		if not prewarm_is_calm() or not (still >= trickle_still_sec or prewarm_ui_modal_open()):
			pauses += 1
			continue
		var pw: Node3D = (load(PREWARM_PATH) as GDScript).new()
		var c: Camera3D = cam if cam != null and is_instance_valid(cam) and cam.is_inside_tree() else (get_viewport().get_camera_3d() if get_viewport() != null else null)
		pw.set(&"camera", c)
		pw.set(&"build_budget_ms", 4.0)
		pw.set(&"max_wall_ms", 3000.0)
		pw.set(&"hold_frames", 3)
		if fx_left:
			pw.set(&"include_enemies", false)
			pw.set(&"include_fx", true)
		else:
			pw.set(&"include_fx", false)
			pw.set(&"entries", [_trickle_left[0]])
		add_child(pw)
		var st: Dictionary = await pw.call(&"run")
		if is_instance_valid(pw) and not pw.is_queued_for_deletion():
			pw.queue_free()
		if not is_inside_tree():
			return
		last_build = Time.get_ticks_msec()
		prev_t = Time.get_ticks_usec()
		pipes += int(st.get("pipelines", 0))
		max_slice = maxf(max_slice, float(st.get("max_slice_ms", 0.0)))
		if fx_left:
			fx_left = false  # one attempt; a partial FX kit is not retried forever
		elif not _trickle_left.is_empty():
			_trickle_left.remove_at(0)
			warmed += 1
	prewarm_trickle_stats = {"warmed": warmed, "pauses": pauses, "pipelines": pipes, "max_slice_ms": max_slice,
		"wall_sec": float(Time.get_ticks_msec() - t0) / 1000.0, "fx": fx_needed}
	prewarm_trickle_state = &"done"
	print("[EnemyPrewarm] trickle done: warmed=%d fx=%s gated_polls=%d pipelines+%d max_slice=%.1fms wall=%.1fs" % [
		warmed, str(fx_needed), pauses, pipes, max_slice, float(prewarm_trickle_stats["wall_sec"])])
	prewarm_trickle_done.emit(prewarm_trickle_stats)


const TRICKLE_POLL_SEC: float = 0.25
var trickle_still_speed: float = 1.5  # m/s horizontal, local player AND active camera
var trickle_still_sec: float = 1.0
var _trickle_prev_player: Vector3 = Vector3.ZERO
var _trickle_prev_cam: Vector3 = Vector3.ZERO
var _trickle_prev_valid: bool = false


## Local player and active camera both moved < trickle_still_speed (horizontal) since the last poll.
## The camera counts too: a flythrough / spectator / cutscene camera moving means pipelines are busy.
func _trickle_stationary(dt: float) -> bool:
	var me: Node3D = _local_player()
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var pp: Vector3 = me.global_position if me != null else Vector3.ZERO
	var cp: Vector3 = cam.global_position if cam != null and cam.is_inside_tree() else Vector3.ZERO
	var ok: bool = true
	if _trickle_prev_valid:
		var lim: float = trickle_still_speed * dt
		if Vector2(pp.x - _trickle_prev_player.x, pp.z - _trickle_prev_player.z).length() > lim:
			ok = false
		if Vector2(cp.x - _trickle_prev_cam.x, cp.z - _trickle_prev_cam.z).length() > lim:
			ok = false
	else:
		ok = false
	_trickle_prev_player = pp
	_trickle_prev_cam = cp
	_trickle_prev_valid = true
	return ok


## A blocking UI is open (pause menu / shop / modal: groups modal_ui, ui_blocking_input, blocking_ui_modal).
func prewarm_ui_modal_open() -> bool:
	for g: StringName in [&"modal_ui", &"ui_blocking_input", &"blocking_ui_modal"]:
		for n: Node in get_tree().get_nodes_in_group(g):
			if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
				continue
			return true
	return false


## Seconds left in the playing intro cinematic (world already loaded), -1 if none is playing.
const INTRO_CAP_MS: float = 20000.0
const INTRO_UNKNOWN_SEC: float = 8.0


func intro_remaining_sec() -> float:
	var best: float = -1.0
	for n: Node in get_tree().get_nodes_in_group(&"cinematic_playing"):
		if n.has_method(&"is_playing") and not bool(n.call(&"is_playing")):
			continue
		if n.has_method(&"get_total_duration") and "_t" in n:
			best = maxf(best, float(n.call(&"get_total_duration")) - float(n.get("_t")))
		else:
			best = maxf(best, INTRO_UNKNOWN_SEC if best < 0.0 else best)
	return best


func queue_spawn(type_id: StringName, pos: Vector3, opts: Dictionary = {}, callback: Callable = Callable()) -> int:
	if not is_host():
		push_warning("EnemyService.queue_spawn: host only")
		return -1
	_spawn_ticket += 1
	_spawn_queue.append({"t": type_id, "p": pos, "o": opts, "cb": callback, "k": _spawn_ticket})
	set_process(true)
	return _spawn_ticket


func pending_spawn_count() -> int:
	return _spawn_queue.size()


func cancel_queued(ticket: int = -1) -> int:
	var before: int = _spawn_queue.size()
	if ticket < 0:
		_spawn_queue.clear()
	else:
		_spawn_queue = _spawn_queue.filter(func(d: Dictionary) -> bool: return int(d["k"]) != ticket)
	return before - _spawn_queue.size()


func _process(_dt: float) -> void:
	if _spawn_queue.is_empty():
		set_process(false)
		return
	var t0: int = Time.get_ticks_usec()
	var done: int = 0
	var cap: int = maxi(1, spawn_budget_per_frame)
	while not _spawn_queue.is_empty() and done < cap:
		if done > 0 and float(Time.get_ticks_usec() - t0) / 1000.0 >= spawn_budget_ms:
			break
		var d: Dictionary = _spawn_queue.pop_front()
		var node: Node = spawn_enemy(StringName(d["t"]), d["p"], d["o"])
		done += 1
		var cb: Callable = d["cb"]
		if cb.is_valid():
			cb.call(node, int(d["k"]))
	spawned_per_frame_log.append(done)
	if spawned_per_frame_log.size() > 64:
		spawned_per_frame_log.pop_front()
	if _spawn_queue.is_empty():
		set_process(false)


# ---- LAN smoke hook (Enemies team verification only; inert unless --enemy_smoke=N is passed) -----------
func _ready() -> void:
	set_process(not _spawn_queue.is_empty())
	var n: int = 0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--enemy_smoke="):
			n = int(a.get_slice("=", 1))
		elif a.begins_with("--enemy_smoke_boss="):
			_smoke_boss = StringName(a.get_slice("=", 1))
	if n > 0 or _smoke_boss != &"":
		_smoke_run.call_deferred(mini(n, 24))


var _smoke_boss: StringName = &""


func _smoke_run(n: int) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.create_timer(25.0).timeout
	if not is_inside_tree():
		return
	if is_host():
		var base: Vector3 = Vector3.ZERO
		var players: Array[Node] = tree.get_nodes_in_group(&"player")
		if not players.is_empty() and players[0] is Node3D:
			base = (players[0] as Node3D).global_position
		var types: Array[StringName] = get_regular_types()
		var spawned: int = 0
		for i: int in n:
			var ang: float = TAU * float(i) / float(n)
			var pos: Vector3 = ground_at(base + Vector3(cos(ang) * 22.0, 0.0, sin(ang) * 22.0))
			if spawn_enemy(types[i % types.size()], pos, {}) != null:
				spawned += 1
		print("[EnemySmoke] host spawned %d/%d around %s" % [spawned, n, str(base)])
		if _smoke_boss != &"":
			var b: Node = spawn_boss(_smoke_boss)
			print("[EnemySmoke] host spawn_boss(%s) -> %s" % [_smoke_boss, str(b.get_path()) if b != null else "null"])
	for k: int in 8:
		await tree.create_timer(10.0).timeout
		if not is_inside_tree():
			return
		var alive: int = 0
		var sample: String = ""
		for e: Node in tree.get_nodes_in_group(&"enemies"):
			if is_instance_valid(e) and e is Node3D and not _as_dead(e):
				alive += 1
				if e.get("is_boss") == true:
					print("[EnemySmoke] peer=%d boss=%s pos=%s hp=%s phase=%s state=%s" % [multiplayer.get_unique_id(), String(e.get("enemy_type")), str((e as Node3D).global_position.snapped(Vector3.ONE * 0.1)), str(e.get("hp")), str(e.get("net_phase")), str(e.get("ai_state"))])
				if sample.is_empty():
					sample = "%s@%s hp=%s state=%s" % [String(e.get("enemy_type")), str((e as Node3D).global_position.snapped(Vector3.ONE * 0.1)), str(e.get("hp")), str(e.get("ai_state"))]
		var php: String = ""
		for p: Node in tree.get_nodes_in_group(&"player"):
			php += "%s:%s " % [p.name, str(p.get("health") if "health" in p else p.get("hp"))]
		print("[EnemySmoke] t=%ds peer=%d alive_enemies=%d sample=[%s] players=[%s]" % [25 + (k + 1) * 10, multiplayer.get_unique_id(), alive, sample, php])


func _as_dead(e: Node) -> bool:
	var v: Variant = e.get("is_dead")
	return v is bool and v