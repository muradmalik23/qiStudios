extends Node
## Networked enemy projectile / hitscan / telegraph / explosion manager.
## One instance per match at world/EnemyProjectiles on EVERY peer (enemy_mount creates it with the same name),
## group "enemy_projectiles". Host simulates hits and damage; clients get RPCs and simulate visuals only.
## Offline/tests: EnemyBase.get_projectile_fx_node() creates one lazily under current_scene.

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const MAX_SHOTS: int = 256
const PLAYER_HIT_RADIUS: float = 0.55
const PLAYER_CENTER_Y: float = 0.9
const WORLD_MASK: int = 0x01 | 0x04 | 0x10  # WORLD_STATIC | VEHICLES | DYNAMIC_PROPS

var _next_id: int = 1
## Host shots: {id, pos, vel, g, life, dmg, radius, type, kind, color, size, shooter:WeakRef, falloff}
var _shots: Array = []
## Visual shots on every peer: id -> {node, pos, vel, g, life}
var _vis: Dictionary = {}
## Timed visuals: [{node, t, dur, kind, data}]
var _timed: Array = []
var _debris: Array = []
## Delayed local FX calls: [{t: seconds left, fn: Callable}]
var _pending: Array = []

## Global physics-scrap budget (all EnemyProjectiles instances): [{node, t, owner, level}]
const MAX_SCRAP: int = 60
const SCRAP_LIFE: float = 6.0
const SCRAP_COOL_SEC: float = 4.0
const MAX_DEATH_LIGHTS: int = 6
static var _scrap_live: Array = []


func _ready() -> void:
	add_to_group(&"enemy_projectiles")
	process_physics_priority = 10


func is_host() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return true
	return mp.is_server()


func _remote() -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	if mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return not mp.get_peers().is_empty()


func active_shot_count() -> int:
	return _shots.size()


# ------------------------------------------------------------------ host API
## opts: gravity (m/s^2, default 0), radius (AoE m, 0 = direct hit), life (s, 4), color, size (1.0),
## kind (&"bolt"|&"shell"|&"rocket"|&"slag"|&"water"), dmg_type (&"kinetic"), falloff_min (0.35),
## telegraph (bool: draw landing circle for ballistic shells using flight time), push (impulse m/s on hit)
func fire(shooter: Node, from: Vector3, vel: Vector3, damage: float, opts: Dictionary = {}) -> int:
	if not is_host() or not from.is_finite() or not vel.is_finite():
		return 0
	if _shots.size() >= MAX_SHOTS:
		return 0
	var id: int = _next_id
	_next_id += 1
	var color: Color = opts.get("color", Color(1.0, 0.3, 0.15))
	var kind: StringName = StringName(opts.get("kind", &"bolt"))
	var size: float = float(opts.get("size", 1.0))
	var g: float = float(opts.get("gravity", 0.0))
	var life: float = float(opts.get("life", 4.0))
	_shots.append({
		"id": id, "pos": from, "vel": vel, "g": g, "life": life, "dmg": damage,
		"radius": float(opts.get("radius", 0.0)), "type": StringName(opts.get("dmg_type", &"kinetic")),
		"kind": kind, "color": color, "size": size, "falloff": float(opts.get("falloff_min", 0.35)),
		"push": float(opts.get("push", 0.0)),
		"shooter": weakref(shooter) if shooter != null else null,
	})
	if _remote():
		_rpc_spawn_vis.rpc(id, kind, from, vel, g, life, color, size)
	else:
		_rpc_spawn_vis(id, kind, from, vel, g, life, color, size)
	if bool(opts.get("telegraph", false)) and g > 0.0:
		var land: Dictionary = _predict_landing(from, vel, g, life)
		if bool(land.get("ok", false)):
			telegraph_circle(land["pos"], maxf(1.0, float(opts.get("radius", 2.0))), float(land["t"]), Color(1.0, 0.12, 0.08))
	return id


## Instant ray. Returns the player node hit (or null). opts: color, width, dmg_type, spread (rad)
func hitscan(shooter: Node, from: Vector3, to: Vector3, damage: float, opts: Dictionary = {}) -> Node:
	if not is_host() or not from.is_finite() or not to.is_finite():
		return null
	var end: Vector3 = to
	var hit_world: Dictionary = _ray_world(from, to, shooter)
	if not hit_world.is_empty():
		end = hit_world["position"]
	var victim: Node3D = _first_player_on_segment(from, end, PLAYER_HIT_RADIUS)
	if victim != null:
		end = _closest_point_on_segment(from, end, victim.global_position + Vector3(0.0, PLAYER_CENTER_Y, 0.0))
		_apply_player_damage(shooter, victim, damage, StringName(opts.get("dmg_type", &"kinetic")), end)
	var color: Color = opts.get("color", Color(1.0, 0.2, 0.15))
	var width: float = float(opts.get("width", 0.04))
	_broadcast_line(from, end, 0.08, color, width)
	return victim


func telegraph_circle(center: Vector3, radius: float, duration: float, color: Color = Color(1.0, 0.15, 0.1)) -> void:
	if not is_host():
		return
	if _remote():
		_rpc_circle.rpc(center, radius, duration, color)
	else:
		_rpc_circle(center, radius, duration, color)


func telegraph_line(from: Vector3, to: Vector3, duration: float, color: Color = Color(1.0, 0.1, 0.1), width: float = 0.05) -> void:
	if not is_host():
		return
	_broadcast_line(from, to, duration, color, width)


func explosion(center: Vector3, radius: float, color: Color = Color(1.0, 0.5, 0.15)) -> void:
	if not is_host():
		return
	if _remote():
		_rpc_explosion.rpc(center, radius, color)
	else:
		_rpc_explosion(center, radius, color)


func _broadcast_line(from: Vector3, to: Vector3, duration: float, color: Color, width: float) -> void:
	if _remote():
		_rpc_line.rpc(from, to, duration, color, width)
	else:
		_rpc_line(from, to, duration, color, width)


# ------------------------------------------------------------------ RPC (visuals on every peer)
@rpc("authority", "call_local", "unreliable")
func _rpc_spawn_vis(id: int, kind: StringName, from: Vector3, vel: Vector3, g: float, life: float, color: Color, size: float) -> void:
	var host_root: Node3D = _fx_root()
	if host_root == null:
		return
	var n: Node3D = EnemyFXScript.make_projectile(kind, color, size)
	host_root.add_child(n)
	n.global_position = from
	_orient(n, vel)
	_vis[id] = {"node": n, "pos": from, "vel": vel, "g": g, "life": life}


@rpc("authority", "call_local", "unreliable")
func _rpc_impact(id: int, pos: Vector3, radius: float, color: Color) -> void:
	if _vis.has(id):
		var v: Dictionary = _vis[id]
		var node: Node = v["node"]
		if is_instance_valid(node):
			node.queue_free()
		_vis.erase(id)
	_spawn_explosion_local(pos, maxf(radius, 0.6), color)


@rpc("authority", "call_local", "unreliable")
func _rpc_circle(center: Vector3, radius: float, duration: float, color: Color) -> void:
	var host_root: Node3D = _fx_root()
	if host_root == null:
		return
	var n: Node3D = EnemyFXScript.make_circle_telegraph(radius, color)
	host_root.add_child(n)
	n.global_position = center + Vector3(0.0, 0.05, 0.0)
	_timed.append({"node": n, "t": 0.0, "dur": maxf(0.05, duration), "kind": &"circle"})


@rpc("authority", "call_local", "unreliable")
func _rpc_line(from: Vector3, to: Vector3, duration: float, color: Color, width: float) -> void:
	_spawn_line_local(from, to, duration, color, width)


@rpc("authority", "call_local", "unreliable")
func _rpc_explosion(center: Vector3, radius: float, color: Color) -> void:
	_spawn_explosion_local(center, radius, color)


# ------------------------------------------------------------------ local visual helpers (no RPC)
func _spawn_line_local(from: Vector3, to: Vector3, duration: float, color: Color, width: float) -> Node3D:
	var host_root: Node3D = _fx_root()
	if host_root == null or from.distance_squared_to(to) < 1e-4:
		return null
	var n: Node3D = EnemyFXScript.make_laser_telegraph(color, width) if duration >= 0.2 else EnemyFXScript.make_beam(color, width)
	host_root.add_child(n)
	n.global_position = from
	_orient(n, to - from)
	n.scale = Vector3(1.0, 1.0, from.distance_to(to))
	_timed.append({"node": n, "t": 0.0, "dur": maxf(0.03, duration), "kind": &"line"})
	return n


func _spawn_explosion_local(center: Vector3, radius: float, color: Color) -> void:
	var host_root: Node3D = _fx_root()
	if host_root == null:
		return
	var n: Node3D = EnemyFXScript.make_explosion(radius, color)
	host_root.add_child(n)
	n.global_position = center
	_timed.append({"node": n, "t": 0.0, "dur": 0.55, "kind": &"explosion", "radius": radius})


## Local death burst + physics scrap (called on each peer from EnemyBase._present_death).
## scale_k >= 1.8 (bosses) -> multi-stage: staggered pops around the body, then a big final blast.
func spawn_scrap_burst(pos: Vector3, scale_k: float = 1.0, hot_color: Color = Color(1.0, 0.45, 0.1)) -> void:
	var host_root: Node3D = _fx_root()
	if host_root == null or not pos.is_finite():
		return
	var k: float = clampf(scale_k if is_finite(scale_k) else 1.0, 0.3, 6.0)
	if k >= 1.8:
		var pops: int = 4
		for i: int in range(pops):
			var off := Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.4), randf_range(-1.0, 1.0)) * 0.6 * k
			var delay: float = 0.05 + 0.22 * float(i) + randf_range(0.0, 0.08)
			_pending.append({"t": delay, "fn": _death_stage.bind(pos + off, 0.9, hot_color, false, 3)})
		_pending.append({"t": 1.05, "fn": _death_stage.bind(pos + Vector3(0.0, 0.3 * k, 0.0), k, hot_color, true, clampi(int(9.0 * k), 12, 26))})
		_spawn_scorch(pos, 2.2 * k)
		return
	_death_stage(pos, k, hot_color, false, clampi(int(8.0 * k), 3, 12))
	_spawn_scorch(pos, 1.4 * k)


func _death_stage(pos: Vector3, k: float, hot_color: Color, boss: bool, scrap_count: int) -> void:
	var host_root: Node3D = _fx_root()
	if host_root == null:
		return
	var n: Node3D = EnemyFXScript.make_death_explosion(k, hot_color, boss)
	var lights: int = 0
	for e: Dictionary in _timed:
		if StringName(e.get("kind", &"")) == &"death_boom":
			lights += 1
	if lights >= MAX_DEATH_LIGHTS:
		var fl: Node = n.get_node_or_null(^"Flash")
		if fl != null:
			fl.free()
	host_root.add_child(n)
	n.global_position = pos
	_timed.append({"node": n, "t": 0.0, "dur": float(n.get_meta(&"dur", 2.6)), "kind": &"death_boom"})
	_spawn_scrap_bodies(host_root, pos, k, hot_color, scrap_count)


func _spawn_scrap_bodies(host_root: Node3D, pos: Vector3, k: float, hot_color: Color, count: int) -> void:
	for i: int in range(count):
		_trim_scrap(MAX_SCRAP - 1)
		var body: RigidBody3D = EnemyFXScript.make_hot_scrap_body(clampf(k, 0.5, 2.0) * randf_range(0.7, 1.3), hot_color)
		host_root.add_child(body)
		body.global_position = pos + Vector3(randf_range(-0.35, 0.35), randf_range(0.0, 0.5), randf_range(-0.35, 0.35)) * k
		body.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.7, 1.8), randf_range(-1.0, 1.0)).normalized()
		body.linear_velocity = dir * randf_range(4.0, 9.0) * sqrt(k)
		body.angular_velocity = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 14.0
		_scrap_live.append({"node": body, "t": 0.0, "owner": get_instance_id(), "level": 0})


## Free the oldest scrap until at most `keep` remain (global budget).
func _trim_scrap(keep: int) -> void:
	var i: int = 0
	while i < _scrap_live.size():
		if not is_instance_valid(_scrap_live[i]["node"]):
			_scrap_live.remove_at(i)
		else:
			i += 1
	while _scrap_live.size() > maxi(0, keep):
		var old: Dictionary = _scrap_live.pop_front()
		var nd: Node = old["node"]
		if is_instance_valid(nd):
			nd.queue_free()


func active_scrap_count() -> int:
	_trim_scrap(MAX_SCRAP)
	return _scrap_live.size()


func _spawn_scorch(pos: Vector3, radius: float) -> void:
	var host_root: Node3D = _fx_root()
	if host_root == null:
		return
	var ground: Vector3 = pos + Vector3(0.0, -0.6, 0.0)
	var hit: Dictionary = _ray_world(pos + Vector3(0.0, 0.5, 0.0), pos + Vector3(0.0, -4.0, 0.0), null)
	if not hit.is_empty():
		ground = hit["position"]
	var sc: MeshInstance3D = EnemyFXScript.make_scorch_decal(radius)
	host_root.add_child(sc)
	sc.global_position = ground + Vector3(0.0, 0.025, 0.0)
	sc.rotation.y = randf() * TAU
	_timed.append({"node": sc, "t": 0.0, "dur": 9.0, "kind": &"scorch"})


## Generic named FX hook used by EnemyBase._play_fx for unknown kinds (cosmetic; extend freely).
func play_generic_fx(kind: StringName, a: Vector3, b: Vector3, f: float, _s: StringName) -> void:
	match kind:
		&"muzzle":
			_spawn_explosion_local(a, 0.35, Color(1.0, 0.6, 0.2))
		&"tracer":
			_spawn_line_local(a, b, 0.06, Color(1.0, 0.85, 0.4), 0.03)
		&"laser":
			_spawn_line_local(a, b, maxf(0.05, f), Color(1.0, 0.1, 0.1), 0.05)
		&"boom":
			_spawn_explosion_local(a, maxf(0.5, f), Color(1.0, 0.5, 0.15))
		&"scrap":
			spawn_scrap_burst(a, maxf(0.3, f))
		_:
			pass


# ------------------------------------------------------------------ simulation
func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if is_host():
		_step_host(dt)
	_step_vis(dt)


func _process(delta: float) -> void:
	# Clamp so a hitch frame (shader compile, level load) doesn't skip whole effects in one step.
	var d: float = clampf(delta, 0.0, 0.05) if is_finite(delta) else 0.0
	_step_timed(d)
	_step_debris(d)
	_step_pending(d)
	_step_scrap(d)


func _step_pending(delta: float) -> void:
	if _pending.is_empty():
		return
	var due: Array = []
	var i: int = _pending.size() - 1
	while i >= 0:
		var p: Dictionary = _pending[i]
		p["t"] = float(p["t"]) - delta
		if float(p["t"]) <= 0.0:
			due.append(p["fn"])
			_pending.remove_at(i)
		i -= 1
	for fn: Callable in due:
		if fn.is_valid():
			fn.call()


func _step_scrap(delta: float) -> void:
	var me: int = get_instance_id()
	var i: int = _scrap_live.size() - 1
	while i >= 0:
		var s: Dictionary = _scrap_live[i]
		var body: Node3D = s["node"] as Node3D if is_instance_valid(s["node"]) else null
		if body == null:
			_scrap_live.remove_at(i)
			i -= 1
			continue
		if int(s["owner"]) != me:
			i -= 1
			continue
		s["t"] = float(s["t"]) + delta
		var t: float = float(s["t"])
		var lv: int = clampi(int(t / SCRAP_COOL_SEC * float(EnemyFXScript.HEAT_LEVELS - 1)), 0, EnemyFXScript.HEAT_LEVELS - 1)
		if lv != int(s["level"]):
			s["level"] = lv
			var hot: Color = body.get_meta(&"hot_color", Color(1.0, 0.45, 0.1))
			var mat: Material = EnemyFXScript.heat_material(hot, lv)
			for e: Variant in body.get_meta(&"edges", []):
				if is_instance_valid(e) and e is MeshInstance3D:
					(e as MeshInstance3D).material_override = mat
		var left: float = SCRAP_LIFE - t
		if left < 0.5:
			var sc: float = maxf(0.01, left / 0.5)
			for c: Node in body.get_children():
				if c is MeshInstance3D:
					(c as MeshInstance3D).scale = Vector3.ONE * sc
		if left <= 0.0 or body.global_position.y < -200.0:
			body.queue_free()
			_scrap_live.remove_at(i)
		i -= 1


func _exit_tree() -> void:
	# Drop this instance's scrap from the global budget (nodes die with the world).
	var me: int = get_instance_id()
	var i: int = _scrap_live.size() - 1
	while i >= 0:
		if int(_scrap_live[i].get("owner", 0)) == me:
			_scrap_live.remove_at(i)
		i -= 1


func _step_host(dt: float) -> void:
	var i: int = _shots.size() - 1
	while i >= 0:
		var s: Dictionary = _shots[i]
		var p0: Vector3 = s["pos"]
		var v: Vector3 = s["vel"]
		v.y -= float(s["g"]) * dt
		var p1: Vector3 = p0 + v * dt
		s["vel"] = v
		s["life"] = float(s["life"]) - dt
		var shooter: Node = null
		if s["shooter"] != null:
			shooter = (s["shooter"] as WeakRef).get_ref() as Node
		var impact: bool = false
		var impact_pos: Vector3 = p1
		var victim: Node3D = _first_player_on_segment(p0, p1, PLAYER_HIT_RADIUS + 0.12 * float(s["size"]))
		var w: Dictionary = _ray_world(p0, p1, shooter)
		if not w.is_empty():
			var wp: Vector3 = w["position"]
			if victim == null or p0.distance_squared_to(wp) < p0.distance_squared_to(victim.global_position):
				victim = null
				impact = true
				impact_pos = wp
		if victim != null:
			impact = true
			impact_pos = _closest_point_on_segment(p0, p1, victim.global_position + Vector3(0.0, PLAYER_CENTER_Y, 0.0))
		if not impact and float(s["life"]) <= 0.0:
			impact = float(s["radius"]) > 0.0
			impact_pos = p1
			if not impact:
				_end_shot(i, s, p1, false)
				i -= 1
				continue
		if impact:
			var radius: float = float(s["radius"])
			if radius > 0.0:
				_aoe(shooter, impact_pos, radius, float(s["dmg"]), s["type"], float(s["falloff"]), float(s["push"]))
			elif victim != null:
				_apply_player_damage(shooter, victim, float(s["dmg"]), s["type"], impact_pos)
				if float(s["push"]) > 0.0:
					_push(shooter, victim, v.normalized() * float(s["push"]))
			_end_shot(i, s, impact_pos, true)
		else:
			s["pos"] = p1
		i -= 1


func _end_shot(index: int, s: Dictionary, pos: Vector3, exploded: bool) -> void:
	_shots.remove_at(index)
	var radius: float = float(s["radius"]) if exploded else 0.0
	var color: Color = s["color"]
	if _remote():
		_rpc_impact.rpc(int(s["id"]), pos, radius if radius > 0.0 else (0.45 if exploded else 0.0), color)
	else:
		_rpc_impact(int(s["id"]), pos, radius if radius > 0.0 else (0.45 if exploded else 0.0), color)


func _step_vis(dt: float) -> void:
	var dead: Array = []
	for id: Variant in _vis.keys():
		var v: Dictionary = _vis[id]
		var node: Node3D = v["node"]
		if not is_instance_valid(node):
			dead.append(id)
			continue
		var vel: Vector3 = v["vel"]
		vel.y -= float(v["g"]) * dt
		var p: Vector3 = (v["pos"] as Vector3) + vel * dt
		v["vel"] = vel
		v["pos"] = p
		v["life"] = float(v["life"]) - dt
		node.global_position = p
		_orient(node, vel)
		# Clients: hide on own world hit / expiry (host impact RPC also removes it).
		if float(v["life"]) <= -0.3 or (not is_host() and p.y < -50.0):
			node.queue_free()
			dead.append(id)
	for id2: Variant in dead:
		_vis.erase(id2)


func _step_timed(delta: float) -> void:
	var i: int = _timed.size() - 1
	while i >= 0:
		var e: Dictionary = _timed[i]
		var node: Node3D = e["node"]
		if not is_instance_valid(node):
			_timed.remove_at(i)
			i -= 1
			continue
		e["t"] = float(e["t"]) + delta
		var k: float = clampf(float(e["t"]) / float(e["dur"]), 0.0, 1.0)
		match StringName(e["kind"]):
			&"circle":
				EnemyFXScript.set_telegraph_progress(node, k)
				node.visible = true
			&"line":
				if float(e["dur"]) >= 0.2:
					EnemyFXScript.step_laser_telegraph(node, k, float(e["t"]))
			&"death_boom":
				EnemyFXScript.step_death_explosion(node, float(e["t"]))
			&"scorch":
				var smi: MeshInstance3D = node as MeshInstance3D
				if smi != null and smi.material_override is StandardMaterial3D:
					var sm: StandardMaterial3D = smi.material_override
					sm.albedo_color.a = 0.75 * clampf((1.0 - k) / 0.4, 0.0, 1.0)
			&"explosion":
				var r: float = float(e.get("radius", 1.0))
				var core: Node3D = node.get_node_or_null("Core") as Node3D
				var shell: Node3D = node.get_node_or_null("Shell") as Node3D
				var light: OmniLight3D = node.get_node_or_null("Flash") as OmniLight3D
				if core != null:
					core.scale = Vector3.ONE * maxf(0.01, r * 0.45 * (1.0 - k))
				if shell != null:
					shell.scale = Vector3.ONE * maxf(0.01, r * lerpf(0.3, 1.0, sqrt(k)))
					var mi: MeshInstance3D = shell as MeshInstance3D
					if mi != null and mi.material_override is StandardMaterial3D:
						var m: StandardMaterial3D = mi.material_override
						m.albedo_color.a = 0.55 * (1.0 - k)
				if light != null:
					light.light_energy = 6.0 * maxf(0.0, 1.0 - k * 2.5)
		if float(e["t"]) >= float(e["dur"]):
			node.queue_free()
			_timed.remove_at(i)
		i -= 1


func _step_debris(delta: float) -> void:
	var dt: float = minf(delta, 0.1)
	var i: int = _debris.size() - 1
	while i >= 0:
		var d: Dictionary = _debris[i]
		var mi: Node3D = d["node"]
		if not is_instance_valid(mi):
			_debris.remove_at(i)
			i -= 1
			continue
		d["t"] = float(d["t"]) + dt
		var vel: Vector3 = d["vel"]
		vel.y -= 18.0 * dt
		var p: Vector3 = mi.global_position + vel * dt
		if p.y < float(d["floor"]):
			p.y = float(d["floor"])
			vel = Vector3(vel.x * 0.5, absf(vel.y) * 0.3, vel.z * 0.5)
		d["vel"] = vel
		mi.global_position = p
		mi.rotation += (d["spin"] as Vector3) * dt * clampf(vel.length() / 6.0, 0.0, 1.0)
		var left: float = float(d["dur"]) - float(d["t"])
		if left < 0.4:
			mi.scale = Vector3.ONE * maxf(0.01, left / 0.4)
		if left <= 0.0:
			mi.queue_free()
			_debris.remove_at(i)
		i -= 1


# ------------------------------------------------------------------ helpers
func _fx_root() -> Node3D:
	if not is_inside_tree():
		return null
	var p: Node = get_parent()
	if p is Node3D:
		return p as Node3D
	var cs: Node = get_tree().current_scene
	if cs is Node3D:
		return cs as Node3D
	# Fallback: own Node3D holder
	var holder: Node3D = get_node_or_null("FxHolder") as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = "FxHolder"
		add_child(holder)
	return holder


func _orient(n: Node3D, dir: Vector3) -> void:
	if dir.length_squared() < 1e-6 or not n.is_inside_tree():
		return
	var d: Vector3 = dir.normalized()
	var up: Vector3 = Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	n.look_at(n.global_position + d, up)


func _players() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_inside_tree():
		return out
	var grp: StringName = &"player"
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if "life_state" in n:
			grp = &"player_alive"
			break
	for n2: Node in get_tree().get_nodes_in_group(grp):
		if n2 is Node3D and is_instance_valid(n2) and (n2 as Node3D).is_inside_tree():
			if n2.has_method(&"is_alive") and not bool(n2.call(&"is_alive")):
				continue
			out.append(n2 as Node3D)
	return out


func _first_player_on_segment(a: Vector3, b: Vector3, radius: float) -> Node3D:
	var best: Node3D = null
	var best_t: float = INF
	for p: Node3D in _players():
		var c: Vector3 = p.global_position + Vector3(0.0, PLAYER_CENTER_Y, 0.0)
		var cp: Vector3 = _closest_point_on_segment(a, b, c)
		# Treat the player as a vertical capsule ~1.8 m: compare horizontal distance and vertical span.
		var dxz: float = Vector2(cp.x - c.x, cp.z - c.z).length()
		var dy: float = absf(cp.y - c.y)
		if dxz <= radius and dy <= 0.95:
			var t: float = a.distance_squared_to(cp)
			if t < best_t:
				best_t = t
				best = p
	return best


static func _closest_point_on_segment(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab: Vector3 = b - a
	var l2: float = ab.length_squared()
	if l2 < 1e-8:
		return a
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return a + ab * t


func _ray_world(a: Vector3, b: Vector3, shooter: Node) -> Dictionary:
	if not is_inside_tree():
		return {}
	var w: Viewport = get_viewport()
	if w == null or w.world_3d == null:
		return {}
	var space: PhysicsDirectSpaceState3D = w.world_3d.direct_space_state
	if space == null:
		return {}
	var excl: Array[RID] = []
	if shooter is CollisionObject3D and is_instance_valid(shooter):
		excl.append((shooter as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(a, b, WORLD_MASK, excl)
	q.collide_with_areas = false
	return space.intersect_ray(q)


func _apply_player_damage(shooter: Node, victim: Node, amount: float, dmg_type: StringName, pos: Vector3) -> void:
	if shooter != null and is_instance_valid(shooter) and shooter.has_method(&"damage_player"):
		shooter.call(&"damage_player", victim, amount, dmg_type, pos)
		return
	# Shooter already freed: call the player API directly (ARCHITECTURE §4 order; legacy detected by Combat).
	if victim.has_method(&"apply_damage"):
		victim.call(&"apply_damage", amount, dmg_type, null, pos)


func _push(shooter: Node, victim: Node, impulse: Vector3) -> void:
	if shooter != null and is_instance_valid(shooter) and shooter.has_method(&"push_player"):
		shooter.call(&"push_player", victim, impulse)


func _aoe(shooter: Node, center: Vector3, radius: float, dmg: float, dmg_type: StringName, falloff_min: float, push: float) -> void:
	for p: Node3D in _players():
		var pp: Vector3 = p.global_position + Vector3(0.0, PLAYER_CENTER_Y, 0.0)
		var d: float = center.distance_to(pp)
		if d > radius:
			continue
		var k: float = lerpf(1.0, clampf(falloff_min, 0.0, 1.0), clampf(d / maxf(radius, 0.01), 0.0, 1.0))
		# LOS: splash doesn't pass through walls (world layer 1 only). Big blasts (radius >= AOE_BIG_RADIUS)
		# leak 25% damage around cover and don't push; small splash is fully blocked.
		if _aoe_blocked(shooter, center + Vector3(0.0, 0.5, 0.0), pp):
			if radius < AOE_BIG_RADIUS:
				continue
			_apply_player_damage(shooter, p, dmg * k * AOE_COVER_LEAK, dmg_type, pp)
			continue
		_apply_player_damage(shooter, p, dmg * k, dmg_type, pp)
		if push > 0.0:
			var dir: Vector3 = (pp - center)
			dir.y = maxf(dir.y, 0.4)
			_push(shooter, p, dir.normalized() * push * k)


const AOE_BIG_RADIUS: float = 4.0
const AOE_COVER_LEAK: float = 0.25


func _aoe_blocked(shooter: Node, a: Vector3, b: Vector3) -> bool:
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var w: World3D = vp.find_world_3d() if vp != null else null
	if w == null or w.direct_space_state == null:
		return false
	var excl: Array[RID] = []
	if shooter is CollisionObject3D and is_instance_valid(shooter):
		excl.append((shooter as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(a, b, 0x01, excl)
	q.collide_with_areas = false
	return not w.direct_space_state.intersect_ray(q).is_empty()


func _predict_landing(from: Vector3, vel: Vector3, g: float, life: float) -> Dictionary:
	var p: Vector3 = from
	var v: Vector3 = vel
	var t: float = 0.0
	var step: float = 1.0 / 60.0
	while t < life:
		v.y -= g * step
		var np: Vector3 = p + v * step
		var hit: Dictionary = _ray_world(p, np, null)
		if not hit.is_empty():
			return {"ok": true, "pos": hit["position"], "t": t}
		p = np
		t += step
	return {"ok": false}


## Utility for ballistic shooters: launch velocity to hit `to` from `from` with flight time `t`.
static func ballistic_velocity(from: Vector3, to: Vector3, g: float, t: float) -> Vector3:
	var tt: float = maxf(0.1, t)
	var d: Vector3 = to - from
	return Vector3(d.x / tt, (d.y + 0.5 * g * tt * tt) / tt, d.z / tt)
