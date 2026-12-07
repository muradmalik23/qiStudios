extends Node
## GameState (autoload) — BOILER DOWN slim RunState + compatibility shims.
## docs/pve/ARCHITECTURE.md §2/§4. Owner: Foundation.
##
## What lives here:
##   1. RunState (shared, host-authoritative, mirrored on clients by Match/Net):
##      mode, difficulty, seed, match_state, sector progress mirror, threat, kill counter.
##   2. LEGACY LOCAL-PLAYER MIRROR: vitals / cyber-RAM / arsenal / vehicle / heat fields that
##      the pre-LAN code (WeaponRig, CyberDeckAbility, VehicleController, HUDController, enemies)
##      still reads. Per-player truth lives on the player node (§4); Combat mirrors the LOCAL
##      player's hp/shield into `hp`/`armor`. These fields are NOT replicated and will shrink as
##      owning teams migrate to per-player state.
##   3. CAMPAIGN SHIMS: get-only neutral values / no-op methods for removed story fields that
##      not-yet-retired UI (TitleScreen/HUDController/MenusOverlay/PanopticonEye) still touches.
##      They store nothing and are not saved. Delete once no caller remains.
## IMPORTANT: Must NOT declare `class_name` (collides with the GameState autoload).

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")

const SAVE_SCHEMA_VERSION: int = 2

# ==============================================================================
# 1. RunState
# ==============================================================================
const MODES: Array[StringName] = [&"short", &"full", &"dead"]
const DIFFICULTIES: Array[StringName] = [&"easy", &"normal", &"hard", &"finals_week"]

var mode: StringName = &"short"
var difficulty: StringName = &"normal"
var run_seed: int = 0  # (named run_seed: 'seed' shadows the built-in seed())
## lobby|intro|sector|boss|extract|results|failed (mirrors EventBus.match_state_changed)
var match_state: StringName = &"lobby"
## sector_id -> {"state": StringName, "progress": float} (mirrors EventBus.sector_state_changed)
var sectors: Dictionary = {}
var current_sector_id: StringName = &""
## 0..1 squad threat level (WaveDirector / Match drive it).
var threat: float = 0.0
var enemies_eliminated_total: int = 0
var play_time_sec: float = 0.0

# ==============================================================================
# 2. Legacy local-player mirror (read by pre-LAN systems; see header)
# ==============================================================================
var _hp: float = 100.0
var _armor: float = 50.0
var hp: float:
	get:
		var p: Node = get_local_player()
		if p != null and p.has_method("is_local") and "hp" in p:
			return float(p.get("hp"))
		return _hp
	set(value):
		_hp = value
var armor: float:
	get:
		var p: Node = get_local_player()
		if p != null and p.has_method("is_local") and "shield" in p:
			return float(p.get("shield"))
		return _armor
	set(value):
		_armor = value
var max_hp: float = 100.0
var max_armor: float = 100.0
var cyber_ram: float = 8.0
var max_cyber_ram: float = 8.0
var cyber_ram_regen_per_sec: float = 0.85
var is_hack_mode_active: bool = false

var heat_score: float = 0.0
var heat_stars: int = 0
var panopticon_lock_progress: float = 0.0
var is_in_steam_tunnels: bool = false
var is_in_cryo_fog: bool = false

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

var graphics_preset: StringName = SchemasScript.PRESET_RTX_ULTRA
var weather_state: StringName = SchemasScript.WEATHER_LIGHT_RAIN
var rain_wetness: float = 0.65
var active_vehicle_id: StringName = &""
var is_in_vehicle: bool = false
var vehicle_third_person_camera: bool = false
var player_position: Vector3 = SchemasScript.POS_HELLO_WALK_START
var player_rotation_y: float = 0.0
var active_radio_station: String = ""
var radio_enabled: bool = false

var weapon_overcharge_timer: float = 0.0
var weapon_overcharge_multiplier: float = 1.25
var cyber_ram_regen_boost_timer: float = 0.0
var cyber_ram_regen_boost_multiplier: float = 1.50

var custom_waypoint_active: bool = false
var custom_waypoint_pos: Vector3 = Vector3.ZERO
var custom_waypoint_label: String = ""

## Used by CutsceneDirector (intro watched-once tracking). Runtime only.
var cutscenes_watched: Dictionary = {}

# ==============================================================================
# 3. Campaign shims (store nothing; see header)
# ==============================================================================
var game_mode: StringName:
	get:
		return &"open_world"
	set(_v):
		pass
var is_freeroam: bool:
	get:
		return true
	set(_v):
		pass
var pending_campaign_intro: bool:
	get:
		return false
	set(_v):
		pass
var current_mission_id: StringName:
	get:
		return &""
	set(_v):
		pass
var current_objective_index: int:
	get:
		return 0
	set(_v):
		pass
var ending_choice: StringName:
	get:
		return &""
	set(_v):
		pass
var campaign_level_index: int:
	get:
		return 1
	set(_v):
		pass
var collected_audio_logs: Array[StringName]:
	get:
		return _empty_sn()
	set(_v):
		pass
var completed_missions: Array[StringName]:
	get:
		return _empty_sn()
	set(_v):
		pass
var mission_flags: Dictionary:
	get:
		return {}
	set(_v):
		pass
var side_activity_records: Dictionary:
	get:
		return {}
	set(_v):
		pass

var _damage_shim_depth: int = 0


func _empty_sn() -> Array[StringName]:
	return []


func _ready() -> void:
	reset_for_run()
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null:
		if bus.has_signal("sector_state_changed"):
			bus.connect("sector_state_changed", _on_sector_state_changed)
		if bus.has_signal("match_state_changed"):
			bus.connect("match_state_changed", _on_match_state_changed)
		if bus.has_signal("enemy_killed"):
			bus.connect("enemy_killed", _on_enemy_killed)


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if match_state != &"lobby":
		play_time_sec += delta
	if weapon_overcharge_timer > 0.0:
		weapon_overcharge_timer = maxf(0.0, weapon_overcharge_timer - delta)
	if cyber_ram_regen_boost_timer > 0.0:
		cyber_ram_regen_boost_timer = maxf(0.0, cyber_ram_regen_boost_timer - delta)


func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


# ==============================================================================
# RunState API
# ==============================================================================

func configure_run(new_mode: StringName, new_difficulty: StringName = &"normal", new_seed: int = 0) -> void:
	mode = new_mode if MODES.has(new_mode) else &"short"
	difficulty = new_difficulty if DIFFICULTIES.has(new_difficulty) else &"normal"
	run_seed = new_seed


func set_threat(value: float) -> void:
	if is_finite(value):
		threat = clampf(value, 0.0, 1.0)


func get_sector_state(sector_id: StringName) -> StringName:
	var e: Variant = sectors.get(sector_id, null)
	if e is Dictionary:
		return StringName((e as Dictionary).get("state", &"locked"))
	return &"locked"


func get_liberated_sector_count() -> int:
	var n: int = 0
	for k: Variant in sectors.keys():
		var e: Variant = sectors[k]
		if e is Dictionary and StringName((e as Dictionary).get("state", &"")) == &"liberated":
			n += 1
	return n


func run_state_to_dict() -> Dictionary:
	return {
		"mode": String(mode),
		"difficulty": String(difficulty),
		"seed": run_seed,
		"match_state": String(match_state),
		"sectors": sectors.duplicate(true),
		"current_sector_id": String(current_sector_id),
		"threat": threat,
		"enemies_eliminated_total": enemies_eliminated_total,
		"play_time_sec": play_time_sec,
	}


func apply_run_state(data: Dictionary) -> void:
	mode = StringName(str(data.get("mode", mode)))
	difficulty = StringName(str(data.get("difficulty", difficulty)))
	run_seed = SchemasScript.safe_int(data.get("seed", run_seed), run_seed)
	match_state = StringName(str(data.get("match_state", match_state)))
	var s: Variant = data.get("sectors", null)
	if s is Dictionary:
		sectors = (s as Dictionary).duplicate(true)
	current_sector_id = StringName(str(data.get("current_sector_id", current_sector_id)))
	threat = clampf(SchemasScript.safe_float(data.get("threat", threat), threat), 0.0, 1.0)
	enemies_eliminated_total = maxi(0, SchemasScript.safe_int(data.get("enemies_eliminated_total", enemies_eliminated_total), 0))
	play_time_sec = maxf(0.0, SchemasScript.safe_float(data.get("play_time_sec", play_time_sec), 0.0))


func _on_sector_state_changed(sector_id: StringName, state: StringName, progress: float) -> void:
	sectors[sector_id] = {"state": state, "progress": progress}
	if state == &"contested":
		current_sector_id = sector_id


func _on_match_state_changed(state: StringName) -> void:
	match_state = state


func _on_enemy_killed(_t: StringName, _k: int, _p: Vector3, _b: int, _w: bool) -> void:
	enemies_eliminated_total += 1


# ==============================================================================
# Local player lookup (§4: per-player state lives on the player node)
# ==============================================================================

## First node in group "player" that is controlled by this peer (is_local()), or whose name is
## this peer's id, or the only player. null if no player exists.
func get_local_player() -> Node:
	if not is_inside_tree():
		return null
	var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
	if players.is_empty():
		return null
	var my_id: int = 1
	if multiplayer != null and multiplayer.has_multiplayer_peer():
		my_id = multiplayer.get_unique_id()
	for p: Node in players:
		if p.has_method("is_local") and bool(p.call("is_local")):
			return p
	for p: Node in players:
		if not p.has_method("is_local") and String(p.name).to_int() == my_id:
			return p
	return null


func get_players() -> Array[Node]:
	if not is_inside_tree():
		return []
	return get_tree().get_nodes_in_group(&"player")


# ==============================================================================
# Vitals shims
# ==============================================================================

func set_health(new_hp: float, new_armor: float = -1.0) -> void:
	if not is_finite(new_hp):
		return
	_hp = clampf(new_hp, 0.0, max_hp)
	if is_finite(new_armor) and new_armor >= 0.0:
		_armor = clampf(new_armor, 0.0, max_armor)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.player_health_changed.emit(_hp, max_hp, _armor)


## SHIM (§4): legacy callers damage "the player". Forwards to the local player's
## apply_damage when the player implements the new per-player API (has is_local()).
## Otherwise (legacy PlayerController, or no player) uses the old local clamp math.
## Re-entrancy guarded so a player calling back here can never recurse.
func apply_player_damage(amount: float, world_source: Vector3 = Vector3.ZERO, is_emp: bool = false) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	var safe_source: Vector3 = world_source if world_source.is_finite() else Vector3.ZERO
	if _damage_shim_depth == 0:
		var p: Node = get_local_player()
		if p != null and p.has_method("is_local") and p.has_method("apply_damage"):
			_damage_shim_depth += 1
			p.call("apply_damage", amount, &"emp" if is_emp else &"kinetic", null, safe_source)
			_damage_shim_depth -= 1
			return
	if not is_finite(_hp):
		_hp = 0.0
	if not is_finite(_armor):
		_armor = 0.0
	var remaining: float = amount
	if _armor > 0.0:
		var absorbed: float = minf(_armor, remaining)
		_armor = clampf(_armor - absorbed, 0.0, max_armor)
		remaining -= absorbed
	if remaining > 0.0:
		_hp = clampf(_hp - remaining, 0.0, max_hp)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.player_damaged.emit(amount, safe_source, is_emp)
		bus.player_health_changed.emit(_hp, max_hp, _armor)


## SHIM: forwards to local player heal()/add_shield() when available.
func heal_player(hp_amount: float, armor_amount: float = 0.0) -> void:
	var apply_hp: bool = is_finite(hp_amount) and hp_amount > 0.0
	var apply_armor: bool = is_finite(armor_amount) and armor_amount > 0.0
	if not apply_hp and not apply_armor:
		return
	var p: Node = get_local_player()
	if p != null and p.has_method("is_local") and p.has_method("heal"):
		if apply_hp:
			p.call("heal", hp_amount)
		if apply_armor and p.has_method("add_shield"):
			p.call("add_shield", armor_amount)
		return
	if apply_hp:
		_hp = clampf(_hp + hp_amount, 0.0, max_hp)
	if apply_armor:
		_armor = clampf(_armor + armor_amount, 0.0, max_armor)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.player_health_changed.emit(_hp, max_hp, _armor)


# ==============================================================================
# Cyber-RAM (legacy local mirror)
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
	if not is_finite(cyber_ram):
		cyber_ram = 0.0
	if cyber_ram + 1e-5 < cost:
		return false
	set_cyber_ram(cyber_ram - cost)
	return true


func restore_cyber_ram(delta_ram: float) -> void:
	if not is_finite(delta_ram) or delta_ram <= 0.0:
		return
	if not is_finite(cyber_ram):
		cyber_ram = 0.0
	set_cyber_ram(cyber_ram + delta_ram)


# ==============================================================================
# Heat (legacy; Match may map threat <-> heat)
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
	if not is_finite(heat_score):
		heat_score = 0.0
	set_heat_score(heat_score + delta)


# ==============================================================================
# Economy (legacy grit tokens; Boiler Bucks are per-player on the player node)
# ==============================================================================

func add_grit_tokens(delta: int) -> int:
	if delta == 0:
		return grit_tokens
	var prev: int = grit_tokens
	grit_tokens = maxi(0, grit_tokens + delta)
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.grit_tokens_changed.emit(grit_tokens, grit_tokens - prev)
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
# Weapons, quickhacks, grenades (legacy local mirror)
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
	weapon_ammo[weapon_id] = {"mag": maxi(0, mag), "reserve": maxi(0, reserve)}


func unlock_quickhack(hack_id: StringName) -> void:
	if hack_id != &"" and not unlocked_quickhacks.has(hack_id):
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
# Vehicles & camera (legacy local mirror)
# ==============================================================================

func unlock_vehicle(vehicle_id: StringName) -> void:
	if vehicle_id != &"" and not unlocked_vehicles.has(vehicle_id):
		unlocked_vehicles.append(vehicle_id)


func has_vehicle(vehicle_id: StringName) -> bool:
	return unlocked_vehicles.has(vehicle_id)


func set_vehicle_state(in_vehicle: bool, vehicle_id: StringName = &"") -> void:
	is_in_vehicle = in_vehicle
	active_vehicle_id = vehicle_id if in_vehicle else &""
	if in_vehicle:
		set_vehicle_third_person(false)


func set_vehicle_third_person(enabled: bool) -> void:
	vehicle_third_person_camera = enabled
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.vehicle_camera_mode_changed.emit(vehicle_third_person_camera)


# ==============================================================================
# Environment / graphics
# ==============================================================================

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
# Runtime buffs, waypoint, cutscenes
# ==============================================================================

func activate_weapon_overcharge(duration_sec: float = 60.0, multiplier: float = 1.25) -> void:
	if is_finite(duration_sec) and duration_sec > 0.0:
		weapon_overcharge_timer = maxf(weapon_overcharge_timer, duration_sec)
	if is_finite(multiplier) and multiplier >= 1.0:
		weapon_overcharge_multiplier = clampf(multiplier, 1.0, 2.0)


func get_weapon_damage_multiplier() -> float:
	if weapon_overcharge_timer > 0.0 and weapon_overcharge_multiplier > 1.0:
		return weapon_overcharge_multiplier
	return 1.0


func activate_cyber_ram_regen_boost(duration_sec: float = 60.0, multiplier: float = 1.50) -> void:
	if is_finite(duration_sec) and duration_sec > 0.0:
		cyber_ram_regen_boost_timer = maxf(cyber_ram_regen_boost_timer, duration_sec)
	if is_finite(multiplier) and multiplier >= 1.0:
		cyber_ram_regen_boost_multiplier = clampf(multiplier, 1.0, 3.0)


func get_cyber_ram_regen_multiplier() -> float:
	if cyber_ram_regen_boost_timer > 0.0 and cyber_ram_regen_boost_multiplier > 1.0:
		return cyber_ram_regen_boost_multiplier
	return 1.0


func clear_runtime_buffs() -> void:
	weapon_overcharge_timer = 0.0
	weapon_overcharge_multiplier = 1.25
	cyber_ram_regen_boost_timer = 0.0
	cyber_ram_regen_boost_multiplier = 1.50


func set_custom_waypoint(pos: Vector3, label: String) -> void:
	if not pos.is_finite():
		return
	custom_waypoint_active = true
	custom_waypoint_pos = pos
	custom_waypoint_label = label
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.custom_waypoint_changed.emit(true, custom_waypoint_pos, custom_waypoint_label)


func clear_custom_waypoint(emit_signal: bool = true) -> void:
	custom_waypoint_active = false
	custom_waypoint_pos = Vector3.ZERO
	custom_waypoint_label = ""
	if emit_signal:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.custom_waypoint_changed.emit(false, Vector3.ZERO, "")


func mark_cutscene_watched(cutscene_id: StringName) -> void:
	if cutscene_id != &"":
		cutscenes_watched[cutscene_id] = true


func has_watched_cutscene(cutscene_id: StringName) -> bool:
	return cutscene_id != &"" and bool(cutscenes_watched.get(cutscene_id, false))


# ==============================================================================
# Campaign shims (no-ops; story removed)
# ==============================================================================

func is_campaign_mode() -> bool:
	return false


func set_campaign_level(_level_idx: int, _checkpoint_id: StringName = &"") -> void:
	pass


func get_mission_flag(_key: String, default_val: Variant = false) -> Variant:
	return default_val


func set_mission_flag(_key: String, _val: Variant) -> void:
	pass


func is_mission_completed(_mission_id: StringName) -> bool:
	return false


func mark_mission_completed(_mission_id: StringName) -> void:
	pass


func collect_audio_log(_log_id: StringName) -> bool:
	return false


func has_audio_log(_log_id: StringName) -> bool:
	return false


func set_ending_choice(_ending_id: StringName) -> void:
	pass


func get_minigame_record(_minigame_id: StringName) -> Dictionary:
	return {}


func get_stunt_jump_summary() -> Dictionary:
	return {}


func record_npc_interaction(_npc_id: StringName) -> int:
	return 0


func get_npc_interaction_count(_npc_id: StringName) -> int:
	return 0


func reset_for_campaign() -> void:
	reset_for_run()


func reset_for_freeroam() -> void:
	reset_for_run()


# ==============================================================================
# Resets
# ==============================================================================

func _init_default_weapon_ammo() -> void:
	weapon_ammo.clear()
	var specs: Dictionary = SchemasScript.get_default_weapon_specs()
	for wid_variant: Variant in specs.keys():
		var wid: StringName = wid_variant
		var spec: SchemasScript.WeaponSpec = specs[wid]
		weapon_ammo[wid] = {"mag": spec.mag_size, "reserve": spec.max_reserve}


## Fresh run. Keeps mode/difficulty/seed and graphics preset (call configure_run to change them).
func reset_for_run() -> void:
	match_state = &"lobby"
	sectors.clear()
	current_sector_id = &""
	threat = 0.0
	enemies_eliminated_total = 0
	play_time_sec = 0.0

	_hp = 100.0
	max_hp = 100.0
	_armor = 50.0
	max_armor = 100.0
	max_cyber_ram = 12.0
	cyber_ram = 12.0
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
	for wid: StringName in SchemasScript.ALL_WEAPON_IDS:
		unlocked_weapons.append(wid)
	active_weapon_id = SchemasScript.WEAPON_COIL_NAILER
	_init_default_weapon_ammo()
	unlocked_quickhacks.clear()
	for hid: StringName in SchemasScript.ALL_QUICKHACK_IDS:
		unlocked_quickhacks.append(hid)
	active_quickhack_id = SchemasScript.HACK_SHORT_CIRCUIT
	active_grenade_id = SchemasScript.GRENADE_EMP
	grenade_count = 4
	max_grenade_count = 4
	unlocked_vehicles.clear()
	for vid: StringName in SchemasScript.ALL_VEHICLE_IDS:
		unlocked_vehicles.append(vid)
	upgrades = {
		"snowplow_ram": false,
		"ln2_nitrous": false,
		"faraday_plating": false,
		"ram_capacitor_tier": 0,
		"weapon_overclock_tier": 0,
	}

	weather_state = SchemasScript.WEATHER_LIGHT_RAIN
	rain_wetness = 0.65
	active_vehicle_id = &""
	is_in_vehicle = false
	vehicle_third_person_camera = false
	player_position = SchemasScript.POS_HELLO_WALK_START
	player_rotation_y = 0.0
	active_radio_station = ""
	radio_enabled = false
	cutscenes_watched.clear()
	clear_runtime_buffs()
	clear_custom_waypoint(custom_waypoint_active)


# ==============================================================================
# Serialization (run snapshot only; the persistent profile lives in SaveManager)
# ==============================================================================

func to_dict() -> Dictionary:
	var d: Dictionary = run_state_to_dict()
	d["schema_version"] = SAVE_SCHEMA_VERSION
	d["graphics_preset"] = String(graphics_preset)
	return d


func from_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	apply_run_state(data)
	var loaded_preset: StringName = SchemasScript.safe_string_name(data.get("graphics_preset", null), graphics_preset)
	if SchemasScript.ALL_GRAPHICS_PRESETS.has(loaded_preset):
		graphics_preset = loaded_preset
