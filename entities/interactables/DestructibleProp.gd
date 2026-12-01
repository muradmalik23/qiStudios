class_name DestructibleProp
extends RigidBody3D
## Destructible Campus Prop & Bell Tower Resonance Coupler (M4B-2).
## Strict Jolt RigidBody3D on DYNAMIC_PROPS (0x10 / mask 0x1F) with split child
## InteractArea (0x80 / mask 0x06, meta &"damage_owner" = self), supporting 4
## rich procedural multi-surface prop_types: streetlamp, bike_rack, barricade,
## and resonance_coupler (with PanopticonEyeController notification).
## IMPORTANT: Zero child node names may contain "Coupler", "Resonance", or "Relay".

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const VALID_PROP_TYPES: Array[StringName] = [
	&"streetlamp",
	&"bike_rack",
	&"barricade",
	&"resonance_coupler",
]

const MAX_IMPULSE_MAGNITUDE: float = 6000.0
const MAX_BODY_SPEED_MPS: float = 34.0
const MAX_DEBRIS_SPEED_MPS: float = 24.0
const DEBRIS_SETTLE_TIME_SEC: float = 2.8
const DEBRIS_FLOOR_SAFETY_DELTA_Y: float = -45.0
const BRITTLE_FREEZE_THRESHOLD: float = 2.0
const BRITTLE_FREEZE_DURATION_SEC: float = 6.0
const BRITTLE_SHATTER_MULTIPLIER: float = 3.0

static var _mesh_cache: Dictionary = {}

# ==============================================================================
# Authoritative Signals (per M4B-2 Reconciled Contract)
# ==============================================================================
signal prop_destroyed(prop_type: StringName, coupler_index: int, world_pos: Vector3)
signal prop_damaged(prop_type: StringName, current_hp: float, max_hp: float)
signal prop_emp_disrupted(prop_type: StringName, duration_sec: float)

# ==============================================================================
# Exported & Public State
# ==============================================================================
var _prop_type: StringName = &"barricade"
@export var prop_type: StringName = &"barricade":
	get:
		return _prop_type
	set(value):
		if not is_valid_prop_type(value):
			return
		var changed: bool = _prop_type != value
		_prop_type = value
		if is_node_ready() and changed:
			_apply_type_config(true, -1.0)

@export var coupler_index: int = -1
@export var max_hp: float = 120.0
@export var current_hp: float = 120.0
@export var is_destroyed: bool = false
@export var vehicle_shatter_speed_mps: float = 6.0
@export var heavy_vehicle_shatter_speed_mps: float = 4.0
@export var grit_reward_on_destroy: int = 0

var hp: float:
	get:
		return current_hp
	set(value):
		if not is_finite(value):
			return
		current_hp = clampf(value, 0.0, maxf(0.0, max_hp))

var is_dead: bool:
	get:
		return is_destroyed

var destruction_count: int = 0
var is_emp_disrupted: bool = false
var is_brittle_frozen: bool = false

# ==============================================================================
# Internal Node References & Runtime State
# ==============================================================================
@onready var _body_shape: CollisionShape3D = get_node_or_null("BodyCollisionShape") as CollisionShape3D
@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D
@onready var _interact_shape: CollisionShape3D = get_node_or_null("InteractArea/InteractShape") as CollisionShape3D
@onready var _visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var _intact_mesh: MeshInstance3D = get_node_or_null("VisualRoot/IntactMesh") as MeshInstance3D
@onready var _holo_mesh: MeshInstance3D = get_node_or_null("VisualRoot/HoloAccentMesh") as MeshInstance3D
@onready var _stub_mesh: MeshInstance3D = get_node_or_null("VisualRoot/BrokenStubMesh") as MeshInstance3D
@onready var _status_light: OmniLight3D = get_node_or_null("VisualRoot/StatusLight") as OmniLight3D
@onready var _debris_root: Node3D = get_node_or_null("VisualRoot/DebrisRoot") as Node3D

var _cryo_stacks: float = 0.0
var _brittle_timer: float = 0.0
var _emp_timer: float = 0.0
var _anim_time: float = 0.0
var _reward_granted: bool = false
var _debris_shards: Array[RigidBody3D] = []
var _debris_age: float = 0.0
var _debris_frozen: bool = false
var _shatter_origin_y: float = 0.0
var _glb_override_root: Node3D = null
var _type_configured_before_ready: bool = false
var _custom_hp_before_ready: float = -1.0
var _prev_linear_velocity: Vector3 = Vector3.ZERO
var _emp_dispatch_depth: int = 0
var _state_epoch: int = 0
var _shatter_committed: bool = false


# ==============================================================================
# Static Utilities & Cache
# ==============================================================================

static func is_valid_prop_type(p_type: StringName) -> bool:
	return VALID_PROP_TYPES.has(p_type)


static func clear_cache() -> void:
	_mesh_cache.clear()


static func _vc(ao: float, weather: float, corruption: float, sub_id: float) -> Color:
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, sub_id)


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	for grp: StringName in [&"destructible", &"destructible_props", &"dynamic_props", &"interactable", &"hackable"]:
		if not is_in_group(grp):
			add_to_group(grp)

	# Enforce strict t2_f20 physics bits on root RigidBody3D: 0x10 / 0x1F (NEVER 0x90!)
	PhysicsLayersScript.configure_prop(self)
	contact_monitor = true
	max_contacts_reported = maxi(6, max_contacts_reported)
	can_sleep = true
	linear_damp = 0.25
	angular_damp = 0.45
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	if _interact_area != null:
		PhysicsLayersScript.configure_interactable(_interact_area)
		_interact_area.monitoring = true
		_interact_area.monitorable = true
		_interact_area.set_meta(&"damage_owner", self)
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")

	if _holo_mesh != null:
		_holo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	if _status_light != null:
		_status_light.shadow_enabled = false
		_status_light.distance_fade_enabled = true

	var hp_override: float = _custom_hp_before_ready if _type_configured_before_ready else -1.0
	_apply_type_config(true, hp_override)
	_type_configured_before_ready = false
	_custom_hp_before_ready = -1.0


func _exit_tree() -> void:
	_clear_debris_shards()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_anim_time += delta

	# Keep active dynamic prop velocities finite and bounded under extreme Jolt impacts.
	if not is_destroyed and not freeze:
		if not linear_velocity.is_finite():
			linear_velocity = Vector3.ZERO
		elif linear_velocity.length() > MAX_BODY_SPEED_MPS:
			linear_velocity = linear_velocity.limit_length(MAX_BODY_SPEED_MPS)
		if not angular_velocity.is_finite():
			angular_velocity = Vector3.ZERO
		elif angular_velocity.length() > 20.0:
			angular_velocity = angular_velocity.limit_length(20.0)
		if is_inside_tree() and not global_position.is_finite():
			global_position = Vector3.ZERO
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
		_prev_linear_velocity = linear_velocity
	else:
		_prev_linear_velocity = Vector3.ZERO

	# Tick EMP & Brittle-Frozen status timers.
	if _emp_timer > 0.0:
		_emp_timer = maxf(0.0, _emp_timer - delta)
		if _emp_timer <= 0.0:
			is_emp_disrupted = false
			_refresh_visual_state()

	if _brittle_timer > 0.0:
		_brittle_timer = maxf(0.0, _brittle_timer - delta)
		if _brittle_timer <= 0.0:
			is_brittle_frozen = false
			_cryo_stacks = 0.0
			_refresh_visual_state()

	# Animate subtle holo pulse / spin while intact.
	if not is_destroyed and _holo_mesh != null and _holo_mesh.visible:
		if _prop_type == &"resonance_coupler":
			_holo_mesh.rotate_y(0.95 * delta)
		if is_emp_disrupted and _status_light != null:
			var flicker: float = 0.15 + 0.85 * absf(sin(_anim_time * 30.0))
			_status_light.light_energy = 1.6 * flicker

	# Guard dynamic debris shards: clamp velocities, enforce floorless fall safety, settle cleanly.
	if is_destroyed and not _debris_shards.is_empty() and not _debris_frozen:
		_debris_age += delta
		var should_freeze_all: bool = _debris_age >= DEBRIS_SETTLE_TIME_SEC
		var min_safe_y: float = _shatter_origin_y + DEBRIS_FLOOR_SAFETY_DELTA_Y
		for shard: RigidBody3D in _debris_shards:
			if shard == null or not is_instance_valid(shard):
				continue
			if not shard.global_transform.is_finite():
				shard.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, _shatter_origin_y, 0.0))
				shard.linear_velocity = Vector3.ZERO
				shard.angular_velocity = Vector3.ZERO
				shard.freeze = true
				continue
			if should_freeze_all or shard.global_position.y < min_safe_y:
				shard.linear_velocity = Vector3.ZERO
				shard.angular_velocity = Vector3.ZERO
				shard.freeze = true
				shard.sleeping = true
			else:
				if not shard.linear_velocity.is_finite():
					shard.linear_velocity = Vector3.ZERO
				elif shard.linear_velocity.length() > MAX_DEBRIS_SPEED_MPS:
					shard.linear_velocity = shard.linear_velocity.limit_length(MAX_DEBRIS_SPEED_MPS)
				if not shard.angular_velocity.is_finite():
					shard.angular_velocity = Vector3.ZERO
				elif shard.angular_velocity.length() > 18.0:
					shard.angular_velocity = shard.angular_velocity.limit_length(18.0)
		if should_freeze_all:
			_debris_frozen = true


# ==============================================================================
# Configuration & Reset API
# ==============================================================================

func configure(p_prop_type: StringName, p_coupler_index: int = -1, p_max_hp: float = -1.0) -> bool:
	if not is_valid_prop_type(p_prop_type):
		return false
	_prop_type = p_prop_type
	coupler_index = p_coupler_index
	if is_node_ready():
		_apply_type_config(true, p_max_hp)
	else:
		_apply_type_stat_defaults(p_max_hp)
		_type_configured_before_ready = true
		_custom_hp_before_ready = p_max_hp
		_sync_interaction_label()
	return true


func set_prop_type(p_prop_type: StringName) -> bool:
	if not is_valid_prop_type(p_prop_type):
		return false
	_prop_type = p_prop_type
	if is_node_ready():
		_apply_type_config(true, -1.0)
	else:
		_apply_type_stat_defaults(-1.0)
		_type_configured_before_ready = true
		_custom_hp_before_ready = -1.0
		_sync_interaction_label()
	return true


func reset_prop() -> void:
	_state_epoch += 1
	var reset_epoch: int = _state_epoch
	_clear_debris_shards()
	is_destroyed = false
	_shatter_committed = false
	destruction_count = 0
	is_emp_disrupted = false
	is_brittle_frozen = false
	_cryo_stacks = 0.0
	_brittle_timer = 0.0
	_emp_timer = 0.0
	_reward_granted = false
	_debris_age = 0.0
	_debris_frozen = false

	_apply_type_stat_defaults(-1.0)
	PhysicsLayersScript.configure_prop(self)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

	call_deferred(&"_apply_collider_state", reset_epoch)
	if _intact_mesh != null:
		_intact_mesh.visible = (_glb_override_root == null)
	if _glb_override_root != null and is_instance_valid(_glb_override_root):
		_glb_override_root.visible = true
	if _stub_mesh != null:
		_stub_mesh.visible = false

	_refresh_visual_state()
	_sync_interaction_label()


# ==============================================================================
# Health, Damage, Shatter, Cryo & EMP Protocol
# ==============================================================================

func is_alive() -> bool:
	return not is_destroyed


func get_hp() -> float:
	return current_hp


func get_hp_ratio() -> float:
	if not is_finite(max_hp) or max_hp <= 0.0:
		return 0.0
	return clampf(current_hp / max_hp, 0.0, 1.0)


func take_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	impulse: Vector3 = Vector3.ZERO,
	damage_type: StringName = &"kinetic"
) -> bool:
	if is_destroyed or _shatter_committed:
		return false
	if is_nan(amount) or is_inf(amount) or amount <= 0.0:
		return false

	var origin: Vector3 = _safe_world_pos()
	var safe_hit_pos: Vector3 = hit_pos if hit_pos.is_finite() else origin
	if safe_hit_pos == Vector3.ZERO and origin != Vector3.ZERO:
		safe_hit_pos = origin
	var safe_impulse: Vector3 = impulse.limit_length(MAX_IMPULSE_MAGNITUDE) if impulse.is_finite() else Vector3.ZERO

	if damage_type == &"cryo":
		apply_cryo(1.25, null)

	var mult: float = 1.0
	if is_brittle_frozen and (
		damage_type == &"kinetic"
		or damage_type == &"railgun"
		or damage_type == &"ram"
		or damage_type == &"thermite"
	):
		mult *= BRITTLE_SHATTER_MULTIPLIER

	if _prop_type == &"barricade" and (
		damage_type == &"ram"
		or damage_type == &"thermite"
		or damage_type == &"railgun"
	):
		mult *= 1.5
	elif _prop_type == &"resonance_coupler" and (
		damage_type == &"railgun"
		or damage_type == &"thermite"
		or damage_type == &"emp"
		or damage_type == &"ram"
	):
		mult *= 1.5
	elif _prop_type == &"streetlamp" and damage_type == &"emp":
		mult *= 1.35

	if damage_type == &"emp" and _emp_dispatch_depth == 0:
		_trigger_emp_disruption(3.5)

	var pre_epoch: int = _state_epoch
	var capped_amount: float = minf(amount, maxf(max_hp, 1.0) * 100.0)
	var final_dmg: float = capped_amount * mult
	current_hp = clampf(current_hp - final_dmg, 0.0, maxf(0.0, max_hp))
	var became_destroyed: bool = (current_hp <= 0.0) and not is_destroyed
	if became_destroyed:
		current_hp = 0.0
		is_destroyed = true
	prop_damaged.emit(_prop_type, current_hp, max_hp)

	if became_destroyed and is_destroyed and not _shatter_committed and _state_epoch == pre_epoch:
		_shatter(safe_hit_pos, safe_impulse)
	elif not became_destroyed and not is_destroyed:
		if not freeze and safe_impulse.length_squared() > 1e-4:
			sleeping = false
			var rel_offset: Vector3 = (safe_hit_pos - origin).limit_length(2.5)
			apply_impulse(safe_impulse, rel_offset)
		_refresh_visual_state()
		_sync_interaction_label()
	return true


func apply_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	if is_destroyed or _shatter_committed:
		return 0.0
	if is_nan(amount) or is_inf(amount) or amount <= 0.0:
		return 0.0

	var prev_hp: float = current_hp
	var capped_amount: float = minf(amount, maxf(max_hp, 1.0) * 100.0)
	var eff_amount: float = capped_amount * (1.5 if is_weakpoint else 1.0)
	var knock_impulse: Vector3 = Vector3.ZERO
	if source != null and is_instance_valid(source) and source is Node3D:
		var src3: Node3D = source as Node3D
		if src3.is_inside_tree() and src3.global_position.is_finite():
			var dir: Vector3 = _safe_world_pos() - src3.global_position
			dir.y = maxf(dir.y, 0.25)
			if dir.length_squared() > 1e-4:
				knock_impulse = dir.normalized() * minf(eff_amount * 4.5, 1200.0)

	if not take_damage(eff_amount, hit_pos, knock_impulse, damage_type):
		return 0.0
	return maxf(0.0, prev_hp - current_hp)


func destroy() -> bool:
	if is_destroyed or _shatter_committed:
		return false
	return take_damage(maxf(max_hp, 9999.0), _safe_world_pos(), Vector3.UP * 120.0, &"kinetic")


func shatter() -> bool:
	return destroy()


func break_prop() -> bool:
	return destroy()


func apply_emp(duration_sec: float = 3.5, damage: float = 0.0, source: Node = null) -> void:
	if is_destroyed or _shatter_committed:
		return
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return
	if not is_finite(damage) or damage < 0.0:
		return
	var safe_dur: float = clampf(duration_sec, 0.0, 60.0)
	_emp_dispatch_depth += 1
	_trigger_emp_disruption(safe_dur)
	_play_sfx(&"emp_blast")
	if damage > 0.0:
		apply_damage(damage, _safe_world_pos(), source, &"emp", false)
	_emp_dispatch_depth = maxi(0, _emp_dispatch_depth - 1)


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if is_destroyed or is_nan(stacks) or is_inf(stacks) or stacks <= 0.0:
		return
	_cryo_stacks = minf(_cryo_stacks + stacks, 6.0)
	if _cryo_stacks >= BRITTLE_FREEZE_THRESHOLD:
		is_brittle_frozen = true
		_brittle_timer = maxf(_brittle_timer, BRITTLE_FREEZE_DURATION_SEC)
		_refresh_visual_state()
		_sync_interaction_label()


# ==============================================================================
# Quickhack & Unified Interaction Protocol (Dual Bridge)
# ==============================================================================

func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	if is_destroyed or _shatter_committed:
		_play_sfx(&"hack_error")
		return false
	if hack_id != SchemasScript.HACK_SHORT_CIRCUIT:
		_play_sfx(&"hack_error")
		return false

	# CyberDeckAbility passes a non-empty params Dictionary and emits EventBus.hack_executed itself.
	var should_emit_bus: bool = params.is_empty()
	var dur_sec: float = 3.5
	var dmg: float = 95.0
	var raw_dur_v: Variant = params.get("stun_sec", null)
	if raw_dur_v is float or raw_dur_v is int:
		var raw_dur: float = float(raw_dur_v)
		if is_finite(raw_dur) and raw_dur > 0.0:
			dur_sec = clampf(raw_dur, 0.0, 60.0)
	var raw_dmg_v: Variant = params.get("damage", null)
	if raw_dmg_v is float or raw_dmg_v is int:
		var raw_dmg: float = float(raw_dmg_v)
		if is_finite(raw_dmg) and raw_dmg > 0.0:
			dmg = minf(raw_dmg, maxf(max_hp, 1.0) * 100.0)

	_emp_dispatch_depth += 1
	_trigger_emp_disruption(dur_sec)
	_play_sfx(&"emp_blast")
	apply_damage(dmg, _safe_world_pos(), source, &"emp", false)
	_emp_dispatch_depth = maxi(0, _emp_dispatch_depth - 1)

	if should_emit_bus:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"hack_executed"):
			# Exact frozen 2-arg EventBus signature (autoload/EventBus.gd:16): (target_node: Node3D, hack_action: StringName)
			bus.emit_signal(&"hack_executed", self, hack_id)
	return true


func receive_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	return apply_quickhack(hack_id, source, params)


func on_hacked(hack_id: StringName = SchemasScript.HACK_SHORT_CIRCUIT, source: Node = null) -> bool:
	return apply_quickhack(hack_id, source, {})


func can_interact(_actor: Variant = null) -> bool:
	return not is_destroyed


func get_key_hint() -> String:
	return "[E]"


func get_prompt_text() -> String:
	if is_destroyed:
		return "Destroyed"
	match _prop_type:
		&"streetlamp":
			return "Overload Streetlamp Junction"
		&"bike_rack":
			return "Shove Campus Bike Rack"
		&"barricade":
			return "Sabotage PAL-9000 Barricade"
		&"resonance_coupler":
			return "Overload Bell Tower Coupler (%d%%)" % int(roundf(get_hp_ratio() * 100.0))
		_:
			return "Sabotage Prop"


func get_interaction_prompt() -> String:
	var prompt: String = get_prompt_text()
	set_meta(&"interaction_label", prompt)
	return prompt


func interact(actor: Variant = null) -> bool:
	if not can_interact(actor):
		return false
	var actor_node: Node = _extract_actor_node(actor)
	if _prop_type == &"bike_rack":
		var push_dir: Vector3 = Vector3(0.0, 0.3, 1.0)
		if actor_node is Node3D and (actor_node as Node3D).is_inside_tree():
			var d: Vector3 = _safe_world_pos() - (actor_node as Node3D).global_position
			d.y = 0.25
			if d.length_squared() > 1e-4:
				push_dir = d.normalized()
		return take_damage(25.0, _safe_world_pos(), push_dir * 320.0, &"kinetic")
	return apply_quickhack(SchemasScript.HACK_SHORT_CIRCUIT, actor_node, {})


# ==============================================================================
# High-Speed Vehicle & Boss Contact Shatter (Jolt Contact Monitor)
# ==============================================================================

func _on_body_entered(body: Node) -> void:
	if is_destroyed or body == null or not is_instance_valid(body):
		return
	var is_vehicle: bool = (body is VehicleBody3D) or body.is_in_group(&"vehicles")
	var is_boss: bool = body.is_in_group(&"boss")
	if not is_vehicle and not is_boss:
		return

	var body_vel: Vector3 = _read_body_velocity(body)
	var self_vel: Vector3 = linear_velocity if linear_velocity.is_finite() else Vector3.ZERO
	var prev_vel: Vector3 = _prev_linear_velocity if _prev_linear_velocity.is_finite() else Vector3.ZERO
	# Because Jolt emits body_entered POST-solve, a dynamic prop may already share velocity with the
	# colliding vehicle; measure max of instant rel speed, pre-impact closing speed, and prop delta-v.
	var rel_vel: Vector3 = body_vel - self_vel
	var pre_closing_vel: Vector3 = body_vel - prev_vel
	var delta_vel: Vector3 = self_vel - prev_vel
	var impact_speed: float = maxf(rel_vel.length(), maxf(pre_closing_vel.length(), delta_vel.length()))
	if not is_finite(impact_speed) or impact_speed <= 0.1:
		return

	var impact_vec: Vector3 = pre_closing_vel
	if impact_vec.length_squared() < delta_vel.length_squared():
		impact_vec = delta_vel
	if impact_vec.length_squared() < rel_vel.length_squared():
		impact_vec = rel_vel
	var impact_dir: Vector3 = impact_vec.normalized() if impact_vec.length_squared() > 1e-4 else Vector3.FORWARD

	if is_vehicle:
		var is_heavy: bool = false
		if body is RigidBody3D and (body as RigidBody3D).mass >= 1500.0:
			is_heavy = true
		elif body.has_method(&"get_vehicle_id"):
			if StringName(body.call(&"get_vehicle_id")) == SchemasScript.VEH_BOILERMAKER_SPECIAL:
				is_heavy = true
		var threshold: float = heavy_vehicle_shatter_speed_mps if is_heavy else vehicle_shatter_speed_mps
		if impact_speed >= threshold:
			var ram_dmg: float = maxf(max_hp, impact_speed * 25.0)
			var launch_impulse: Vector3 = (impact_dir * minf(impact_speed * 65.0, 2200.0) + Vector3.UP * 180.0).limit_length(MAX_IMPULSE_MAGNITUDE)
			take_damage(ram_dmg, _safe_world_pos(), launch_impulse, &"ram")
	elif is_boss and impact_speed >= 12.0:
		var boss_dmg: float = maxf(max_hp, impact_speed * 30.0)
		var launch_impulse: Vector3 = (impact_dir * 1400.0 + Vector3.UP * 220.0).limit_length(MAX_IMPULSE_MAGNITUDE)
		take_damage(boss_dmg, _safe_world_pos(), launch_impulse, &"ram")


# ==============================================================================
# Idempotent Shatter, Bounded Debris & Panopticon Coupler Notification
# ==============================================================================

func _shatter(hit_pos: Vector3, impulse: Vector3) -> void:
	if _shatter_committed:
		return
	_shatter_committed = true
	_state_epoch += 1
	var shatter_epoch: int = _state_epoch
	is_destroyed = true
	current_hp = 0.0
	destruction_count += 1

	var world_pos: Vector3 = _safe_world_pos()
	_shatter_origin_y = world_pos.y

	# Hide intact visuals, reveal charred broken base stub, extinguish light.
	if _intact_mesh != null:
		_intact_mesh.visible = false
	if _glb_override_root != null and is_instance_valid(_glb_override_root):
		_glb_override_root.visible = false
	if _holo_mesh != null:
		_holo_mesh.visible = false
	if _stub_mesh != null:
		_stub_mesh.visible = true
	if _status_light != null:
		_status_light.visible = false
		_status_light.light_energy = 0.0

	# Update colliders via unified epoch-guarded call_deferred (safe during Jolt body_entered flush AND
	# immune to same-frame shatter <-> reset_prop clobber!) while keeping root layer == 0x10 (t2_f20!).
	call_deferred(&"_apply_collider_state", shatter_epoch)

	# Freeze root RigidBody3D cleanly so post-shatter inspection & floorless probes stay finite.
	PhysicsLayersScript.configure_prop(self)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true
	sleeping = true

	# Strictly one-shot Grit reward if configured.
	if grit_reward_on_destroy > 0 and not _reward_granted:
		_reward_granted = true
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"add_grit_tokens"):
			gs.call(&"add_grit_tokens", grit_reward_on_destroy)

	# Synchronously spawn 4 bounded dynamic Jolt debris shards under DebrisRoot.
	_spawn_debris_shards(world_pos, hit_pos, impulse)

	# Audio feedback
	match _prop_type:
		&"resonance_coupler":
			_play_sfx(&"weakpoint_crit")
		&"barricade":
			_play_sfx(&"thermite_blast")
		_:
			_play_sfx(&"emp_blast")

	_sync_interaction_label()

	# Emit authoritative signal: prop_destroyed(prop_type, coupler_index, world_pos)
	prop_destroyed.emit(_prop_type, coupler_index, world_pos)

	# Resonance coupler -> PanopticonEyeController notification (exact-object dedup guard!)
	if _prop_type == &"resonance_coupler":
		_notify_panopticon_eye_coupler_destroyed()

	# Dynamic MissionManager notification for couplers and barricades
	if _prop_type == &"resonance_coupler" or _prop_type == &"barricade":
		_notify_mission_manager(&"prop_destroyed", {
			"prop_type": _prop_type,
			"coupler_index": coupler_index,
			"world_pos": world_pos,
		})


func _apply_collider_state(epoch: int) -> void:
	if _state_epoch != epoch:
		return
	var active: bool = not is_destroyed
	if _body_shape != null:
		_body_shape.disabled = not active
	if _interact_area != null:
		_interact_area.monitoring = active
		_interact_area.monitorable = active
	if _interact_shape != null:
		_interact_shape.disabled = not active


func _spawn_debris_shards(world_pos: Vector3, _hit_pos: Vector3, impulse: Vector3) -> void:
	if _debris_root == null:
		return
	_clear_debris_shards()
	_debris_age = 0.0
	_debris_frozen = false

	var shard_mesh: ArrayMesh = _get_shard_mesh(_prop_type)
	var shard_count: int = 4
	var base_dir: Vector3 = Vector3.ZERO
	if impulse.is_finite() and impulse.length_squared() > 1e-4:
		base_dir = impulse.normalized() * minf(impulse.length() * 0.012, 8.0)

	var base_height: float = 0.85
	match _prop_type:
		&"streetlamp":
			base_height = 2.40
		&"bike_rack":
			base_height = 0.55
		&"barricade":
			base_height = 0.72
		&"resonance_coupler":
			base_height = 2.15

	var in_tree: bool = is_inside_tree()
	for i: int in range(shard_count):
		var angle: float = float(i) * (TAU / float(shard_count)) + 0.42
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var local_offset := Vector3(radial.x * 0.36, base_height + float(i % 2) * 0.28, radial.z * 0.36)

		var shard := RigidBody3D.new()
		shard.name = "Shard_%d" % i
		PhysicsLayersScript.configure_prop(shard)
		shard.mass = 6.0
		shard.linear_damp = 0.65
		shard.angular_damp = 0.85
		shard.can_sleep = true
		shard.top_level = in_tree

		var mi := MeshInstance3D.new()
		mi.name = "ShardMesh"
		mi.mesh = shard_mesh
		shard.add_child(mi)

		var cs := CollisionShape3D.new()
		cs.name = "ShardShape"
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(0.32, 0.24, 0.28)
		cs.shape = bshape
		shard.add_child(cs)

		_debris_root.add_child(shard)
		if in_tree:
			shard.global_position = world_pos + local_offset
		else:
			shard.position = local_offset

		var vel: Vector3 = (radial * (3.6 + float(i) * 0.55) + Vector3.UP * (2.8 + float(i % 2) * 1.1) + base_dir).limit_length(14.0)
		shard.linear_velocity = vel
		shard.angular_velocity = Vector3(3.2 - float(i), 2.5, -2.4 + float(i)).limit_length(8.0)
		_debris_shards.append(shard)


func _clear_debris_shards() -> void:
	for shard: RigidBody3D in _debris_shards:
		if shard != null and is_instance_valid(shard):
			shard.queue_free()
	_debris_shards.clear()


func _notify_panopticon_eye_coupler_destroyed() -> void:
	if not is_inside_tree():
		return

	# Collect exact Object instance IDs already connected to prop_destroyed so test spies NEVER suppress Eye notification!
	var connected_obj_ids: Dictionary = {}
	for conn: Dictionary in prop_destroyed.get_connections():
		var cb_var: Variant = conn.get("callable", Callable())
		if cb_var is Callable:
			var cb: Callable = cb_var as Callable
			if cb.is_valid():
				var obj: Object = cb.get_object()
				if obj != null:
					connected_obj_ids[obj.get_instance_id()] = true

	var eye_candidates: Array[Node] = []
	var seen_eye_ids: Dictionary = {}
	for grp: StringName in [&"panopticon_eye", &"panopticon", &"panopticon_eye_controller"]:
		for node: Node in get_tree().get_nodes_in_group(grp):
			if node != null and is_instance_valid(node):
				var nid: int = node.get_instance_id()
				if not seen_eye_ids.has(nid):
					seen_eye_ids[nid] = true
					eye_candidates.append(node)

	# Fallback name lookup under tree root if Eye controller is not grouped yet
	var named_eye: Node = _find_node_by_name(get_tree().root, "PanopticonEyeController")
	if named_eye != null and is_instance_valid(named_eye):
		var nid: int = named_eye.get_instance_id()
		if not seen_eye_ids.has(nid):
			seen_eye_ids[nid] = true
			eye_candidates.append(named_eye)

	var resolved_idx: int = _resolve_effective_coupler_index()
	for eye: Node in eye_candidates:
		if connected_obj_ids.has(eye.get_instance_id()):
			continue
		for method_name: StringName in [&"notify_coupler_destroyed", &"on_coupler_destroyed", &"register_coupler_destroyed"]:
			if eye.has_method(method_name):
				var argc: int = _get_method_arg_count(eye, method_name)
				if argc >= 1:
					eye.call(method_name, resolved_idx)
				else:
					eye.call(method_name)
				break


func _resolve_effective_coupler_index() -> int:
	if coupler_index >= 0:
		return coupler_index
	var pos: Vector3 = _safe_world_pos()
	var positions: Array[Vector3] = SchemasScript.BELL_TOWER_COUPLER_POSITIONS
	if positions.is_empty():
		return 0
	var best_idx: int = 0
	var best_dist_sq: float = INF
	for i: int in range(positions.size()):
		var ref_pos: Vector3 = positions[i]
		var dx: float = pos.x - ref_pos.x
		var dz: float = pos.z - ref_pos.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_idx = i
	return best_idx


func _trigger_emp_disruption(duration_sec: float) -> void:
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return
	var safe_dur: float = clampf(duration_sec, 0.0, 60.0)
	is_emp_disrupted = true
	_emp_timer = minf(maxf(_emp_timer, safe_dur), 60.0)
	_refresh_visual_state()
	prop_emp_disrupted.emit(_prop_type, safe_dur)


func _notify_mission_manager(event_name: StringName, payload: Dictionary) -> void:
	var mm: Node = _mission_manager()
	if mm == null or not mm.has_method(&"advance_objective"):
		return
	var first_arg_type: int = _get_first_arg_type(mm, &"advance_objective")
	if first_arg_type == TYPE_NIL or first_arg_type == TYPE_DICTIONARY:
		var ev: Dictionary = payload.duplicate()
		ev["event"] = event_name
		mm.call(&"advance_objective", ev)


# ==============================================================================
# Per-Type Physics, Colliders, Guarded .glb Override & Visuals
# ==============================================================================

func _apply_type_stat_defaults(hp_override: float) -> void:
	match _prop_type:
		&"streetlamp":
			max_hp = 80.0
			mass = 95.0
			center_of_mass = Vector3(0.0, 0.45, 0.0)
			freeze = false
		&"bike_rack":
			max_hp = 55.0
			mass = 45.0
			center_of_mass = Vector3(0.0, 0.25, 0.0)
			freeze = false
		&"barricade":
			max_hp = 120.0
			mass = 160.0
			center_of_mass = Vector3(0.0, 0.35, 0.0)
			freeze = false
		&"resonance_coupler":
			max_hp = 220.0
			mass = 320.0
			center_of_mass = Vector3(0.0, 0.65, 0.0)
			freeze = true

	if is_finite(hp_override) and hp_override > 0.0:
		max_hp = hp_override
	current_hp = max_hp


func _apply_type_config(reset_stats: bool, hp_override: float) -> void:
	if reset_stats and not is_destroyed:
		_apply_type_stat_defaults(hp_override)

	# Keep coupler group strictly synchronized with prop_type
	if _prop_type == &"resonance_coupler":
		if not is_in_group(&"resonance_couplers"):
			add_to_group(&"resonance_couplers")
	elif is_in_group(&"resonance_couplers"):
		remove_from_group(&"resonance_couplers")

	# Strict root physics layer 0x10 / 0x1F invariant
	PhysicsLayersScript.configure_prop(self)
	if not is_destroyed and not freeze:
		sleeping = false

	_configure_colliders_for_type()
	_rebuild_visuals_for_type()
	_refresh_visual_state()
	_sync_interaction_label()


func _configure_colliders_for_type() -> void:
	match _prop_type:
		&"streetlamp":
			if _body_shape != null:
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.26
				cyl.height = 5.20
				_body_shape.shape = cyl
				_body_shape.position = Vector3(0.0, 2.60, 0.0)
			if _interact_shape != null:
				var ibox := BoxShape3D.new()
				ibox.size = Vector3(0.95, 2.40, 0.95)
				_interact_shape.shape = ibox
				_interact_shape.position = Vector3(0.0, 1.20, 0.0)

		&"bike_rack":
			if _body_shape != null:
				var box := BoxShape3D.new()
				box.size = Vector3(2.40, 0.85, 0.70)
				_body_shape.shape = box
				_body_shape.position = Vector3(0.0, 0.425, 0.0)
			if _interact_shape != null:
				var ibox := BoxShape3D.new()
				ibox.size = Vector3(2.65, 1.15, 0.96)
				_interact_shape.shape = ibox
				_interact_shape.position = Vector3(0.0, 0.575, 0.0)

		&"barricade":
			if _body_shape != null:
				var box := BoxShape3D.new()
				box.size = Vector3(2.60, 1.15, 0.72)
				_body_shape.shape = box
				_body_shape.position = Vector3(0.0, 0.575, 0.0)
			if _interact_shape != null:
				var ibox := BoxShape3D.new()
				ibox.size = Vector3(2.88, 1.45, 1.00)
				_interact_shape.shape = ibox
				_interact_shape.position = Vector3(0.0, 0.725, 0.0)

		&"resonance_coupler":
			if _body_shape != null:
				var cyl := CylinderShape3D.new()
				cyl.radius = 1.10
				cyl.height = 3.90
				_body_shape.shape = cyl
				_body_shape.position = Vector3(0.0, 1.95, 0.0)
			if _interact_shape != null:
				var icyl := CylinderShape3D.new()
				icyl.radius = 1.38
				icyl.height = 4.10
				_interact_shape.shape = icyl
				_interact_shape.position = Vector3(0.0, 2.05, 0.0)


func _rebuild_visuals_for_type() -> void:
	_clear_glb_override()

	if _intact_mesh != null:
		_intact_mesh.mesh = _get_intact_mesh(_prop_type)
		_intact_mesh.visible = not is_destroyed

	if _stub_mesh != null:
		_stub_mesh.mesh = _get_stub_mesh(_prop_type)
		_stub_mesh.visible = is_destroyed

	if _holo_mesh != null:
		_holo_mesh.mesh = _get_holo_accent_mesh(_prop_type)
		_holo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_holo_mesh.rotation = Vector3.ZERO
		match _prop_type:
			&"streetlamp":
				_holo_mesh.position = Vector3(0.0, 5.10, 0.95)
			&"bike_rack":
				_holo_mesh.position = Vector3(0.0, 0.88, 0.0)
			&"barricade":
				_holo_mesh.position = Vector3(0.0, 0.95, 0.30)
			&"resonance_coupler":
				_holo_mesh.position = Vector3(0.0, 2.55, 0.0)

	# Guard optional .glb overrides strictly behind .glb.import check (0 B stderr before M5 import!)
	match _prop_type:
		&"streetlamp":
			_try_mount_imported_glb(&"prop_streetlamp")
		&"barricade":
			_try_mount_imported_glb(&"prop_barricade")
		&"resonance_coupler":
			_try_mount_imported_glb(&"hero_resonance_coupler")


func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


func _instantiate_prop_glb(asset_id: StringName) -> Node3D:
	var reg: Node = get_node_or_null("/root/AssetRegistry") if is_inside_tree() else null
	var reg_has_glb: bool = (
		reg != null
		and reg.has_method(&"has_glb_override")
		and bool(reg.call(&"has_glb_override", asset_id))
	)
	if reg_has_glb and reg.has_method(&"instantiate_visual"):
		var inst_var: Variant = reg.call(&"instantiate_visual", asset_id, Callable())
		if inst_var is Node3D and is_instance_valid(inst_var):
			var inst_3d: Node3D = inst_var as Node3D
			if _subtree_has_mesh(inst_3d):
				return inst_3d
			inst_3d.free()
		elif inst_var is Node and is_instance_valid(inst_var):
			(inst_var as Node).free()

	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	if reg != null and reg.has_method(&"resolve_glb_path"):
		var resolved: String = str(reg.call(&"resolve_glb_path", asset_id))
		if not resolved.is_empty():
			glb_path = resolved
	if not _is_glb_import_ready(glb_path):
		return null
	var res: Resource = ResourceLoader.load(glb_path)
	if res is PackedScene:
		var raw: Node = (res as PackedScene).instantiate()
		if raw is Node3D:
			var raw_3d: Node3D = raw as Node3D
			if _subtree_has_mesh(raw_3d):
				return raw_3d
			raw_3d.free()
		elif raw != null:
			raw.free()
	return null


func _try_mount_imported_glb(asset_id: StringName) -> void:
	if _visual_root == null:
		return
	var inst: Node3D = _instantiate_prop_glb(asset_id)
	if inst == null:
		return
	# Never include "Coupler"/"Resonance"/"Relay"/"Hatch" in any child name (t2_f06 / t2_f07 rules)!
	inst.name = "GlbOverride"
	_sanitize_override_names(inst)
	_visual_root.add_child(inst)
	_glb_override_root = inst
	inst.visible = not is_destroyed
	if _intact_mesh != null:
		_intact_mesh.visible = false


func _sanitize_override_names(root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	var idx: int = 0
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var lower: String = String(cur.name).to_lower()
		if lower.contains("coupler") or lower.contains("resonance") or lower.contains("relay") or lower.contains("hatch"):
			cur.name = "PropPart_%d" % idx
		idx += 1
		for ch: Node in cur.get_children():
			stack.append(ch)


func _clear_glb_override() -> void:
	if _glb_override_root != null and is_instance_valid(_glb_override_root):
		_glb_override_root.queue_free()
	_glb_override_root = null


func _subtree_has_mesh(root_node: Node) -> bool:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		for ch: Node in cur.get_children():
			stack.append(ch)
	return false


func _refresh_visual_state() -> void:
	# Swap cached MaterialLibrary references only — NEVER mutate shared singleton materials in place!
	if is_destroyed:
		if _holo_mesh != null:
			_holo_mesh.visible = false
		if _status_light != null:
			_status_light.visible = false
			_status_light.light_energy = 0.0
		return

	var holo_vis: bool = false
	var holo_mat: Material = MaterialLibraryScript.get_hologram_gold()
	var light_col: Color = Color(1.0, 0.78, 0.42, 1.0)
	var light_energy: float = 0.0
	var light_range: float = 5.0
	var light_atten: float = 1.5
	var light_vol_fog: float = 0.50
	var light_pos: Vector3 = Vector3(0.0, 1.35, 0.0)

	match _prop_type:
		&"streetlamp":
			holo_vis = is_brittle_frozen or is_emp_disrupted
			holo_mat = MaterialLibraryScript.get_hologram_cyan() if is_brittle_frozen else MaterialLibraryScript.get_hologram_gold()
			light_col = Color(0.22, 0.88, 1.0, 1.0) if is_brittle_frozen else Color(1.0, 0.80, 0.50, 1.0)
			light_energy = 0.45 if is_emp_disrupted else 1.85
			light_range = 6.0
			light_atten = 1.65
			light_vol_fog = 0.55
			light_pos = Vector3(0.0, 4.95, 0.95)

		&"bike_rack":
			holo_vis = is_brittle_frozen
			holo_mat = MaterialLibraryScript.get_hologram_cyan()
			light_col = Color(0.20, 0.88, 1.0, 1.0)
			light_energy = 0.9 if is_brittle_frozen else 0.0
			light_pos = Vector3(0.0, 0.85, 0.0)

		&"barricade":
			holo_vis = true
			if is_brittle_frozen:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.20, 0.88, 1.0, 1.0)
			else:
				holo_mat = MaterialLibraryScript.get_hologram_crimson()
				light_col = Color(1.0, 0.16, 0.22, 1.0)
			light_energy = 0.45 if is_emp_disrupted else 1.45
			light_pos = Vector3(0.0, 1.32, 0.0)

		&"resonance_coupler":
			holo_vis = true
			if is_brittle_frozen:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.20, 0.88, 1.0, 1.0)
			elif is_emp_disrupted or get_hp_ratio() < 0.45:
				holo_mat = MaterialLibraryScript.get_hologram_crimson()
				light_col = Color(1.0, 0.18, 0.22, 1.0)
			else:
				holo_mat = MaterialLibraryScript.get_hologram_gold()
				light_col = Color(1.0, 0.78, 0.42, 1.0)
			light_energy = 0.95
			light_range = 4.0
			light_atten = 1.8
			light_vol_fog = 0.35
			light_pos = Vector3(0.0, 2.65, 0.0)

	if _holo_mesh != null:
		_holo_mesh.visible = holo_vis
		_holo_mesh.material_override = holo_mat

	if _status_light != null:
		_status_light.shadow_enabled = false
		_status_light.position = light_pos
		_status_light.light_color = light_col
		_status_light.light_energy = light_energy
		_status_light.omni_range = light_range
		_status_light.omni_attenuation = light_atten
		_status_light.light_volumetric_fog_energy = light_vol_fog
		_status_light.visible = light_energy > 0.01


func _sync_interaction_label() -> void:
	set_meta(&"interaction_label", get_prompt_text())


# ==============================================================================
# Multi-Surface Procedural Mesh Builders (Cached Strictly as ArrayMesh)
# ==============================================================================

static func _get_intact_mesh(p_type: StringName) -> ArrayMesh:
	var key: StringName = StringName("prop_intact:" + String(p_type))
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh: ArrayMesh = null
	match p_type:
		&"streetlamp":
			mesh = _build_streetlamp_mesh()
		&"bike_rack":
			mesh = _build_bike_rack_mesh()
		&"resonance_coupler":
			mesh = _build_coupler_mesh()
		_:
			mesh = _build_barricade_mesh()

	_mesh_cache[key] = mesh
	return mesh


static func _get_stub_mesh(p_type: StringName) -> ArrayMesh:
	var key: StringName = StringName("prop_stub:" + String(p_type))
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_base: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var mesh: ArrayMesh = null

	match p_type:
		&"streetlamp":
			ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.0, 0.0), 0.28, 0.22, 0.36, 8, true, true)
			ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.36, 0.0), 0.15, 0.11, 0.42, 8, true, true, _vc(0.55, 0.40, 0.0, 0.35), _vc(0.80, 0.25, 0.0, 0.35), Basis(Vector3.RIGHT, deg_to_rad(18.0)))
			mesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
		&"bike_rack":
			ArchPrimitivesScript.add_box(st_metal, Vector3(-0.45, 0.05, -0.26), Vector3(1.10, 0.08, 0.12))
			ArchPrimitivesScript.add_box(st_metal, Vector3(0.45, 0.06, 0.24), Vector3(1.15, 0.08, 0.12), _vc(0.60, 0.30, 0.0, 0.35), _vc(0.84, 0.16, 0.0, 0.35), 1.0, Basis(Vector3.UP, deg_to_rad(14.0)))
			mesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, false)
		&"resonance_coupler":
			# Charred cracked Indiana limestone plinth & sheared dark-metal mounting collar
			ArchPrimitivesScript.add_box(st_base, Vector3(0.0, 0.26, 0.0), Vector3(2.38, 0.52, 2.38), _vc(0.55, 0.48, 0.0, 0.15), _vc(0.82, 0.28, 0.0, 0.15))
			ArchPrimitivesScript.add_box(st_base, Vector3(0.0, 0.72, 0.0), Vector3(1.66, 0.40, 1.66), _vc(0.58, 0.44, 0.0, 0.15), _vc(0.84, 0.24, 0.0, 0.15))
			ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.92, 0.0), 0.70, 0.58, 0.22, 12, true, true)
			mesh = ArchPrimitivesScript.commit_surface(st_base, MaterialLibraryScript.get_indiana_limestone(&"weathered"), null, false)
			mesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false)
		_:
			ArchPrimitivesScript.add_tapered_prism(st_base, Vector3(0.0, 0.0, 0.0), Vector2(2.45, 0.68), Vector2(2.10, 0.42), 0.30)
			ArchPrimitivesScript.add_box(st_metal, Vector3(-0.35, 0.34, 0.02), Vector3(0.68, 0.14, 0.22), _vc(0.60, 0.32, 0.0, 0.35), _vc(0.84, 0.18, 0.0, 0.35), 1.0, Basis(Vector3.FORWARD, deg_to_rad(-15.0)))
			mesh = ArchPrimitivesScript.commit_surface(st_base, MaterialLibraryScript.get_sidewalk_concrete(), null, false)
			mesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false)

	_mesh_cache[key] = mesh
	return mesh


static func _get_holo_accent_mesh(p_type: StringName) -> ArrayMesh:
	var key: StringName = StringName("prop_holo:" + String(p_type))
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_b: Color = _vc(0.92, 0.0, 0.85, 0.50)
	var vc_t: Color = _vc(1.0, 0.0, 0.95, 0.50)

	match p_type:
		&"resonance_coupler":
			ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, -0.06, 0.0), 1.05, 1.05, 0.12, 24, false, false, vc_b, vc_t)
			ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.45, 0.0), 0.86, 0.86, 0.08, 20, false, false, vc_b, vc_t, Basis(Vector3.RIGHT, deg_to_rad(18.0)))
		&"streetlamp":
			ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, -0.25, 0.0), 0.32, 0.36, 0.50, 12, false, false, vc_b, vc_t)
		&"bike_rack":
			ArchPrimitivesScript.add_box(st, Vector3.ZERO, Vector3(2.20, 0.12, 0.58), vc_b, vc_t)
		_:
			ArchPrimitivesScript.add_box(st, Vector3.ZERO, Vector3(2.24, 0.24, 0.05), vc_b, vc_t)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, MaterialLibraryScript.get_hologram_crimson(), null, true, 45.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_shard_mesh(p_type: StringName) -> ArrayMesh:
	var key: StringName = StringName("prop_shard:" + String(p_type))
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_tapered_prism(st, Vector3(0.0, -0.10, 0.0), Vector2(0.32, 0.26), Vector2(0.18, 0.16), 0.22, _vc(0.65, 0.30, 0.65, 0.35), _vc(0.95, 0.10, 0.85, 0.35))
	var mat: Material = MaterialLibraryScript.get_dark_metal()
	match p_type:
		&"barricade":
			mat = MaterialLibraryScript.get_sidewalk_concrete()
		&"resonance_coupler":
			mat = MaterialLibraryScript.get_cyber_corruption(0.85, 6.5)
	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, mat, null, false)
	_mesh_cache[key] = mesh
	return mesh


static func _build_streetlamp_mesh() -> ArrayMesh:
	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Stepped octagonal plinth & fluted dark-iron tapered mast (H=5.12m)
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.0, 0.0), 0.28, 0.24, 0.34, 8, true, true, _vc(0.58, 0.35, 0.0, 0.30), _vc(0.82, 0.18, 0.0, 0.30))
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.34, 0.0), 0.22, 0.16, 0.32, 8, true, true, _vc(0.64, 0.25, 0.0, 0.30), _vc(0.88, 0.14, 0.0, 0.30))
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.66, 0.0), 0.14, 0.085, 4.46, 10, true, true, _vc(0.66, 0.22, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
	# PA klaxon control box mounted on mast
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 3.65, 0.16), Vector3(0.24, 0.36, 0.20), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	# Cantilever arm, diagonal scroll strut, pagoda lantern hood & lower socket
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 5.46, 0.48), Vector3(0.11, 0.12, 1.12), _vc(0.70, 0.15, 0.0, 0.35), _vc(0.94, 0.06, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 4.98, 0.42), Vector3(0.08, 0.08, 0.92), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35), 1.0, Basis(Vector3.RIGHT, deg_to_rad(-38.0)))
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 5.38, 0.95), 0.32, 0.09, 0.26, 8, true, true)
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 4.72, 0.95), 0.16, 0.20, 0.10, 8, true, true)

	# Old Gold bronze collar rings & finial
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 0.64, 0.0), 0.18, 0.18, 0.10, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 2.55, 0.0), 0.14, 0.14, 0.12, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 4.70, 0.0), 0.13, 0.13, 0.14, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 5.64, 0.95), 0.08, 0.03, 0.24, 8, true, true)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 5.12, 0.0), 0.11, 0.04, 0.38, 8, true, true)

	# HDR Old Gold glowing octagonal lantern globe
	ArchPrimitivesScript.add_cylinder(st_glow, Vector3(0.0, 4.82, 0.95), 0.19, 0.24, 0.56, 8, true, true, _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_glow, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.25), 5.5), mesh, true, 38.0)
	return mesh


static func _build_bike_rack_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Twin base anchor rails (2.40m W x 0.70m D)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.04, -0.30), Vector3(2.40, 0.08, 0.10), _vc(0.62, 0.25, 0.0, 0.35), _vc(0.88, 0.12, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.04, 0.30), Vector3(2.40, 0.08, 0.10), _vc(0.62, 0.25, 0.0, 0.35), _vc(0.88, 0.12, 0.0, 0.35))
	# 5 inverted-U tubular steel hoops + bronze curb clamp collars
	for hi: int in range(5):
		var hx: float = -1.00 + float(hi) * 0.50
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 0.43125, -0.28), Vector3(0.065, 0.7025, 0.065))
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 0.43125, 0.28), Vector3(0.065, 0.7025, 0.065))
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 0.815, 0.0), Vector3(0.065, 0.065, 0.62))
		ArchPrimitivesScript.add_box(st_bronze, Vector3(hx, 0.10, -0.28), Vector3(0.10, 0.05, 0.10))
		ArchPrimitivesScript.add_box(st_bronze, Vector3(hx, 0.10, 0.28), Vector3(0.10, 0.05, 0.10))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, false)
	return mesh


static func _build_barricade_mesh() -> ArrayMesh:
	var st_conc: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_red: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Flared concrete Jersey barrier foot
	ArchPrimitivesScript.add_tapered_prism(st_conc, Vector3(0.0, 0.0, 0.0), Vector2(2.60, 0.72), Vector2(2.48, 0.44), 0.46, _vc(0.58, 0.38, 0.05, 0.15), _vc(0.86, 0.20, 0.05, 0.15))
	# Cyber-corrupted armored upper hull & angled chevron warning fin
	ArchPrimitivesScript.add_tapered_prism(st_cyber, Vector3(0.0, 0.46, 0.0), Vector2(2.44, 0.42), Vector2(2.36, 0.24), 0.58, _vc(0.72, 0.18, 0.88, 0.45), _vc(0.98, 0.06, 0.95, 0.45))
	ArchPrimitivesScript.add_box(st_cyber, Vector3(0.0, 0.86, 0.22), Vector3(2.15, 0.30, 0.10), _vc(0.76, 0.14, 0.90, 0.45), _vc(1.0, 0.04, 0.96, 0.45), 1.0, Basis(Vector3.RIGHT, deg_to_rad(14.0)))
	# Dual glowing crimson hazard bars
	for bx: float in [-0.75, 0.75]:
		ArchPrimitivesScript.add_box(st_red, Vector3(bx, 1.10, 0.0), Vector3(0.62, 0.11, 0.18), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_conc, MaterialLibraryScript.get_sidewalk_concrete(), null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.65, 5.5), mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_red, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.15, 0.18), 5.5), mesh, false)
	return mesh


static func _build_coupler_mesh() -> ArrayMesh:
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_core: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# 2-tier stepped Indiana limestone plinth (Y=0..1.10m)
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.275, 0.0), Vector3(2.40, 0.55, 2.40), _vc(0.70, 0.34, 0.0, 0.15), _vc(0.96, 0.10, 0.0, 0.15))
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.825, 0.0), Vector3(1.70, 0.55, 1.70), _vc(0.70, 0.34, 0.0, 0.15), _vc(0.96, 0.10, 0.0, 0.15))

	# Dark-metal collar, 4 grounding cage struts & top conical armored cap
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 1.10, 0.0), 0.72, 0.68, 0.25, 16, false, true, _vc(0.72, 0.22, 0.0, 0.45), _vc(0.94, 0.08, 0.0, 0.45))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(st_metal, Vector3(sx * 0.56, 2.50, sz * 0.56), Vector3(0.12, 2.30, 0.12), _vc(0.72, 0.22, 0.0, 0.45), _vc(0.94, 0.08, 0.0, 0.45))
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 3.65, 0.0), 0.86, 0.32, 0.34, 16, true, true, _vc(0.72, 0.22, 0.0, 0.45), _vc(0.94, 0.08, 0.0, 0.45))

	# 4 Flared ceramic/titanium cyber-corrupted high-voltage insulator discs
	for disc_y: float in [1.50, 2.02, 2.54, 3.06]:
		ArchPrimitivesScript.add_cylinder(st_cyber, Vector3(0.0, disc_y, 0.0), 0.64, 0.48, 0.24, 16, true, true, _vc(0.90, 0.04, 0.88, 0.40), _vc(1.0, 0.0, 0.96, 0.40))

	# Glowing Old Gold superconducting resonance core cylinder
	ArchPrimitivesScript.add_cylinder(st_core, Vector3(0.0, 1.35, 0.0), 0.34, 0.34, 2.30, 16, false, false, _vc(1.0, 0.0, 0.90, 0.50), _vc(1.0, 0.0, 0.90, 0.50))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_stone, MaterialLibraryScript.get_indiana_limestone(&"default"), null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.85, 7.5), mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_core, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.76, 0.16, 1.0), 6.5), mesh, true, 45.0)
	return mesh


# ==============================================================================
# Autoload & Reflection Helpers (100% Dynamic — Zero Cross-Track Preloads)
# ==============================================================================

func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _mission_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/MissionManager")


func _audio_synth() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _play_sfx(patch_id: StringName) -> void:
	var synth: Node = _audio_synth()
	if synth == null:
		return
	var pos: Vector3 = _safe_world_pos()
	if synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", patch_id, pos, 0.0, 1.0)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, pos)


func _safe_world_pos() -> Vector3:
	var p: Vector3 = global_position if is_inside_tree() else position
	return p if p.is_finite() else Vector3.ZERO


static func _extract_actor_node(actor: Variant) -> Node:
	if typeof(actor) == TYPE_OBJECT and is_instance_valid(actor) and actor is Node:
		return actor as Node
	return null


static func _read_body_velocity(body: Node) -> Vector3:
	if body is RigidBody3D:
		var lv: Vector3 = (body as RigidBody3D).linear_velocity
		if lv.is_finite():
			return lv
	elif body is CharacterBody3D:
		var cv: Vector3 = (body as CharacterBody3D).velocity
		if cv.is_finite():
			return cv
	var raw_lv: Variant = body.get(&"linear_velocity")
	if raw_lv is Vector3 and (raw_lv as Vector3).is_finite():
		return raw_lv as Vector3
	var raw_v: Variant = body.get(&"velocity")
	if raw_v is Vector3 and (raw_v as Vector3).is_finite():
		return raw_v as Vector3
	return Vector3.ZERO


static func _find_node_by_name(root_node: Node, target_name: String) -> Node:
	if root_node == null:
		return null
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur != null and is_instance_valid(cur):
			if String(cur.name) == target_name:
				return cur
			for ch: Node in cur.get_children():
				stack.append(ch)
	return null


static func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	var target_str: String = String(method_name)
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target_str:
			var args_var: Variant = m.get("args", [])
			if args_var is Array:
				return (args_var as Array).size()
	return 0


static func _get_first_arg_type(obj: Object, method_name: StringName) -> int:
	var target_str: String = String(method_name)
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target_str:
			var args_var: Variant = m.get("args", [])
			if args_var is Array and not (args_var as Array).is_empty():
				var first_var: Variant = (args_var as Array)[0]
				if first_var is Dictionary:
					return int((first_var as Dictionary).get("type", TYPE_INT))
	return TYPE_INT
