extends StaticBody3D
## Orange-Barrel Detour Wall (gadget #16). Owner: Weapons worker F.
## 5 barrels across 6 m + "ROAD WORK AHEAD" sign. 1,200 HP, 40 s. Host simulates; clients see a replica.
##
## Collision choice (documented in docs/pve/requests/weapons_to_enemies_detour_wall.md):
##   The wall body is on PLAYER_BODY (layer 2), mask 0. That layer is in the masks of ENEMIES_NPCS (bodies),
##   PROJ_ENEMY (robot projectiles) and LOS occlusion, but NOT in the masks of players or player projectiles.
##   Result: robots and robot shots are blocked; the squad can walk and shoot straight through their own
##   construction zone (no self-trapping, no blocked friendly fire). Group `detour_wall` + NavigationObstacle3D.
##   A slightly larger host-only Area3D gives robots that touch it DETOUR (stunned + confused, 1.5 s) with a
##   per-robot 4 s re-application cooldown so a robot pinned against the wall is not perma-stunned.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const WORLD_MODELS_PATH := "res://entities/weapons/viewmodels/WorldModels.gd"
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const NET_KIND := &"detour_wall"
const WALL_HEIGHT := 1.9
const WALL_DEPTH := 0.8
const TOUCH_MARGIN := 0.45
const DETOUR_RECHARGE_SEC := 4.0
const COL_AMBER := Color(1.0, 0.62, 0.08)
const COL_ORANGE := Color(1.0, 0.42, 0.05)

signal destroyed(reason: StringName)

var rig: Node = null
var ctx: Object = null
var owner_player: Node3D = null
var owner_peer: int = 1
var uid: int = 0
var is_replica: bool = false
var manual_sim: bool = false

var width_m: float = 6.0
var barrels: int = 5
var max_hp: float = 1200.0
var life_sec: float = 40.0
var detour_stun: float = 1.5

var hp: float = 1200.0
var life_left: float = 40.0
var dead: bool = false
var age: float = 0.0
var detours_applied: int = 0

var _touch_area: Area3D = null
var _detour_next: Dictionary = {}   # instance_id -> time it may be detoured again
var _barrel_nodes: Array[Node3D] = []
var _barrel_rest: Array[Vector3] = []
var _sign: Node3D = null
var _lamps: Array[Node3D] = []
var _wm: GDScript = null
var _wm_anim: bool = false
var _blink_t: float = 0.0
var _hp_sent: float = -1.0
var _hp_send_cd: float = 0.0
var _check_cd: float = 0.0


func setup(init: Dictionary) -> void:
	rig = init.get("rig", rig)
	ctx = init.get("ctx", ctx)
	var o: Variant = init.get("owner", null)
	if o is Node3D:
		owner_player = o
	owner_peer = int(init.get("owner_peer", owner_peer))
	uid = int(init.get("uid", uid))
	is_replica = bool(init.get("replica", false))
	manual_sim = bool(init.get("manual_sim", manual_sim))
	var p: Dictionary = init.get("params", {})
	width_m = float(p.get("width_m", width_m))
	barrels = maxi(1, int(p.get("barrels", barrels)))
	max_hp = float(p.get("hp", max_hp))
	life_sec = float(p.get("life_sec", life_sec))
	detour_stun = float(p.get("detour_stun", detour_stun))
	hp = float(init.get("hp", max_hp))
	life_left = float(init.get("life", life_sec))
	var xf: Variant = init.get("xform", null)
	if xf is Transform3D:
		transform = xf
	set_meta(&"owner_peer", owner_peer)


func _ready() -> void:
	if uid != 0:
		name = "DetourWall_%d" % uid
	collision_layer = 0x02   # PLAYER_BODY: blocks robots + robot projectiles, not players / player shots
	collision_mask = 0
	add_to_group(&"detour_wall")
	var shape := CollisionShape3D.new()
	shape.name = "WallShape"
	var box := BoxShape3D.new()
	box.size = Vector3(width_m, WALL_HEIGHT, WALL_DEPTH)
	shape.shape = box
	shape.position = Vector3(0.0, WALL_HEIGHT * 0.5, 0.0)
	add_child(shape)
	if is_replica:
		collision_layer = 0
	_add_nav_obstacle()
	if not is_replica:
		_touch_area = Area3D.new()
		_touch_area.name = "DetourTouch"
		_touch_area.collision_layer = 0
		_touch_area.collision_mask = 0x08   # ENEMIES_NPCS
		_touch_area.monitorable = false
		var ts := CollisionShape3D.new()
		var tb := BoxShape3D.new()
		tb.size = Vector3(width_m + TOUCH_MARGIN * 2.0, WALL_HEIGHT + 0.4, WALL_DEPTH + TOUCH_MARGIN * 2.0)
		ts.shape = tb
		ts.position = Vector3(0.0, WALL_HEIGHT * 0.5, 0.0)
		_touch_area.add_child(ts)
		add_child(_touch_area)
		_touch_area.body_entered.connect(_on_body_touch)
	_build_visuals()
	if not is_replica:
		send_net({"ev": "spawn", "uid": uid, "xform": global_transform, "hp": hp, "max_hp": max_hp, "life": life_left,
			"params": {"width_m": width_m, "barrels": barrels, "hp": max_hp, "life_sec": life_sec}}, true)
	_sfx(&"wpn_detour_thunk", global_position)


func _add_nav_obstacle() -> void:
	var obs := NavigationObstacle3D.new()
	obs.name = "NavObstacle"
	obs.radius = width_m * 0.5 + 0.2
	obs.height = WALL_HEIGHT
	var hw: float = width_m * 0.5
	var hd: float = WALL_DEPTH * 0.5 + 0.1
	obs.vertices = PackedVector3Array([Vector3(-hw, 0, -hd), Vector3(hw, 0, -hd), Vector3(hw, 0, hd), Vector3(-hw, 0, hd)])
	obs.avoidance_enabled = true
	if "affect_navigation_mesh" in obs:
		obs.set("affect_navigation_mesh", true)
	add_child(obs)


# --------------------------------------------------------------------------------------------
# Public API
# --------------------------------------------------------------------------------------------

func is_alive() -> bool:
	return not dead


func get_hp_ratio() -> float:
	return clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)


func get_barrel_count() -> int:
	return _barrel_nodes.size()


func get_barrel_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b in _barrel_nodes:
		out.append(b.global_position)
	return out


func apply_damage(amount: float, arg2: Variant = Vector3.ZERO, arg3: Variant = null, _arg4: Variant = &"kinetic", _wp: bool = false) -> float:
	if dead or is_replica or not is_finite(amount) or amount <= 0.0:
		return 0.0
	if is_inside_tree() and multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		return 0.0
	var source: Node = arg3 as Node if (is_instance_valid(arg3) and arg3 is Node) else null
	if source != null and (source.is_in_group(&"player") or source.is_in_group(&"player_faction_decoy")):
		return 0.0
	var dealt: float = minf(hp, amount)
	hp -= dealt
	if not FX.is_headless() and is_inside_tree():
		var hp_pos: Vector3 = arg2 if arg2 is Vector3 and arg2 != Vector3.ZERO else global_position + Vector3(0, 0.8, 0)
		FX.impact(FX.world_parent(self), hp_pos, Vector3.UP, COL_ORANGE, &"spark", 0.6)
	if hp <= 0.0:
		hp = 0.0
		collapse(&"destroyed")
	return dealt


func collapse(reason: StringName = &"expired") -> void:
	if dead:
		return
	dead = true
	collision_layer = 0
	remove_from_group(&"detour_wall")
	if _touch_area != null:
		_touch_area.monitoring = false
	if not is_replica:
		send_net({"ev": "despawn", "uid": uid, "reason": str(reason)}, true)
	destroyed.emit(reason)
	if reason == &"destroyed":
		_sfx(&"wpn_detour_collapse", global_position if is_inside_tree() else position)
	if FX.is_headless() or not is_inside_tree():
		queue_free()
		return
	# Barrels topple over and sink.
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for b in _barrel_nodes:
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "rotation", Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1, 1), rng.randf_range(-1.5, 1.5)), 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "position", b.position + Vector3(0, -1.2, 0), 0.6).set_delay(0.6)
	if _sign != null:
		var ts := _sign.create_tween()
		ts.tween_property(_sign, "rotation:x", -1.5, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	FX.burst(FX.world_parent(self), global_position + Vector3(0, 0.6, 0), COL_ORANGE, 20, 5.0, 0.6, 0.06)
	var tq := create_tween()
	tq.tween_interval(1.3)
	tq.tween_callback(queue_free)


# --------------------------------------------------------------------------------------------
# Simulation
# --------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_replica or manual_sim:
		return
	sim_step(delta)


func sim_step(delta: float) -> void:
	if dead or delta <= 0.0:
		return
	age += delta
	life_left -= delta
	if life_left <= 0.0:
		life_left = 0.0
		collapse(&"timeout")
		return
	_check_cd -= delta
	if _check_cd <= 0.0 and _touch_area != null and _touch_area.monitoring:
		_check_cd = 0.2
		for b in _touch_area.get_overlapping_bodies():
			_on_body_touch(b)
	_hp_send_cd -= delta
	if _hp_send_cd <= 0.0 and absf(hp - _hp_sent) > 0.5:
		_hp_send_cd = 0.25
		_hp_sent = hp
		send_net({"ev": "state", "uid": uid, "hp": hp}, false)


func _on_body_touch(body: Node) -> void:
	if dead or body == null or not is_instance_valid(body):
		return
	if not body.is_in_group(&"enemies"):
		return
	if "is_dead" in body and bool(body.get("is_dead")):
		return
	try_detour(body)


## Apply DETOUR to a robot touching the wall (respects the per-robot recharge). Returns true if applied.
func try_detour(body: Node) -> bool:
	var id: int = body.get_instance_id()
	if age < float(_detour_next.get(id, -1.0)):
		return false
	_detour_next[id] = age + DETOUR_RECHARGE_SEC
	if ctx != null and ctx.has_method(&"apply_status"):
		ctx.apply_status(body, &"detour", {"sec": detour_stun})
	elif body.has_method(&"apply_status"):
		body.call(&"apply_status", &"detour", {"sec": detour_stun})
	else:
		body.set_meta(&"pve_detour_until", Time.get_ticks_msec() + int(detour_stun * 1000.0))
	detours_applied += 1
	if not FX.is_headless() and is_inside_tree() and body is Node3D:
		FX.text_pop(FX.world_parent(self), (body as Node3D).global_position + Vector3(0, 2.2, 0), "DETOUR", COL_AMBER, 0.55, 1.2)
	send_net({"ev": "detour", "uid": uid, "pos": (body as Node3D).global_position if body is Node3D else global_position}, true)
	return true


# --------------------------------------------------------------------------------------------
# Net
# --------------------------------------------------------------------------------------------

func send_net(data: Dictionary, reliable: bool) -> void:
	if rig == null or not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	var mp: MultiplayerAPI = rig.multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if not mp.is_server() or mp.get_peers().is_empty():
		return
	data["behavior"] = "deploy_wall"
	if reliable and rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", NET_KIND, data, &"deploy_wall")
	elif not reliable and rig.has_method(&"replicate_world_state"):
		rig.call(&"replicate_world_state", NET_KIND, uid, data, &"deploy_wall")


func apply_net(data: Dictionary) -> void:
	match str(data.get("ev", "")):
		"state":
			hp = float(data.get("hp", hp))
		"detour":
			if not FX.is_headless() and is_inside_tree():
				FX.text_pop(FX.world_parent(self), (data.get("pos", global_position) as Vector3) + Vector3(0, 2.2, 0), "DETOUR", COL_AMBER, 0.55, 1.2)
		"despawn":
			collapse(StringName(str(data.get("reason", "expired"))))


# --------------------------------------------------------------------------------------------
# Visuals
# --------------------------------------------------------------------------------------------

func _build_visuals() -> void:
	if ResourceLoader.exists(WORLD_MODELS_PATH):
		_wm = load(WORLD_MODELS_PATH) as GDScript
	var has_barrel: bool = _script_has(_wm, "build_orange_barrel")
	var has_sign: bool = _script_has(_wm, "build_detour_sign")
	_wm_anim = _script_has(_wm, "animate_prop")
	var spacing: float = width_m / float(barrels)
	var visuals := Node3D.new()
	visuals.name = "Visuals"
	add_child(visuals)
	for i in barrels:
		var x: float = -width_m * 0.5 + spacing * (float(i) + 0.5)
		var b: Node3D = null
		if has_barrel:
			var v: Variant = _wm.call(&"build_orange_barrel", i % 2 == 0)   # lamps on every other barrel (perf)
			if v is Node3D:
				b = v
		if b == null:
			b = _fallback_barrel(i % 2 == 0)
		b.name = "Barrel%d" % i
		var local := Vector3(x, 0.0, 0.0)
		local.y = _local_ground_offset(local)
		visuals.add_child(b)
		b.position = local
		b.rotation.y = randf() * TAU
		_barrel_nodes.append(b)
		_barrel_rest.append(local)
		var lamp: Node3D = b.find_child("Lamp", true, false) as Node3D
		if lamp != null:
			_lamps.append(lamp)
	# Sign stands just behind the middle, facing the robots (the side away from the deployer = -Z local).
	if has_sign:
		var s: Variant = _wm.call(&"build_detour_sign")
		if s is Node3D:
			_sign = s
	if _sign == null:
		_sign = _fallback_sign()
	_sign.name = "Sign"
	visuals.add_child(_sign)
	_sign.position = Vector3(spacing * 0.5, _local_ground_offset(Vector3(spacing * 0.5, 0, 0.75)), 0.75)
	_sign.rotation.y = PI   # readable from the robot side (-Z) and, since H3's sign is double-sided, from ours
	# Caution tape between barrels.
	var tape_mat := StandardMaterial3D.new()
	tape_mat.albedo_color = Color(1.0, 0.85, 0.1)
	tape_mat.emission_enabled = true
	tape_mat.emission = Color(1.0, 0.8, 0.1)
	tape_mat.emission_energy_multiplier = 0.3
	for i in barrels - 1:
		var a: Vector3 = _barrel_rest[i] + Vector3(0, 0.82, 0)
		var c: Vector3 = _barrel_rest[i + 1] + Vector3(0, 0.82, 0)
		var tape := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(a.distance_to(c), 0.07, 0.008)
		tape.mesh = bm
		tape.material_override = tape_mat
		tape.position = (a + c) * 0.5
		tape.rotation.z = atan2(c.y - a.y, c.x - a.x)
		visuals.add_child(tape)
	# Thunk-down: barrels drop in one after another.
	if not FX.is_headless() and is_inside_tree():
		for i in _barrel_nodes.size():
			var b: Node3D = _barrel_nodes[i]
			var rest: Vector3 = _barrel_rest[i]
			b.position = rest + Vector3(0, 2.5, 0)
			b.scale = Vector3(1, 1, 1)
			var tw := b.create_tween()
			tw.tween_interval(0.07 * i)
			tw.tween_property(b, "position", rest, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_property(b, "scale", Vector3(1.12, 0.85, 1.12), 0.06)
			tw.tween_property(b, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_callback(_thunk_fx.bind(i))
		var sr: float = _sign.rotation.y
		_sign.scale = Vector3(1, 0.01, 1)
		var tws := _sign.create_tween()
		tws.tween_interval(0.07 * barrels + 0.1)
		tws.tween_property(_sign, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_sign.rotation.y = sr


func _thunk_fx(i: int) -> void:
	if dead or i >= _barrel_nodes.size() or not is_inside_tree():
		return
	FX.smoke_puff(FX.world_parent(self), _barrel_nodes[i].global_position + Vector3(0, 0.05, 0), Color(0.6, 0.55, 0.5, 0.5), 0.5, 0.5)


func _process(delta: float) -> void:
	if dead:
		return
	if is_replica:
		age += delta
	_blink_t += delta
	if _wm_anim:
		for b in _barrel_nodes:
			_wm.call(&"animate_prop", b, _blink_t, delta)
	else:
		var on: bool = fmod(_blink_t, 0.8) < 0.4
		for i in _lamps.size():
			_lamps[i].visible = on if i % 2 == 0 else not on


## Local Y offset so each barrel sits on uneven terrain (raycast down against layer 1; OSM height fallback).
func _local_ground_offset(local: Vector3) -> float:
	if not is_inside_tree():
		return 0.0
	var world_p: Vector3 = global_transform * local
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(world_p + Vector3(0, 1.5, 0), world_p - Vector3(0, 3.0, 0), 0x01)
		q.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			return clampf((hit["position"] as Vector3).y - global_position.y, -1.0, 1.0)
	return 0.0


func _fallback_barrel(lamp: bool) -> Node3D:
	var root := Node3D.new()
	var orange := StandardMaterial3D.new()
	orange.albedo_color = COL_ORANGE
	orange.roughness = 0.6
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.95, 0.95)
	white.emission_enabled = true
	white.emission = Color(0.9, 0.9, 0.9)
	white.emission_energy_multiplier = 0.25
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.27
	cm.bottom_radius = 0.3
	cm.height = 0.95
	body.mesh = cm
	body.material_override = orange
	body.position = Vector3(0, 0.475, 0)
	root.add_child(body)
	for k in 2:
		var band := MeshInstance3D.new()
		var bc := CylinderMesh.new()
		bc.top_radius = 0.29 - k * 0.01
		bc.bottom_radius = 0.295 - k * 0.01
		bc.height = 0.1
		band.mesh = bc
		band.material_override = white
		band.position = Vector3(0, 0.45 + k * 0.25, 0)
		root.add_child(band)
	if lamp:
		var l := Node3D.new()
		l.name = "Lamp"
		l.position = Vector3(0, 1.0, 0)
		root.add_child(l)
		var lm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.1
		lm.mesh = sm
		var am := StandardMaterial3D.new()
		am.albedo_color = COL_AMBER
		am.emission_enabled = true
		am.emission = COL_AMBER
		am.emission_energy_multiplier = 4.0
		lm.material_override = am
		l.add_child(lm)
		var ol := OmniLight3D.new()
		ol.light_color = COL_AMBER
		ol.light_energy = 1.2
		ol.omni_range = 2.5
		l.add_child(ol)
	return root


func _fallback_sign() -> Node3D:
	var root := Node3D.new()
	var plate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.9, 0.03)
	plate.mesh = bm
	var om := StandardMaterial3D.new()
	om.albedo_color = COL_ORANGE
	plate.material_override = om
	plate.position = Vector3(0, 1.25, 0)
	plate.rotation.z = PI * 0.25
	root.add_child(plate)
	for side in [1.0, -1.0]:
		var lab := Label3D.new()
		lab.text = "ROAD\nWORK\nAHEAD"
		lab.font_size = 64
		lab.pixel_size = 0.004
		lab.modulate = Color(0.02, 0.02, 0.02)
		lab.outline_size = 0
		lab.position = Vector3(0, 1.25, 0.02 * side)
		lab.rotation.y = 0.0 if side > 0 else PI
		root.add_child(lab)
	var leg := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.05, 0.9, 0.05)
	leg.mesh = lb
	leg.position = Vector3(0, 0.45, 0)
	root.add_child(leg)
	return root


static func _script_has(s: Script, fn: String) -> bool:
	if s == null:
		return false
	for m in s.get_script_method_list():
		if str(m.get("name", "")) == fn:
			return true
	return false


func _sfx(id: StringName, pos: Vector3) -> void:
	if not is_inside_tree():
		return
	# Map to detour_wall def sfx event keys (fire = thunk, impact = hit); unknown ids play as raw sfx.
	var ev: StringName = &""
	match id:
		&"wpn_detour_thunk": ev = &"fire"
		&"wpn_detour_hit": ev = &"impact"
		&"wpn_detour_blink": ev = &"blink"
		&"wpn_detour_collapse": ev = &"impact"
	if ev != &"" and rig != null and is_instance_valid(rig) and rig.has_method(&"sfx_weapon"):
		rig.call(&"sfx_weapon", &"detour_wall", ev, pos)
		return
	var ad: Node = get_node_or_null(^"/root/AudioDirector")
	if ev != &"" and ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", &"detour_wall", ev, pos)
	elif ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, {})
