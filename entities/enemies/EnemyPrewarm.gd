extends Node3D
## EnemyPrewarm: one-shot GPU pipeline / shader prewarm for every enemy + boss type and the enemy FX kit.
## Created by EnemyService.prewarm() on EVERY peer (pipeline compiles are per-GPU). No class_name.
##
## Every robot/boss in EnemyRegistry (plain, elite+hit-flash, death-char variants) and every EnemyFX maker
## output is instanced INERT under this node, which rides 2 m in front of the active camera at 0.002 scale
## (a few pixels: inside the frustum, so the renderer draws it and compiles its pipelines, incl. shadow /
## depth passes) for HOLD_FRAMES rendered frames, then everything is freed.
## Inert = meta "eb_prewarm" set before add_child (EnemyBase: no groups, no authority, no EventBus, no audio,
## no net_fx), process_mode DISABLED (no AI; physics bodies removed from the space), NetSync
## MultiplayerSynchronizer detached before entering the tree, never touches Net.spawn_entity.
## Main thread only (no Thread / WorkerThreadPool / direct RenderingServer resource work).
##
## Priority (so a capped run warms what every wave needs first): FX kit (projectiles, hit/death FX)
## interleaved with the plain top-4 robots -> other plain robots by wave frequency (PRIORITY) -> elite+hit-flash
## variants -> death-char variants -> bosses (opt-in). Whatever the wall cap cut off is returned in stats.remaining ([[id, variant], ...]) and
## stats.fx_done, for EnemyService's calm-time trickle.
##
##   var stats: Dictionary = await prewarm.run()

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const FX_PATH := "res://entities/enemies/EnemyFX.gd"
const PREWARM_META := &"eb_prewarm"
const HOLD_FRAMES: int = 3
const ROOT_SCALE: float = 0.002
const ROOT_DIST: float = 2.0
const GRID_STEP: float = 5.0
const BOSS_STEP: float = 40.0
## Robot types by wave frequency (WaveDirector SQUADS x per-sector weights; early sectors first).
const PRIORITY: Array[StringName] = [&"delivery_bot", &"scooter", &"spotlight_drone", &"ta_bot", &"groundskeeper",
	&"sniper", &"sentry", &"boiler_hound", &"hotbox_mortar", &"detour_dozer"]

var camera: Camera3D = null
var include_bosses: bool = false  # bosses are opt-in (heavy; warm them via types=[boss_id] before an arena)
var hold_frames: int = HOLD_FRAMES
var only_types: Array = []  # non-empty =>prewarm exactly these registry ids (regular or boss), no FX
var entries: Array = []  # non-empty => build exactly these [id, variant] pairs (trickle), overrides only_types
var include_fx: bool = true
var include_enemies: bool = true
var max_wall_ms: float = 5000.0  # hard cap on total wall time; the rest goes to stats.remaining (truncated)
var base_cap_ms: float = 1e12  # past this, keep going only while extend_while.call() is true (intro window)
var extend_while: Callable = Callable()
var _run_t0: int = 0

var _instances: Array[Node3D] = []
var _orphans: Array[Node] = []
var _top_level: Array = []  # [node, owner_instance, rel Transform3D]
var _fx_root: Node3D = null
var _stats: Dictionary = {}


func _init() -> void:
	name = "EnemyPrewarm"
	process_mode = Node.PROCESS_MODE_ALWAYS


static func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func pipeline_compiles() -> int:
	var n: int = 0
	for m: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
			Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += int(Performance.get_monitor(m))
	return n


## Registry robot ids in prewarm priority order (PRIORITY first, then any other registered type).
static func ordered_regular() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in PRIORITY:
		if EnemyRegistry.exists(id) and not EnemyRegistry.is_boss(id):
			out.append(id)
	for id2: StringName in EnemyRegistry.regular_types():
		if not out.has(id2):
			out.append(id2)
	return out


## [[id, variant], ...] this run would build, in order.
func plan() -> Array:
	if not entries.is_empty():
		return entries.duplicate()
	var out: Array = []
	var regs: Array[StringName] = ordered_regular()
	var listed: Callable = func(id: StringName) -> bool:
		return only_types.has(id) or only_types.has(String(id))
	for variant: int in 3:
		for id: StringName in regs:
			if only_types.is_empty() or listed.call(id):
				out.append([id, variant])
	for bid: StringName in EnemyRegistry.boss_ids():
		if not EnemyRegistry.exists(bid):
			continue
		if (only_types.is_empty() and include_bosses) or (not only_types.is_empty() and listed.call(bid)):
			out.append([bid, 0])
	return out


func _active_camera() -> Camera3D:
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var c: Camera3D = vp.get_camera_3d() if vp != null else null
	if c != null and is_instance_valid(c) and c.is_inside_tree():
		return c
	if camera != null and is_instance_valid(camera) and camera.is_inside_tree():
		return camera
	return null


func _follow_camera() -> void:
	var c: Camera3D = _active_camera()
	var base: Transform3D = c.global_transform if c != null else Transform3D(Basis(), Vector3(0.0, -5000.0, 0.0))
	global_transform = base * Transform3D(Basis().scaled(Vector3.ONE * ROOT_SCALE), Vector3(0.0, 0.0, -ROOT_DIST))
	for e: Array in _top_level:
		var n: Node3D = e[0]
		var inst: Node3D = e[1]
		if is_instance_valid(n) and is_instance_valid(inst) and n.is_inside_tree():
			n.global_transform = Transform3D(global_basis, inst.global_position) * (e[2] as Transform3D)


func _process(_dt: float) -> void:
	_follow_camera()


## Builds everything (time-sliced: at most ~build_budget_ms of instancing per frame, so a cold first
## build never stalls one frame for seconds), holds HOLD_FRAMES rendered frames, frees everything.
func run() -> Dictionary:
	if not is_inside_tree():
		return {"ok": false, "reason": "not_in_tree"}
	var t0: int = Time.get_ticks_usec()
	_run_t0 = t0
	var pc0: int = pipeline_compiles()
	_follow_camera()
	var todo: Array = plan() if include_enemies else []
	var want_fx: bool = include_fx and only_types.is_empty() and entries.is_empty() or (include_fx and not include_enemies)
	var fx_calls: Array = _fx_calls() if want_fx else []
	_stats = {"ok": true, "instances": 0, "bosses": 0, "bosses_skipped": [], "fx": 0, "failed": [],
		"slices": 1, "max_slice_ms": 0.0, "truncated": false, "fx_wanted": want_fx, "fx_done": fx_calls.is_empty(),
		"planned": todo.size(), "warmed": [], "remaining": todo.duplicate(), "cap_ms": max_wall_ms}
	_slice_t0 = Time.get_ticks_usec()
	await _build_steps(_interleave(fx_calls, todo), fx_calls.size(), todo)
	_end_slice()
	_follow_camera()
	_stats["build_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	for i: int in hold_frames:
		if not is_inside_tree():
			break
		await _next_frame()
		if not is_inside_tree():
			break
		_sweep_all()
	_stats["pipelines"] = pipeline_compiles() - pc0
	_stats["camera"] = str(_active_camera().get_path()) if _active_camera() != null else "none"
	_cleanup()
	_stats["total_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[EnemyPrewarm] instances=%d bosses=%d fx=%d fx_done=%s pipelines+%d slices=%d max_slice=%.1fms build=%.1fms total=%.1fms cap=%.0fms truncated=%s remaining=%d camera=%s skipped=%s failed=%s" % [
		int(_stats["instances"]), int(_stats["bosses"]), int(_stats["fx"]), str(_stats["fx_done"]), int(_stats["pipelines"]),
		int(_stats["slices"]), float(_stats["max_slice_ms"]),
		float(_stats["build_ms"]), float(_stats["total_ms"]), max_wall_ms, str(_stats["truncated"]), (_stats["remaining"] as Array).size(),
		String(_stats["camera"]), str(_stats["bosses_skipped"]), str(_stats["failed"])])
	return _stats


const FX_CHUNK: int = 5
const INTERLEAVE_TOP: int = 4

## Steps: ["fx", call] / ["en", [id, variant]]. FX are interleaved with the plain variants of the top
## INTERLEAVE_TOP robots (FX_CHUNK fx, robot, FX_CHUNK fx, robot, ...) so a capped first run never ends
## with 0 robots, and never with 0 FX.
func _interleave(fx_calls: Array, todo: Array) -> Array:
	var steps: Array = []
	var top: Array = []
	var rest: Array = []
	for e: Array in todo:
		if top.size() < INTERLEAVE_TOP and int(e[1]) == 0 and not EnemyRegistry.is_boss(StringName(e[0])) and not fx_calls.is_empty():
			top.append(e)
		else:
			rest.append(e)
	var fi: int = 0
	for e2: Array in top:
		for k: int in FX_CHUNK:
			if fi < fx_calls.size():
				steps.append(["fx", fx_calls[fi]])
				fi += 1
		steps.append(["en", e2])
	while fi < fx_calls.size():
		steps.append(["fx", fx_calls[fi]])
		fi += 1
	for e3: Array in rest:
		steps.append(["en", e3])
	return steps


func _build_steps(steps: Array, fx_total: int, todo: Array) -> void:
	var regs: Array[StringName] = ordered_regular()
	var bosses: Array[StringName] = EnemyRegistry.boss_ids()
	var fx_built: int = 0
	var left: Array = todo.duplicate()
	var fx: Script = (load(FX_PATH) as Script) if (fx_total > 0 and ResourceLoader.exists(FX_PATH)) else null
	for st: Array in steps:
		if not is_inside_tree():
			return
		if String(st[0]) == "fx":
			if fx != null:
				_fx_build_one(fx, st[1])
			fx_built += 1
			_stats["fx_done"] = fx_built >= fx_total
		else:
			var e: Array = st[1]
			var id: StringName = StringName(e[0])
			var variant: int = int(e[1])
			var boss: bool = EnemyRegistry.is_boss(id)
			var pos: Vector3
			if boss:
				pos = Vector3(float(maxi(0, bosses.find(id))) * BOSS_STEP, 0.0, -4.0 * GRID_STEP - BOSS_STEP)
			else:
				pos = Vector3(float(maxi(0, regs.find(id))) * GRID_STEP, 0.0, -float(variant) * GRID_STEP)
			if EnemyRegistry.exists(id):
				_spawn_inert(id, pos, variant if not boss else 0, boss)
			(_stats["warmed"] as Array).append("%s:%d" % [String(id), variant])
			left.erase(e)
			_stats["remaining"] = left.duplicate()
		if not await _maybe_yield():
			return
	if is_instance_valid(_fx_root):
		_sweep(_fx_root, null)


var build_budget_ms: float = 4.0
var _slice_t0: int = 0


func _next_frame() -> void:
	if _headless():
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw


func _end_slice() -> void:
	var ms: float = float(Time.get_ticks_usec() - _slice_t0) / 1000.0
	_stats["max_slice_ms"] = maxf(float(_stats["max_slice_ms"]), ms)


## Yields a frame once the current slice used its budget. Returns false if we left the tree meanwhile
## or the wall cap is (nearly) reached.
func _maybe_yield() -> bool:
	var el: float = float(Time.get_ticks_usec() - _run_t0) / 1000.0
	if el > max_wall_ms - 250.0 or (el > base_cap_ms - 250.0 and extend_while.is_valid() and not bool(extend_while.call())):
		_stats["truncated"] = true
		return false
	if float(Time.get_ticks_usec() - _slice_t0) / 1000.0 < build_budget_ms:
		return true
	_end_slice()
	await _next_frame()
	if not is_inside_tree():
		return false
	_sweep_all()
	_stats["slices"] = int(_stats["slices"]) + 1
	_slice_t0 = Time.get_ticks_usec()
	return true


# ---- enemies ------------------------------------------------------------------------------

func _spawn_inert(id: StringName, local_pos: Vector3, variant: int, boss: bool) -> void:
	var node: Node = EnemyRegistry.instantiate(id)
	if node == null:
		(_stats["failed"] as Array).append(String(id))
		return
	if not (node is Node3D):
		node.free()
		(_stats["failed"] as Array).append(String(id))
		return
	var n3: Node3D = node as Node3D
	if boss and not n3.has_method(&"is_prewarm"):
		# Without the EnemyBase prewarm flag a boss _ready would emit boss_spawned / start mechanics.
		(_stats["bosses_skipped"] as Array).append(String(id))
		n3.free()
		return
	n3.set_meta(PREWARM_META, true)
	n3.process_mode = Node.PROCESS_MODE_DISABLED
	n3.name = ("pw_%s_%d" % [String(id), variant]).validate_node_name()
	# NetSync (MultiplayerSynchronizer) must never enter the tree: the host would replicate it to peers.
	for c: Node in n3.get_children():
		if c is MultiplayerSynchronizer or c is MultiplayerSpawner:
			n3.remove_child(c)
			_orphans.append(c)
	var data: Dictionary = {"t": String(id), "p": local_pos, "y": 0.0, "m": 1.0, "id": -1, "boss": boss}
	if variant == 1:
		data["elite"] = true
	n3.position = local_pos
	if n3.has_method(&"apply_spawn_data"):
		n3.call(&"apply_spawn_data", data)
	n3.position = local_pos
	add_child(n3)
	_instances.append(n3)
	_stats["instances"] = int(_stats["instances"]) + 1
	if boss:
		_stats["bosses"] = int(_stats["bosses"]) + 1
	_sweep(n3, n3)
	if variant == 1 and n3.has_method(&"_apply_hit_flash"):
		n3.call(&"_apply_hit_flash", false)
	elif variant == 2 and n3.has_method(&"_apply_death_char_overlay"):
		n3.call(&"_apply_death_char_overlay")


## Strips gameplay groups / collisions, forces visibility, mutes lights, tracks top_level nodes.
func _sweep(n: Node, inst: Node3D) -> void:
	for g: StringName in n.get_groups():
		if not String(g).begins_with("_"):
			n.remove_from_group(g)
	if n is MultiplayerSynchronizer and n.get_parent() != null:
		n.get_parent().remove_child(n)
		_orphans.append(n)
		return
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0
	if n is Node3D:
		(n as Node3D).visible = true
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		gi.visibility_range_begin = 0.0
		gi.visibility_range_end = 0.0
	if n is Light3D:
		var l := n as Light3D
		l.light_energy = 0.0
		if l is OmniLight3D:
			(l as OmniLight3D).omni_range = minf((l as OmniLight3D).omni_range, 1.0)
		elif l is SpotLight3D:
			(l as SpotLight3D).spot_range = minf((l as SpotLight3D).spot_range, 1.0)
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
		n.set(&"autoplay", false)
		n.call(&"stop")
	if n != inst and n is Node3D and (n as Node3D).top_level and inst != null:
		var known: bool = false
		for e: Array in _top_level:
			if e[0] == n:
				known = true
				break
		if not known:
			var frame := Transform3D(Basis(), inst.global_position)
			var g3: Transform3D = (n as Node3D).global_transform
			# Normalise: express relative to an unscaled frame at the instance (bosses' arenas sit at it).
			_top_level.append([n, inst, frame.affine_inverse() * g3])
	for c: Node in n.get_children():
		_sweep(c, inst)


func _sweep_all() -> void:
	for inst: Node3D in _instances:
		if is_instance_valid(inst):
			_sweep(inst, inst)
	if is_instance_valid(_fx_root):
		_sweep(_fx_root, null)
	_follow_camera()


# ---- FX kit ------------------------------------------------------------------------------

## FX kit calls, projectiles first (every ranged robot), then hit / death FX, then the rest.
## [kind, method, args]: kind "n" = node maker, "m" = material maker (put on a quad).
func _fx_calls() -> Array:
	if not ResourceLoader.exists(FX_PATH):
		return []
	var orange := Color(1.0, 0.45, 0.1)
	var red := Color(1.0, 0.15, 0.1)
	var cyan := Color(0.2, 0.9, 1.0)
	var calls: Array = [
		["n", &"make_projectile", [&"bolt", red, 0.3]],
		["n", &"make_projectile", [&"rocket", orange, 0.4]],
		["n", &"make_projectile", [&"shell", orange, 0.4]],
		["n", &"make_projectile", [&"slag", orange, 0.5]],
		["n", &"make_projectile", [&"water", cyan, 0.4]],
		["n", &"make_spark_burst", [16]],
		["n", &"make_death_explosion", [1.0, orange, false]],
		["n", &"make_death_explosion", [2.0, orange, true]],
		["n", &"make_explosion", [3.0, orange]],
		["n", &"make_scrap_piece", [0.5, orange]],
		["n", &"make_hot_scrap_body", [0.6, orange]],
		["n", &"make_fireball", [1.0]],
		["n", &"make_smoke_puff", [8]],
		["n", &"make_shock_ring", []],
		["n", &"make_scorch_decal", [2.0]],
		["n", &"make_circle_telegraph", [3.0, red]],
		["n", &"make_laser_telegraph", [red, 0.05]],
		["n", &"make_beam", [red, 0.2]],
		["n", &"make_shield_bubble", [2.0, cyan]],
		["n", &"make_holo_wall", [4.0, 3.0, cyan]],
		["n", &"make_neon_sign", ["PREWARM", Color(1.0, 0.2, 0.7), 0.5, false]],
		["n", &"make_neon_sign", ["PREWARM", Color(1.0, 0.2, 0.7), 0.5, true]],
		["n", &"make_holo_panel", []],
		["n", &"make_cable", [Vector3.ZERO, Vector3(2.0, 0.0, 0.0), cyan]],
		["n", &"make_wind_cone", [4.0, 0.5]],
		["n", &"make_spotlight_cone", [4.0, 0.5]],
		["m", &"make_warning_stripes_material", []],
		["m", &"make_shield_hex_material", []],
		["m", &"heat_material", [orange, 0]],
		["m", &"heat_material", [orange, 1]],
		["m", &"heat_material", [orange, 2]],
	]
	return calls


func _fx_build_one(fx: Script, c: Array) -> void:
	if not _script_has(fx, c[1]):
		return
	if not is_instance_valid(_fx_root):
		_fx_root = Node3D.new()
		_fx_root.name = "FX"
		_fx_root.process_mode = Node.PROCESS_MODE_ALWAYS  # particles emit
		_fx_root.position = Vector3(0.0, 0.0, 2.0 * GRID_STEP)
		add_child(_fx_root)
	var i: int = int(_stats["fx"])
	var v: Variant = fx.callv(c[1], c[2])
	if String(c[0]) == "m":
		if v is Material:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(2.0, 2.0)
			q.mesh = qm
			q.material_override = v as Material
			_add_fx(q, i)
			_stats["fx"] = i + 1
		return
	if v is Node3D:
		_add_fx(v as Node3D, i)
		_stats["fx"] = i + 1
	elif v is Node:
		(v as Node).free()


func _add_fx(n: Node3D, i: int) -> void:
	n.position = Vector3(float(i % 8) * GRID_STEP, 0.0, float(i / 8) * GRID_STEP)
	if n is RigidBody3D:
		(n as RigidBody3D).freeze = true
	if n is CollisionObject3D:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	_fx_root.add_child(n)
	_sweep(n, null)
	for c: Node in n.find_children("*", "CollisionObject3D", true, false):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	for p: Node in n.find_children("*", "GPUParticles3D", true, false):
		(p as GPUParticles3D).emitting = true
	for p2: Node in n.find_children("*", "CPUParticles3D", true, false):
		(p2 as CPUParticles3D).emitting = true
	if n is GPUParticles3D:
		(n as GPUParticles3D).emitting = true
	elif n is CPUParticles3D:
		(n as CPUParticles3D).emitting = true


static func _script_has(s: Script, m: StringName) -> bool:
	for d: Dictionary in s.get_script_method_list():
		if StringName(d.get("name", "")) == m:
			return true
	return false


# ---- cleanup -----------------------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for o: Node in _orphans:
			if is_instance_valid(o):
				o.free()
		_orphans.clear()


## Deferred deletion only (queue_free at end of frame, the engine's safe path); hidden first.
func _cleanup() -> void:
	_top_level.clear()
	visible = false
	for inst: Node3D in _instances:
		if is_instance_valid(inst) and not inst.is_queued_for_deletion():
			inst.queue_free()
	_instances.clear()
	if is_instance_valid(_fx_root) and not _fx_root.is_queued_for_deletion():
		_fx_root.queue_free()
	_fx_root = null
	for o: Node in _orphans:
		if is_instance_valid(o) and not o.is_queued_for_deletion():
			o.queue_free()
	_orphans.clear()
	# Any stray children (e.g. FX makers that re-parented) go too.
	for c: Node in get_children():
		if not c.is_queued_for_deletion():
			c.queue_free()
