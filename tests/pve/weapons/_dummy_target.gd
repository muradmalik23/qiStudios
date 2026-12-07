extends CharacterBody3D
## Weapons-team test dummy (owner: worker B). EnemyBase-compatible target that RECORDS every call.
## Mirrors EnemyBase damage math: weakpoint mult (default 2.0), BRITTLE x3 shatter for kinetic/railgun while
## frozen (cryo stacks >= 2), plasma x1.5 vs shield, shield absorbs first. Overwhelmed meta is NOT applied for
## player-sourced damage (EnemyBase skips it too; WeaponContext applies it).
##
## Spawn via tests/pve/weapons/_harness.gd: H.spawn_dummy(tree_or_world, pos, hp, shield, opts).
## Inspect: d.calls (Array of {fn, ...}), d.damage_calls(), d.total_dealt(), d.count(&"apply_emp"), d.last(&"apply_cryo").

const PhysicsLayersScript := preload("res://core/PhysicsLayers.gd")

const PLASMA_SHIELD_MULTIPLIER: float = 1.5
const BRITTLE_FREEZE_THRESHOLD: float = 2.0
const BRITTLE_FREEZE_DURATION_SEC: float = 6.0
const BRITTLE_SHATTER_MULTIPLIER: float = 3.0

var enemy_type: StringName = &"test_dummy"
var display_name: String = "Test Dummy"
var bounty: int = 50
var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 0.0
var max_shield: float = 0.0
var is_dead: bool = false
var is_boss: bool = false
var default_weakpoint_multiplier: float = 2.0
var weakpoint_multiplier: float:
	get:
		return default_weakpoint_multiplier
	set(value):
		default_weakpoint_multiplier = value
var can_be_staggered: bool = true
var cryo_stacks: float = 0.0
var brittle_frozen_timer: float = 0.0
var emp_stun_timer: float = 0.0
var stagger_timer: float = 0.0
var slow_mult: float = 1.0
var taunt_target: Node3D = null
var knockback_total: Vector3 = Vector3.ZERO
var statuses: Dictionary = {}          # id -> params (last)
var calls: Array = []                  # every recorded call, in order
var killed_by: Node = null
var weakpoint_area: Area3D = null
## If true, apply_knockback moves the body (velocity) and _physics_process slides it.
var simulate_motion: bool = false
var gravity_on: bool = false


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"enemy")
	PhysicsLayersScript.configure_enemy(self)


func setup_dummy(p_hp: float, p_shield: float, opts: Dictionary = {}) -> void:
	max_hp = maxf(1.0, p_hp)
	hp = max_hp
	max_shield = maxf(0.0, p_shield)
	shield = max_shield
	if opts.has("name"):
		name = String(opts["name"])
	display_name = String(opts.get("display_name", display_name))
	enemy_type = StringName(opts.get("enemy_type", enemy_type))
	bounty = int(opts.get("bounty", bounty))
	is_boss = bool(opts.get("boss", false))
	if is_boss:
		add_to_group(&"boss")
	can_be_staggered = bool(opts.get("can_be_staggered", true))
	default_weakpoint_multiplier = float(opts.get("weakpoint_mult", 2.0))
	simulate_motion = bool(opts.get("simulate_motion", false))
	gravity_on = bool(opts.get("gravity", false))
	var radius: float = float(opts.get("radius", 0.45))
	var height: float = float(opts.get("height", 1.8))
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	col.shape = cap
	col.position = Vector3(0.0, height * 0.5, 0.0)
	add_child(col)
	if bool(opts.get("visual", true)):
		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		var cm := CapsuleMesh.new()
		cm.radius = radius
		cm.height = height
		mi.mesh = cm
		mi.position = col.position
		var mat := StandardMaterial3D.new()
		mat.albedo_color = opts.get("color", Color(0.75, 0.25, 0.2))
		mi.material_override = mat
		add_child(mi)
	if bool(opts.get("weakpoint", false)):
		_add_weakpoint(float(opts.get("weakpoint_radius", 0.25)), height)


func _add_weakpoint(r: float, height: float) -> void:
	var area := Area3D.new()
	area.name = "Weakpoint_Head"
	area.collision_layer = PhysicsLayersScript.ENEMIES_NPCS
	area.collision_mask = 0
	area.monitorable = true
	area.monitoring = false
	area.add_to_group(&"weakpoint")
	area.set_meta(&"is_weakpoint", true)
	area.set_meta(&"weakpoint_multiplier", default_weakpoint_multiplier)
	area.set_meta(&"weakpoint_radius", r)
	area.set_meta(&"damage_owner", self)
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r
	cs.shape = sp
	area.add_child(cs)
	# Sits slightly in FRONT of (toward +Z/-Z doesn't matter for tests) and above the capsule top so rays hit it first.
	area.position = Vector3(0.0, height + r * 0.5, 0.0)
	add_child(area)
	weakpoint_area = area


## Aim point helpers for tests.
func body_point() -> Vector3:
	return global_position + Vector3(0.0, 0.9, 0.0)


func head_point() -> Vector3:
	if weakpoint_area != null and is_instance_valid(weakpoint_area):
		return weakpoint_area.global_position
	return global_position + Vector3(0.0, 1.7, 0.0)


func _record(fn: StringName, d: Dictionary) -> Dictionary:
	d["fn"] = fn
	d["t_msec"] = Time.get_ticks_msec()
	calls.append(d)
	return d


# --- EnemyBase-compatible API -------------------------------------------------

## Accepts both orders like EnemyBase:
##   legacy apply_damage(amount, hit_pos:Vector3, source:Node, damage_type:StringName, is_weakpoint:bool)
##   new    apply_damage(amount, dmg_type:StringName, source:Node, hit_pos:Vector3)
func apply_damage(amount: float, arg2: Variant = Vector3.ZERO, arg3: Variant = null, arg4: Variant = &"kinetic", is_weakpoint: bool = false) -> float:
	var hit_pos := Vector3.ZERO
	var damage_type: StringName = &"kinetic"
	var source: Node = arg3 as Node if (arg3 is Node and is_instance_valid(arg3)) else null
	var order := "legacy"
	if arg2 is StringName or arg2 is String:
		damage_type = StringName(arg2)
		order = "new"
		if arg4 is Vector3:
			hit_pos = arg4
	else:
		if arg2 is Vector3:
			hit_pos = arg2
		if arg4 is StringName or arg4 is String:
			damage_type = StringName(arg4)
	return _damage_impl(amount, hit_pos, source, damage_type, is_weakpoint, order, null)


func apply_weakpoint_damage(amount: float, area: Variant, hit_pos: Vector3 = Vector3.ZERO, source: Node = null, damage_type: StringName = &"kinetic") -> float:
	var wp := area is Area3D and is_instance_valid(area) and (area as Area3D).is_in_group(&"weakpoint")
	return _damage_impl(amount, hit_pos, source, damage_type, wp or area == null, "weakpoint", area)


func _damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool, order: String, area: Variant) -> float:
	var rec := _record(&"apply_damage", {
		"amount": amount, "type": damage_type, "weakpoint": is_weakpoint, "source": source,
		"hit_pos": hit_pos, "order": order, "area": area, "dealt": 0.0, "shatter": false,
		"hp_before": hp, "shield_before": shield,
	})
	if is_dead or not is_finite(amount) or amount <= 0.0:
		return 0.0
	if damage_type == &"impact" or damage_type == &"ram":
		damage_type = &"kinetic"
	var raw := amount
	if is_weakpoint:
		raw *= default_weakpoint_multiplier
	if is_brittle_frozen() and (damage_type == &"kinetic" or damage_type == &"railgun"):
		raw *= BRITTLE_SHATTER_MULTIPLIER
		rec["shatter"] = true
		brittle_frozen_timer = 0.0
		cryo_stacks = 0.0
	var smult := PLASMA_SHIELD_MULTIPLIER if damage_type == &"plasma" else 1.0
	var shield_dealt := 0.0
	var remaining := raw
	if shield > 0.0 and remaining > 0.0:
		var eff := remaining * smult
		if eff <= shield:
			shield_dealt = eff
			shield -= eff
			remaining = 0.0
		else:
			shield_dealt = shield
			remaining = maxf(0.0, remaining - shield / smult)
			shield = 0.0
	var hp_dealt := 0.0
	if remaining > 0.0 and hp > 0.0:
		hp_dealt = minf(hp, remaining)
		hp -= hp_dealt
	var dealt := shield_dealt + hp_dealt
	rec["dealt"] = dealt
	rec["shield_dealt"] = shield_dealt
	rec["hp_dealt"] = hp_dealt
	if hp <= 0.0 and not is_dead:
		is_dead = true
		killed_by = source
		rec["killed"] = true
		if weakpoint_area != null and is_instance_valid(weakpoint_area):
			weakpoint_area.collision_layer = 0
	return dealt


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	_record(&"apply_emp", {"sec": duration_sec, "damage": damage, "source": source})
	if is_dead:
		return
	emp_stun_timer = maxf(emp_stun_timer, duration_sec)
	if damage > 0.0:
		_damage_impl(damage, global_position, source, &"emp", false, "emp", null)


func apply_cryo(stacks: float = 1.0, source: Node = null) -> void:
	_record(&"apply_cryo", {"stacks": stacks, "source": source})
	if is_dead or stacks <= 0.0:
		return
	cryo_stacks = minf(cryo_stacks + stacks, 5.0)
	if cryo_stacks >= BRITTLE_FREEZE_THRESHOLD:
		brittle_frozen_timer = maxf(brittle_frozen_timer, BRITTLE_FREEZE_DURATION_SEC)


func clear_cryo() -> void:
	_record(&"clear_cryo", {})
	cryo_stacks = 0.0
	brittle_frozen_timer = 0.0


func clear_brittle_frozen() -> void:
	_record(&"clear_brittle_frozen", {})
	brittle_frozen_timer = 0.0


func apply_brittle_frozen(duration_sec: float = BRITTLE_FREEZE_DURATION_SEC, _source: Node = null) -> void:
	_record(&"apply_brittle_frozen", {"sec": duration_sec})
	cryo_stacks = maxf(cryo_stacks, BRITTLE_FREEZE_THRESHOLD)
	brittle_frozen_timer = maxf(brittle_frozen_timer, duration_sec)


func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	_record(&"apply_stagger", {"sec": duration_sec, "bypass": bypass_immunity})
	if is_dead or duration_sec <= 0.0:
		return false
	if not can_be_staggered and not bypass_immunity:
		return false
	stagger_timer = maxf(stagger_timer, duration_sec)
	return true


func apply_knockback(impulse: Vector3) -> void:
	_record(&"apply_knockback", {"vec": impulse})
	knockback_total += impulse
	if simulate_motion:
		velocity += impulse


func apply_slow(mult: float, sec: float) -> void:
	_record(&"apply_slow", {"mult": mult, "sec": sec})
	slow_mult = minf(slow_mult, mult)


func apply_taunt(target: Node3D, sec: float) -> void:
	_record(&"apply_taunt", {"target": target, "sec": sec})
	taunt_target = target


func apply_status(id: StringName, params: Dictionary = {}) -> void:
	_record(&"apply_status", {"id": id, "params": params.duplicate()})
	statuses[id] = params.duplicate()


func is_alive() -> bool:
	return not is_dead


func is_brittle_frozen() -> bool:
	return brittle_frozen_timer > 0.0


func has_shield() -> bool:
	return shield > 0.0


func get_shield_ratio() -> float:
	return clampf(shield / max_shield, 0.0, 1.0) if max_shield > 0.0 else 0.0


func get_health_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0


func _physics_process(delta: float) -> void:
	emp_stun_timer = maxf(0.0, emp_stun_timer - delta)
	stagger_timer = maxf(0.0, stagger_timer - delta)
	brittle_frozen_timer = maxf(0.0, brittle_frozen_timer - delta)
	if simulate_motion:
		if gravity_on and not is_on_floor():
			velocity.y -= 9.8 * delta
		move_and_slide()
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)


# --- Test inspection helpers -----------------------------------------------

func calls_of(fn: StringName) -> Array:
	var out: Array = []
	for c in calls:
		if c.get("fn") == fn:
			out.append(c)
	return out


func damage_calls() -> Array:
	return calls_of(&"apply_damage")


func count(fn: StringName) -> int:
	return calls_of(fn).size()


func last(fn: StringName) -> Dictionary:
	var arr := calls_of(fn)
	return arr[arr.size() - 1] if not arr.is_empty() else {}


func total_dealt() -> float:
	var s := 0.0
	for c in damage_calls():
		s += float(c.get("dealt", 0.0))
	return s


func total_amount() -> float:
	var s := 0.0
	for c in damage_calls():
		s += float(c.get("amount", 0.0))
	return s


func clear_calls() -> void:
	calls.clear()


func reset_dummy() -> void:
	hp = max_hp
	shield = max_shield
	is_dead = false
	cryo_stacks = 0.0
	brittle_frozen_timer = 0.0
	emp_stun_timer = 0.0
	stagger_timer = 0.0
	knockback_total = Vector3.ZERO
	statuses.clear()
	calls.clear()
	if weakpoint_area != null and is_instance_valid(weakpoint_area):
		weakpoint_area.collision_layer = PhysicsLayersScript.ENEMIES_NPCS
