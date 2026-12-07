extends Node3D
## Generic thrown, arcing, bouncing gadget with a fuse (gadgets #14 Textbook Grenade, #15 Blue-Light EMP).
## Owner: Weapons worker F. Host simulates and detonates (damage + status). Clients run the same ballistic arc
## as a cosmetic replica and play the detonation FX when the host's "detonate" packet arrives.
##
## Perks (params resolved by behaviors/throwable.gd):
##  - Textbook grad "Required Reading": params.zone_sec > 0 -> after the blast the node stays as a lecture zone
##    (zone_radius) re-applying Overwhelmed every zone_tick_sec to robots inside, then frees itself.
##  - EMP senior "SafeWalk": params.ally_shield > 0 -> players inside the radius gain that much shield.
##  - EMP grad "Emergency Broadcast": params.stunned_dmg_mult > 0 -> stunned robots get Overwhelmed
##    {mult stunned_dmg_mult, slow params.slow (0), sec stun_sec}.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const WORLD_MODELS_PATH := "res://entities/weapons/viewmodels/WorldModels.gd"
const NET_KIND := &"thrown_gadget"
const GRAVITY := 18.0
const RESTITUTION := 0.35
const FRICTION := 0.55
const RADIUS := 0.08
const HIT_MASK := 0x01 | 0x08 | 0x10   # WORLD_STATIC | ENEMIES_NPCS | DYNAMIC_PROPS
const BOSS_STUN_MULT := 0.25            # balance P0 #2: EMP stun on bosses x0.25 (params.boss_stun_mult overrides)

const COL_PAPER := Color(0.96, 0.94, 0.86)
const COL_INK := Color(0.12, 0.16, 0.42)
const COL_GOLD := Color(0.81, 0.72, 0.57)
const COL_EMP := Color(0.25, 0.55, 1.0)
const FORMULAS: Array[String] = ["∫", "∂", "Σ", "∫ f(x) dx", "∂y/∂x", "Σ 1/n²", "lim x→∞", "dy/dx", "∇·F", "e^(iπ)+1=0", "∮", "π²/6"]

signal detonated(pos: Vector3, hits: Array)
signal zone_ended()

var rig: Node = null
var ctx: Object = null
var owner_player: Node3D = null
var owner_peer: int = 1
var uid: int = 0
var gadget: StringName = &"textbook"    # textbook | emp
var weapon_id: StringName = &"textbook_grenade"
var is_replica: bool = false
var manual_sim: bool = false

var damage: float = 120.0
var dmg_type: StringName = &"kinetic"
var radius: float = 6.0
var fuse: float = 1.0
var params: Dictionary = {}

var vel: Vector3 = Vector3.ZERO
var fuse_left: float = 1.0
var settled: bool = false
var exploded: bool = false
var bounces: int = 0
var last_hits: Array = []
var shields_given: Array = []        # [{player, amount}] (SafeWalk)
# Required Reading zone (host)
var zone_active: bool = false
var zone_left: float = 0.0
var zone_tick_left: float = 0.0
var zone_ticks: int = 0
var zone_applied: int = 0
var _zone_center: Vector3 = Vector3.ZERO

var _spin: Vector3 = Vector3(9.0, 4.0, 2.0)
var _replica_ttl: float = 4.0
var model: Node3D = null
var _wm: GDScript = null
var _wm_anim: bool = false
var _age: float = 0.0


func setup(init: Dictionary) -> void:
	rig = init.get("rig", rig)
	ctx = init.get("ctx", ctx)
	var o: Variant = init.get("owner", null)
	if o is Node3D:
		owner_player = o
	owner_peer = int(init.get("owner_peer", owner_peer))
	uid = int(init.get("uid", uid))
	gadget = StringName(str(init.get("gadget", gadget)))
	weapon_id = StringName(str(init.get("weapon_id", weapon_id)))
	is_replica = bool(init.get("replica", false))
	manual_sim = bool(init.get("manual_sim", manual_sim))
	params = init.get("params", {})
	damage = float(init.get("damage", damage))
	dmg_type = StringName(str(init.get("damage_type", dmg_type)))
	radius = float(params.get("radius", radius))
	fuse = float(params.get("fuse", 1.0))
	fuse_left = fuse
	vel = init.get("vel", Vector3.ZERO)
	if init.has("pos"):
		if is_inside_tree():
			global_position = init["pos"]
		else:
			position = init["pos"]
	_replica_ttl = fuse + 3.0


func _ready() -> void:
	if uid != 0:
		name = "Thrown_%s_%d" % [gadget, uid]
	_build_model()
	if not is_replica:
		send_net({"ev": "spawn", "uid": uid, "gadget": str(gadget), "pos": global_position, "vel": vel, "fuse": fuse_left, "radius": radius}, true)


func _physics_process(delta: float) -> void:
	if manual_sim and not is_replica:
		return
	sim_step(delta)


func _process(delta: float) -> void:
	_age += delta
	if model != null and model.visible:
		if not settled:
			model.rotation += _spin * delta
		if _wm_anim:
			_wm.call(&"animate_prop", model, _age, delta)


func sim_step(delta: float) -> void:
	if delta <= 0.0:
		return
	if exploded:
		if zone_active and not is_replica:
			_tick_zone(delta)
		return
	if is_replica:
		_replica_ttl -= delta
		if _replica_ttl <= 0.0:
			queue_free()
			return
	_integrate(delta)
	fuse_left -= delta
	if fuse_left <= 0.0 and not is_replica:
		detonate()


func _integrate(delta: float) -> void:
	if settled:
		return
	vel.y -= GRAVITY * delta
	var from: Vector3 = global_position
	var to: Vector3 = from + vel * delta
	var hit: Dictionary = _ray(from, to)
	if hit.is_empty():
		global_position = to
		return
	var n: Vector3 = hit.get("normal", Vector3.UP)
	var p: Vector3 = hit.get("position", to)
	global_position = p + n * RADIUS
	var vn: Vector3 = n * vel.dot(n)
	var vt: Vector3 = vel - vn
	vel = vt * (1.0 - FRICTION) - vn * RESTITUTION
	bounces += 1
	_spin *= 0.5
	if n.y > 0.7 and vel.length() < 1.6:
		vel = Vector3.ZERO
		settled = true
		if model != null:
			model.rotation = Vector3(0.0, model.rotation.y, 0.0)
	if bounces == 1 and not is_replica:
		_sfx(&"bounce", p)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	if not is_inside_tree() or from.is_equal_approx(to):
		return {}
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, to, HIT_MASK)
	var ex: Array[RID] = []
	if owner_player is CollisionObject3D:
		ex.append((owner_player as CollisionObject3D).get_rid())
	q.exclude = ex
	return space.intersect_ray(q)


# --------------------------------------------------------------------------------------------
# Detonation (host)
# --------------------------------------------------------------------------------------------

func detonate() -> void:
	if exploded:
		return
	exploded = true
	var center: Vector3 = global_position
	var hits: Array = []
	var stun: float = float(params.get("stun_sec", 8.0))
	var eb_mult: float = float(params.get("stunned_dmg_mult", 0.0))
	for t in _targets(center):
		var hp_pos: Vector3 = (t as Node3D).global_position + Vector3(0.0, 0.8, 0.0)
		var res: Dictionary = _deal(t, damage, dmg_type, hp_pos)
		var alive: bool = _alive(t)
		var boss: bool = is_boss(t)
		if gadget == &"textbook":
			if alive:
				_apply_textbook_overwhelmed(t, boss)
		elif gadget == &"emp":
			if alive:
				# Balance P0 #2: bosses only take a quarter of the stun (8 s -> 2 s).
				var tstun: float = stun * float(params.get("boss_stun_mult", BOSS_STUN_MULT)) if boss else stun
				_status(t, &"emp", {"sec": tstun, "damage": 0.0})
				# Hot-Box hatch contract (Enemies team). Guarded: only if the enemy exposes a hook.
				for m in [&"emp_open_hatch", &"force_open_hatch", &"open_hatch_for"]:
					if t.has_method(m):
						t.call(m, tstun)
						break
				if eb_mult > 0.0:
					# Emergency Broadcast: +20% damage taken from everyone for the full stun, no slow.
					# Bosses use the data's boss_mult / boss_sec (Grad: 1.10 for 4 s).
					var eb_slow: float = float(params.get("slow", 0.0))
					var bm: float = float(params.get("boss_mult", eb_mult))
					var bs: float = float(params.get("boss_sec", tstun))
					if boss:
						apply_overwhelmed(ctx, t, bm, eb_slow, bs, {"boss_mult": bm, "boss_sec": bs})
					else:
						apply_overwhelmed(ctx, t, eb_mult, eb_slow, stun, {"boss_mult": bm, "boss_sec": bs})
		hits.append({"target": t, "dealt": float(res.get("dealt", 0.0)), "killed": bool(res.get("killed", false)), "boss": boss})
	last_hits = hits
	if gadget == &"emp":
		var ally_shield: float = float(params.get("ally_shield", 0.0))
		if ally_shield > 0.0:
			for p in _players_in_radius(center, radius):
				if p.has_method(&"add_shield"):
					p.call(&"add_shield", ally_shield)
					shields_given.append({"player": p, "amount": ally_shield})
	var zsec: float = float(params.get("zone_sec", 0.0)) if gadget == &"textbook" else 0.0
	var zr: float = float(params.get("zone_radius", radius))
	play_detonation_fx(self, gadget, center, radius, zsec, zr)
	send_net({"ev": "detonate", "uid": uid, "gadget": str(gadget), "pos": center, "radius": radius, "zone_sec": zsec, "zone_radius": zr}, true)
	detonated.emit(center, hits)
	if zsec > 0.0:
		zone_active = true
		zone_left = zsec
		zone_tick_left = float(params.get("zone_tick_sec", 1.0))
		_zone_center = center
		if model != null:
			model.visible = false
		return
	queue_free()


func _apply_textbook_overwhelmed(t: Node, boss: bool) -> void:
	var mult: float = float(params.get("overwhelmed_mult", 1.25))
	var slow: float = float(params.get("overwhelmed_slow", 0.30))
	var sec: float = float(params.get("overwhelmed_sec", 6.0))
	var bmult: float = float(params.get("boss_mult", 1.10))
	var bslow: float = float(params.get("boss_slow", 0.10))
	var bsec: float = float(params.get("boss_sec", 3.0))
	if boss:
		apply_overwhelmed(ctx, t, bmult, bslow, bsec, {"boss_mult": bmult, "boss_sec": bsec, "slow_boss": true})
	else:
		apply_overwhelmed(ctx, t, mult, slow, sec, {"boss_mult": bmult, "boss_sec": bsec})


## Required Reading: re-apply Overwhelmed to every robot inside the zone once per zone_tick_sec.
func _tick_zone(delta: float) -> void:
	zone_left -= delta
	zone_tick_left -= delta
	if zone_tick_left <= 0.0 and zone_left > -0.001:
		zone_tick_left += float(params.get("zone_tick_sec", 1.0))
		zone_ticks += 1
		var zr: float = float(params.get("zone_radius", radius))
		for t in _targets_r(_zone_center, zr):
			if _alive(t):
				_apply_textbook_overwhelmed(t, is_boss(t))
				zone_applied += 1
	if zone_left <= 0.0:
		zone_active = false
		zone_ended.emit()
		queue_free()


func _targets(center: Vector3) -> Array:
	return _targets_r(center, radius)


func _targets_r(center: Vector3, r: float) -> Array:
	var out: Array = []
	if ctx != null and ctx.has_method(&"targets_in_radius"):
		var arr: Variant = ctx.targets_in_radius(center + Vector3(0.0, 0.25, 0.0), r, {"los": true})
		if arr is Array:
			return arr
	if not is_inside_tree():
		return out
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e: Node3D = n as Node3D
		if e == null or not e.is_inside_tree() or not _alive(e):
			continue
		var tp: Vector3 = e.global_position + Vector3(0.0, 0.8, 0.0)
		if center.distance_to(e.global_position) > r and center.distance_to(tp) > r:
			continue
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(center + Vector3(0.0, 0.25, 0.0), tp, 0x01)
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty() and hit.get("collider") != e:
				continue
		out.append(e)
	return out


func _players_in_radius(center: Vector3, r: float) -> Array:
	if ctx != null and ctx.has_method(&"players_in_radius"):
		var arr: Variant = ctx.players_in_radius(center, r)
		if arr is Array:
			return arr
	var out: Array = []
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group(&"player"):
			if p is Node3D and (p as Node3D).global_position.distance_to(center) <= r:
				out.append(p)
	return out


func _deal(t: Node, amount: float, typ: StringName, pos: Vector3) -> Dictionary:
	if amount <= 0.0:
		return {}
	if ctx != null and ctx.has_method(&"deal_damage"):
		var r: Variant = ctx.deal_damage(t, amount, typ, pos, false, {})
		return r if r is Dictionary else {}
	if t.has_method(&"apply_damage"):
		var was: bool = _alive(t)
		var d: Variant = t.apply_damage(amount, pos, owner_player, typ, false)
		return {"dealt": float(d) if (d is float or d is int) else amount, "killed": was and not _alive(t)}
	return {}


func _status(t: Node, id: StringName, p: Dictionary) -> void:
	if ctx != null and ctx.has_method(&"apply_status"):
		ctx.apply_status(t, id, p)
		return
	if id == &"emp" and t.has_method(&"apply_emp"):
		t.call(&"apply_emp", float(p.get("sec", 8.0)), float(p.get("damage", 0.0)), owner_player)


## Overwhelmed: +X% damage taken (metas read by WeaponContext.deal_damage / EnemyBase) and slower movement.
static func apply_overwhelmed(c: Object, t: Node, mult: float, slow: float, sec: float, extra: Dictionary = {}) -> void:
	if c != null and c.has_method(&"apply_status"):
		var p: Dictionary = {"mult": mult, "slow": slow, "sec": sec}
		for k in extra.keys():
			p[k] = extra[k]
		c.apply_status(t, &"overwhelmed", p)
		return
	# No-ctx fallback: MERGE with an active Overwhelmed (balance P0 #3), never last-write-wins.
	var now: int = Time.get_ticks_msec()
	var new_until: int = now + int(sec * 1000.0)
	var cur_until: int = int(t.get_meta(&"pve_overwhelmed_until", 0))
	var cur_mult: float = float(t.get_meta(&"pve_overwhelmed_mult", 0.0)) if cur_until > now else 0.0
	t.set_meta(&"pve_overwhelmed_until", maxi(cur_until, new_until))
	t.set_meta(&"pve_overwhelmed_mult", maxf(cur_mult, mult))
	if slow > 0.0:
		var s_until: int = int(t.get_meta(&"pve_slow_until", 0))
		var s_cur: float = float(t.get_meta(&"pve_slow_mult", 1.0)) if s_until > now else 1.0
		t.set_meta(&"pve_slow_until", maxi(s_until, new_until))
		t.set_meta(&"pve_slow_mult", minf(s_cur, 1.0 - slow))
		if t.has_method(&"apply_slow"):
			t.call(&"apply_slow", 1.0 - slow, sec)


static func is_boss(t: Node) -> bool:
	if t == null:
		return false
	if t.is_in_group(&"boss") or t.is_in_group(&"bosses"):
		return true
	if "is_boss" in t and bool(t.get("is_boss")):
		return true
	if t.has_method(&"is_boss"):
		return bool(t.call(&"is_boss"))
	return bool(t.get_meta(&"is_boss", false)) or bool(t.get_meta(&"boss", false))


static func _alive(t: Node) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t.has_method(&"is_dead"):
		if bool(t.call(&"is_dead")):
			return false
	elif "is_dead" in t and bool(t.get("is_dead")):
		return false
	if t.has_method(&"is_alive"):
		return bool(t.call(&"is_alive"))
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
	data["behavior"] = "throwable"
	if reliable and rig.has_method(&"replicate_world"):
		rig.call(&"replicate_world", NET_KIND, data, &"throwable")
	elif not reliable and rig.has_method(&"replicate_world_state"):
		rig.call(&"replicate_world_state", NET_KIND, uid, data, &"throwable")


## Client replica: apply a packet.
func apply_net(data: Dictionary) -> void:
	if str(data.get("ev", "")) == "detonate":
		exploded = true
		play_detonation_fx(self, StringName(str(data.get("gadget", gadget))), data.get("pos", global_position),
			float(data.get("radius", radius)), float(data.get("zone_sec", 0.0)), float(data.get("zone_radius", radius)))
		queue_free()


# --------------------------------------------------------------------------------------------
# Visuals
# --------------------------------------------------------------------------------------------

func _build_model() -> void:
	if ResourceLoader.exists(WORLD_MODELS_PATH):
		_wm = load(WORLD_MODELS_PATH) as GDScript
	var builder: String = "build_textbook" if gadget == &"textbook" else "build_emp_puck"
	if _wm != null and _script_has(_wm, builder):
		var m: Variant = _wm.call(StringName(builder)) if gadget == &"textbook" else _wm.call(StringName(builder), true)
		if m is Node3D:
			model = m
			_wm_anim = _script_has(_wm, "animate_prop")
	if model == null:
		model = Node3D.new()
		var mi := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		if gadget == &"textbook":
			var bm := BoxMesh.new()
			bm.size = Vector3(0.26, 0.065, 0.21)
			mi.mesh = bm
			mat.albedo_color = Color(0.75, 0.12, 0.1)
		else:
			var cm := CylinderMesh.new()
			cm.top_radius = 0.075
			cm.bottom_radius = 0.075
			cm.height = 0.05
			mi.mesh = cm
			mat.albedo_color = Color(0.1, 0.12, 0.16)
			mat.emission_enabled = true
			mat.emission = COL_EMP
			mat.emission_energy_multiplier = 1.5
		mi.material_override = mat
		model.add_child(mi)
	model.name = "Model"
	add_child(model)


static func _script_has(s: Script, fn: String) -> bool:
	if s == null:
		return false
	for m in s.get_script_method_list():
		if str(m.get("name", "")) == fn:
			return true
	return false


func _sfx(event: StringName, pos: Vector3) -> void:
	_weapon_sfx(self, rig, weapon_id, event, pos)


## Sound only through the rig (rig.sfx_weapon) or AudioDirector.play_weapon (def sfx table keys).
static func _weapon_sfx(from_node: Node, r: Node, wid: StringName, event: StringName, pos: Vector3) -> void:
	if r != null and is_instance_valid(r) and r.has_method(&"sfx_weapon"):
		r.call(&"sfx_weapon", wid, event, pos)
		return
	if from_node == null or not is_instance_valid(from_node) or not from_node.is_inside_tree():
		return
	var ad: Node = from_node.get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", wid, event, pos)


## All peers: the signature detonation FX. Safe headless (returns early after sounds).
static func play_detonation_fx(from_node: Node, kind: StringName, pos: Vector3, r: float, zone_sec: float = 0.0, zone_r: float = 6.0) -> void:
	if from_node == null or not is_instance_valid(from_node) or not from_node.is_inside_tree():
		return
	var wid: StringName = &"textbook_grenade" if kind == &"textbook" else &"bluelight_emp"
	var rr: Node = from_node.get("rig") as Node if ("rig" in from_node) else null
	_weapon_sfx(from_node, rr, wid, &"impact", pos)
	_weapon_sfx(from_node, rr, wid, &"pages" if kind == &"textbook" else &"strobe", pos)
	if FX.is_headless():
		return
	var parent: Node = FX.world_parent(from_node)
	if parent == null:
		return
	if kind == &"textbook":
		_fx_textbook(parent, pos, r)
		if zone_sec > 0.0:
			_fx_zone(parent, pos, zone_r, zone_sec)
	else:
		_fx_emp(parent, pos, r)


## Adversarial review: detonation FX share cached meshes/materials and use fewer nodes (was 22 pages + 12 labels).
const PAGE_COUNT := 14
const FORMULA_LABELS := 8
static var _page_mesh_c: QuadMesh = null
static var _page_mat_c: StandardMaterial3D = null
static var _emp_ring_mesh_c: TorusMesh = null


static func _cached_page_mesh() -> QuadMesh:
	if _page_mesh_c == null:
		_page_mesh_c = QuadMesh.new()
		_page_mesh_c.size = Vector2(0.30, 0.40)   # 1.4x the old 0.21x0.28: fewer (14) but bigger pages read the same
	return _page_mesh_c


static func _cached_page_mat() -> StandardMaterial3D:
	if _page_mat_c == null:
		_page_mat_c = StandardMaterial3D.new()
		_page_mat_c.albedo_color = COL_PAPER
		_page_mat_c.cull_mode = BaseMaterial3D.CULL_DISABLED
		_page_mat_c.emission_enabled = true
		_page_mat_c.emission = COL_PAPER
		_page_mat_c.emission_energy_multiplier = 0.35
	return _page_mat_c


static func _cached_emp_ring_mesh() -> TorusMesh:
	if _emp_ring_mesh_c == null:
		_emp_ring_mesh_c = TorusMesh.new()
		_emp_ring_mesh_c.inner_radius = 0.92
		_emp_ring_mesh_c.outer_radius = 1.0
		_emp_ring_mesh_c.rings = 48
		_emp_ring_mesh_c.ring_segments = 6
	return _emp_ring_mesh_c


static func _fx_textbook(parent: Node, pos: Vector3, r: float) -> void:
	var c: Vector3 = pos + Vector3(0.0, 0.4, 0.0)
	FX.light_flash(parent, c, Color(1.0, 0.92, 0.75), 5.0, r * 1.5, 0.18)
	FX.burst(parent, c, COL_PAPER, 28, 7.0, 0.7, 0.07)
	FX.ring(parent, pos + Vector3(0.0, 0.08, 0.0), r, COL_GOLD, 0.5, 0.15)
	FX.smoke_puff(parent, c, Color(0.85, 0.83, 0.78, 0.5), 1.4, 0.9)
	FX.formula_flurry(parent, c, r * 0.5, COL_INK)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Pages: tumbling paper quads flung outward (one cached QuadMesh + material shared by every page/detonation).
	var page_mesh: QuadMesh = _cached_page_mesh()
	var page_mat: StandardMaterial3D = _cached_page_mat()
	for i in PAGE_COUNT:
		var page := MeshInstance3D.new()
		page.mesh = page_mesh
		page.material_override = page_mat
		page.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(page)
		page.global_position = c
		page.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 1.2), rng.randf_range(-1, 1)).normalized()
		var dist: float = rng.randf_range(0.4, 0.75) * r
		var end: Vector3 = c + dir * dist + Vector3(0.0, -0.4, 0.0)
		var life: float = rng.randf_range(0.9, 1.5)
		var tw := page.create_tween().set_parallel(true)
		tw.tween_property(page, "global_position", end, life).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.tween_property(page, "rotation", page.rotation + Vector3(rng.randf_range(-8, 8), rng.randf_range(-8, 8), rng.randf_range(-8, 8)), life)
		tw.tween_property(page, "scale", Vector3.ONE * 0.2, life).set_delay(life * 0.5)
		tw.chain().tween_callback(page.queue_free)
	# Formula flurry (∫ ∂ Σ ...): billboarded ink labels that burst outward and float up.
	for i in FORMULA_LABELS:
		var txt: String = FORMULAS[i % FORMULAS.size()]
		var ang: float = TAU * float(i) / float(FORMULA_LABELS) + rng.randf_range(-0.2, 0.2)
		var dir2 := Vector3(cos(ang), rng.randf_range(0.35, 0.9), sin(ang)).normalized()
		var lab := Label3D.new()
		lab.text = txt
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = false
		lab.font_size = 96 if txt.length() <= 2 else 56
		lab.pixel_size = 0.006
		lab.outline_size = 18
		lab.modulate = COL_INK if i % 3 != 0 else Color(0.85, 0.08, 0.12)
		lab.outline_modulate = COL_PAPER
		lab.shaded = false
		parent.add_child(lab)
		lab.global_position = c
		var life2: float = rng.randf_range(1.3, 1.9)
		var dest: Vector3 = c + dir2 * rng.randf_range(0.45, 0.8) * r + Vector3(0.0, 1.2, 0.0)
		lab.scale = Vector3.ONE * 0.3
		var tw2 := lab.create_tween().set_parallel(true)
		tw2.tween_property(lab, "global_position", dest, life2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw2.tween_property(lab, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw2.tween_property(lab, "modulate:a", 0.0, life2 * 0.4).set_delay(life2 * 0.6)
		tw2.tween_property(lab, "outline_modulate:a", 0.0, life2 * 0.4).set_delay(life2 * 0.6)
		tw2.chain().tween_callback(lab.queue_free)
	FX.text_pop(parent, c + Vector3(0.0, 1.6, 0.0), "OVERWHELMED", Color(0.85, 0.08, 0.12), 0.5, 1.2)


## Required Reading lecture zone: a gold chalk circle + sign that lingers for zone_sec.
static func _fx_zone(parent: Node, pos: Vector3, zr: float, zsec: float) -> void:
	var holder := Node3D.new()
	holder.name = "LectureZone"
	parent.add_child(holder)
	holder.global_position = pos + Vector3(0.0, 0.05, 0.0)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = zr
	cm.bottom_radius = zr
	cm.height = 0.02
	cm.radial_segments = 48
	disc.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.16)
	disc.material_override = dm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(disc)
	var edge := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = zr - 0.12
	tm.outer_radius = zr
	tm.rings = 64
	tm.ring_segments = 4
	edge.mesh = tm
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = COL_GOLD
	em.emission_enabled = true
	em.emission = COL_GOLD
	em.emission_energy_multiplier = 1.4
	edge.material_override = em
	edge.scale = Vector3(1.0, 0.3, 1.0)
	holder.add_child(edge)
	var lab := Label3D.new()
	lab.text = "REQUIRED READING"
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.font_size = 64
	lab.pixel_size = 0.006
	lab.outline_size = 14
	lab.modulate = COL_INK
	lab.outline_modulate = COL_PAPER
	lab.shaded = false
	lab.position = Vector3(0.0, 2.4, 0.0)
	holder.add_child(lab)
	var tw := holder.create_tween()
	tw.tween_interval(maxf(0.1, zsec - 0.4))
	tw.tween_property(holder, "scale", Vector3(1.0, 0.01, 1.0), 0.4)
	tw.tween_callback(holder.queue_free)


static func _fx_emp(parent: Node, pos: Vector3, r: float) -> void:
	var c: Vector3 = pos + Vector3(0.0, 0.25, 0.0)
	FX.burst(parent, c, Color(0.6, 0.85, 1.0), 26, 9.0, 0.45, 0.05)
	FX.ring(parent, pos + Vector3(0.0, 0.1, 0.0), r, COL_EMP, 0.6, 0.3)
	# Blue strobe: expanding emissive rings + a strobing light (Campus Safety blue light).
	var holder := Node3D.new()
	holder.name = "EmpStrobe"
	parent.add_child(holder)
	holder.global_position = pos + Vector3(0.0, 0.12, 0.0)
	var light := OmniLight3D.new()
	light.light_color = COL_EMP
	light.light_energy = 8.0
	light.omni_range = r * 1.4
	light.position = Vector3(0.0, 1.2, 0.0)
	holder.add_child(light)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.albedo_color = Color(0.35, 0.65, 1.0, 0.95)
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var ring := MeshInstance3D.new()
		ring.mesh = _cached_emp_ring_mesh()
		ring.material_override = ring_mat.duplicate()
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.scale = Vector3(0.2, 0.6, 0.2)
		holder.add_child(ring)
		var delay: float = 0.13 * i
		var tw := ring.create_tween().set_parallel(true)
		tw.tween_property(ring, "scale", Vector3(r, 1.0 + i * 0.4, r), 0.55).set_delay(delay).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.3).set_delay(delay + 0.35)
	# Vertical strobe column.
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.6
	cyl.height = 4.0
	col.mesh = cyl
	var col_mat: StandardMaterial3D = ring_mat.duplicate()
	col_mat.albedo_color = Color(0.3, 0.6, 1.0, 0.45)
	col.material_override = col_mat
	col.position = Vector3(0.0, 2.0, 0.0)
	holder.add_child(col)
	var tl := light.create_tween()
	for k in 6:
		tl.tween_property(light, "light_energy", 10.0, 0.0)
		tl.tween_callback(col.set.bind("visible", true))
		tl.tween_interval(0.06)
		tl.tween_property(light, "light_energy", 0.0, 0.0)
		tl.tween_callback(col.set.bind("visible", false))
		tl.tween_interval(0.08)
	tl.tween_callback(holder.queue_free)
	FX.text_pop(parent, c + Vector3(0.0, 1.8, 0.0), "SYSTEMS OFFLINE", COL_EMP, 0.45, 1.0)
