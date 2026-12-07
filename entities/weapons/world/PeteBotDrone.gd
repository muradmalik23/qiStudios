extends StaticBody3D
## Pete-Bot Sidekick Drone (gadget #13). Owner: Weapons worker F.
## Host: simulates follow / turret / taunt / life and replicates to clients through the rig.
## Clients: the same script runs as a cosmetic replica (is_replica = true) that interpolates state packets.
##
## Collision: the drone sits on PLAYER_BODY (layer 2) with mask 0. Enemy projectiles (mask PROJ_ENEMY includes
## PLAYER_BODY) hit it and call apply_damage, but player projectiles / player bodies ignore it, so it never blocks
## the squad's own shots. Group `player_faction_decoy` + `apply_damage` + `is_alive` make robots able to shoot it.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const WORLD_MODELS_PATH := "res://entities/weapons/viewmodels/WorldModels.gd"
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"

const NET_KIND := &"petebot"
const STATE_HZ := 12.0
const HOVER_HEIGHT := 2.2          # above the owner's feet
const MIN_GROUND_CLEARANCE := 1.3
const MAX_SPEED := 16.0
const TELEPORT_DIST := 30.0
const RETARGET_SEC := 0.2
const HAMMER_EMOTE_SEC := 0.9
const COLOR_TRACER := Color(1.0, 0.78, 0.25)

signal expired(reason: StringName)

# ---- configuration (set by setup()) ----
var rig: Node = null
var ctx: Object = null
var owner_player: Node3D = null
var owner_peer: int = 1
var uid: int = 0
var is_free: bool = false            # solo "free" drone (not from a gadget slot)
var side: float = 1.0                # +1 behind-right shoulder, -1 behind-left (Pete's Posse 2nd drone)
var is_replica: bool = false
var manual_sim: bool = false         # tests drive sim_step() themselves

var turret_damage: float = 12.0
var turret_rpm: float = 400.0
var life_sec: float = 45.0
var max_hp: float = 300.0
var follow_m: float = 3.0
var taunt_radius: float = 10.0
var taunt_sec: float = 3.0
var taunt_every: float = 15.0
var range_m: float = 30.0
var dmg_type: StringName = &"kinetic"

# ---- runtime ----
var hp: float = 300.0
var life_left: float = 45.0
var age: float = 0.0
var dead: bool = false
var current_target: Node3D = null
var shots_fired: int = 0
var damage_dealt_total: float = 0.0
var kills: int = 0
var taunts_applied: int = 0
var taunt_pulses: int = 0

var _fire_cd: float = 0.0
var _retarget_cd: float = 0.0
var _taunt_cd: float = 0.0
var _ground_cd: float = 0.0
var _ground_y: float = NAN
var _state_cd: float = 0.0
var _vel: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _hammer_t: float = 0.0
var _firing_vis: float = 0.0
var _aim_point: Vector3 = Vector3.ZERO
var _bob_t: float = 0.0
var _vis_tracer_cd: float = 0.0
# replica interpolation
var _net_pos: Vector3 = Vector3.ZERO
var _net_yaw: float = 0.0
var _net_has: bool = false

var model: Node3D = null
var _rotors: Array[Node3D] = []
var _hammer: Node3D = null
var _muzzle: Node3D = null
var _uses_world_models: bool = false
var _wm: GDScript = null
var _wm_anim: bool = false
var _wm_hammer: bool = false


func setup(init: Dictionary) -> void:
	rig = init.get("rig", rig)
	ctx = init.get("ctx", ctx)
	var o: Variant = init.get("owner", null)
	if o is Node3D:
		owner_player = o
	owner_peer = int(init.get("owner_peer", owner_peer))
	uid = int(init.get("uid", uid))
	is_free = bool(init.get("free", false))
	side = -1.0 if float(init.get("side", 1.0)) < 0.0 else 1.0
	is_replica = bool(init.get("replica", false))
	manual_sim = bool(init.get("manual_sim", manual_sim))
	var p: Dictionary = init.get("params", {})
	turret_damage = float(p.get("turret_damage", turret_damage))
	turret_rpm = maxf(1.0, float(p.get("turret_rpm", turret_rpm)))
	life_sec = float(p.get("life_sec", life_sec))
	max_hp = float(p.get("hp", max_hp))
	follow_m = float(p.get("follow_m", follow_m))
	taunt_radius = float(p.get("taunt_radius", taunt_radius))
	taunt_sec = float(p.get("taunt_sec", taunt_sec))
	taunt_every = maxf(0.5, float(p.get("taunt_every", taunt_every)))
	range_m = float(p.get("range_m", range_m))
	dmg_type = StringName(str(init.get("damage_type", dmg_type)))
	hp = max_hp
	life_left = life_sec
	_taunt_cd = 0.0   # first taunt pulse fires on deploy
	if init.has("pos"):
		_net_pos = init["pos"]
		_net_has = true
		if is_inside_tree():
			global_position = init["pos"]
		else:
			position = init["pos"]
	_yaw = float(init.get("yaw", 0.0))
	_net_yaw = _yaw
	set_meta(&"owner_peer", owner_peer)


func _ready() -> void:
	name = "PeteBot_%d" % uid if uid != 0 else name
	collision_layer = 0x02   # PLAYER_BODY
	collision_mask = 0
	if not is_replica:
		add_to_group(&"player_faction_decoy")
		add_to_group(&"pete_bot")
	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.38
	shape.shape = sph
	add_child(shape)
	_build_model()
	rotation = Vector3(0.0, _yaw, 0.0)
	if not is_replica:
		_ground_y = _sample_ground(global_position)
		_net_send_spawn()


# --------------------------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------------------------

func is_alive() -> bool:
	return not dead


func get_owner_peer_id() -> int:
	return owner_peer


func get_hp_ratio() -> float:
	return clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)


## Same tolerant signature as EnemyBase / PlayerController:
##   apply_damage(amount, hit_pos:Vector3, source:Node, type:StringName, wp:bool) or apply_damage(amount, type, source, hit_pos)
func apply_damage(amount: float, arg2: Variant = Vector3.ZERO, arg3: Variant = null, arg4: Variant = &"kinetic", _wp: bool = false) -> float:
	if dead or is_replica or not is_finite(amount) or amount <= 0.0:
		return 0.0
	if not _is_authority():
		return 0.0
	var source: Node = arg3 as Node if (is_instance_valid(arg3) and arg3 is Node) else null
	if source != null and (source.is_in_group(&"player") or source.is_in_group(&"player_faction_decoy")):
		return 0.0   # no friendly fire on the sidekick
	var dealt: float = minf(hp, amount)
	hp -= dealt
	if hp <= 0.0:
		hp = 0.0
		expire(&"destroyed")
	return dealt


func expire(reason: StringName = &"expired") -> void:
	if dead:
		return
	dead = true
	current_target = null
	if not is_replica:
		_net_send(NET_KIND, {"ev": "despawn", "uid": uid, "reason": str(reason), "pos": global_position if is_inside_tree() else position}, true)
	play_despawn_fx(reason)
	expired.emit(reason)
	collision_layer = 0
	if is_inside_tree():
		remove_from_group(&"player_faction_decoy")
		if not FX.is_headless():
			var tw := create_tween()
			tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.25)
			tw.tween_callback(queue_free)
		else:
			queue_free()
	else:
		queue_free()


# --------------------------------------------------------------------------------------------
# Simulation
# --------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_replica:
		_replica_tick(delta)
		return
	if manual_sim:
		return
	sim_step(delta)


func _process(delta: float) -> void:
	_animate(delta)


func sim_step(delta: float) -> void:
	if dead or delta <= 0.0:
		return
	age += delta
	life_left -= delta
	if life_left <= 0.0:
		life_left = 0.0
		expire(&"timeout")
		return
	if owner_player == null or not is_instance_valid(owner_player) or not owner_player.is_inside_tree():
		expire(&"owner_gone")
		return
	_tick_follow(delta)
	_tick_taunt(delta)
	_tick_turret(delta)
	if _hammer_t > 0.0:
		_hammer_t = maxf(0.0, _hammer_t - delta)
	_state_cd -= delta
	if _state_cd <= 0.0:
		_state_cd = 1.0 / STATE_HZ
		_net_send_state()


func get_follow_target() -> Vector3:
	var opos: Vector3 = owner_player.global_position
	var fwd: Vector3 = _owner_forward()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	# Behind-right shoulder, exactly follow_m metres away horizontally.
	var off: Vector3 = (right * 0.55 * side - fwd * 0.835).normalized() * follow_m
	return opos + off + Vector3(0.0, HOVER_HEIGHT, 0.0)


func _tick_follow(delta: float) -> void:
	var goal: Vector3 = get_follow_target()
	_bob_t += delta
	goal.y += sin(_bob_t * 2.1) * 0.12
	_ground_cd -= delta
	if _ground_cd <= 0.0:
		_ground_cd = 0.25
		var gy: float = _sample_ground(Vector3(goal.x, goal.y + 2.0, goal.z))
		if is_finite(gy):
			_ground_y = gy
	if is_finite(_ground_y):
		goal.y = maxf(goal.y, _ground_y + MIN_GROUND_CLEARANCE)
	var pos: Vector3 = global_position
	if pos.distance_to(goal) > TELEPORT_DIST:
		global_position = goal
		_vel = Vector3.ZERO
		return
	var desired: Vector3 = (goal - pos) * 5.0
	if desired.length() > MAX_SPEED:
		desired = desired.normalized() * MAX_SPEED
	_vel = _vel.lerp(desired, clampf(delta * 8.0, 0.0, 1.0))
	global_position = pos + _vel * delta
	# Face the target if any, otherwise the owner's facing.
	var look: Vector3 = _owner_forward()
	if current_target != null and is_instance_valid(current_target):
		look = current_target.global_position - global_position
	look.y = 0.0
	if look.length_squared() > 0.0001:
		var want: float = atan2(-look.x, -look.z)
		_yaw = lerp_angle(_yaw, want, clampf(delta * 10.0, 0.0, 1.0))
	rotation = Vector3(0.0, _yaw, _vel.x * -0.02)


func _tick_taunt(delta: float) -> void:
	_taunt_cd -= delta
	if _taunt_cd > 0.0:
		return
	_taunt_cd += taunt_every
	taunt_pulses += 1
	var n: int = 0
	for e in _enemies_in_radius(global_position, taunt_radius):
		_apply_status(e, &"taunt", {"node": self, "sec": taunt_sec})
		n += 1
	taunts_applied += n
	play_taunt_fx()
	if n > 0:
		_net_send(NET_KIND, {"ev": "taunt", "uid": uid}, false)


func _tick_turret(delta: float) -> void:
	_retarget_cd -= delta
	if current_target != null and not _target_valid(current_target, range_m + 2.0):
		current_target = null
	if _retarget_cd <= 0.0 or current_target == null:
		_retarget_cd = RETARGET_SEC
		current_target = _pick_target()
	var interval: float = 60.0 / turret_rpm
	if current_target == null:
		_fire_cd = maxf(_fire_cd - delta, 0.0)
		_firing_vis = maxf(_firing_vis - delta, 0.0)
		return
	_fire_cd -= delta
	var guard: int = 0
	while _fire_cd <= 0.0 and current_target != null and guard < 8:
		guard += 1
		_fire_cd += interval
		_fire_once(current_target)
		if current_target != null and not _target_valid(current_target, range_m + 2.0):
			current_target = null


func _fire_once(t: Node3D) -> void:
	var hit_pos: Vector3 = _aim_pos(t)
	_aim_point = hit_pos
	shots_fired += 1
	_firing_vis = 0.25
	var was_alive: bool = _is_target_alive(t)
	var res: Dictionary = {}
	if ctx != null and ctx.has_method(&"deal_damage"):
		res = ctx.deal_damage(t, turret_damage, dmg_type, hit_pos, false, {"via": self, "weapon": &"pete_bot_drone"})
	elif t.has_method(&"apply_damage"):
		var d: Variant = t.apply_damage(turret_damage, hit_pos, owner_player, dmg_type, false)
		res = {"dealt": float(d) if (d is float or d is int) else turret_damage}
	damage_dealt_total += float(res.get("dealt", 0.0))
	var killed: bool = bool(res.get("killed", false)) or (was_alive and not _is_target_alive(t))
	if killed:
		kills += 1
		_hammer_t = HAMMER_EMOTE_SEC
		play_kill_fx(hit_pos)
		_net_send(NET_KIND, {"ev": "kill", "uid": uid, "pos": hit_pos}, true)
	_draw_shot(hit_pos)


func _pick_target() -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	var me: Vector3 = global_position
	for e in _enemies_in_radius(me, range_m):
		var d: float = me.distance_squared_to(e.global_position)
		if d >= best_d:
			continue
		if not _has_los(me, _aim_pos(e), e):
			continue
		best = e
		best_d = d
	return best


func _target_valid(t: Node3D, r: float) -> bool:
	if t == null or not is_instance_valid(t) or not t.is_inside_tree():
		return false
	if not _is_target_alive(t):
		return false
	return global_position.distance_to(t.global_position) <= r


static func _is_target_alive(t: Node) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if "is_dead" in t and bool(t.get("is_dead")):
		return false
	if t.has_method(&"is_alive"):
		return bool(t.call(&"is_alive"))
	return true


func _enemies_in_radius(center: Vector3, r: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e: Node3D = n as Node3D
		if e == null or not e.is_inside_tree() or not _is_target_alive(e):
			continue
		if center.distance_to(e.global_position) <= r:
			out.append(e)
	return out


func _aim_pos(t: Node3D) -> Vector3:
	if t.has_method(&"get_eye_position"):
		var v: Variant = t.call(&"get_eye_position")
		if v is Vector3 and (v as Vector3).is_finite():
			return (v as Vector3).lerp(t.global_position, 0.35)
	return t.global_position + Vector3(0.0, 0.9, 0.0)


func _has_los(from: Vector3, to: Vector3, target: Node) -> bool:
	if not is_inside_tree():
		return true
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, 0x01)   # WORLD_STATIC occludes
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return true
	return hit.get("collider") == target


func _apply_status(e: Node, status: StringName, p: Dictionary) -> void:
	if ctx != null and ctx.has_method(&"apply_status"):
		ctx.apply_status(e, status, p)
		return
	if status == &"taunt":
		if e.has_method(&"apply_taunt"):
			e.call(&"apply_taunt", self, float(p.get("sec", taunt_sec)))
		else:
			e.set_meta(&"pve_taunt_target", self)
			e.set_meta(&"pve_taunt_until", Time.get_ticks_msec() + int(float(p.get("sec", taunt_sec)) * 1000.0))


func _owner_forward() -> Vector3:
	var f: Vector3 = Vector3.FORWARD
	if owner_player != null and is_instance_valid(owner_player):
		if owner_player.has_method(&"get_aim_direction"):
			var v: Variant = owner_player.call(&"get_aim_direction")
			if v is Vector3:
				f = v
		else:
			f = -owner_player.global_transform.basis.z
	f.y = 0.0
	if f.length_squared() < 0.0001:
		return Vector3.FORWARD
	return f.normalized()


func _is_authority() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	return mp == null or mp.multiplayer_peer == null or mp.is_server()


func _sample_ground(from: Vector3) -> float:
	if is_inside_tree():
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(from + Vector3(0.0, 1.0, 0.0), from - Vector3(0.0, 60.0, 0.0), 0x01)
			q.exclude = [get_rid()]
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				return (hit["position"] as Vector3).y
	return osm_ground_height(from)


static func script_has(s: Script, fn: String) -> bool:
	if s == null:
		return false
	for m in s.get_script_method_list():
		if str(m.get("name", "")) == fn:
			return true
	return false


static func osm_ground_height(p: Vector3) -> float:
	if not ResourceLoader.exists(OSM_LOADER_PATH):
		return NAN
	var s: Script = load(OSM_LOADER_PATH)
	if s == null:
		return NAN
	for m in s.get_script_method_list():
		if str(m.get("name", "")) == "get_ground_height":
			var v: Variant = s.call(&"get_ground_height", Vector2(p.x, p.z))
			if v is float:
				return v
	return NAN


# --------------------------------------------------------------------------------------------
# Networking (host -> clients)
# --------------------------------------------------------------------------------------------

func _net_send_spawn() -> void:
	_net_send(NET_KIND, {
		"ev": "spawn", "uid": uid, "pos": global_position, "yaw": _yaw, "owner_peer": owner_peer,
		"free": is_free, "life": life_left, "hp": hp, "max_hp": max_hp,
	}, true)


func _net_send_state() -> void:
	var aiming: bool = current_target != null
	_net_send(NET_KIND, {
		"ev": "state", "uid": uid, "p": global_position, "y": _yaw, "f": aiming,
		"a": _aim_point, "hp": hp, "h": _hammer_t > 0.0,
	}, false)


func _net_send(kind: StringName, data: Dictionary, reliable: bool) -> void:
	# Teardown-safe: the rig (or its player) may already be freed when we expire in the same frame.
	# Never pass a freed object into a typed parameter (that is a script error in Godot 4).
	if rig == null or not is_instance_valid(rig):
		rig = null
		return
	send_net(rig, kind, data, reliable)


## Shared by all F world entities. Uses the rig's replicate_world / replicate_world_state when present.
## `r` is deliberately untyped so a freed instance is rejected here instead of erroring at the call.
static func send_net(r, kind: StringName, data: Dictionary, reliable: bool) -> void:
	if r == null or not is_instance_valid(r) or not (r is Node) or not (r as Node).is_inside_tree():
		return
	var mp: MultiplayerAPI = r.multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if not mp.is_server() or mp.get_peers().is_empty():
		return
	var beh: String = _behavior_for_kind(kind)
	if not data.has("behavior"):
		data["behavior"] = beh
	# B's rig API: replicate_world(kind, data, behavior) reliable; replicate_world_state(kind, uid, data, behavior)
	# unreliable (we throttle to <= 12 Hz). Both go to remote peers only (never echoed to the host).
	if reliable:
		if r.has_method(&"replicate_world"):
			r.call(&"replicate_world", kind, data, StringName(beh))
	else:
		if r.has_method(&"replicate_world_state"):
			r.call(&"replicate_world_state", kind, int(data.get("uid", 0)), data, StringName(beh))
		elif r.has_method(&"replicate_world"):
			r.call(&"replicate_world", kind, data, StringName(beh))


static func _behavior_for_kind(kind: StringName) -> String:
	match kind:
		&"petebot":
			return "deploy_drone"
		&"detour_wall":
			return "deploy_wall"
		_:
			return "throwable"


## Client replica: apply a packet.
func apply_net(data: Dictionary) -> void:
	var ev: String = str(data.get("ev", "state"))
	match ev:
		"state":
			if data.has("p"):
				_net_pos = data["p"]
				_net_has = true
			_net_yaw = float(data.get("y", _net_yaw))
			hp = float(data.get("hp", hp))
			if bool(data.get("f", false)):
				_firing_vis = 0.3
				_aim_point = data.get("a", _aim_point)
			if bool(data.get("h", false)) and _hammer_t <= 0.0:
				_hammer_t = HAMMER_EMOTE_SEC
		"kill":
			_hammer_t = HAMMER_EMOTE_SEC
			play_kill_fx(data.get("pos", global_position))
		"taunt":
			play_taunt_fx()
		"despawn":
			expire(StringName(str(data.get("reason", "expired"))))


func _replica_tick(delta: float) -> void:
	if dead or not _net_has:
		return
	var pos: Vector3 = global_position
	if pos.distance_to(_net_pos) > TELEPORT_DIST:
		global_position = _net_pos
	else:
		global_position = pos.lerp(_net_pos, clampf(delta * 10.0, 0.0, 1.0))
	_yaw = lerp_angle(_yaw, _net_yaw, clampf(delta * 10.0, 0.0, 1.0))
	rotation = Vector3(0.0, _yaw, 0.0)
	if _hammer_t > 0.0:
		_hammer_t = maxf(0.0, _hammer_t - delta)
	if _firing_vis > 0.0:
		_firing_vis -= delta
		_vis_tracer_cd -= delta
		if _vis_tracer_cd <= 0.0:
			_vis_tracer_cd = 60.0 / turret_rpm
			_draw_shot(_aim_point + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)))


# --------------------------------------------------------------------------------------------
# Visuals
# --------------------------------------------------------------------------------------------

func _build_model() -> void:
	if ResourceLoader.exists(WORLD_MODELS_PATH):
		_wm = load(WORLD_MODELS_PATH) as GDScript
	if script_has(_wm, "build_pete_bot"):
		var m: Variant = _wm.call(&"build_pete_bot", true)
		if m is Node3D:
			model = m
			_uses_world_models = true
			_wm_anim = script_has(_wm, "animate_prop")
			_wm_hammer = script_has(_wm, "pose_pete_hammer")
	if model == null:
		model = _build_fallback_model()
	model.name = "Model"
	add_child(model)
	for i in 4:
		var r: Node3D = model.find_child("Rotor%d" % i, true, false) as Node3D
		if r != null:
			_rotors.append(r)
	_hammer = model.find_child("Hammer", true, false) as Node3D
	_muzzle = model.find_child("Muzzle", true, false) as Node3D


func _build_fallback_model() -> Node3D:
	var root := Node3D.new()
	var skin := _mat(Color(0.93, 0.74, 0.58), 0.0, 0.7)
	var gold := _mat(Color(0.81, 0.72, 0.57), 0.6, 0.35)
	var black := _mat(Color(0.05, 0.05, 0.06), 0.4, 0.5)
	var head := _mi(root, SphereMesh.new(), Vector3(0, 0, 0), skin)
	(head.mesh as SphereMesh).radius = 0.17
	(head.mesh as SphereMesh).height = 0.36
	var hat := _mi(root, SphereMesh.new(), Vector3(0, 0.08, 0), gold)
	(hat.mesh as SphereMesh).radius = 0.18
	(hat.mesh as SphereMesh).height = 0.2
	(hat.mesh as SphereMesh).is_hemisphere = true
	var brim := _mi(root, CylinderMesh.new(), Vector3(0, 0.08, -0.04), gold)
	(brim.mesh as CylinderMesh).top_radius = 0.23
	(brim.mesh as CylinderMesh).bottom_radius = 0.23
	(brim.mesh as CylinderMesh).height = 0.02
	for i in 4:
		var a: float = PI * 0.25 + i * PI * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var arm := _mi(root, BoxMesh.new(), dir * 0.2 + Vector3(0, 0.02, 0), black)
		(arm.mesh as BoxMesh).size = Vector3(0.26, 0.03, 0.04)
		arm.rotation.y = -a
		var rotor := Node3D.new()
		rotor.name = "Rotor%d" % i
		rotor.position = dir * 0.32 + Vector3(0, 0.06, 0)
		root.add_child(rotor)
		var blade := _mi(rotor, BoxMesh.new(), Vector3.ZERO, black)
		(blade.mesh as BoxMesh).size = Vector3(0.22, 0.008, 0.03)
	var hammer := Node3D.new()
	hammer.name = "Hammer"
	hammer.position = Vector3(0.2, -0.05, 0)
	root.add_child(hammer)
	var handle := _mi(hammer, BoxMesh.new(), Vector3(0, -0.1, 0), _mat(Color(0.42, 0.26, 0.14), 0.0, 0.8))
	(handle.mesh as BoxMesh).size = Vector3(0.025, 0.2, 0.025)
	var hh := _mi(hammer, BoxMesh.new(), Vector3(0, -0.2, 0), _mat(Color(0.56, 0.58, 0.62), 0.9, 0.3))
	(hh.mesh as BoxMesh).size = Vector3(0.06, 0.05, 0.12)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, -0.15, -0.2)
	root.add_child(muzzle)
	return root


static func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _mi(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _animate(delta: float) -> void:
	if model == null:
		return
	if _wm_anim:
		_wm.call(&"animate_prop", model, age, delta)
	else:
		for r in _rotors:
			r.rotate_y(delta * 60.0)
	if not is_replica:
		pass
	# Hammer emote: wind back, smash, recover.
	if _hammer != null:
		var u: float = 0.0
		if _hammer_t > 0.0:
			u = 1.0 - _hammer_t / HAMMER_EMOTE_SEC
		if _wm_hammer:
			_wm.call(&"pose_pete_hammer", model, u)
		else:
			var ang: float = 0.0
			if u > 0.0:
				ang = (sin(u * PI) * 1.4) if u < 0.5 else (-sin((u - 0.5) * 2.0 * PI) * 1.8)
			_hammer.rotation.x = ang
	# Little recoil jitter while firing.
	if _firing_vis > 0.0:
		model.position = Vector3(0.0, sin(age * 70.0) * 0.008, 0.012 * sin(age * 90.0))
	else:
		model.position = Vector3.ZERO


const TURRET_SFX_MIN_MS := 500   # adversarial review: turret sfx at most 2/s (the gun fires at ~6.7 Hz)
var _turret_sfx_next_ms: int = 0


## True (and arms the throttle) when the turret sfx may play at `now_ms`; at most one per TURRET_SFX_MIN_MS.
func turret_sfx_allowed(now_ms: int) -> bool:
	if now_ms < _turret_sfx_next_ms:
		return false
	_turret_sfx_next_ms = now_ms + TURRET_SFX_MIN_MS
	return true


func _draw_shot(hit_pos: Vector3) -> void:
	if FX.is_headless() or not is_inside_tree():
		return
	if turret_sfx_allowed(Time.get_ticks_msec()):
		_rig_sfx(&"turret", global_position)
	var parent: Node = FX.world_parent(self)
	var from: Vector3 = _muzzle.global_position if _muzzle != null else global_position
	_vis_tracer_cd = 60.0 / turret_rpm
	FX.muzzle_world(parent, from, (hit_pos - from).normalized(), COLOR_TRACER, 0.5)
	var tr: Node3D = FX.tracer(parent, from, hit_pos, COLOR_TRACER, 0.035, 0.09)
	if tr == null:
		_fallback_tracer(parent, from, hit_pos)
	FX.impact(parent, hit_pos, (from - hit_pos).normalized(), COLOR_TRACER, &"spark", 0.6)


func _fallback_tracer(parent: Node, from: Vector3, to: Vector3) -> void:
	if parent == null:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var seg_len: float = from.distance_to(to)
	bm.size = Vector3(0.02, 0.02, seg_len)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = COLOR_TRACER
	m.emission_enabled = true
	m.emission = COLOR_TRACER
	m.emission_energy_multiplier = 4.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = (from + to) * 0.5
	if seg_len > 0.01:
		mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_interval(0.05)
	tw.tween_callback(mi.queue_free)


func play_kill_fx(pos: Vector3) -> void:
	_rig_sfx(&"hammer", pos)
	if FX.is_headless() or not is_inside_tree():
		return
	var parent: Node = FX.world_parent(self)
	var bonk: Array[String] = ["BONK!", "HAMMER TIME", "BOILER UP!", "FIXED IT."]
	FX.text_pop(parent, global_position + Vector3(0, 0.55, 0), bonk[kills % bonk.size()], Color(0.81, 0.72, 0.57), 0.45, 1.0)


func play_taunt_fx() -> void:
	_rig_sfx(&"taunt", global_position if is_inside_tree() else position)
	if FX.is_headless() or not is_inside_tree():
		return
	var parent: Node = FX.world_parent(self)
	FX.ring(parent, global_position - Vector3(0, 0.3, 0), taunt_radius, Color(1.0, 0.75, 0.2, 0.6), 0.6, 0.12)


func play_despawn_fx(reason: StringName) -> void:
	var pos: Vector3 = global_position if is_inside_tree() else position
	if reason == &"destroyed":
		_rig_sfx(&"destroyed", pos)
	if FX.is_headless() or not is_inside_tree():
		return
	var parent: Node = FX.world_parent(self)
	FX.burst(parent, pos, Color(1.0, 0.7, 0.2), 16, 5.0, 0.5, 0.05)
	if reason == &"destroyed":
		FX.light_flash(parent, pos, Color(1.0, 0.6, 0.2), 4.0, 5.0, 0.15)


func _rig_sfx(event: StringName, pos: Vector3) -> void:
	# `event` is a pete_bot_drone def sfx key (turret / taunt / hammer / destroyed ...).
	if not is_inside_tree():
		return
	if rig != null and is_instance_valid(rig) and rig.has_method(&"sfx_weapon"):
		rig.call(&"sfx_weapon", &"pete_bot_drone", event, pos)
		return
	var ad: Node = get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", &"pete_bot_drone", event, pos)
