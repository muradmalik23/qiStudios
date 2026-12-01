extends Node
## Canonical Runtime Game State Singleton (Autoload #2).
## Holds player vitals, Cyber-RAM, Heat, Grit Tokens, unlocks, ammo, missions,
## audio logs, endings, Free-Roam flags, and full JSON save/load serialization.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] GameState).

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")

const SAVE_SCHEMA_VERSION: int = 1

# ==============================================================================
# Vitals & BoilerBreaker Cyberdeck
# ==============================================================================
var hp: float = 100.0
var max_hp: float = 100.0
var armor: float = 50.0
var max_armor: float = 100.0
var cyber_ram: float = 8.0
var max_cyber_ram: float = 8.0
var cyber_ram_regen_per_sec: float = 0.85
var is_hack_mode_active: bool = false

# ==============================================================================
# Heat & Environmental Exposure
# ==============================================================================
var heat_score: float = 0.0
var heat_stars: int = 0
var panopticon_lock_progress: float = 0.0
var is_in_steam_tunnels: bool = false
var is_in_cryo_fog: bool = false

# ==============================================================================
# Arsenal, Vehicles & Economy
# ==============================================================================
var grit_tokens: int = 0
var grit_skill_points: int = 0
var active_weapon_id: StringName = SchemasScript.WEAPON_COIL_NAILER
var unlocked_weapons: Array[StringName] = []
var weapon_ammo: Dictionary = {}  # StringName -> {"mag": int, "reserve": int}
var active_quickhack_id: StringName = SchemasScript.HACK_SHORT_CIRCUIT
var unlocked_quickhacks: Array[StringName] = []
var active_grenade_id: StringName = SchemasScript.GRENADE_EMP
var grenade_count: int = 4
var max_grenade_count: int = 4
var unlocked_vehicles: Array[StringName] = []
var upgrades: Dictionary = {}

# ==============================================================================
# Campaign & Free-Roam Sandbox
# ==============================================================================
var is_freeroam: bool = false
var current_mission_id: StringName = &""
var current_objective_index: int = 0
var completed_missions: Array[StringName] = []
var mission_flags: Dictionary = {}
var collected_audio_logs: Array[StringName] = []
var ending_choice: StringName = &""
var side_activity_records: Dictionary = {}
var enemies_eliminated_total: int = 0

# ==============================================================================
# World, Vehicle, Spatial & Advisor State
# ==============================================================================
var graphics_preset: StringName = SchemasScript.PRESET_RTX_ULTRA
var weather_state: StringName = SchemasScript.WEATHER_LIGHT_RAIN
var rain_wetness: float = 0.65
var active_vehicle_id: StringName = &""
var is_in_vehicle: bool = false
var vehicle_third_person_camera: bool = false  # Defaults strictly to FP Cockpit (docs/04 §2.1)
var player_position: Vector3 = SchemasScript.POS_BHEE_SPAWN
var player_rotation_y: float = 0.0
var active_radio_station: String = ""
var radio_enabled: bool = false
var advisor_cues_seen: Array[StringName] = []
var play_time_sec: float = 0.0


func _ready() -> void:
	if unlocked_weapons.is_empty():
		reset_for_campaign()


func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


# ==============================================================================
# Vitals & Damage Mutators
# ==============================================================================

func set_health(new_hp: float, new_armor: float = -1.0) -> void:
	if not is_finite(new_hp):
		return
	hp = clampf(new_hp, 0.0, max_hp)
	if is_finite(new_armor) and new_armor >= 0.0:
		armor = clampf(new_armor, 0.0, max_armor)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.player_health_changed.emit(hp, max_hp, armor)


func apply_player_damage(
	amount: float,
	world_source: Vector3 = Vector3.ZERO,
	is_emp: bool = false
) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	var safe_source: Vector3 = world_source if world_source.is_finite() else Vector3.ZERO
	var remaining: float = amount
	if armor > 0.0:
		var absorbed: float = minf(armor, remaining)
		armor = clampf(armor - absorbed, 0.0, max_armor)
		remaining -= absorbed
	if remaining > 0.0:
		hp = clampf(hp - remaining, 0.0, max_hp)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.player_damaged.emit(amount, safe_source, is_emp)
		bus.player_health_changed.emit(hp, max_hp, armor)


func heal_player(hp_amount: float, armor_amount: float = 0.0) -> void:
	var apply_hp: bool = is_finite(hp_amount) and hp_amount > 0.0
	var apply_armor: bool = is_finite(armor_amount) and armor_amount > 0.0
	if not apply_hp and not apply_armor:
		return
	if apply_hp:
		hp = clampf(hp + hp_amount, 0.0, max_hp)
	if apply_armor:
		armor = clampf(armor + armor_amount, 0.0, max_armor)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.player_health_changed.emit(hp, max_hp, armor)


# ==============================================================================
# Cyber-RAM Mutators
# ==============================================================================

func set_cyber_ram(new_ram: float) -> void:
	if not is_finite(new_ram):
		return
	cyber_ram = clampf(new_ram, 0.0, max_cyber_ram)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.cyber_ram_changed.emit(cyber_ram, max_cyber_ram)


func consume_cyber_ram(cost: float) -> bool:
	if not is_finite(cost) or cost < 0.0:
		return false
	if cyber_ram + 1e-5 < cost:
		return false
	set_cyber_ram(cyber_ram - cost)
	return true


func restore_cyber_ram(delta_ram: float) -> void:
	if not is_finite(delta_ram) or delta_ram <= 0.0:
		return
	set_cyber_ram(cyber_ram + delta_ram)


# ==============================================================================
# Heat Mutators
# ==============================================================================

func set_heat_score(new_score: float) -> void:
	if not is_finite(new_score):
		return
	heat_score = clampf(new_score, 0.0, SchemasScript.HEAT_MAX_SCORE)
	heat_stars = SchemasScript.heat_score_to_stars(heat_score)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.heat_level_changed.emit(heat_stars, heat_score)


func add_heat_score(delta: float) -> void:
	if not is_finite(delta):
		return
	set_heat_score(heat_score + delta)


# ==============================================================================
# Economy (Encrypted Grit Tokens)
# ==============================================================================

func add_grit_tokens(delta: int) -> int:
	if delta == 0:
		return grit_tokens
	var prev: int = grit_tokens
	grit_tokens = maxi(0, grit_tokens + delta)
	var actual_delta: int = grit_tokens - prev
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.grit_tokens_changed.emit(grit_tokens, actual_delta)
	return grit_tokens


func spend_grit_tokens(cost: int) -> bool:
	if cost < 0 or grit_tokens < cost:
		return false
	if cost == 0:
		return true
	grit_tokens -= cost
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.grit_tokens_changed.emit(grit_tokens, -cost)
	return true


# ==============================================================================
# Weapons, Quickhacks & Grenades
# ==============================================================================

func unlock_weapon(weapon_id: StringName) -> void:
	if weapon_id == &"":
		return
	if not unlocked_weapons.has(weapon_id):
		unlocked_weapons.append(weapon_id)
	if not weapon_ammo.has(weapon_id):
		var specs: Dictionary = SchemasScript.get_default_weapon_specs()
		if specs.has(weapon_id):
			var spec: SchemasScript.WeaponSpec = specs[weapon_id]
			weapon_ammo[weapon_id] = {"mag": spec.mag_size, "reserve": spec.max_reserve}
		else:
			weapon_ammo[weapon_id] = {"mag": 18, "reserve": 72}


func has_weapon(weapon_id: StringName) -> bool:
	return unlocked_weapons.has(weapon_id)


func set_active_weapon(weapon_id: StringName) -> bool:
	if not has_weapon(weapon_id):
		return false
	active_weapon_id = weapon_id
	var ammo: Dictionary = get_weapon_ammo(weapon_id)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.weapon_switched.emit(weapon_id, int(ammo["mag"]), int(ammo["reserve"]))
	return true


func get_weapon_ammo(weapon_id: StringName) -> Dictionary:
	if weapon_ammo.has(weapon_id):
		var entry: Dictionary = weapon_ammo[weapon_id]
		return {
			"mag": SchemasScript.safe_int(entry.get("mag", 0), 0),
			"reserve": SchemasScript.safe_int(entry.get("reserve", 0), 0),
		}
	return {"mag": 0, "reserve": 0}


func set_weapon_ammo(weapon_id: StringName, mag: int, reserve: int) -> void:
	if weapon_id == &"":
		return
	weapon_ammo[weapon_id] = {
		"mag": maxi(0, mag),
		"reserve": maxi(0, reserve),
	}


func unlock_quickhack(hack_id: StringName) -> void:
	if hack_id == &"":
		return
	if not unlocked_quickhacks.has(hack_id):
		unlocked_quickhacks.append(hack_id)


func has_quickhack(hack_id: StringName) -> bool:
	return unlocked_quickhacks.has(hack_id)


func set_active_quickhack(hack_id: StringName) -> bool:
	if not has_quickhack(hack_id):
		return false
	active_quickhack_id = hack_id
	var ram_cost: float = float(SchemasScript.QUICKHACK_RAM_COSTS.get(hack_id, 2.0))
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.quickhack_selected.emit(hack_id, ram_cost)
	return true


func toggle_grenade_type() -> StringName:
	if active_grenade_id == SchemasScript.GRENADE_EMP:
		active_grenade_id = SchemasScript.GRENADE_THERMITE
	else:
		active_grenade_id = SchemasScript.GRENADE_EMP
	return active_grenade_id


# ==============================================================================
# Vehicles & Camera Mode
# ==============================================================================

func unlock_vehicle(vehicle_id: StringName) -> void:
	if vehicle_id == &"":
		return
	if not unlocked_vehicles.has(vehicle_id):
		unlocked_vehicles.append(vehicle_id)


func has_vehicle(vehicle_id: StringName) -> bool:
	return unlocked_vehicles.has(vehicle_id)


func set_vehicle_state(in_vehicle: bool, vehicle_id: StringName = &"") -> void:
	is_in_vehicle = in_vehicle
	active_vehicle_id = vehicle_id if in_vehicle else &""
	if in_vehicle:
		# Every vehicle entry starts in FP Cockpit camera by default (docs/04 §2.1).
		set_vehicle_third_person(false)


func set_vehicle_third_person(enabled: bool) -> void:
	vehicle_third_person_camera = enabled
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.vehicle_camera_mode_changed.emit(vehicle_third_person_camera)


# ==============================================================================
# Collectibles, Missions, Endings, Advisor & Environment
# ==============================================================================

func collect_audio_log(log_id: StringName) -> bool:
	if log_id == &"" or collected_audio_logs.has(log_id):
		return false
	collected_audio_logs.append(log_id)
	grit_skill_points += 1
	var title: String = String(log_id)
	if SchemasScript.AUDIO_LOG_CATALOG.has(log_id):
		var meta: Dictionary = SchemasScript.AUDIO_LOG_CATALOG[log_id]
		title = str(meta.get("title", title))
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.audio_log_collected.emit(log_id, title, collected_audio_logs.size())
	return true


func has_audio_log(log_id: StringName) -> bool:
	return collected_audio_logs.has(log_id)


func mark_mission_completed(mission_id: StringName) -> void:
	if mission_id == &"":
		return
	if not completed_missions.has(mission_id):
		completed_missions.append(mission_id)
	if current_mission_id == mission_id:
		current_mission_id = &""
		current_objective_index = 0


func is_mission_completed(mission_id: StringName) -> bool:
	return completed_missions.has(mission_id)


func set_mission_flag(key: String, val: Variant) -> void:
	if key.is_empty():
		return
	mission_flags[key] = val


func get_mission_flag(key: String, default_val: Variant = false) -> Variant:
	return mission_flags.get(key, default_val)


func set_ending_choice(ending_id: StringName) -> void:
	ending_choice = ending_id
	if ending_id == SchemasScript.ENDING_A_HARD_RESET:
		mission_flags["curse_disabled"] = true
		mission_flags["beat_the_curse"] = true
		mission_flags["provost_wheel_unlocked"] = false
	elif ending_id == SchemasScript.ENDING_B_ROOT_ACCESS:
		mission_flags["curse_disabled"] = true
		mission_flags["provost_wheel_unlocked"] = true
	var bus: EventBusScript = _event_bus()
	if bus != null and ending_id != &"":
		bus.ending_triggered.emit(ending_id)


func mark_advisor_cue_seen(cue_id: StringName) -> void:
	if cue_id == &"":
		return
	if not advisor_cues_seen.has(cue_id):
		advisor_cues_seen.append(cue_id)


func has_seen_advisor_cue(cue_id: StringName) -> bool:
	return advisor_cues_seen.has(cue_id)


func set_weather(new_weather: StringName, wetness: float) -> void:
	if not is_finite(wetness):
		return
	weather_state = new_weather
	rain_wetness = clampf(wetness, 0.0, 1.0)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.weather_state_changed.emit(weather_state, rain_wetness)


func set_graphics_preset(preset_id: StringName) -> void:
	if preset_id == &"":
		return
	graphics_preset = preset_id
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.graphics_preset_changed.emit(graphics_preset)


# ==============================================================================
# Campaign & Free-Roam State Resets
# ==============================================================================

func _init_default_weapon_ammo() -> void:
	weapon_ammo.clear()
	var specs: Dictionary = SchemasScript.get_default_weapon_specs()
	for wid_variant: Variant in specs.keys():
		var wid: StringName = wid_variant
		var spec: SchemasScript.WeaponSpec = specs[wid]
		weapon_ammo[wid] = {
			"mag": spec.mag_size,
			"reserve": spec.max_reserve,
		}


func reset_for_campaign() -> void:
	var preserved_preset: StringName = graphics_preset

	hp = 100.0
	max_hp = 100.0
	armor = 50.0
	max_armor = 100.0
	cyber_ram = 8.0
	max_cyber_ram = 8.0
	cyber_ram_regen_per_sec = 0.85
	is_hack_mode_active = false

	heat_score = 0.0
	heat_stars = 0
	panopticon_lock_progress = 0.0
	is_in_steam_tunnels = false
	is_in_cryo_fog = false

	grit_tokens = 0
	grit_skill_points = 0
	unlocked_weapons.clear()
	unlocked_weapons.append(SchemasScript.WEAPON_COIL_NAILER)
	active_weapon_id = SchemasScript.WEAPON_COIL_NAILER
	_init_default_weapon_ammo()

	unlocked_quickhacks.clear()
	unlocked_quickhacks.append(SchemasScript.HACK_SHORT_CIRCUIT)
	unlocked_quickhacks.append(SchemasScript.HACK_OPTIC_BLIND)
	unlocked_quickhacks.append(SchemasScript.HACK_CAN_HIJACK)
	active_quickhack_id = SchemasScript.HACK_SHORT_CIRCUIT

	active_grenade_id = SchemasScript.GRENADE_EMP
	grenade_count = 4
	max_grenade_count = 4

	unlocked_vehicles.clear()
	unlocked_vehicles.append(SchemasScript.VEH_SPIN_SCOOTER)
	upgrades = {
		"snowplow_ram": false,
		"ln2_nitrous": false,
		"faraday_plating": false,
		"ram_capacitor_tier": 0,
		"weapon_overclock_tier": 0,
	}

	is_freeroam = false
	current_mission_id = SchemasScript.MISSION_M01
	current_objective_index = 0
	completed_missions.clear()
	mission_flags = {
		"garage_unlocked": false,
		"minimap_unlocked": false,
		"radio_unlocked": false,
		"hatch_lwsn_unlocked": false,
		"hatch_anvil_unlocked": false,
		"curse_disabled": false,
		"provost_wheel_unlocked": false,
	}
	collected_audio_logs.clear()
	ending_choice = &""
	side_activity_records.clear()
	enemies_eliminated_total = 0

	graphics_preset = preserved_preset
	weather_state = SchemasScript.WEATHER_LIGHT_RAIN
	rain_wetness = 0.65
	active_vehicle_id = &""
	is_in_vehicle = false
	vehicle_third_person_camera = false
	player_position = SchemasScript.POS_BHEE_SPAWN
	player_rotation_y = 0.0
	active_radio_station = ""
	radio_enabled = false
	advisor_cues_seen.clear()
	play_time_sec = 0.0


func reset_for_freeroam() -> void:
	reset_for_campaign()

	is_freeroam = true
	current_mission_id = &""
	current_objective_index = 0
	player_position = SchemasScript.POS_HELLO_WALK_START
	player_rotation_y = 0.0

	max_cyber_ram = 12.0
	cyber_ram = 12.0
	armor = 100.0
	grit_tokens = 1500

	unlocked_weapons.clear()
	for wid: StringName in SchemasScript.ALL_WEAPON_IDS:
		unlocked_weapons.append(wid)
	active_weapon_id = SchemasScript.WEAPON_COIL_NAILER
	_init_default_weapon_ammo()

	unlocked_quickhacks.clear()
	for hid: StringName in SchemasScript.ALL_QUICKHACK_IDS:
		unlocked_quickhacks.append(hid)
	active_quickhack_id = SchemasScript.HACK_SHORT_CIRCUIT

	unlocked_vehicles.clear()
	for vid: StringName in SchemasScript.ALL_VEHICLE_IDS:
		unlocked_vehicles.append(vid)

	mission_flags["garage_unlocked"] = true
	mission_flags["minimap_unlocked"] = true
	mission_flags["radio_unlocked"] = true
	mission_flags["hatch_lwsn_unlocked"] = true
	mission_flags["hatch_anvil_unlocked"] = true
	active_radio_station = "99.9 FM Radio Free Chauncey"
	radio_enabled = true


# ==============================================================================
# JSON-Safe Serialization (`to_dict` / `from_dict`)
# ==============================================================================

static func _string_name_array_to_json(arr: Array[StringName]) -> Array:
	var out: Array = []
	for item: StringName in arr:
		out.append(String(item))
	return out


static func _json_to_string_name_array(val: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if val is Array:
		for item: Variant in val:
			var t: int = typeof(item)
			if t == TYPE_STRING or t == TYPE_STRING_NAME:
				var s: String = String(item)
				if not s.is_empty():
					var sn := StringName(s)
					if not out.has(sn):
						out.append(sn)
	return out


func to_dict() -> Dictionary:
	var ammo_json: Dictionary = {}
	for wid_variant: Variant in weapon_ammo.keys():
		var wid_str: String = String(wid_variant)
		var entry: Dictionary = weapon_ammo[wid_variant]
		ammo_json[wid_str] = {
			"mag": SchemasScript.safe_int(entry.get("mag", 0), 0),
			"reserve": SchemasScript.safe_int(entry.get("reserve", 0), 0),
		}

	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"hp": hp,
		"max_hp": max_hp,
		"armor": armor,
		"max_armor": max_armor,
		"cyber_ram": cyber_ram,
		"max_cyber_ram": max_cyber_ram,
		"cyber_ram_regen_per_sec": cyber_ram_regen_per_sec,
		"is_hack_mode_active": is_hack_mode_active,
		"heat_score": heat_score,
		"heat_stars": heat_stars,
		"panopticon_lock_progress": panopticon_lock_progress,
		"is_in_steam_tunnels": is_in_steam_tunnels,
		"is_in_cryo_fog": is_in_cryo_fog,
		"grit_tokens": grit_tokens,
		"grit_skill_points": grit_skill_points,
		"active_weapon_id": String(active_weapon_id),
		"unlocked_weapons": _string_name_array_to_json(unlocked_weapons),
		"weapon_ammo": ammo_json,
		"active_quickhack_id": String(active_quickhack_id),
		"unlocked_quickhacks": _string_name_array_to_json(unlocked_quickhacks),
		"active_grenade_id": String(active_grenade_id),
		"grenade_count": grenade_count,
		"max_grenade_count": max_grenade_count,
		"unlocked_vehicles": _string_name_array_to_json(unlocked_vehicles),
		"upgrades": upgrades.duplicate(true),
		"is_freeroam": is_freeroam,
		"current_mission_id": String(current_mission_id),
		"current_objective_index": current_objective_index,
		"completed_missions": _string_name_array_to_json(completed_missions),
		"mission_flags": mission_flags.duplicate(true),
		"collected_audio_logs": _string_name_array_to_json(collected_audio_logs),
		"ending_choice": String(ending_choice),
		"side_activity_records": side_activity_records.duplicate(true),
		"enemies_eliminated_total": enemies_eliminated_total,
		"graphics_preset": String(graphics_preset),
		"weather_state": String(weather_state),
		"rain_wetness": rain_wetness,
		"active_vehicle_id": String(active_vehicle_id),
		"is_in_vehicle": is_in_vehicle,
		"vehicle_third_person_camera": vehicle_third_person_camera,
		"player_position": SchemasScript.vec3_to_array(player_position),
		"player_rotation_y": player_rotation_y,
		"active_radio_station": active_radio_station,
		"radio_enabled": radio_enabled,
		"advisor_cues_seen": _string_name_array_to_json(advisor_cues_seen),
		"play_time_sec": play_time_sec,
	}


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return

	max_hp = maxf(1.0, SchemasScript.safe_float(data.get("max_hp", null), 100.0))
	hp = clampf(SchemasScript.safe_float(data.get("hp", null), max_hp), 0.0, max_hp)
	max_armor = maxf(0.0, SchemasScript.safe_float(data.get("max_armor", null), 100.0))
	armor = clampf(SchemasScript.safe_float(data.get("armor", null), 50.0), 0.0, max_armor)
	max_cyber_ram = maxf(1.0, SchemasScript.safe_float(data.get("max_cyber_ram", null), 8.0))
	cyber_ram = clampf(SchemasScript.safe_float(data.get("cyber_ram", null), max_cyber_ram), 0.0, max_cyber_ram)
	cyber_ram_regen_per_sec = maxf(0.0, SchemasScript.safe_float(data.get("cyber_ram_regen_per_sec", null), 0.85))
	is_hack_mode_active = SchemasScript.safe_bool(data.get("is_hack_mode_active", null), false)

	heat_score = clampf(SchemasScript.safe_float(data.get("heat_score", null), 0.0), 0.0, SchemasScript.HEAT_MAX_SCORE)
	heat_stars = SchemasScript.heat_score_to_stars(heat_score)
	panopticon_lock_progress = clampf(SchemasScript.safe_float(data.get("panopticon_lock_progress", null), 0.0), 0.0, 1.0)
	is_in_steam_tunnels = SchemasScript.safe_bool(data.get("is_in_steam_tunnels", null), false)
	is_in_cryo_fog = SchemasScript.safe_bool(data.get("is_in_cryo_fog", null), false)

	grit_tokens = maxi(0, SchemasScript.safe_int(data.get("grit_tokens", null), 0))
	grit_skill_points = maxi(0, SchemasScript.safe_int(data.get("grit_skill_points", null), 0))

	unlocked_weapons = _json_to_string_name_array(data.get("unlocked_weapons", [String(SchemasScript.WEAPON_COIL_NAILER)]))
	if unlocked_weapons.is_empty():
		unlocked_weapons.append(SchemasScript.WEAPON_COIL_NAILER)
	var loaded_weapon: StringName = SchemasScript.safe_string_name(data.get("active_weapon_id", null), unlocked_weapons[0])
	active_weapon_id = loaded_weapon if unlocked_weapons.has(loaded_weapon) else unlocked_weapons[0]

	_init_default_weapon_ammo()
	var raw_ammo: Variant = data.get("weapon_ammo", null)
	if raw_ammo is Dictionary:
		for key_variant: Variant in raw_ammo.keys():
			var wid: StringName = SchemasScript.safe_string_name(key_variant, &"")
			if wid == &"":
				continue
			var entry_variant: Variant = raw_ammo[key_variant]
			if entry_variant is Dictionary:
				var default_entry: Dictionary = weapon_ammo.get(wid, {"mag": 0, "reserve": 0})
				var default_mag: int = SchemasScript.safe_int(default_entry.get("mag", 0), 0)
				var default_res: int = SchemasScript.safe_int(default_entry.get("reserve", 0), 0)
				weapon_ammo[wid] = {
					"mag": maxi(0, SchemasScript.safe_int(entry_variant.get("mag", null), default_mag)),
					"reserve": maxi(0, SchemasScript.safe_int(entry_variant.get("reserve", null), default_res)),
				}

	unlocked_quickhacks = _json_to_string_name_array(data.get("unlocked_quickhacks", [String(SchemasScript.HACK_SHORT_CIRCUIT)]))
	if unlocked_quickhacks.is_empty():
		unlocked_quickhacks.append(SchemasScript.HACK_SHORT_CIRCUIT)
	var loaded_hack: StringName = SchemasScript.safe_string_name(data.get("active_quickhack_id", null), unlocked_quickhacks[0])
	active_quickhack_id = loaded_hack if unlocked_quickhacks.has(loaded_hack) else unlocked_quickhacks[0]

	var loaded_grenade: StringName = SchemasScript.safe_string_name(data.get("active_grenade_id", null), SchemasScript.GRENADE_EMP)
	active_grenade_id = loaded_grenade if SchemasScript.ALL_GRENADE_IDS.has(loaded_grenade) else SchemasScript.GRENADE_EMP
	max_grenade_count = maxi(1, SchemasScript.safe_int(data.get("max_grenade_count", null), 4))
	grenade_count = clampi(SchemasScript.safe_int(data.get("grenade_count", null), 4), 0, max_grenade_count)

	unlocked_vehicles = _json_to_string_name_array(data.get("unlocked_vehicles", [String(SchemasScript.VEH_SPIN_SCOOTER)]))
	var raw_upgrades: Variant = data.get("upgrades", null)
	upgrades = raw_upgrades.duplicate(true) if raw_upgrades is Dictionary else {}

	is_freeroam = SchemasScript.safe_bool(data.get("is_freeroam", null), false)
	current_mission_id = SchemasScript.safe_string_name(data.get("current_mission_id", null), &"", true)
	current_objective_index = maxi(0, SchemasScript.safe_int(data.get("current_objective_index", null), 0))
	completed_missions = _json_to_string_name_array(data.get("completed_missions", []))
	var raw_flags: Variant = data.get("mission_flags", null)
	mission_flags = raw_flags.duplicate(true) if raw_flags is Dictionary else {}
	collected_audio_logs = _json_to_string_name_array(data.get("collected_audio_logs", []))
	ending_choice = SchemasScript.safe_string_name(data.get("ending_choice", null), &"", true)
	var raw_records: Variant = data.get("side_activity_records", null)
	side_activity_records = raw_records.duplicate(true) if raw_records is Dictionary else {}
	enemies_eliminated_total = maxi(0, SchemasScript.safe_int(data.get("enemies_eliminated_total", null), 0))

	var loaded_preset: StringName = SchemasScript.safe_string_name(data.get("graphics_preset", null), SchemasScript.PRESET_RTX_ULTRA)
	graphics_preset = loaded_preset if SchemasScript.ALL_GRAPHICS_PRESETS.has(loaded_preset) else SchemasScript.PRESET_RTX_ULTRA
	var loaded_weather: StringName = SchemasScript.safe_string_name(data.get("weather_state", null), SchemasScript.WEATHER_LIGHT_RAIN)
	weather_state = loaded_weather if loaded_weather != &"" else SchemasScript.WEATHER_LIGHT_RAIN
	rain_wetness = clampf(SchemasScript.safe_float(data.get("rain_wetness", null), 0.65), 0.0, 1.0)

	var raw_in_vehicle: bool = SchemasScript.safe_bool(data.get("is_in_vehicle", null), false)
	var raw_vehicle_id: StringName = SchemasScript.safe_string_name(data.get("active_vehicle_id", null), &"", true)
	is_in_vehicle = raw_in_vehicle and raw_vehicle_id != &""
	active_vehicle_id = raw_vehicle_id if is_in_vehicle else &""
	vehicle_third_person_camera = SchemasScript.safe_bool(data.get("vehicle_third_person_camera", null), false)
	player_position = SchemasScript.array_to_vec3(data.get("player_position", null), SchemasScript.POS_BHEE_SPAWN)
	player_rotation_y = SchemasScript.safe_float(data.get("player_rotation_y", null), 0.0)
	active_radio_station = SchemasScript.safe_str(data.get("active_radio_station", null), "")
	radio_enabled = SchemasScript.safe_bool(data.get("radio_enabled", null), false)
	advisor_cues_seen = _json_to_string_name_array(data.get("advisor_cues_seen", []))
	play_time_sec = maxf(0.0, SchemasScript.safe_float(data.get("play_time_sec", null), 0.0))
