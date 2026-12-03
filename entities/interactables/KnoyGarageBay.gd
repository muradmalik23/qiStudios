extends Node3D
## Knoy/BIDC Garage Bay (Marcus "Torque" Kowski's Faraday Repair & Upgrade Bay)
## Canonical location: Vector3(250.0, 0.0, -140.0) at MSEE/Knoy/BIDC Socket_GarageBay.
##
## Responsibilities:
## - AAA multi-surface procedural gantry, concrete/hydraulic repair pad, 14-slat
##   corrugated rolling shutter, rotating amber warning beacons, welding spark glow,
##   and holographic BIDC diagnostic console.
## - Vehicle hull restoration (100% + meta("hull_hp") sync), permanent vehicle
##   registration, unlocked vehicle summoning, strict 1-2 star Heat clearing
##   (always refusing 3-5 star Heat), and 5 Grit Token upgrades persisted directly
##   to GameState.upgrades.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const CANONICAL_POSITION: Vector3 = Vector3(250.0, 0.0, -140.0)
const GARAGE_POSITION: Vector3 = Vector3(250.0, 0.0, -140.0)

const MATERIAL_LIBRARY_PATH: String = "res://materials/MaterialLibrary.gd"
const AUTO_SERVICE_DEBOUNCE_SEC: float = 2.5
const SHUTTER_IDLE_OPEN_RATIO: float = 0.74
const SHUTTER_ACTIVE_OPEN_RATIO: float = 1.0
const SHUTTER_HEIGHT_FULL: float = 4.10
const SPAWN_OVERLAP_CLEAR_RADIUS_M: float = 7.5
const MAX_REPAIR_PROXIMITY_M: float = 14.0
const DEFAULT_SPAWN_LOCAL_POS: Vector3 = Vector3(0.0, 0.35, -8.5)

const UPGRADE_DEFINITIONS: Array[Dictionary] = [
	{
		"id": "snowplow_ram",
		"name": "Snowplow Ram Bumper",
		"description": "Reinforced locomotive-grade cowcatcher plow (+50% vehicle ram impact damage).",
		"is_bool": true,
		"max_tier": 1,
		"costs": [300],
	},
	{
		"id": "ln2_nitrous",
		"name": "LN2 Nitrous Tank",
		"description": "Cryo-cooled nitrous injection (+50% boost thrust, higher top speed, -26% boost drain).",
		"is_bool": true,
		"max_tier": 1,
		"costs": [350],
	},
	{
		"id": "faraday_plating",
		"name": "Faraday Chassis Shield",
		"description": "Copper-mesh Faraday armor (-50% vehicle EMP stun/damage, -30% player EMP damage).",
		"is_bool": true,
		"max_tier": 1,
		"costs": [400],
	},
	{
		"id": "ram_capacitor_tier",
		"name": "Cyber-RAM Expander",
		"description": "Stacked BIDC supercapacitors (+2 Max Cyber-RAM per tier, up to 16 RAM).",
		"is_bool": false,
		"max_tier": 4,
		"costs": [300, 450, 600, 750],
	},
	{
		"id": "weapon_overclock_tier",
		"name": "BIDC Weapon Overclock",
		"description": "High-current coil & plasma bus overclock (tops up all unlocked weapon ammo & armor).",
		"is_bool": false,
		"max_tier": 3,
		"costs": [350, 550, 800],
	},
]

const UPGRADE_ALIASES: Dictionary = {
	"snowplow_ram": "snowplow_ram",
	"snowplow_bumper": "snowplow_ram",
	"snowplow": "snowplow_ram",
	"ln2_nitrous": "ln2_nitrous",
	"ln2_nitrous_tank": "ln2_nitrous",
	"nitrous": "ln2_nitrous",
	"faraday_plating": "faraday_plating",
	"faraday_chassis_shield": "faraday_plating",
	"faraday_shield": "faraday_plating",
	"faraday_cage": "faraday_plating",
	"faraday": "faraday_plating",
	"ram_capacitor_tier": "ram_capacitor_tier",
	"cyber_ram_expander": "ram_capacitor_tier",
	"ram_expander": "ram_capacitor_tier",
	"ram_capacitor": "ram_capacitor_tier",
	"weapon_overclock_tier": "weapon_overclock_tier",
	"bidc_weapon_overclock": "weapon_overclock_tier",
	"weapon_overclock": "weapon_overclock_tier",
	"overclock": "weapon_overclock_tier",
}

@export var garage_id: StringName = &"knoy_bidc_garage"

var _bay_structure_mesh: MeshInstance3D = null
var _rolling_shutter_mesh: MeshInstance3D = null
var _repair_pad_holo_mesh: MeshInstance3D = null
var _kiosk_holo_screen: MeshInstance3D = null
var _beacon_left_pivot: Node3D = null
var _beacon_right_pivot: Node3D = null
var _welding_spark_glow: OmniLight3D = null
var _bay_work_light: OmniLight3D = null
var _bay_trigger_area: Area3D = null
var _kiosk_interact_area: Area3D = null
var _socket_vehicle_spawn: Marker3D = null
var _socket_repair_center: Marker3D = null

var _bay_vehicle: Node3D = null
var _last_summoned_vehicle: Node3D = null
var _bodies_in_bay: Array[Node3D] = []
var _auto_service_timestamps: Dictionary = {}
var _player_in_bay: bool = false
var _player_in_kiosk: bool = false

# Local standalone fallbacks if GameState autoload is absent in isolated tests.
var _local_grit_tokens: int = 0
var _local_upgrades: Dictionary = {
	"snowplow_ram": false,
	"ln2_nitrous": false,
	"faraday_plating": false,
	"ram_capacitor_tier": 0,
	"weapon_overclock_tier": 0,
}
var _local_unlocked_vehicles: Array[StringName] = [&"veh_spin_scooter"]

# Animation timers (shutter, beacons, welding sparks).
var _shutter_open_ratio: float = SHUTTER_IDLE_OPEN_RATIO
var _shutter_hold_timer: float = 0.0
var _anim_time: float = 0.0
var _spark_boost_timer: float = 0.0


func _ready() -> void:
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")
	if not is_in_group(&"garage"):
		add_to_group(&"garage")
	if not is_in_group(&"knoy_garage"):
		add_to_group(&"knoy_garage")

	_cache_scene_nodes()
	_configure_physics_layers()
	_build_procedural_visuals()
	_connect_triggers()
	_refresh_interaction_metadata()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_anim_time += delta

	if _beacon_left_pivot != null:
		_beacon_left_pivot.rotate_y(delta * 3.4)
	if _beacon_right_pivot != null:
		_beacon_right_pivot.rotate_y(-delta * 3.4)

	if _spark_boost_timer > 0.0:
		_spark_boost_timer = maxf(0.0, _spark_boost_timer - delta)

	if _welding_spark_glow != null:
		var pulse_a: float = sin(_anim_time * 19.0) * sin(_anim_time * 7.3)
		var pulse_b: float = maxf(0.0, sin(_anim_time * 41.0))
		var boost: float = 2.6 if _spark_boost_timer > 0.0 else 0.0
		if pulse_a > 0.45 or _spark_boost_timer > 0.0:
			_welding_spark_glow.light_energy = 1.4 + pulse_b * 2.8 + boost
		else:
			_welding_spark_glow.light_energy = 0.35 + 0.25 * absf(sin(_anim_time * 2.5))

	if _shutter_hold_timer > 0.0:
		_shutter_hold_timer = maxf(0.0, _shutter_hold_timer - delta)

	_prune_bay_bodies()
	var should_open: bool = (
		not _bodies_in_bay.is_empty()
		or _shutter_hold_timer > 0.0
		or (_bay_vehicle != null and is_instance_valid(_bay_vehicle))
	)
	var target_open: float = SHUTTER_ACTIVE_OPEN_RATIO if should_open else SHUTTER_IDLE_OPEN_RATIO
	_shutter_open_ratio = lerpf(_shutter_open_ratio, target_open, clampf(delta * 4.5, 0.0, 1.0))
	_apply_shutter_transform()


# ==============================================================================
# Unified Interactable Protocol & PlayerController Hook
# ==============================================================================

func can_interact(_actor: Node = null) -> bool:
	return true


func get_prompt_text() -> String:
	if _bay_vehicle != null and is_instance_valid(_bay_vehicle):
		return "Service Vehicle & Open Torque's Knoy/BIDC Garage"
	return "Open Knoy/BIDC Garage (Repair, Call & Upgrades)"


func get_interaction_prompt() -> String:
	return get_prompt_text()


func get_key_hint() -> String:
	return "[E]"


func interact(actor: Node = null) -> bool:
	_play_sfx(&"sfx_ui_click", -3.0)
	var target_vehicle: Node = _resolve_target_vehicle(actor)
	return service_vehicle(target_vehicle)


# ==============================================================================
# Garage Core Services (Repair, Heat Clear, Register, Summon, Upgrades, UI)
# ==============================================================================

func enter_garage(vehicle: Node = null) -> bool:
	return service_vehicle(vehicle)


func service_vehicle(vehicle: Node = null) -> bool:
	var target_vehicle: Node = _resolve_target_vehicle(vehicle)
	var resolved_vid: StringName = &""

	if target_vehicle != null and is_instance_valid(target_vehicle):
		if target_vehicle is Node3D:
			_bay_vehicle = target_vehicle as Node3D
		register_vehicle(target_vehicle)
		repair_vehicle(target_vehicle)
		resolved_vid = _resolve_vehicle_id(target_vehicle)

	clear_low_heat()
	_shutter_hold_timer = 4.5
	open_garage_ui(resolved_vid)
	_refresh_interaction_metadata()
	return true


func repair_vehicle(vehicle: Node = null) -> bool:
	if vehicle != null:
		if not is_instance_valid(vehicle):
			return false
		if not _is_vehicle_like(vehicle) and not vehicle.has_method(&"get_active_vehicle"):
			return false

	var target: Node = _resolve_target_vehicle(vehicle)
	if target == null or not is_instance_valid(target):
		return false

	var resolved_max_hp: float = _resolve_vehicle_max_hp(target)

	if target.has_method(&"repair_full"):
		target.call(&"repair_full")
	elif target.has_method(&"repair"):
		target.call(&"repair")
	elif target.has_method(&"heal"):
		target.call(&"heal", resolved_max_hp)
	elif target.has_method(&"set_hull_hp"):
		target.call(&"set_hull_hp", resolved_max_hp)

	# Synchronize standard hull properties when present on the target object.
	var hp_props: Array[String] = [
		"current_hp",
		"hull_hp",
		"current_hull_hp",
		"hp",
		"health",
		"hull",
	]
	for prop_name: String in hp_props:
		if _has_object_property(target, prop_name):
			target.set(prop_name, resolved_max_hp)

	if _has_object_property(target, "hull_ratio"):
		target.set("hull_ratio", 1.0)
	if _has_object_property(target, "is_destroyed"):
		var cur_destroyed: Variant = target.get("is_destroyed")
		if typeof(cur_destroyed) == TYPE_BOOL:
			target.set("is_destroyed", false)

	# Re-read max_hp after repair_full() in case the vehicle computed it dynamically.
	resolved_max_hp = _resolve_vehicle_max_hp(target)

	# Synchronize external metadata probes so hull_hp meta stays consistent with current_hp.
	if target.has_meta(&"hull_hp"):
		target.set_meta(&"hull_hp", resolved_max_hp)
	if target.has_meta(&"current_hull_hp"):
		target.set_meta(&"current_hull_hp", resolved_max_hp)

	_spark_boost_timer = 1.8
	_play_sfx(&"sfx_mission_complete", -4.0)
	return true


func try_clear_heat(_actor: Node = null) -> bool:
	return clear_low_heat()


func clear_heat() -> bool:
	return clear_low_heat()


func clear_low_heat() -> bool:
	var stars: int = _get_current_heat_stars()
	if stars <= 0:
		return false

	if stars >= 3:
		_play_sfx(&"hack_error", -2.0)
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"aurelius_broadcast"):
			bus.emit_signal(
				&"aurelius_broadcast",
				"TORQUE // BIDC BAY",
				"Too hot, Sparky! 3-star+ Heat has Panopticon drones locked on our bay—hit a Blue-Light Callbox or Steam Tunnel first!",
				1,
				4.5
			)
		return false

	# Strictly 1-star or 2-star Heat: wipe cleanly to 0 stars.
	var cd: Node = _get_campus_director()
	var gs: Node = _get_game_state()
	if cd != null and cd.has_method(&"clear_heat"):
		cd.call(&"clear_heat")
	elif gs != null and gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", 0.0)

	# Ensure GameState is also zeroed without double-emitting heat_level_changed.
	if gs != null and gs.has_method(&"set_heat_score"):
		var remaining_score: float = float(gs.get("heat_score"))
		var remaining_stars: int = int(gs.get("heat_stars"))
		if remaining_score > 0.0 or remaining_stars > 0:
			gs.call(&"set_heat_score", 0.0)

	_play_sfx(&"sfx_callbox_wipe", -2.0)
	return true


func register_vehicle(vehicle_or_id: Variant) -> bool:
	var vid: StringName = _resolve_vehicle_id(vehicle_or_id)
	if vid == &"" or not SchemasScript.ALL_VEHICLE_IDS.has(vid):
		return false

	var gs: Node = _get_game_state()
	if gs != null and gs.has_method(&"unlock_vehicle"):
		gs.call(&"unlock_vehicle", vid)
	else:
		if not _local_unlocked_vehicles.has(vid):
			_local_unlocked_vehicles.append(vid)
	return true


func call_vehicle(vehicle_id: Variant, spawn_pos: Vector3 = Vector3.INF) -> Node3D:
	var vid: StringName = _resolve_vehicle_id(vehicle_id)
	if vid == &"" or not SchemasScript.VEHICLE_SCENE_PATHS.has(vid):
		_play_sfx(&"hack_error", -2.0)
		return null

	var unlocked: bool = false
	var gs: Node = _get_game_state()
	if gs != null and gs.has_method(&"has_vehicle"):
		unlocked = bool(gs.call(&"has_vehicle", vid))
	else:
		unlocked = _local_unlocked_vehicles.has(vid)

	if not unlocked:
		_play_sfx(&"hack_error", -2.0)
		return null

	var scene_path: String = str(SchemasScript.VEHICLE_SCENE_PATHS[vid])
	if not ResourceLoader.exists(scene_path):
		push_warning("KnoyGarageBay: Vehicle scene not found at '%s'" % scene_path)
		return null

	var loaded: Resource = ResourceLoader.load(scene_path)
	if not (loaded is PackedScene):
		return null

	var packed: PackedScene = loaded as PackedScene
	var instance: Node = packed.instantiate()
	if not (instance is Node3D):
		if instance != null:
			if instance.get_parent() == null:
				instance.free()
			else:
				instance.queue_free()
		return null

	var veh: Node3D = instance as Node3D
	# Parent to our parent node (never get_tree().root) so sandbox cleanup leaves zero orphans.
	var spawn_parent: Node = get_parent() if get_parent() != null else self
	var local_to_self: bool = (spawn_parent == self) and (not is_inside_tree())
	var target_xform: Transform3D = _compute_spawn_transform(spawn_pos, local_to_self)

	# Clear unoccupied overlapping vehicles within the 7.5m footprint (covering BoilermakerSpecial's
	# 7.1m length) BEFORE add_child() so Jolt immediately vacates the pad on the same frame.
	# Never delete a vehicle occupied by a driver; refuse cleanly so single-bay spawns never intrude
	# onto Northwestern Ave or M2 masonry walls.
	var overlap_info: Dictionary = _resolve_spawn_overlaps(target_xform, spawn_parent)
	if bool(overlap_info.get("blocked", false)):
		veh.free()
		_play_sfx(&"hack_error", -2.0)
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"aurelius_broadcast"):
			bus.emit_signal(
				&"aurelius_broadcast",
				"TORQUE // BIDC BAY",
				"Bay pad is occupied, Sparky! Step out of your ride or pull clear of the bay before calling a new chassis.",
				1,
				4.5
			)
		return null
	target_xform = overlap_info.get("transform", target_xform) as Transform3D

	spawn_parent.add_child(veh)
	if veh.is_inside_tree():
		veh.global_transform = target_xform
	else:
		veh.transform = target_xform
	veh.set_meta(&"garage_summoned", true)

	if veh is RigidBody3D:
		var rb: RigidBody3D = veh as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	if _has_object_property(veh, "is_locked"):
		veh.set("is_locked", false)

	_last_summoned_vehicle = veh
	_bay_vehicle = veh
	_shutter_hold_timer = 5.0
	_play_sfx(&"sfx_vehicle_enter", -2.0)
	_refresh_interaction_metadata()
	return veh


func get_available_upgrades() -> Array[Dictionary]:
	var upgrades_dict: Dictionary = _get_upgrades_dict()
	var current_grit: int = _get_grit_tokens()
	var out: Array[Dictionary] = []

	for def_entry: Dictionary in UPGRADE_DEFINITIONS:
		var uid: String = str(def_entry["id"])
		var is_bool: bool = bool(def_entry["is_bool"])
		var max_tier: int = int(def_entry["max_tier"])
		var costs: Array = def_entry["costs"] as Array

		var current_tier: int = 0
		if is_bool:
			current_tier = 1 if bool(upgrades_dict.get(uid, false)) else 0
		else:
			current_tier = clampi(int(upgrades_dict.get(uid, 0)), 0, max_tier)

		var is_maxed: bool = current_tier >= max_tier
		var cost: int = 0 if is_maxed else int(costs[current_tier])
		var can_afford: bool = (not is_maxed) and (current_grit >= cost)

		out.append({
			"id": uid,
			"name": str(def_entry["name"]),
			"description": str(def_entry["description"]),
			"cost": cost,
			"price": cost,
			"owned": current_tier > 0,
			"is_maxed": is_maxed,
			"can_afford": can_afford,
			"tier": current_tier,
			"current_tier": current_tier,
			"max_tier": max_tier,
			"is_bool": is_bool,
		})
	return out


func get_upgrade_cost(upgrade_id: Variant) -> int:
	var resolved_id: String = _normalize_upgrade_id(upgrade_id)
	if resolved_id.is_empty():
		return -1

	var def_entry: Dictionary = _find_upgrade_definition(resolved_id)
	if def_entry.is_empty():
		return -1

	var upgrades_dict: Dictionary = _get_upgrades_dict()
	var is_bool: bool = bool(def_entry["is_bool"])
	var max_tier: int = int(def_entry["max_tier"])
	var costs: Array = def_entry["costs"] as Array

	var current_tier: int = 0
	if is_bool:
		current_tier = 1 if bool(upgrades_dict.get(resolved_id, false)) else 0
	else:
		current_tier = clampi(int(upgrades_dict.get(resolved_id, 0)), 0, max_tier)

	if current_tier >= max_tier:
		return -1
	return int(costs[current_tier])


func purchase_upgrade(upgrade_id: Variant, second_arg: Variant = null) -> bool:
	var resolved_id: String = _normalize_upgrade_id(upgrade_id)
	if resolved_id.is_empty() and second_arg != null:
		resolved_id = _normalize_upgrade_id(second_arg)

	if resolved_id.is_empty():
		_play_sfx(&"hack_error", -2.0)
		return false

	var def_entry: Dictionary = _find_upgrade_definition(resolved_id)
	if def_entry.is_empty():
		_play_sfx(&"hack_error", -2.0)
		return false

	var is_bool: bool = bool(def_entry["is_bool"])
	var max_tier: int = int(def_entry["max_tier"])
	var costs: Array = def_entry["costs"] as Array
	var upgrades_dict: Dictionary = _get_upgrades_dict()

	var current_tier: int = 0
	if is_bool:
		current_tier = 1 if bool(upgrades_dict.get(resolved_id, false)) else 0
	else:
		current_tier = clampi(int(upgrades_dict.get(resolved_id, 0)), 0, max_tier)

	if current_tier >= max_tier:
		_play_sfx(&"hack_error", -2.0)
		return false

	var cost: int = int(costs[current_tier])
	var gs: Node = _get_game_state()
	if gs != null and gs.has_method(&"spend_grit_tokens"):
		# GameState.spend_grit_tokens() already emits EventBus.grit_tokens_changed.
		var spent: bool = bool(gs.call(&"spend_grit_tokens", cost))
		if not spent:
			_play_sfx(&"hack_error", -2.0)
			return false
	else:
		if _local_grit_tokens < cost:
			_play_sfx(&"hack_error", -2.0)
			return false
		_local_grit_tokens -= cost
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"grit_tokens_changed"):
			bus.emit_signal(&"grit_tokens_changed", _local_grit_tokens, -cost)

	var new_tier: int = current_tier + 1
	if is_bool:
		upgrades_dict[resolved_id] = true
	else:
		upgrades_dict[resolved_id] = new_tier

	if gs != null:
		gs.set("upgrades", upgrades_dict)
		_apply_live_upgrade_effects(gs, resolved_id, new_tier)
	else:
		_local_upgrades = upgrades_dict

	_spark_boost_timer = 1.4
	_play_sfx(&"sfx_mission_complete", -2.0)
	return true


func open_garage_ui(vehicle_id: StringName = &"") -> void:
	var resolved_vid: StringName = vehicle_id
	if resolved_vid == &"" and _bay_vehicle != null and is_instance_valid(_bay_vehicle):
		resolved_vid = _resolve_vehicle_id(_bay_vehicle)

	var gs: Node = _get_game_state()
	if resolved_vid == &"" and gs != null:
		var active_raw: Variant = gs.get("active_vehicle_id")
		if active_raw is StringName:
			resolved_vid = active_raw as StringName
		elif active_raw is String and not (active_raw as String).is_empty():
			resolved_vid = StringName(active_raw as String)
		if resolved_vid == &"":
			var unlocked_raw: Variant = gs.get("unlocked_vehicles")
			if unlocked_raw is Array and not (unlocked_raw as Array).is_empty():
				var first_v: Variant = (unlocked_raw as Array)[0]
				resolved_vid = _resolve_vehicle_id(first_v)

	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"garage_opened"):
		bus.emit_signal(&"garage_opened", resolved_vid)


func get_bay_vehicle() -> Node3D:
	if _bay_vehicle != null and is_instance_valid(_bay_vehicle):
		return _bay_vehicle
	return null


func get_unlocked_vehicles() -> Array[StringName]:
	var out: Array[StringName] = []
	var gs: Node = _get_game_state()
	if gs != null:
		var raw: Variant = gs.get("unlocked_vehicles")
		if raw is Array:
			for item: Variant in (raw as Array):
				var vid: StringName = _resolve_vehicle_id(item)
				if vid != &"" and not out.has(vid):
					out.append(vid)
			return out
	for vid: StringName in _local_unlocked_vehicles:
		out.append(vid)
	return out


func get_spawn_transform() -> Transform3D:
	return _compute_spawn_transform(Vector3.INF)


# ==============================================================================
# Trigger Callbacks (Drive-In / Walk-In)
# ==============================================================================

func _on_bay_body_entered(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if not _bodies_in_bay.has(body):
		_bodies_in_bay.append(body)

	if _is_vehicle_like(body):
		_bay_vehicle = body
		_refresh_interaction_metadata()
		# Only auto-service vehicles with an active driver so unmanned vehicles
		# spawned on the pad do not prematurely consume state or emit signals.
		var active_driver: Variant = null
		if body.has_method(&"get_driver"):
			active_driver = body.call(&"get_driver")
		if active_driver != null:
			var bid: int = body.get_instance_id()
			var now_sec: float = float(Time.get_ticks_msec()) * 0.001
			var last_sec: float = float(_auto_service_timestamps.get(bid, -999.0))
			if (now_sec - last_sec) >= AUTO_SERVICE_DEBOUNCE_SEC:
				_auto_service_timestamps[bid] = now_sec
				service_vehicle(body)
	elif body.is_in_group(&"player"):
		_player_in_bay = true
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", true, get_key_hint(), get_prompt_text())


func _on_bay_body_exited(body: Node3D) -> void:
	if body == null:
		return
	_bodies_in_bay.erase(body)
	if _bay_vehicle == body:
		_bay_vehicle = null
		_refresh_interaction_metadata()
	if body.is_in_group(&"player"):
		_player_in_bay = false
		if not _player_in_kiosk:
			var bus: Node = _get_event_bus()
			if bus != null and bus.has_signal(&"interaction_prompt_changed"):
				bus.emit_signal(&"interaction_prompt_changed", false, "", "")


func _on_kiosk_body_entered(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.is_in_group(&"player"):
		_player_in_kiosk = true
		var bus: Node = _get_event_bus()
		if bus != null and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", true, get_key_hint(), get_prompt_text())


func _on_kiosk_body_exited(body: Node3D) -> void:
	if body == null:
		return
	if body.is_in_group(&"player"):
		_player_in_kiosk = false
		if not _player_in_bay:
			var bus: Node = _get_event_bus()
			if bus != null and bus.has_signal(&"interaction_prompt_changed"):
				bus.emit_signal(&"interaction_prompt_changed", false, "", "")


# ==============================================================================
# Internal State & Autoload Helpers
# ==============================================================================

func _cache_scene_nodes() -> void:
	_bay_structure_mesh = get_node_or_null("VisualRoot/BayStructureMesh") as MeshInstance3D
	_rolling_shutter_mesh = get_node_or_null("VisualRoot/RollingShutterMesh") as MeshInstance3D
	_repair_pad_holo_mesh = get_node_or_null("VisualRoot/RepairPadHoloMesh") as MeshInstance3D
	_kiosk_holo_screen = get_node_or_null("VisualRoot/KioskHoloScreen") as MeshInstance3D
	_beacon_left_pivot = get_node_or_null("VisualRoot/BeaconLeftPivot") as Node3D
	_beacon_right_pivot = get_node_or_null("VisualRoot/BeaconRightPivot") as Node3D
	_welding_spark_glow = get_node_or_null("VisualRoot/WeldingSparkGlow") as OmniLight3D
	_bay_work_light = get_node_or_null("VisualRoot/BayWorkLight") as OmniLight3D
	_bay_trigger_area = get_node_or_null("BayTriggerArea") as Area3D
	_kiosk_interact_area = get_node_or_null("KioskInteractArea") as Area3D
	_socket_vehicle_spawn = get_node_or_null("Socket_VehicleSpawn") as Marker3D
	_socket_repair_center = get_node_or_null("Socket_RepairCenter") as Marker3D


func _configure_physics_layers() -> void:
	var static_paths: Array[String] = [
		"BayFloorBody",
		"GantryLeftPierBody",
		"GantryRightPierBody",
		"GantryHeaderBody",
		"KioskBody",
	]
	for p: String in static_paths:
		var body: CollisionObject3D = get_node_or_null(p) as CollisionObject3D
		if body != null:
			PhysicsLayersScript.configure_static(body)

	if _bay_trigger_area != null:
		PhysicsLayersScript.configure_interactable(_bay_trigger_area)
		if not _bay_trigger_area.is_in_group(&"interactable"):
			_bay_trigger_area.add_to_group(&"interactable")
	if _kiosk_interact_area != null:
		PhysicsLayersScript.configure_interactable(_kiosk_interact_area)
		if not _kiosk_interact_area.is_in_group(&"interactable"):
			_kiosk_interact_area.add_to_group(&"interactable")


func _connect_triggers() -> void:
	if _bay_trigger_area != null:
		if not _bay_trigger_area.body_entered.is_connected(_on_bay_body_entered):
			_bay_trigger_area.body_entered.connect(_on_bay_body_entered)
		if not _bay_trigger_area.body_exited.is_connected(_on_bay_body_exited):
			_bay_trigger_area.body_exited.connect(_on_bay_body_exited)
	if _kiosk_interact_area != null:
		if not _kiosk_interact_area.body_entered.is_connected(_on_kiosk_body_entered):
			_kiosk_interact_area.body_entered.connect(_on_kiosk_body_entered)
		if not _kiosk_interact_area.body_exited.is_connected(_on_kiosk_body_exited):
			_kiosk_interact_area.body_exited.connect(_on_kiosk_body_exited)


func _refresh_interaction_metadata() -> void:
	set_meta(&"interaction_label", get_prompt_text())


func _prune_bay_bodies() -> void:
	var idx: int = _bodies_in_bay.size() - 1
	while idx >= 0:
		if not is_instance_valid(_bodies_in_bay[idx]):
			_bodies_in_bay.remove_at(idx)
		idx -= 1
	if _bay_vehicle != null and not is_instance_valid(_bay_vehicle):
		_bay_vehicle = null


func _get_event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _get_campus_director() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/CampusDirector")


func _get_audio_synthesizer() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _play_sfx(patch_id: StringName, volume_db: float = 0.0) -> void:
	var synth: Node = _get_audio_synthesizer()
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, volume_db)


func _get_current_heat_stars() -> int:
	var max_stars: int = 0
	var cd: Node = _get_campus_director()
	if cd != null:
		if cd.has_method(&"get_heat_stars"):
			max_stars = maxi(max_stars, int(cd.call(&"get_heat_stars")))
		if cd.has_method(&"get_heat_score"):
			var cd_score: float = float(cd.call(&"get_heat_score"))
			if is_finite(cd_score):
				max_stars = maxi(max_stars, SchemasScript.heat_score_to_stars(cd_score))
		var local_stars_var: Variant = cd.get(&"_local_heat_stars")
		if typeof(local_stars_var) == TYPE_INT or typeof(local_stars_var) == TYPE_FLOAT:
			max_stars = maxi(max_stars, int(local_stars_var))
		var local_score_var: Variant = cd.get(&"_local_heat_score")
		if typeof(local_score_var) == TYPE_FLOAT or typeof(local_score_var) == TYPE_INT:
			var local_score: float = float(local_score_var)
			if is_finite(local_score):
				max_stars = maxi(max_stars, SchemasScript.heat_score_to_stars(local_score))

	var gs: Node = _get_game_state()
	if gs != null:
		var gs_stars_var: Variant = gs.get(&"heat_stars")
		if typeof(gs_stars_var) == TYPE_INT or typeof(gs_stars_var) == TYPE_FLOAT:
			max_stars = maxi(max_stars, int(gs_stars_var))
		var gs_score_var: Variant = gs.get(&"heat_score")
		if typeof(gs_score_var) == TYPE_FLOAT or typeof(gs_score_var) == TYPE_INT:
			var gs_score: float = float(gs_score_var)
			if is_finite(gs_score):
				max_stars = maxi(max_stars, SchemasScript.heat_score_to_stars(gs_score))

	return max_stars


func _get_grit_tokens() -> int:
	var gs: Node = _get_game_state()
	if gs != null:
		return int(gs.get("grit_tokens"))
	return _local_grit_tokens


func _get_upgrades_dict() -> Dictionary:
	var gs: Node = _get_game_state()
	if gs != null:
		var raw: Variant = gs.get("upgrades")
		if raw is Dictionary:
			return raw as Dictionary
		var created: Dictionary = _local_upgrades.duplicate(true)
		gs.set("upgrades", created)
		return created
	return _local_upgrades


func _apply_live_upgrade_effects(gs: Node, resolved_id: String, new_tier: int) -> void:
	if resolved_id == "ram_capacitor_tier":
		var cur_max: float = float(gs.get("max_cyber_ram"))
		var target_max: float = clampf(maxf(cur_max + 2.0, 8.0 + float(new_tier) * 2.0), 1.0, 16.0)
		gs.set("max_cyber_ram", target_max)
		if gs.has_method(&"restore_cyber_ram"):
			gs.call(&"restore_cyber_ram", 2.0)
		elif gs.has_method(&"set_cyber_ram"):
			var cur_ram: float = float(gs.get("cyber_ram"))
			gs.call(&"set_cyber_ram", minf(target_max, cur_ram + 2.0))
	elif resolved_id == "weapon_overclock_tier":
		var specs: Dictionary = SchemasScript.get_default_weapon_specs()
		var unlocked_raw: Variant = gs.get("unlocked_weapons")
		if unlocked_raw is Array and gs.has_method(&"set_weapon_ammo"):
			for w_item: Variant in (unlocked_raw as Array):
				var wid: StringName = StringName(str(w_item))
				if specs.has(wid):
					var spec: SchemasScript.WeaponSpec = specs[wid] as SchemasScript.WeaponSpec
					if spec != null:
						gs.call(&"set_weapon_ammo", wid, spec.mag_size, spec.max_reserve)
		if gs.has_method(&"heal_player"):
			var max_armor: float = float(gs.get("max_armor"))
			gs.call(&"heal_player", 0.0, max_armor)


func _normalize_upgrade_id(raw: Variant) -> String:
	if typeof(raw) != TYPE_STRING and typeof(raw) != TYPE_STRING_NAME:
		return ""
	var key: String = str(raw).strip_edges().to_lower()
	if key.is_empty():
		return ""
	if UPGRADE_ALIASES.has(key):
		return str(UPGRADE_ALIASES[key])
	return ""


func _find_upgrade_definition(canonical_id: String) -> Dictionary:
	for def_entry: Dictionary in UPGRADE_DEFINITIONS:
		if str(def_entry["id"]) == canonical_id:
			return def_entry
	return {}


func _is_vehicle_like(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node is VehicleBody3D:
		return true
	if node.is_in_group(&"vehicles"):
		return true
	if node.has_method(&"repair_full") or node.has_method(&"get_hull_ratio"):
		return true
	if _has_object_property(node, "vehicle_spec_id") or _has_object_property(node, "vehicle_id"):
		return true
	return false


func _resolve_target_vehicle(candidate: Node) -> Node:
	if candidate != null and is_instance_valid(candidate):
		if _is_vehicle_like(candidate):
			return candidate
		if candidate.has_method(&"get_active_vehicle"):
			var active_v: Variant = candidate.call(&"get_active_vehicle")
			if is_instance_valid(active_v) and active_v is Node:
				return active_v as Node

	if _bay_vehicle != null and is_instance_valid(_bay_vehicle):
		return _bay_vehicle

	if is_inside_tree():
		var ref_pos: Vector3 = _get_repair_reference_position()
		var origin_pos: Vector3 = global_position
		var vehicles: Array[Node] = get_tree().get_nodes_in_group(&"vehicles")
		var nearest_driven: Node3D = null
		var nearest_driven_dist: float = MAX_REPAIR_PROXIMITY_M
		for v_node: Node in vehicles:
			if not is_instance_valid(v_node) or not (v_node is Node3D):
				continue
			var v3: Node3D = v_node as Node3D
			if not v3.is_inside_tree():
				continue
			if v3.has_method(&"get_driver") and v3.call(&"get_driver") != null:
				var d: float = minf(v3.global_position.distance_to(ref_pos), v3.global_position.distance_to(origin_pos))
				if d <= nearest_driven_dist:
					nearest_driven_dist = d
					nearest_driven = v3
		if nearest_driven != null:
			return nearest_driven

		var nearest: Node3D = null
		var nearest_dist: float = MAX_REPAIR_PROXIMITY_M
		for v_node: Node in vehicles:
			if is_instance_valid(v_node) and v_node is Node3D:
				var v3: Node3D = v_node as Node3D
				if not v3.is_inside_tree():
					continue
				var d: float = minf(v3.global_position.distance_to(ref_pos), v3.global_position.distance_to(origin_pos))
				if d <= nearest_dist:
					nearest_dist = d
					nearest = v3
		if nearest != null:
			return nearest

	return null


func _get_repair_reference_position() -> Vector3:
	if _socket_repair_center != null and _socket_repair_center.is_inside_tree():
		return _socket_repair_center.global_position
	if is_inside_tree():
		return global_position
	return position


func _resolve_vehicle_id(vehicle_or_id: Variant) -> StringName:
	if typeof(vehicle_or_id) == TYPE_STRING_NAME:
		return vehicle_or_id as StringName
	if typeof(vehicle_or_id) == TYPE_STRING:
		var s: String = (vehicle_or_id as String).strip_edges()
		return StringName(s) if not s.is_empty() else &""

	if is_instance_valid(vehicle_or_id) and vehicle_or_id is Node:
		var node: Node = vehicle_or_id as Node
		if _has_object_property(node, "vehicle_spec_id"):
			var v1: Variant = node.get("vehicle_spec_id")
			var sn1: StringName = _resolve_vehicle_id(v1)
			if sn1 != &"":
				return sn1
		if _has_object_property(node, "vehicle_id"):
			var v2: Variant = node.get("vehicle_id")
			var sn2: StringName = _resolve_vehicle_id(v2)
			if sn2 != &"":
				return sn2
		if node.has_meta(&"vehicle_spec_id"):
			var sn3: StringName = _resolve_vehicle_id(node.get_meta(&"vehicle_spec_id"))
			if sn3 != &"":
				return sn3
		if node.has_method(&"get_vehicle_spec"):
			var spec_var: Variant = node.call(&"get_vehicle_spec")
			if is_instance_valid(spec_var) and spec_var is Object:
				var spec_obj: Object = spec_var as Object
				if _has_object_property(spec_obj, "id"):
					var sn4: StringName = _resolve_vehicle_id(spec_obj.get("id"))
					if sn4 != &"":
						return sn4
	return &""


func _resolve_vehicle_max_hp(target: Node) -> float:
	var max_props: Array[String] = ["max_hp", "max_hull_hp", "max_health", "max_hull"]
	for prop_name: String in max_props:
		if _has_object_property(target, prop_name):
			var raw: Variant = target.get(prop_name)
			if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT:
				var val: float = float(raw)
				if is_finite(val) and val > 0.0:
					return val
	if target.has_meta(&"max_hull_hp"):
		var meta_val: float = float(target.get_meta(&"max_hull_hp"))
		if is_finite(meta_val) and meta_val > 0.0:
			return meta_val
	return 100.0


func _has_object_property(obj: Object, prop_name: String) -> bool:
	if obj == null:
		return false
	for p_info: Dictionary in obj.get_property_list():
		if str(p_info.get("name", "")) == prop_name:
			return true
	return false


func _compute_spawn_transform(spawn_pos: Vector3, local_to_self: bool = false) -> Transform3D:
	var base_basis: Basis = Basis.IDENTITY
	if local_to_self:
		if _socket_vehicle_spawn != null:
			base_basis = _socket_vehicle_spawn.transform.basis
		if spawn_pos.is_finite():
			return Transform3D(base_basis, spawn_pos)
		if _socket_vehicle_spawn != null:
			return _socket_vehicle_spawn.transform
		return Transform3D(base_basis, DEFAULT_SPAWN_LOCAL_POS)

	if _socket_vehicle_spawn != null and _socket_vehicle_spawn.is_inside_tree():
		base_basis = _socket_vehicle_spawn.global_transform.basis
	elif is_inside_tree():
		base_basis = global_transform.basis
	else:
		base_basis = transform.basis

	if spawn_pos.is_finite():
		return Transform3D(base_basis, spawn_pos)

	if _socket_vehicle_spawn != null and _socket_vehicle_spawn.is_inside_tree():
		return _socket_vehicle_spawn.global_transform

	if _socket_vehicle_spawn != null:
		return transform * _socket_vehicle_spawn.transform

	var base_origin: Vector3 = global_position if is_inside_tree() else position
	var fallback_origin: Vector3 = base_origin + base_basis * DEFAULT_SPAWN_LOCAL_POS
	return Transform3D(base_basis, fallback_origin)


func _collect_candidate_vehicles(spawn_parent: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen_ids: Dictionary = {}
	var raw_candidates: Array[Node] = []

	if _last_summoned_vehicle != null:
		raw_candidates.append(_last_summoned_vehicle)
	if _bay_vehicle != null:
		raw_candidates.append(_bay_vehicle)
	for b: Node3D in _bodies_in_bay:
		raw_candidates.append(b)
	if is_inside_tree():
		for v_node: Node in get_tree().get_nodes_in_group(&"vehicles"):
			raw_candidates.append(v_node)
	if spawn_parent != null:
		for child: Node in spawn_parent.get_children():
			if _is_vehicle_like(child):
				raw_candidates.append(child)

	for cand: Node in raw_candidates:
		if cand == null or not is_instance_valid(cand) or cand.is_queued_for_deletion():
			continue
		if not (cand is Node3D) or not _is_vehicle_like(cand):
			continue
		var cid: int = cand.get_instance_id()
		if seen_ids.has(cid):
			continue
		seen_ids[cid] = true
		out.append(cand as Node3D)
	return out


func _vehicle_overlaps_origin(veh: Node3D, origin: Vector3) -> bool:
	var pos: Vector3 = veh.global_position if veh.is_inside_tree() else veh.position
	var horiz: float = Vector2(pos.x - origin.x, pos.z - origin.z).length()
	var vert: float = absf(pos.y - origin.y)
	return horiz < SPAWN_OVERLAP_CLEAR_RADIUS_M and vert < 4.5


func _has_occupied_overlap(candidates: Array[Node3D], origin: Vector3) -> bool:
	for existing: Node3D in candidates:
		if not is_instance_valid(existing) or existing.is_queued_for_deletion():
			continue
		if not _vehicle_overlaps_origin(existing, origin):
			continue
		var driver: Variant = existing.call(&"get_driver") if existing.has_method(&"get_driver") else null
		if driver != null and (typeof(driver) != TYPE_OBJECT or is_instance_valid(driver)):
			return true
	return false


func _resolve_spawn_overlaps(target_xform: Transform3D, spawn_parent: Node) -> Dictionary:
	var candidates: Array[Node3D] = _collect_candidate_vehicles(spawn_parent)

	# M2's hollow BIDC garage bay is a single-vehicle walled recess fronting Northwestern Ave.
	# Never delete an occupied driven vehicle or blindly offset onto Northwestern Ave / M2 walls.
	if _has_occupied_overlap(candidates, target_xform.origin):
		return {"blocked": true, "transform": target_xform}

	# Clear any unoccupied vehicles overlapping the spawn footprint BEFORE add_child().
	for existing: Node3D in candidates:
		if not is_instance_valid(existing) or existing.is_queued_for_deletion():
			continue
		if not _vehicle_overlaps_origin(existing, target_xform.origin):
			continue
		var driver: Variant = existing.call(&"get_driver") if existing.has_method(&"get_driver") else null
		if driver != null and (typeof(driver) != TYPE_OBJECT or is_instance_valid(driver)):
			continue

		register_vehicle(existing)
		_bodies_in_bay.erase(existing)
		if _bay_vehicle == existing:
			_bay_vehicle = null
		if _last_summoned_vehicle == existing:
			_last_summoned_vehicle = null

		var ex_parent: Node = existing.get_parent()
		if ex_parent != null:
			ex_parent.remove_child(existing)
		if is_inside_tree():
			existing.queue_free()
		else:
			existing.free()

	return {"blocked": false, "transform": target_xform}


# ==============================================================================
# AAA Multi-Surface Procedural Geometry & Dynamic Material Resolution
# ==============================================================================

func _load_material_library() -> Variant:
	if ResourceLoader.exists(MATERIAL_LIBRARY_PATH):
		var res: Resource = ResourceLoader.load(MATERIAL_LIBRARY_PATH)
		if res is GDScript:
			return res
	return null


func _resolve_material(mat_lib: Variant, method_name: StringName, args: Array, fallback_color: Color, metallic: float, roughness: float, emissive_energy: float = 0.0) -> Material:
	if mat_lib != null and mat_lib is Object:
		var lib_obj: Object = mat_lib as Object
		if lib_obj.has_method(method_name):
			var built: Variant = lib_obj.callv(method_name, args)
			if built is Material:
				return built as Material

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.albedo_color = fallback_color
	mat.metallic = metallic
	mat.roughness = roughness
	if emissive_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = fallback_color
		mat.emission_energy_multiplier = emissive_energy
	return mat


func _resolve_holo_material(mat_lib: Variant, method_name: StringName, fallback_color: Color) -> Material:
	if mat_lib != null and mat_lib is Object:
		var lib_obj: Object = mat_lib as Object
		if lib_obj.has_method(method_name):
			var built: Variant = lib_obj.call(method_name)
			if built is Material:
				return built as Material

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(fallback_color.r, fallback_color.g, fallback_color.b, 0.55)
	return mat


func _build_procedural_visuals() -> void:
	var mat_lib: Variant = _load_material_library()

	var mat_concrete: Material = _resolve_material(
		mat_lib, &"get_sidewalk_concrete", [], Color(0.42, 0.43, 0.42), 0.0, 0.65
	)
	var mat_brick: Material = _resolve_material(
		mat_lib, &"get_purdue_brick", [&"weathered"], Color(0.46, 0.21, 0.16), 0.0, 0.80
	)
	var mat_limestone: Material = _resolve_material(
		mat_lib, &"get_indiana_limestone", [&"trim"], Color(0.76, 0.72, 0.64), 0.0, 0.72
	)
	var mat_dark_metal: Material = _resolve_material(
		mat_lib, &"get_dark_metal", [], Color(0.14, 0.16, 0.19), 0.82, 0.36
	)
	var mat_gold_metal: Material = _resolve_material(
		mat_lib, &"get_bronze_gold_metal", [], Color(0.81, 0.66, 0.34), 0.86, 0.28
	)
	var mat_emissive_amber: Material = _resolve_material(
		mat_lib, &"get_emissive_accent", [Color(1.0, 0.76, 0.20), 3.4], Color(1.0, 0.76, 0.20), 0.08, 0.22, 3.4
	)
	var mat_holo_gold: Material = _resolve_holo_material(
		mat_lib, &"get_hologram_gold", Color(1.0, 0.82, 0.32)
	)
	var mat_holo_cyan: Material = _resolve_holo_material(
		mat_lib, &"get_hologram_cyan", Color(0.22, 0.90, 1.0)
	)

	if _bay_structure_mesh != null:
		_bay_structure_mesh.mesh = _build_bay_structure_mesh(
			mat_concrete, mat_brick, mat_limestone, mat_dark_metal, mat_gold_metal, mat_emissive_amber
		)

	if _rolling_shutter_mesh != null:
		_rolling_shutter_mesh.mesh = _build_rolling_shutter_mesh(mat_dark_metal, mat_gold_metal)
		_apply_shutter_transform()

	if _repair_pad_holo_mesh != null:
		_repair_pad_holo_mesh.mesh = _build_repair_pad_holo_mesh(mat_holo_gold)
		_repair_pad_holo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_repair_pad_holo_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	if _kiosk_holo_screen != null:
		_kiosk_holo_screen.mesh = _build_kiosk_holo_mesh(mat_holo_cyan, mat_holo_gold)
		_kiosk_holo_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kiosk_holo_screen.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var beacon_mesh: ArrayMesh = _build_beacon_assembly_mesh(mat_dark_metal, mat_gold_metal, mat_emissive_amber)
	_attach_beacon_mesh(_beacon_left_pivot, beacon_mesh, &"BeaconLeftMesh")
	_attach_beacon_mesh(_beacon_right_pivot, beacon_mesh, &"BeaconRightMesh")


func _apply_shutter_transform() -> void:
	if _rolling_shutter_mesh == null:
		return
	# Top-anchored at Y = 4.66m (header underside). Idle open_ratio=0.74 leaves
	# ~1.22m of corrugated steel slats visible from Y=3.44..4.66 (>3.2m BoilermakerSpecial).
	# Active open_ratio=1.0 retracts cleanly up into the header drum (Y=4.45..4.66).
	var visible_fraction: float = clampf(1.0 - _shutter_open_ratio * 0.95, 0.05, 1.0)
	_rolling_shutter_mesh.position = Vector3(0.0, 4.66, -3.80)
	_rolling_shutter_mesh.scale = Vector3(1.0, visible_fraction, 1.0)


func _build_bay_structure_mesh(
	mat_concrete: Material,
	mat_brick: Material,
	mat_limestone: Material,
	mat_dark_metal: Material,
	mat_gold_metal: Material,
	mat_emissive: Material
) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()

	# Surface 0: Beveled concrete repair deck seated inside M2 hollow bay (Z in [-13.2, -3.0]),
	# recessed apron curbs & rear wheel stops. Deck top Y = +0.022m clears M2 slab (+0.015m).
	var st_conc: SurfaceTool = _begin_st()
	_add_beveled_pad(st_conc, Vector3(0.0, 0.0, -8.10), Vector3(7.30, 0.044, 10.20), 0.18, Color(0.88, 0.25, 0.0, 0.0))
	# Flush side curb aprons (clear of 6.48m drive lane and front gantry piers).
	_add_box(st_conc, Vector3(-3.48, 0.048, -8.35), Vector3(0.34, 0.08, 8.80), Color(0.82, 0.35, 0.0, 0.0))
	_add_box(st_conc, Vector3(3.48, 0.048, -8.35), Vector3(0.34, 0.08, 8.80), Color(0.82, 0.35, 0.0, 0.0))
	# Twin rear wheel-stop blocks behind vehicle parking envelope (Z = -12.65).
	_add_box(st_conc, Vector3(-1.15, 0.068, -12.65), Vector3(1.10, 0.10, 0.24), Color(0.75, 0.40, 0.0, 0.0))
	_add_box(st_conc, Vector3(1.15, 0.068, -12.65), Vector3(1.10, 0.10, 0.24), Color(0.75, 0.40, 0.0, 0.0))
	_commit_surface(mesh, st_conc, mat_concrete)

	# Surface 1: Purdue weathered brick masonry pier plinths anchoring the front portal gantry (Z = -3.80).
	var st_brick: SurfaceTool = _begin_st()
	for side_sign: float in [-1.0, 1.0]:
		var cx: float = side_sign * 3.55
		_add_box(st_brick, Vector3(cx, 0.66, -3.80), Vector3(0.86, 1.32, 1.08), Color(0.85, 0.30, 0.0, 0.2))
		_add_box(st_brick, Vector3(cx, 0.16, -3.80), Vector3(0.94, 0.32, 1.16), Color(0.70, 0.50, 0.0, 0.2))
	_commit_surface(mesh, st_brick, mat_brick)

	# Surface 2: Indiana limestone coping caps & gantry header cornice fascia (top Y = 5.38m <= 5.83m).
	var st_lime: SurfaceTool = _begin_st()
	for side_sign: float in [-1.0, 1.0]:
		var cx: float = side_sign * 3.55
		_add_box(st_lime, Vector3(cx, 1.39, -3.80), Vector3(0.92, 0.14, 1.14), Color(0.92, 0.20, 0.0, 0.3))
	_add_box(st_lime, Vector3(0.0, 5.32, -3.80), Vector3(8.04, 0.12, 1.20), Color(0.95, 0.18, 0.0, 0.3))
	_add_box(st_lime, Vector3(0.0, 5.20, -3.22), Vector3(7.80, 0.09, 0.10), Color(0.90, 0.22, 0.0, 0.3))
	_commit_surface(mesh, st_lime, mat_limestone)

	# Surface 3: Industrial I-beam steelwork, box-girder header, shutter drum, lift rails & kiosk workbench.
	var st_steel: SurfaceTool = _begin_st()
	for side_sign: float in [-1.0, 1.0]:
		var cx: float = side_sign * 3.55
		# I-beam central web.
		_add_box(st_steel, Vector3(cx, 3.06, -3.80), Vector3(0.14, 3.22, 0.64), Color(0.72, 0.35, 0.0, 0.5))
		# Front and rear I-beam flanges.
		_add_box(st_steel, Vector3(cx, 3.06, -3.44), Vector3(0.54, 3.22, 0.12), Color(0.84, 0.25, 0.0, 0.5))
		_add_box(st_steel, Vector3(cx, 3.06, -4.16), Vector3(0.54, 3.22, 0.12), Color(0.80, 0.30, 0.0, 0.5))
		# Horizontal web stiffener gusset ribs every 0.80m.
		for rib_i: int in range(4):
			var ry: float = 1.80 + float(rib_i) * 0.80
			_add_box(st_steel, Vector3(cx, ry, -3.80), Vector3(0.46, 0.07, 0.68), Color(0.78, 0.30, 0.0, 0.5))
		# Angled steel diagonal knee-brace struts tying piers into header.
		_add_angled_strut(
			st_steel,
			Vector3(cx - side_sign * 0.22, 3.72, -3.80),
			Vector3(cx - side_sign * 0.94, 4.66, -3.80),
			0.14,
			0.34,
			Color(0.80, 0.28, 0.0, 0.5)
		)
		# Vertical steel shutter channel tracks + conduit pipe.
		_add_box(st_steel, Vector3(side_sign * 3.24, 2.34, -3.80), Vector3(0.12, 4.64, 0.24), Color(0.70, 0.30, 0.0, 0.5))
		_add_cylinder_y(st_steel, Vector3(cx - side_sign * 0.24, 2.33, -3.36), 0.045, 4.60, 8, Color(0.75, 0.25, 0.0, 0.5))

	# Overhead box-girder header (underside Y = 4.66m) + recessed cylindrical shutter drum housing.
	_add_box(st_steel, Vector3(0.0, 4.97, -3.80), Vector3(7.84, 0.62, 1.08), Color(0.82, 0.25, 0.0, 0.5))
	_add_box(st_steel, Vector3(0.0, 4.69, -3.24), Vector3(7.60, 0.10, 0.14), Color(0.75, 0.30, 0.0, 0.5))
	_add_cylinder_x(st_steel, Vector3(0.0, 4.90, -3.80), 0.28, 6.52, 12, Color(0.68, 0.35, 0.0, 0.5))

	# Recessed flush hydraulic scissor-lift floor tracks (Y_top = 0.028m, visual-only zero snag).
	for side_sign: float in [-1.0, 1.0]:
		var tx: float = side_sign * 1.12
		_add_box(st_steel, Vector3(tx, 0.025, -8.10), Vector3(0.56, 0.006, 6.80), Color(0.65, 0.40, 0.0, 0.5))
		# Cross-ties connecting recessed lift rails.
		for tie_z: float in [-11.1, -9.1, -7.1, -5.1]:
			_add_box(st_steel, Vector3(0.0, 0.0245, tie_z), Vector3(2.24, 0.005, 0.18), Color(0.60, 0.45, 0.0, 0.5))

	# Torque's BIDC Diagnostic Workbench & Rolling Tool Cabinet along interior South wall (-3.05, 0.0, -7.20).
	_add_box(st_steel, Vector3(-3.05, 0.54, -7.20), Vector3(0.96, 1.04, 1.48), Color(0.78, 0.25, 0.0, 0.5))
	# Recessed upper diagnostic hood & angled console bevel.
	_add_box(st_steel, Vector3(-3.16, 1.22, -7.20), Vector3(0.64, 0.34, 1.38), Color(0.82, 0.20, 0.0, 0.5))
	# Vertical holo projector mast on workbench.
	_add_cylinder_y(st_steel, Vector3(-3.14, 1.50, -7.20), 0.055, 0.46, 8, Color(0.85, 0.20, 0.0, 0.5))
	# Industrial argon/CO2 MIG welding gas cylinder next to workbench.
	_add_cylinder_y(st_steel, Vector3(-3.18, 0.70, -8.22), 0.14, 1.32, 12, Color(0.74, 0.30, 0.0, 0.5))
	_add_cylinder_y(st_steel, Vector3(-3.18, 1.44, -8.22), 0.055, 0.18, 8, Color(0.86, 0.20, 0.0, 0.5))
	_commit_surface(mesh, st_steel, mat_dark_metal)

	# Surface 4: Purdue Old Gold bronze anodized trim, safety bollards, drawer pulls & bay plaque.
	var st_gold: SurfaceTool = _begin_st()
	# Heavy steel safety bollards guarding front portal entrance (Z=-3.10, d_perp>=8.98m) & rear bay corners.
	var bollard_positions: Array[Vector3] = [
		Vector3(-3.42, 0.0, -3.10),
		Vector3(3.42, 0.0, -3.10),
		Vector3(-3.42, 0.0, -12.60),
		Vector3(3.42, 0.0, -12.60),
	]
	for bpos: Vector3 in bollard_positions:
		_add_cylinder_y(st_gold, bpos + Vector3(0.0, 0.46, 0.0), 0.105, 0.88, 10, Color(0.92, 0.22, 0.0, 0.7))
		_add_cylinder_y(st_gold, bpos + Vector3(0.0, 0.92, 0.0), 0.085, 0.08, 10, Color(1.0, 0.15, 0.0, 0.7))

	# Old Gold hazard trim rails along curb edges & header fascia nameplate.
	_add_box(st_gold, Vector3(-3.28, 0.068, -8.35), Vector3(0.08, 0.06, 8.40), Color(0.92, 0.25, 0.0, 0.7))
	_add_box(st_gold, Vector3(3.28, 0.068, -8.35), Vector3(0.08, 0.06, 8.40), Color(0.92, 0.25, 0.0, 0.7))
	_add_box(st_gold, Vector3(0.0, 4.97, -3.24), Vector3(3.60, 0.34, 0.08), Color(0.96, 0.18, 0.0, 0.7))
	# Tool cabinet horizontal drawer pulls.
	for drawer_i: int in range(4):
		var dy: float = 0.24 + float(drawer_i) * 0.20
		_add_box(st_gold, Vector3(-2.55, dy, -7.20), Vector3(0.05, 0.035, 1.18), Color(0.95, 0.18, 0.0, 0.7))
	# Welding tank brass valve cap.
	_add_cylinder_y(st_gold, Vector3(-3.18, 1.56, -8.22), 0.045, 0.07, 8, Color(0.98, 0.12, 0.0, 0.7))
	_commit_surface(mesh, st_gold, mat_gold_metal)

	# Surface 5: Warm amber-gold emissive floor guide strips, bay under-header light bars & kiosk LEDs.
	var st_emit: SurfaceTool = _begin_st()
	for side_sign: float in [-1.0, 1.0]:
		# Recessed floor lane LED strips outside the wheel tracks.
		for seg_i: int in range(5):
			var sz: float = -11.2 + float(seg_i) * 1.55
			_add_box(st_emit, Vector3(side_sign * 1.62, 0.028, sz), Vector3(0.09, 0.012, 0.95), Color(1.0, 0.0, 0.0, 1.0))
	# Overhead under-header industrial work light tubes.
	_add_box(st_emit, Vector3(-1.55, 4.655, -3.58), Vector3(1.85, 0.04, 0.10), Color(1.0, 0.0, 0.0, 1.0))
	_add_box(st_emit, Vector3(1.55, 4.655, -3.58), Vector3(1.85, 0.04, 0.10), Color(1.0, 0.0, 0.0, 1.0))
	# Kiosk status readout bar.
	_add_box(st_emit, Vector3(-2.82, 1.34, -7.20), Vector3(0.04, 0.05, 1.10), Color(1.0, 0.0, 0.0, 1.0))
	_commit_surface(mesh, st_emit, mat_emissive)

	return mesh


func _build_rolling_shutter_mesh(mat_dark_metal: Material, mat_gold_metal: Material) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var slat_count: int = 14
	var slat_h: float = SHUTTER_HEIGHT_FULL / float(slat_count)
	var width: float = 6.36

	# Surface 0: 14 corrugated horizontal interlocking steel slats hanging downward from Y=0.
	var st_slats: SurfaceTool = _begin_st()
	for i: int in range(slat_count):
		var y_top: float = -float(i) * slat_h
		var y_mid: float = y_top - slat_h * 0.5
		var y_bot: float = y_top - slat_h
		# Corrugated profile: angled upper facet & lower facet creating ribbed industrial relief.
		_add_box(st_slats, Vector3(0.0, y_top - slat_h * 0.24, 0.025), Vector3(width, slat_h * 0.46, 0.055), Color(0.86, 0.22, 0.0, 0.5))
		_add_box(st_slats, Vector3(0.0, y_bot + slat_h * 0.24, -0.020), Vector3(width, slat_h * 0.46, 0.055), Color(0.70, 0.34, 0.0, 0.5))
		# Horizontal seam groove rib between slats.
		_add_box(st_slats, Vector3(0.0, y_mid, 0.0), Vector3(width, 0.025, 0.085), Color(0.55, 0.40, 0.0, 0.5))
	_commit_surface(mesh, st_slats, mat_dark_metal)

	# Surface 1: Heavy Old Gold hazard bumper bar & twin lift handles along the bottom slat.
	var st_bar: SurfaceTool = _begin_st()
	var bar_y: float = -SHUTTER_HEIGHT_FULL - 0.06
	_add_box(st_bar, Vector3(0.0, bar_y, 0.0), Vector3(width + 0.04, 0.14, 0.13), Color(0.95, 0.18, 0.0, 0.7))
	# Alternating gold hazard chevrons along bottom bumper face.
	for stripe_i: int in range(7):
		var sx: float = -2.70 + float(stripe_i) * 0.90
		_add_box(st_bar, Vector3(sx, bar_y, 0.07), Vector3(0.42, 0.10, 0.025), Color(1.0, 0.10, 0.0, 0.7))
	# Steel-gold manual lift handles.
	_add_box(st_bar, Vector3(-1.35, bar_y + 0.12, 0.09), Vector3(0.32, 0.04, 0.06), Color(0.92, 0.18, 0.0, 0.7))
	_add_box(st_bar, Vector3(1.35, bar_y + 0.12, 0.09), Vector3(0.32, 0.04, 0.06), Color(0.92, 0.18, 0.0, 0.7))
	_commit_surface(mesh, st_bar, mat_gold_metal)

	return mesh


func _build_repair_pad_holo_mesh(mat_holo_gold: Material) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var st: SurfaceTool = _begin_st()

	# Perimeter corner L-brackets around the repair pad.
	var half_w: float = 2.65
	var half_l: float = 3.65
	var bracket_len: float = 1.15
	var bar_w: float = 0.09
	var bar_h: float = 0.014

	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cx: float = sx * half_w
			var cz: float = sz * half_l
			_add_box(st, Vector3(cx - sx * bracket_len * 0.5, 0.0, cz), Vector3(bracket_len, bar_h, bar_w), Color(1.0, 0.0, 0.0, 1.0))
			_add_box(st, Vector3(cx, 0.0, cz - sz * bracket_len * 0.5), Vector3(bar_w, bar_h, bracket_len), Color(1.0, 0.0, 0.0, 1.0))

	# Three center holographic drive-in directional chevrons.
	for chev_i: int in range(3):
		var cz: float = -1.8 + float(chev_i) * 1.8
		_add_angled_strut(st, Vector3(-0.95, 0.005, cz + 0.45), Vector3(0.0, 0.005, cz - 0.45), 0.11, 0.012, Color(1.0, 0.0, 0.0, 1.0))
		_add_angled_strut(st, Vector3(0.95, 0.005, cz + 0.45), Vector3(0.0, 0.005, cz - 0.45), 0.11, 0.012, Color(1.0, 0.0, 0.0, 1.0))

	_commit_surface(mesh, st, mat_holo_gold)
	return mesh


func _build_kiosk_holo_mesh(mat_holo_cyan: Material, mat_holo_gold: Material) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()

	# Surface 0: Main holographic diagnostic projection plane.
	var st_main: SurfaceTool = _begin_st()
	_add_box(st_main, Vector3(0.0, 0.0, 0.0), Vector3(0.92, 0.54, 0.016), Color(1.0, 0.0, 0.0, 1.0))
	_commit_surface(mesh, st_main, mat_holo_cyan)

	# Surface 1: Holographic Old Gold frame & telemetry bar overlays.
	var st_frame: SurfaceTool = _begin_st()
	_add_box(st_frame, Vector3(0.0, 0.28, 0.015), Vector3(0.98, 0.032, 0.016), Color(1.0, 0.0, 0.0, 1.0))
	_add_box(st_frame, Vector3(0.0, -0.28, 0.015), Vector3(0.98, 0.032, 0.016), Color(1.0, 0.0, 0.0, 1.0))
	_add_box(st_frame, Vector3(-0.22, 0.06, 0.018), Vector3(0.32, 0.045, 0.010), Color(1.0, 0.0, 0.0, 1.0))
	_add_box(st_frame, Vector3(-0.14, -0.05, 0.018), Vector3(0.48, 0.045, 0.010), Color(1.0, 0.0, 0.0, 1.0))
	_add_box(st_frame, Vector3(-0.26, -0.15, 0.018), Vector3(0.24, 0.045, 0.010), Color(1.0, 0.0, 0.0, 1.0))
	_commit_surface(mesh, st_frame, mat_holo_gold)

	return mesh


func _build_beacon_assembly_mesh(mat_dark_metal: Material, mat_gold_metal: Material, mat_emissive: Material) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()

	# Surface 0: Industrial beacon base housing & protective cage cap.
	var st_base: SurfaceTool = _begin_st()
	_add_cylinder_y(st_base, Vector3(0.0, 0.05, 0.0), 0.16, 0.10, 10, Color(0.78, 0.25, 0.0, 0.5))
	_add_cylinder_y(st_base, Vector3(0.0, 0.31, 0.0), 0.12, 0.05, 10, Color(0.82, 0.20, 0.0, 0.5))
	_commit_surface(mesh, st_base, mat_dark_metal)

	# Surface 1: Rotating gold reflector vane inside beacon dome.
	var st_vane: SurfaceTool = _begin_st()
	_add_box(st_vane, Vector3(0.0, 0.19, 0.03), Vector3(0.16, 0.16, 0.03), Color(0.98, 0.10, 0.0, 0.7))
	_commit_surface(mesh, st_vane, mat_gold_metal)

	# Surface 2: Emissive amber beacon lens cylinder.
	var st_lens: SurfaceTool = _begin_st()
	_add_cylinder_y(st_lens, Vector3(0.0, 0.19, 0.0), 0.115, 0.19, 10, Color(1.0, 0.0, 0.0, 1.0))
	_commit_surface(mesh, st_lens, mat_emissive)

	return mesh


func _attach_beacon_mesh(pivot: Node3D, beacon_mesh: ArrayMesh, child_name: StringName) -> void:
	if pivot == null:
		return
	var existing: MeshInstance3D = pivot.get_node_or_null(NodePath(String(child_name))) as MeshInstance3D
	if existing != null:
		existing.mesh = beacon_mesh
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = String(child_name)
	mi.mesh = beacon_mesh
	pivot.add_child(mi)


# ==============================================================================
# Clean SurfaceTool Primitive Builders (Non-Degenerate Normals & UVs)
# ==============================================================================

func _begin_st() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, material: Material) -> void:
	st.index()
	var surf_idx: int = mesh.get_surface_count()
	st.commit(mesh)
	if material != null:
		mesh.surface_set_material(surf_idx, material)


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, uv_scale: Vector2, vcol: Color) -> void:
	var n: Vector3 = normal.normalized()
	var uv0: Vector2 = Vector2(0.0, 0.0)
	var uv1: Vector2 = Vector2(uv_scale.x, 0.0)
	var uv2: Vector2 = Vector2(uv_scale.x, uv_scale.y)
	var uv3: Vector2 = Vector2(0.0, uv_scale.y)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(uv0)
	st.add_vertex(p0)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(uv1)
	st.add_vertex(p1)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(uv2)
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(uv0)
	st.add_vertex(p0)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(uv2)
	st.add_vertex(p2)

	st.set_normal(n)
	st.set_color(vcol)
	st.set_uv(uv3)
	st.add_vertex(p3)


func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, vcol: Color) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5

	var p000: Vector3 = center + Vector3(-hx, -hy, -hz)
	var p100: Vector3 = center + Vector3(hx, -hy, -hz)
	var p110: Vector3 = center + Vector3(hx, hy, -hz)
	var p010: Vector3 = center + Vector3(-hx, hy, -hz)
	var p001: Vector3 = center + Vector3(-hx, -hy, hz)
	var p101: Vector3 = center + Vector3(hx, -hy, hz)
	var p111: Vector3 = center + Vector3(hx, hy, hz)
	var p011: Vector3 = center + Vector3(-hx, hy, hz)

	# Godot outward CW winding verified per face normal (ArchPrimitives.gd convention).
	_add_quad(st, p001, p011, p111, p101, Vector3(0.0, 0.0, 1.0), Vector2(size.x, size.y), vcol)
	_add_quad(st, p100, p110, p010, p000, Vector3(0.0, 0.0, -1.0), Vector2(size.x, size.y), vcol)
	_add_quad(st, p101, p111, p110, p100, Vector3(1.0, 0.0, 0.0), Vector2(size.z, size.y), vcol)
	_add_quad(st, p000, p010, p011, p001, Vector3(-1.0, 0.0, 0.0), Vector2(size.z, size.y), vcol)
	_add_quad(st, p011, p010, p110, p111, Vector3(0.0, 1.0, 0.0), Vector2(size.x, size.z), vcol)
	_add_quad(st, p000, p001, p101, p100, Vector3(0.0, -1.0, 0.0), Vector2(size.x, size.z), vcol)


func _add_beveled_pad(st: SurfaceTool, center: Vector3, size: Vector3, bevel: float, vcol: Color) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var b: float = minf(bevel, minf(hx * 0.4, hz * 0.4))

	var top_y: float = center.y + hy
	var bot_y: float = center.y - hy

	var t0: Vector3 = Vector3(center.x - (hx - b), top_y, center.z + (hz - b))
	var t1: Vector3 = Vector3(center.x - (hx - b), top_y, center.z - (hz - b))
	var t2: Vector3 = Vector3(center.x + (hx - b), top_y, center.z - (hz - b))
	var t3: Vector3 = Vector3(center.x + (hx - b), top_y, center.z + (hz - b))

	var b0: Vector3 = Vector3(center.x - hx, bot_y, center.z + hz)
	var b1: Vector3 = Vector3(center.x - hx, bot_y, center.z - hz)
	var b2: Vector3 = Vector3(center.x + hx, bot_y, center.z - hz)
	var b3: Vector3 = Vector3(center.x + hx, bot_y, center.z + hz)

	# Flat top surface flush at Y = top_y.
	_add_quad(st, t0, t1, t2, t3, Vector3.UP, Vector2(size.x, size.z), vcol)
	# Four beveled sloped aprons.
	_add_quad(st, b0, t0, t3, b3, Vector3(0.0, 0.5, 1.0), Vector2(size.x, bevel), vcol)
	_add_quad(st, b2, t2, t1, b1, Vector3(0.0, 0.5, -1.0), Vector2(size.x, bevel), vcol)
	_add_quad(st, b3, t3, t2, b2, Vector3(1.0, 0.5, 0.0), Vector2(size.z, bevel), vcol)
	_add_quad(st, b1, t1, t0, b0, Vector3(-1.0, 0.5, 0.0), Vector2(size.z, bevel), vcol)


func _add_angled_strut(st: SurfaceTool, p_start: Vector3, p_end: Vector3, width: float, depth: float, vcol: Color) -> void:
	var axis: Vector3 = p_end - p_start
	var length: float = axis.length()
	if length < 0.001:
		return
	var dir: Vector3 = axis / length
	var ref_up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	var side: Vector3 = dir.cross(ref_up).normalized()
	var up: Vector3 = side.cross(dir).normalized()

	var hw: float = width * 0.5
	var hd: float = depth * 0.5

	var a0: Vector3 = p_start - side * hw - up * hd
	var a1: Vector3 = p_start + side * hw - up * hd
	var a2: Vector3 = p_start + side * hw + up * hd
	var a3: Vector3 = p_start - side * hw + up * hd

	var b0: Vector3 = p_end - side * hw - up * hd
	var b1: Vector3 = p_end + side * hw - up * hd
	var b2: Vector3 = p_end + side * hw + up * hd
	var b3: Vector3 = p_end - side * hw + up * hd

	_add_quad(st, a3, b3, b2, a2, up, Vector2(length, width), vcol)
	_add_quad(st, a0, a1, b1, b0, -up, Vector2(length, width), vcol)
	_add_quad(st, a1, a2, b2, b1, side, Vector2(length, depth), vcol)
	_add_quad(st, a0, b0, b3, a3, -side, Vector2(length, depth), vcol)
	_add_quad(st, a0, a3, a2, a1, -dir, Vector2(width, depth), vcol)
	_add_quad(st, b0, b1, b2, b3, dir, Vector2(width, depth), vcol)


func _add_cylinder_y(st: SurfaceTool, center: Vector3, radius: float, height: float, segments: int, vcol: Color) -> void:
	var segs: int = maxi(6, segments)
	var hy: float = height * 0.5
	var top_c: Vector3 = center + Vector3(0.0, hy, 0.0)
	var bot_c: Vector3 = center + Vector3(0.0, -hy, 0.0)

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var p_b0: Vector3 = bot_c + Vector3(c0 * radius, 0.0, s0 * radius)
		var p_b1: Vector3 = bot_c + Vector3(c1 * radius, 0.0, s1 * radius)
		var p_t0: Vector3 = top_c + Vector3(c0 * radius, 0.0, s0 * radius)
		var p_t1: Vector3 = top_c + Vector3(c1 * radius, 0.0, s1 * radius)
		var n_mid: Vector3 = Vector3(c0 + c1, 0.0, s0 + s1).normalized()

		_add_quad(st, p_b0, p_b1, p_t1, p_t0, n_mid, Vector2(radius, height), vcol)

		# Top cap triangle (outward CW winding so (v2 - v0) x (v1 - v0) = +Y).
		st.set_normal(Vector3.UP)
		st.set_color(vcol)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(top_c)
		st.set_normal(Vector3.UP)
		st.set_color(vcol)
		st.set_uv(Vector2(0.5 + 0.5 * c0, 0.5 + 0.5 * s0))
		st.add_vertex(p_t0)
		st.set_normal(Vector3.UP)
		st.set_color(vcol)
		st.set_uv(Vector2(0.5 + 0.5 * c1, 0.5 + 0.5 * s1))
		st.add_vertex(p_t1)


func _add_cylinder_x(st: SurfaceTool, center: Vector3, radius: float, length: float, segments: int, vcol: Color) -> void:
	var segs: int = maxi(6, segments)
	var hx: float = length * 0.5
	var left_c: Vector3 = center + Vector3(-hx, 0.0, 0.0)
	var right_c: Vector3 = center + Vector3(hx, 0.0, 0.0)

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var p_l0: Vector3 = left_c + Vector3(0.0, c0 * radius, s0 * radius)
		var p_l1: Vector3 = left_c + Vector3(0.0, c1 * radius, s1 * radius)
		var p_r0: Vector3 = right_c + Vector3(0.0, c0 * radius, s0 * radius)
		var p_r1: Vector3 = right_c + Vector3(0.0, c1 * radius, s1 * radius)
		var n_mid: Vector3 = Vector3(0.0, c0 + c1, s0 + s1).normalized()

		_add_quad(st, p_l0, p_r0, p_r1, p_l1, n_mid, Vector2(length, radius), vcol)
