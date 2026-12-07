extends RefCounted
## WeaponContext (owner: Weapons worker B). Host-only helper passed to behavior `server_fire(ctx, ...)`.
## Contract: entities/weapons/WEAPONS_CONTRACT.md §5. Everything is null-safe and headless-safe.
##
## Fields: rig, owner (player Node3D), peer_id, space (PhysicsDirectSpaceState3D), world (Node for spawned
## entities), weapon_id, now (sec), stats (compute_stats dict of the weapon being fired), entry (loadout entry).
## Extra: last_pierce_end (Vector3, end point of the last raycast_pierce), last_ray_end (end of last raycast).

const PhysicsLayersScript := preload("res://core/PhysicsLayers.gd")
## deal_damage applies the team-wide "marked" meta (pve_marked_until msec / pve_marked_mult); BallisticsCommon checks this.
const HANDLES_MARKED := true

## Fallback mod effects when compute_stats does not provide `mod_effects` (keyed by mod id).
const MOD_EFFECT_FALLBACK := {
	&"cryo_core": {"cryo_on_hit": 0.3},
	&"emp_core": {"emp_proc_chance": 0.05, "emp_proc_sec": 1.0},
	&"plasma_core": {"shield_dmg_mult": 1.25, "hull_dmg_mult": 0.9},
	&"recycler": {"ammo_save_chance": 0.08},
	&"lucky_gold_rivet": {"bb_kill_mult": 1.15},
	&"hail_purdue_keychain": {"revive_kill_heal": 5.0},
	&"library_mode": {"aggro_radius_mult": 0.5},
}

const DEFAULT_RAY_MASK: int = PhysicsLayersScript.MASK_PROJ_PLAYER   # world|vehicles|enemies|props|interact
const ENEMY_MASK: int = PhysicsLayersScript.ENEMIES_NPCS
const WORLD_MASK: int = PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS

var rig: Node = null
var owner: Node3D = null
var peer_id: int = 1
var space: PhysicsDirectSpaceState3D = null
var world: Node = null
var weapon_id: StringName = &""
var now: float = 0.0
var stats: Dictionary = {}
var entry: Dictionary = {}
var last_pierce_end: Vector3 = Vector3.ZERO
var last_ray_end: Vector3 = Vector3.ZERO
## Optional deterministic RNG (tests can seed it).
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Damage-dealt log for tests / behaviors: Array of {target, dealt, crit, killed, type}.
var log: Array = []
const LOG_MAX := 256
var _ex_frame: int = -1
var _ex_cache: Array[RID] = []
static var _sphere_cache: Dictionary = {}   # radius (rounded mm) -> SphereShape3D
## If true, deal_damage never rolls random procs/crits (tests).
var deterministic: bool = false

static var _uid_counter: int = 1000


## Build a context. `p_owner` may be null (pure-logic tests). Pulls space/world from whichever node is valid.
static func make(p_rig: Node, p_owner: Node3D, p_weapon_id: StringName = &"", p_stats: Dictionary = {}, p_entry: Dictionary = {}) -> RefCounted:
	var ctx = load("res://entities/weapons/WeaponContext.gd").new()
	ctx.rig = p_rig
	ctx.owner = p_owner
	ctx.weapon_id = p_weapon_id
	ctx.stats = p_stats
	ctx.entry = p_entry
	ctx.now = Time.get_ticks_msec() / 1000.0
	ctx.rng.randomize()
	ctx.peer_id = _peer_of(p_owner, p_rig)
	var anchor: Node = p_owner if (p_owner != null and is_instance_valid(p_owner)) else p_rig
	if anchor != null and is_instance_valid(anchor) and anchor.is_inside_tree():
		if anchor is Node3D:
			var w3d := (anchor as Node3D).get_world_3d()
			if w3d != null:
				ctx.space = w3d.direct_space_state
		ctx.world = _find_world(anchor)
	return ctx


static func _peer_of(p_owner: Node, p_rig: Node) -> int:
	if p_rig != null and is_instance_valid(p_rig) and p_rig.has_method("get_owner_peer_id"):
		return int(p_rig.get_owner_peer_id())
	if p_owner != null and is_instance_valid(p_owner):
		var v: Variant = p_owner.get("peer_id")
		if v is int and int(v) > 0:
			return int(v)
		var n := String(p_owner.name)
		if n.is_valid_int() and n.to_int() > 0:
			return n.to_int()
	return 1


static func _find_world(anchor: Node) -> Node:
	var tree := anchor.get_tree()
	if tree == null:
		return null
	# Owner lives inside a SubViewport (split-screen / two-peer test branches): spawn into THAT viewport's top-level
	# scene so host-simulated entities share the owner's physics space (not the root current_scene's).
	var vp := anchor.get_viewport()
	if vp != null and vp != tree.root:
		var n: Node = anchor
		while n.get_parent() != null and n.get_parent() != vp:
			n = n.get_parent()
		if n.get_parent() == vp:
			var vsys := n.get_node_or_null("WeaponWorld")
			return vsys if vsys != null else n
	var scene := tree.current_scene
	if scene != null and is_instance_valid(scene):
		var sys := scene.get_node_or_null("WeaponWorld")
		if sys != null:
			return sys
		return scene
	return tree.root


func uid() -> int:
	_uid_counter += 1
	return _uid_counter * 8 + (peer_id % 8)


func is_valid() -> bool:
	return space != null


# ==============================================================================
# Queries
# ==============================================================================

func _base_excludes(extra: Array = []) -> Array[RID]:
	# Cached per physics frame (adversarial review P2): pellets/ticks in one frame reuse the group scan.
	var pf := Engine.get_physics_frames()
	if _ex_frame != pf:
		_ex_frame = pf
		_ex_cache = _scan_excludes()
	var ex: Array[RID] = _ex_cache.duplicate()
	for e in extra:
		if e is RID:
			ex.append(e)
		elif e is CollisionObject3D and is_instance_valid(e):
			ex.append((e as CollisionObject3D).get_rid())
	return ex


func _scan_excludes() -> Array[RID]:
	var ex: Array[RID] = []
	if owner != null and is_instance_valid(owner) and owner is CollisionObject3D:
		ex.append((owner as CollisionObject3D).get_rid())
	var tree := _tree()
	if tree != null:
		for p in tree.get_nodes_in_group(&"player"):
			if p is CollisionObject3D and is_instance_valid(p):
				ex.append((p as CollisionObject3D).get_rid())
		for d in tree.get_nodes_in_group(&"player_faction_decoy"):
			if d is CollisionObject3D and is_instance_valid(d):
				ex.append((d as CollisionObject3D).get_rid())
	return ex


func _tree() -> SceneTree:
	for n in [owner, rig, world]:
		if n != null and is_instance_valid(n) and (n as Node).is_inside_tree():
			return (n as Node).get_tree()
	return null


## Resolve the damageable node for a collider (walks up parents; weakpoint areas map to damage_owner).
static func resolve_target(collider: Object) -> Node:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return null
	var n: Node = collider
	if n.has_meta(&"damage_owner"):
		var o: Variant = n.get_meta(&"damage_owner")
		if o is Node and is_instance_valid(o):
			return o
	var depth := 0
	while n != null and depth < 6:
		if n.has_method("apply_damage") and not n.is_in_group(&"player"):
			return n
		n = n.get_parent()
		depth += 1
	return null


static func _is_alive(t: Object) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t.has_method("is_alive"):
		return bool(t.call("is_alive"))
	var d: Variant = t.get("is_dead")
	if d is bool:
		return not bool(d)
	return true


static func aim_point(t: Node) -> Vector3:
	if t == null or not is_instance_valid(t) or not (t is Node3D):
		return Vector3.ZERO
	if t.has_method("body_point"):
		return t.call("body_point")
	return (t as Node3D).global_position + Vector3(0.0, 0.9, 0.0)


func _is_weakpoint_area(c: Object) -> bool:
	if not (c is Area3D):
		return false
	var a := c as Area3D
	return a.is_in_group(&"weakpoint") or bool(a.get_meta(&"is_weakpoint", false))


## raycast(origin, dir, range_m, opts) -> {hit, position, normal, collider, target, weakpoint, wp_area, distance}
## opts: mask:int, ignore:Array (nodes or RIDs), areas:bool (default true), world_only:bool.
func raycast(origin: Vector3, dir: Vector3, range_m: float, opts: Dictionary = {}) -> Dictionary:
	var res := {"hit": false, "position": origin + dir * range_m, "normal": Vector3.ZERO, "collider": null,
		"target": null, "weakpoint": false, "wp_area": null, "distance": range_m}
	last_ray_end = res["position"]
	if space == null or not origin.is_finite() or not dir.is_finite() or dir.length_squared() < 1e-8 or range_m <= 0.0:
		return res
	var d := dir.normalized()
	var mask: int = int(opts.get("mask", WORLD_MASK if bool(opts.get("world_only", false)) else DEFAULT_RAY_MASK))
	var ex := _base_excludes(opts.get("ignore", []))
	var to := origin + d * range_m
	var q := PhysicsRayQueryParameters3D.create(origin, to, mask, ex)
	q.collide_with_areas = bool(opts.get("areas", true))
	q.collide_with_bodies = true
	q.hit_from_inside = false
	for _i in 12:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return res
		var col: Object = hit.get("collider")
		if col is Area3D:
			if _is_weakpoint_area(col) and (col as Area3D).collision_layer != 0:
				var owner_t := resolve_target(col)
				if owner_t != null and _is_alive(owner_t):
					return _fill(res, hit, origin, owner_t, true, col)
			ex.append(hit.get("rid"))
			q.exclude = ex
			continue
		if col is Node and (col as Node).is_in_group(&"player"):
			ex.append(hit.get("rid"))
			q.exclude = ex
			continue
		var t := resolve_target(col)
		if t != null and not _is_alive(t):
			# Dead bodies don't eat shots.
			ex.append(hit.get("rid"))
			q.exclude = ex
			continue
		return _fill(res, hit, origin, t, false, null)
	return res


func _fill(res: Dictionary, hit: Dictionary, origin: Vector3, t: Node, wp: bool, wp_area: Object) -> Dictionary:
	res["hit"] = true
	res["position"] = hit.get("position", origin)
	res["normal"] = hit.get("normal", Vector3.UP)
	res["collider"] = hit.get("collider")
	res["target"] = t
	res["weakpoint"] = wp
	res["wp_area"] = wp_area
	res["distance"] = origin.distance_to(res["position"])
	last_ray_end = res["position"]
	return res


## Pierces up to max_targets damageable targets. With wall_pierce_m > 0 it may pass through walls whose total
## thickness along the ray is <= wall_pierce_m. Returns target hits only (in order); last_pierce_end = where it stopped.
func raycast_pierce(origin: Vector3, dir: Vector3, range_m: float, max_targets: int, wall_pierce_m: float = 0.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	last_pierce_end = origin + d * range_m
	if space == null:
		return out
	var ignore: Array = []
	var seen := {}
	var start := origin
	var travelled := 0.0
	var wall_budget := maxf(0.0, wall_pierce_m)
	for _i in 32:
		var remaining := range_m - travelled
		if remaining <= 0.01:
			break
		var r := raycast(start, d, remaining, {"ignore": ignore})
		if not bool(r["hit"]):
			last_pierce_end = start + d * remaining
			break
		var pos: Vector3 = r["position"]
		travelled += start.distance_to(pos)
		var t: Node = r["target"]
		if t != null:
			var id := t.get_instance_id()
			if not seen.has(id):
				seen[id] = true
				r["distance"] = travelled
				out.append(r)
			# ignore the whole target (body + weakpoint areas)
			if t is CollisionObject3D:
				ignore.append((t as CollisionObject3D).get_rid())
			if r["collider"] is CollisionObject3D:
				ignore.append((r["collider"] as CollisionObject3D).get_rid())
			for c in t.find_children("*", "Area3D", true, false):
				ignore.append((c as Area3D).get_rid())
			if out.size() >= max_targets:
				last_pierce_end = pos
				break
			start = pos + d * 0.01
			continue
		# world hit: try to pierce the wall; if we can't, the blocking hit is appended (target == null).
		r["distance"] = travelled
		if wall_budget <= 0.0:
			last_pierce_end = pos
			out.append(r)
			break
		var exit := _find_exit(pos, d, wall_budget, r["collider"])
		if exit == Vector3.INF:
			last_pierce_end = pos
			out.append(r)
			break
		var thick := pos.distance_to(exit)
		wall_budget -= thick
		travelled += thick
		start = exit + d * 0.02
	return out


## Cast back from (pos + d*max_thick) toward pos to find where the ray leaves the collider. INF if thicker.
func _find_exit(pos: Vector3, d: Vector3, max_thick: float, collider: Object) -> Vector3:
	if space == null or not (collider is CollisionObject3D):
		return Vector3.INF
	var far := pos + d * (max_thick + 0.001)
	# If the far point is still inside the collider, the wall is too thick.
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = far
	pq.collision_mask = (collider as CollisionObject3D).collision_layer
	pq.collide_with_areas = false
	for h in space.intersect_point(pq, 8):
		if h.get("collider") == collider:
			return Vector3.INF
	var q := PhysicsRayQueryParameters3D.create(far, pos + d * 0.001, (collider as CollisionObject3D).collision_layer)
	q.collide_with_areas = false
	q.hit_from_inside = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	if hit.get("collider") != collider:
		# Another wall behind; treat that face as exit of the combined slab.
		return Vector3.INF
	return hit.get("position", Vector3.INF)


## Enemies within radius of center (group "enemies"/"enemy" + physics on ENEMIES_NPCS). Sorted by distance.
## opts: los:bool (default false), max:int, exclude:Array, include_dead:bool, groups:Array.
func targets_in_radius(center: Vector3, radius: float, opts: Dictionary = {}) -> Array[Node3D]:
	var found := {}
	var out: Array[Node3D] = []
	var tree := _tree()
	var exclude: Array = opts.get("exclude", [])
	var include_dead := bool(opts.get("include_dead", false))
	var groups: Array = opts.get("groups", [&"enemies", &"enemy"])
	var cands: Array = []
	if tree != null:
		for g in groups:
			for n in tree.get_nodes_in_group(g):
				cands.append(n)
	if space != null and radius > 0.0:
		var rkey := int(round(radius * 1000.0))
		var shape: SphereShape3D = _sphere_cache.get(rkey) as SphereShape3D
		if shape == null:
			shape = SphereShape3D.new()
			shape.radius = radius
			if _sphere_cache.size() < 64:
				_sphere_cache[rkey] = shape
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = shape
		sq.transform = Transform3D(Basis.IDENTITY, center)
		sq.collision_mask = ENEMY_MASK
		sq.collide_with_areas = false
		sq.exclude = _base_excludes()
		for h in space.intersect_shape(sq, 64):
			var t := resolve_target(h.get("collider"))
			if t != null:
				cands.append(t)
	var my_w3d := _my_world3d()
	for n in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var id := (n as Node).get_instance_id()
		if found.has(id) or exclude.has(n):
			continue
		if (n as Node).is_in_group(&"player"):
			continue
		if my_w3d != null and (n as Node3D).is_inside_tree() and (n as Node3D).get_world_3d() != my_w3d:
			continue   # group candidates from another World3D (split viewports / two-peer test branches)
		if not include_dead and not _is_alive(n):
			continue
		var dist := _dist_to(n as Node3D, center)
		if dist > radius:
			continue
		if bool(opts.get("los", false)) and not has_los(center, aim_point(n)):
			continue
		found[id] = dist
		out.append(n as Node3D)
	out.sort_custom(func(a, b): return float(found[a.get_instance_id()]) < float(found[b.get_instance_id()]))
	var mx := int(opts.get("max", 0))
	if mx > 0 and out.size() > mx:
		out.resize(mx)
	return out


## Distance from center to the nearer of the target's feet / aim point (capsule-ish).
static func _dist_to(n: Node3D, center: Vector3) -> float:
	var a := n.global_position
	var b := aim_point(n)
	var c := a + Vector3(0.0, 1.6, 0.0)
	return minf(center.distance_to(a), minf(center.distance_to(b), center.distance_to(c)))


func targets_in_cone(origin: Vector3, dir: Vector3, range_m: float, half_angle_deg: float, opts: Dictionary = {}) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var d := dir.normalized() if dir.length_squared() > 1e-8 else Vector3.FORWARD
	var cos_half := cos(deg_to_rad(clampf(half_angle_deg, 0.0, 180.0)))
	var o2 := opts.duplicate()
	o2.erase("max")
	for t in targets_in_radius(origin, range_m, o2):
		var to := aim_point(t) - origin
		if to.length_squared() < 1e-6:
			out.append(t)
			continue
		# Accept if aim point, feet or head is inside the cone (big targets).
		var ok := false
		for p in [aim_point(t), t.global_position + Vector3(0, 0.2, 0), t.global_position + Vector3(0, 1.6, 0)]:
			var v: Vector3 = p - origin
			if v.length() <= range_m + 0.5 and v.normalized().dot(d) >= cos_half:
				ok = true
				break
		if ok:
			out.append(t)
	var mx := int(opts.get("max", 0))
	if mx > 0 and out.size() > mx:
		out.resize(mx)
	return out


func has_los(from: Vector3, to: Vector3) -> bool:
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayersScript.WORLD_STATIC, _base_excludes())
	q.collide_with_areas = false
	return space.intersect_ray(q).is_empty()


## The owner's World3D (null when unknown -> no world filtering).
func _my_world3d() -> World3D:
	var a: Node = owner if (owner != null and is_instance_valid(owner)) else (rig if (rig != null and is_instance_valid(rig)) else null)
	if a is Node3D and (a as Node3D).is_inside_tree():
		return (a as Node3D).get_world_3d()
	return null


func players_in_radius(center: Vector3, r: float, alive_only: bool = true) -> Array:
	var out: Array = []
	var tree := _tree()
	if tree == null:
		return out
	var my_w3d := _my_world3d()
	for p in tree.get_nodes_in_group(&"player_alive" if alive_only else &"player"):
		if p is Node3D and is_instance_valid(p) and (p as Node3D).global_position.distance_to(center) <= r:
			if my_w3d == null or (p as Node3D).get_world_3d() == my_w3d:
				out.append(p)
	if alive_only and out.is_empty():
		# Fallback for players that don't use the player_alive group.
		for p in tree.get_nodes_in_group(&"player"):
			if p is Node3D and is_instance_valid(p) and (p as Node3D).global_position.distance_to(center) <= r:
				if my_w3d != null and (p as Node3D).get_world_3d() != my_w3d:
					continue
				if not p.has_method("is_alive") or bool(p.call("is_alive")):
					out.append(p)
	return out


# ==============================================================================
# Damage
# ==============================================================================

## Mod effects aggregated from stats (compute_stats `mod_effects`, else fallback by mod id).
func mod_effects() -> Dictionary:
	var me: Variant = stats.get("mod_effects", null)
	if me is Dictionary and not (me as Dictionary).is_empty():
		return me
	var out := {}
	var mods: Variant = stats.get("mods", [])
	if mods is Array:
		for m in mods:
			var mid := StringName(str(m.get("id", "")) if m is Dictionary else str(m))
			var eff: Dictionary = MOD_EFFECT_FALLBACK.get(mid, {})
			for k in eff:
				out[k] = eff[k]
	return out


static func target_has_shield(t: Object) -> bool:
	if t == null or not is_instance_valid(t):
		return false
	if t.has_method("has_shield"):
		return bool(t.call("has_shield"))
	for key in ["shield", "shield_hp"]:
		var v: Variant = t.get(key)
		if (v is float or v is int) and float(v) > 0.0:
			return true
	return false


## Current shield points of a target (0 when unknown).
static func target_shield_value(t: Object) -> float:
	if t == null or not is_instance_valid(t):
		return 0.0
	for m in ["get_shield", "get_shield_hp"]:
		if t.has_method(m):
			var r: Variant = t.call(m)
			if r is float or r is int:
				return maxf(0.0, float(r))
	for key in ["shield", "shield_hp", "current_shield"]:
		var v: Variant = t.get(key)
		if v is float or v is int:
			return maxf(0.0, float(v))
	return 0.0


## Shield-only multiplier (lead ruling): shield_take = min(D*m, S); leftover_raw = D - shield_take/m;
## returns the single-call effective amount shield_take + leftover_raw. HP damage is never multiplied.
## If S is unknown (0) but the target reports a shield, the whole hit is treated as shield damage.
static func shield_split_amount(d: float, m: float, s: float) -> float:
	if d <= 0.0 or m <= 0.0 or is_equal_approx(m, 1.0):
		return d
	if s <= 0.0:
		return d * m
	var shield_take := minf(d * m, s)
	var leftover_raw := maxf(0.0, d - shield_take / m)
	return shield_take + leftover_raw


## Host-authoritative damage. Returns {dealt:float, killed:bool, crit:bool, amount:float}.
## opts: shield_mult:float, source:Node (default owner), no_procs:bool, no_crit:bool, crit:bool (force),
##       wp_area:Area3D, no_event:bool, headshot:bool (kill feed), silent:bool.
func deal_damage(target: Object, amount: float, dmg_type: Variant, hit_pos: Vector3, weakpoint: bool = false, opts: Dictionary = {}) -> Dictionary:
	var res := {"dealt": 0.0, "killed": false, "crit": false, "amount": 0.0}
	if target == null or not is_instance_valid(target) or not (target is Node):
		return res
	var t := target as Node
	if not t.has_method("apply_damage") or not is_finite(amount) or amount <= 0.0:
		return res
	if t.is_in_group(&"player"):
		return res   # PvE: no friendly fire
	if not _is_alive(t):
		return res
	var type_sn := StringName(str(dmg_type)) if dmg_type != null else &"kinetic"
	var source: Node = opts.get("source", owner) as Node
	if source != null and not is_instance_valid(source):
		source = null
	var source_is_player := source != null and source.is_in_group(&"player")
	var mult := 1.0
	# Overwhelmed (Textbook). EnemyBase self-applies it for NON-player sources (including source == null), so we apply
	# it for players, and for null sources only on targets that don't self-apply (balance P0 #4: never x1.25^2).
	if source_is_player or (source == null and not t.has_method(&"_status_overwhelmed_active")):
		var until: Variant = t.get_meta(&"pve_overwhelmed_until", 0) if t.has_meta(&"pve_overwhelmed_until") else 0
		if (until is int or until is float) and Time.get_ticks_msec() < int(until):
			mult *= float(t.get_meta(&"pve_overwhelmed_mult", 1.25))
	# Marked (carbine Office Hours): team-wide bonus while pve_marked_until (msec) is in the future.
	if t.has_meta(&"pve_marked_until"):
		var mu: Variant = t.get_meta(&"pve_marked_until", 0)
		if (mu is int or mu is float) and Time.get_ticks_msec() < int(mu):
			mult *= float(t.get_meta(&"pve_marked_mult", 1.10))
	# Owner buffs (downed -50%, global damage buffs).
	if owner != null and is_instance_valid(owner):
		if owner.has_method("get_outgoing_damage_mult"):
			mult *= float(owner.call("get_outgoing_damage_mult"))
		if owner.has_method("get_damage_multiplier"):
			mult *= float(owner.call("get_damage_multiplier"))
		# Perk "dmg" (reststops shop #5). PlayerController.get_outgoing_damage_mult already folds in get_stat_mult(dmg),
		# so only apply it here when the owner has no get_stat_mult (harness / other owners) -> never double.
		if not owner.has_method("get_stat_mult") and rig != null and is_instance_valid(rig) and rig.has_method("perk_mult"):
			mult *= float(rig.call("perk_mult", &"dmg"))
	var has_sh := target_has_shield(t)
	# Lead ruling (shield_mult refinement): the shield multiplier applies ONLY to the part of the hit the shield absorbs.
	var sm := float(opts.get("shield_mult", 1.0))
	if sm <= 0.0:
		sm = 1.0
	var fx := {} if bool(opts.get("no_procs", false)) else mod_effects()
	if not fx.is_empty():
		if has_sh:
			sm *= float(fx.get("shield_dmg_mult", 1.0))
		else:
			mult *= float(fx.get("hull_dmg_mult", 1.0))
	# Weapon crit roll (crit_chance from rarity/mods; crit_mult from def) MULTIPLIES. opts.crit only sets the
	# hit-marker crit flag (behaviors that compute their own crit, e.g. revolver curve, pass the boosted amount).
	# Weakpoints count as crit for hit markers too (EnemyBase applies the weakpoint mult itself).
	var crit := bool(opts.get("crit", false))
	if not bool(opts.get("no_crit", false)) and not deterministic:
		var cc := float(stats.get("crit_chance", 0.0))
		if cc > 0.0 and rng.randf() < cc:
			crit = true
			var cm := float(stats.get("crit_mult", 1.5))
			mult *= cm if cm > 1.0 else 1.5
	var final_amount := amount * mult
	if has_sh and sm > 0.0 and not is_equal_approx(sm, 1.0):
		# The target may apply its OWN shield multiplier on top (EnemyBase: plasma x1.5). Split in the target's raw units
		# (shield / self_mult) so the weapon's bonus never leaks into hull (balance P2 "double shield split").
		var self_sm := 1.0
		if type_sn == &"plasma":
			var pc: Variant = t.get("PLASMA_SHIELD_MULTIPLIER")
			if pc is float or pc is int:
				self_sm = maxf(1.0, float(pc))
		final_amount = shield_split_amount(final_amount, sm, target_shield_value(t) / self_sm)
	res["amount"] = final_amount
	var wp_area: Object = opts.get("wp_area", null)
	var dealt_v: Variant = 0.0
	if weakpoint and wp_area != null and is_instance_valid(wp_area) and t.has_method("apply_weakpoint_damage"):
		dealt_v = t.call("apply_weakpoint_damage", final_amount, wp_area, hit_pos, source, type_sn)
	elif t.is_in_group(&"enemies") or t.has_method("apply_weakpoint_damage") or t.has_method("apply_emp"):
		dealt_v = t.call("apply_damage", final_amount, hit_pos, source, type_sn, weakpoint)
	else:
		# ARCHITECTURE order for generic damageables (props, walls).
		dealt_v = t.call("apply_damage", final_amount, type_sn, source, hit_pos)
	var dealt := float(dealt_v) if (dealt_v is float or dealt_v is int) else final_amount
	var killed := not _is_alive(t)
	res["dealt"] = dealt
	res["killed"] = killed
	res["crit"] = crit or weakpoint
	log.append({"target": t, "dealt": dealt, "crit": crit, "weakpoint": weakpoint, "killed": killed, "type": type_sn, "amount": final_amount})
	if log.size() > LOG_MAX:
		log = log.slice(log.size() - LOG_MAX)
	# Procs (on hit)
	if not fx.is_empty() and not killed and is_instance_valid(t):
		var cryo := float(fx.get("cryo_on_hit", 0.0))
		if cryo > 0.0:
			apply_status(t, &"cryo", {"stacks": cryo})
		var ec := float(fx.get("emp_proc_chance", 0.0))
		if ec > 0.0 and not deterministic and rng.randf() < ec:
			apply_status(t, &"emp", {"sec": float(fx.get("emp_proc_sec", 1.0)), "damage": 0.0})
	if dealt > 0.0 and not bool(opts.get("no_event", false)):
		_emit_damage_dealt(t, dealt, crit or weakpoint, hit_pos)
	if killed:
		_on_kill(t, weakpoint or bool(opts.get("headshot", false)), fx)
	return res


## Public alias: emit damage_dealt (+ relay to remote owner) exactly once. For behaviors that apply damage themselves.
func emit_damage_dealt(t: Node, dealt: float, crit: bool = false, pos: Vector3 = Vector3.ZERO) -> void:
	_emit_damage_dealt(t, dealt, crit, pos)


func _emit_damage_dealt(t: Node, dealt: float, crit: bool, pos: Vector3) -> void:
	var bus := _bus()
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.emit_signal(&"damage_dealt", peer_id, t, dealt, crit, pos)
	if rig != null and is_instance_valid(rig) and rig.has_method("relay_damage_dealt"):
		rig.call("relay_damage_dealt", t, dealt, crit, pos)


func _on_kill(t: Node, headshot: bool, fx: Dictionary) -> void:
	var victim := ""
	for key in ["display_name", "enemy_display_name"]:
		var v: Variant = t.get(key)
		if v is String and not String(v).is_empty():
			victim = v
			break
	if victim.is_empty():
		victim = String(t.name)
	var killer := ""
	if owner != null and is_instance_valid(owner):
		var dn: Variant = owner.get("display_name")
		killer = String(dn) if (dn is String and not String(dn).is_empty()) else String(owner.name)
	var entry_d := {"killer": killer, "killer_peer": peer_id, "weapon": String(weapon_id), "weapon_name": String(stats.get("name", weapon_id)), "victim": victim, "headshot": headshot}
	if rig != null and is_instance_valid(rig) and rig.has_method("broadcast_kill_feed"):
		rig.call("broadcast_kill_feed", entry_d)
	else:
		var bus := _bus()
		if bus != null and bus.has_signal(&"kill_feed"):
			bus.emit_signal(&"kill_feed", entry_d)
	# Lucky Gold Rivet: flat +bb_per_kill BB per kill (mods.json, summed per rivet). Legacy bb_kill_mult still honoured.
	var bpk := int(round(float(fx.get("bb_per_kill", 0.0))))
	if bpk > 0:
		award_bb(bpk, &"lucky_gold_rivet")
	var bkm := float(fx.get("bb_kill_mult", 1.0))
	if bkm > 1.0:
		var bounty: Variant = t.get("bounty")
		if bounty == null:
			bounty = t.get("bounty_credits")
		var base := float(bounty) if (bounty is int or bounty is float) else 50.0
		var bonus := int(round(base * (bkm - 1.0)))
		if bonus > 0:
			award_bb(bonus, &"lucky_gold_rivet")
	# Hail Purdue Keychain: kills while a teammate is reviving heal the REVIVER(s) (mods.json), not the killer.
	var rkh := float(fx.get("revive_kill_heal", 0.0))
	if rkh > 0.0:
		var tree := _tree()
		if tree != null:
			for pl in tree.get_nodes_in_group(&"player"):
				if is_instance_valid(pl) and pl.has_method("is_reviving") and bool(pl.call("is_reviving")):
					heal_player(pl, rkh)
	if rig != null and is_instance_valid(rig) and rig.has_method("_on_ctx_kill"):
		rig.call("_on_ctx_kill", weapon_id, t, headshot)


static func _bus() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("EventBus")
	return null


# ==============================================================================
# Status effects
# ==============================================================================

## status: stagger{sec}, emp{sec, damage}, cryo{stacks}, clear_cryo, knockback{vec}, overwhelmed{mult, slow, sec},
## burn{dps, sec}, detour{sec}, reveal{sec}, taunt{node, sec}, slow{mult, sec}. Returns true if applied.
func apply_status(target: Object, status: StringName, p: Dictionary = {}) -> bool:
	if target == null or not is_instance_valid(target) or not (target is Node):
		return false
	var t := target as Node
	if t.is_in_group(&"player"):
		return false
	var now_ms := Time.get_ticks_msec()
	var sec := float(p.get("sec", 0.0))
	match status:
		&"stagger":
			t.set_meta(&"pve_stagger_until", now_ms + int(sec * 1000.0))
			if t.has_method("apply_stagger"):
				var r: Variant = t.call("apply_stagger", sec, bool(p.get("bypass", false)))
				return bool(r) if r is bool else true
			return _fallback_status(t, status, p)
		&"emp":
			t.set_meta(&"pve_emp_until", now_ms + int(sec * 1000.0))
			if t.has_method("apply_emp"):
				t.call("apply_emp", sec, float(p.get("damage", 0.0)), owner)
				return true
			if float(p.get("damage", 0.0)) > 0.0:
				deal_damage(t, float(p["damage"]), &"emp", aim_point(t), false, {"no_procs": true})
			return _fallback_status(t, status, p)
		&"cryo":
			if t.has_method("apply_cryo"):
				t.call("apply_cryo", float(p.get("stacks", 1.0)), owner)
				return true
			t.set_meta(&"pve_cryo_stacks", float(t.get_meta(&"pve_cryo_stacks", 0.0)) + float(p.get("stacks", 1.0)))
			return true
		&"clear_cryo":
			if t.has_method("clear_cryo"):
				t.call("clear_cryo")
			else:
				var cs: Variant = t.get("cryo_stacks")
				if cs is float or cs is int:
					t.set("cryo_stacks", 0.0)
				if t.has_method("clear_brittle_frozen"):
					t.call("clear_brittle_frozen")
			t.set_meta(&"pve_cryo_stacks", 0.0)
			return true
		&"knockback":
			var v: Vector3 = p.get("vec", Vector3.ZERO)
			if t.has_method("apply_knockback"):
				t.call("apply_knockback", v)
				return true
			if t is CharacterBody3D:
				(t as CharacterBody3D).velocity += v
				return true
			if t is RigidBody3D:
				(t as RigidBody3D).apply_central_impulse(v)
				return true
			return false
		&"overwhelmed":
			var is_boss := t.is_in_group(&"boss") or bool(t.get("is_boss")) if t.get("is_boss") != null else t.is_in_group(&"boss")
			var mult := float(p.get("boss_mult", 1.10) if is_boss else p.get("mult", 1.25))
			var osec := float(p.get("boss_sec", 3.0) if is_boss else p.get("sec", 6.0))
			var slow := float(p.get("slow", 0.30))
			# Merge, never last-write-wins (balance P0 #3): the higher mult and the later expiry win; a 0% slow never
			# overwrites an active slow.
			var cur_until := int(t.get_meta(&"pve_overwhelmed_until", 0))
			var active := now_ms < cur_until
			var cur_mult := float(t.get_meta(&"pve_overwhelmed_mult", 1.0)) if active else 1.0
			t.set_meta(&"pve_overwhelmed_until", maxi(cur_until, now_ms + int(osec * 1000.0)))
			t.set_meta(&"pve_overwhelmed_mult", maxf(cur_mult, mult))
			if slow > 0.0 and (not is_boss or bool(p.get("slow_boss", false))):
				_apply_slow(t, 1.0 - slow, osec)
			if t.has_method("apply_status"):
				t.call("apply_status", &"overwhelmed", {"mult": mult, "slow": slow, "sec": osec})
			return true
		&"slow":
			_apply_slow(t, float(p.get("mult", 0.7)), sec)
			return true
		&"burn":
			if t.has_method("apply_status"):
				t.call("apply_status", &"burn", p)
				return true
			_start_burn(t, float(p.get("dps", 0.0)), sec, StringName(p.get("type", &"thermite")))
			return true
		&"taunt":
			var node: Variant = p.get("node", null)
			t.set_meta(&"pve_taunt_target", node)
			t.set_meta(&"pve_taunt_until", now_ms + int(sec * 1000.0))
			if node is Node:
				_clear_taunt_on_exit(t, node)
			if t.has_method("apply_taunt") and node is Node3D:
				t.call("apply_taunt", node, sec)
			return true
		&"reveal":
			reveal(t as Node3D if t is Node3D else null, sec)
			return true
		_:
			# detour and anything else
			return _fallback_status(t, status, p)
	return false


func _apply_slow(t: Node, mult: float, sec: float) -> void:
	# Merge with an active slow: the lower (stronger) mult and the later expiry win.
	var now_ms := Time.get_ticks_msec()
	var until := now_ms + int(sec * 1000.0)
	var m := mult
	var cur_until := int(t.get_meta(&"pve_slow_until", 0))
	if now_ms < cur_until:
		m = minf(m, float(t.get_meta(&"pve_slow_mult", 1.0)))
		until = maxi(until, cur_until)
	t.set_meta(&"pve_slow_until", until)
	t.set_meta(&"pve_slow_mult", m)
	if t.has_method("apply_slow"):
		t.call("apply_slow", mult, sec)


## Taunt sources (Pete-Bot drone) get freed while enemies still hold meta pve_taunt_target -> EnemyBase's
## `mt is Node3D` raised "Left operand of 'is' is a previously freed instance" every tick (LAN probe finding).
## Clear the meta when the taunter leaves the tree, if it still points at it. Static lambda: no ctx capture.
static func _clear_taunt_on_exit(t: Object, node: Node) -> void:
	if t == null or node == null or not is_instance_valid(node):
		return
	var tid := t.get_instance_id()
	var nid := node.get_instance_id()
	node.tree_exiting.connect(func():
		var tt: Object = instance_from_id(tid)
		if tt == null or not is_instance_valid(tt) or not tt.has_meta(&"pve_taunt_target"):
			return
		var cur: Variant = tt.get_meta(&"pve_taunt_target")
		if typeof(cur) == TYPE_OBJECT and is_instance_valid(cur) and (cur as Object).get_instance_id() == nid:
			tt.remove_meta(&"pve_taunt_target")
			tt.set_meta(&"pve_taunt_until", 0)
	, CONNECT_ONE_SHOT)


func _fallback_status(t: Node, status: StringName, p: Dictionary) -> bool:
	var sec := float(p.get("sec", 0.0))
	t.set_meta(StringName("pve_%s_until" % String(status)), Time.get_ticks_msec() + int(sec * 1000.0))
	if t.has_method("apply_status"):
		t.call("apply_status", status, p)
		return true
	if status == &"detour" and t.has_method("apply_stagger"):
		t.call("apply_stagger", sec, true)
	return true


## Minimal host DoT for targets without apply_status(&"burn"): ticks 4x/s via a SceneTreeTimer chain.
func _start_burn(t: Node, dps: float, sec: float, type_sn: StringName) -> void:
	if dps <= 0.0 or sec <= 0.0:
		return
	var tree := _tree()
	if tree == null:
		return
	t.set_meta(&"pve_burn_until", Time.get_ticks_msec() + int(sec * 1000.0))
	var ticks := int(ceil(sec * 4.0))
	var per := dps / 4.0
	var self_ref: WeakRef = weakref(self)
	var tref: WeakRef = weakref(t)
	_burn_tick(tree, self_ref, tref, ticks, per, type_sn)


static func _burn_tick(tree: SceneTree, cref: WeakRef, tref: WeakRef, left: int, per: float, type_sn: StringName) -> void:
	if left <= 0:
		return
	tree.create_timer(0.25, false).timeout.connect(func():
		var c = cref.get_ref()
		var tt = tref.get_ref()
		if c == null or tt == null or not is_instance_valid(tt):
			return
		c.deal_damage(tt, per, type_sn, aim_point(tt), false, {"no_procs": true, "no_crit": true})
		_burn_tick(tree, cref, tref, left - 1, per, type_sn))


# ==============================================================================
# Players, world, economy
# ==============================================================================

func heal_player(player: Object, amount: float) -> void:
	if player == null or not is_instance_valid(player) or amount <= 0.0:
		return
	if player.has_method("heal"):
		player.call("heal", amount)


## Spawn a host-simulated world entity: script path (.gd) or scene path (.tscn). init keys are set() before
## add_child; `rig`, `ctx`, `owner_player`, `owner_peer` are set as properties when declared (always as metas).
func spawn_world(script_path: String, init: Dictionary = {}) -> Node:
	if script_path.is_empty() or not ResourceLoader.exists(script_path):
		push_warning("WeaponContext.spawn_world: missing %s" % script_path)
		return null
	var res: Resource = load(script_path)
	var node: Node = null
	if res is PackedScene:
		node = (res as PackedScene).instantiate()
	elif res is Script:
		var s := res as Script
		if not s.can_instantiate():
			return null
		var inst: Variant = s.new()
		if inst is Node:
			node = inst
		else:
			return null
	if node == null:
		return null
	var props := {}
	for pi in node.get_property_list():
		props[String(pi.get("name", ""))] = true
	var base := {"rig": rig, "ctx": self, "owner_player": owner, "owner_peer": peer_id}
	for k in base:
		node.set_meta(StringName(k), base[k])
		if props.has(k):
			node.set(k, base[k])
	for k in init:
		if props.has(String(k)):
			node.set(k, init[k])
		else:
			node.set_meta(StringName(str(k)), init[k])
	var parent := world
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		var tree := _tree()
		parent = tree.current_scene if (tree != null and tree.current_scene != null) else (tree.root if tree != null else null)
	if parent == null:
		node.free()
		return null
	parent.add_child(node, true)
	if node is Node3D:
		var p: Variant = init.get("pos", init.get("position", null))
		if p is Vector3:
			(node as Node3D).global_position = p
	# Called AFTER add_child (node is in the tree, global_position valid).
	if node.has_method("setup"):
		node.call("setup", init)
	elif node.has_method("setup_world"):
		node.call("setup_world", self, init)
	return node


## Mark a target as revealed (through-wall marker). Behaviors include target paths in fx so peers draw markers.
func reveal(target: Node3D, sec: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	target.set_meta(&"pve_revealed_until", Time.get_ticks_msec() + int(sec * 1000.0))
	if target.has_method("apply_status"):
		target.call("apply_status", &"reveal", {"sec": sec})


func award_bb(amount: int, reason: StringName = &"") -> void:
	if amount == 0 or owner == null or not is_instance_valid(owner):
		return
	if owner.has_method("add_boiler_bucks"):
		owner.call("add_boiler_bucks", amount)
	elif owner.has_method("add_currency"):
		owner.call("add_currency", amount)
	else:
		var tree := _tree()
		var m: Node = tree.root.get_node_or_null("Match") if tree != null else null
		if m != null and m.has_method("award_bb"):
			m.call("award_bb", peer_id, amount, reason)


## Node path string for fx payloads (plain types only).
static func path_of(n: Node) -> String:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return ""
	return String(n.get_path())


func vfx_parent() -> Node:
	if world != null and is_instance_valid(world):
		return world
	var tree := _tree()
	return tree.current_scene if tree != null else null
