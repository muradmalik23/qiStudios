extends Node
## Canonical Runtime Game State Singleton (Autoload #2).
## Holds player vitals, Cyber-RAM, Heat, Grit Tokens, unlocks, ammo, missions,
## audio logs, endings, Free-Roam flags, and full JSON save/load serialization.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] GameState).

const SchemasScript = preload("res://core/Schemas.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")

const SAVE_SCHEMA_VERSION: int = 1
const CANONICAL_STUNT_JUMP_IDS: Dictionary = {
	"stunt_01_mitch_daniels": true,
	"stunt_02_stadium_east": true,
	"stunt_03_eng_north_quad": true,
	"stunt_04_memorial_south": true,
	"stunt_05_west_campus": true,
	"stunt_06_knoy_east_run": true,
}
const CANONICAL_CAMPAIGN_LEVEL_IDS: Dictionary = {
	"L01": true,
	"L02": true,
	"L03": true,
	"L04": true,
	"L05": true,
	"L06": true,
	"L07": true,
	"L08": true,
	"L09": true,
	"L10": true,
	"L11": true,
	"L12": true,
}
const _MEDAL_RANKS: Dictionary = {
	"none": 0,
	"bronze": 1,
	"silver": 2,
	"gold": 3,
}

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
var _syncing_game_mode: bool = false
var is_freeroam: bool = false:
	set(value):
		is_freeroam = value
		if not _syncing_game_mode:
			_syncing_game_mode = true
			game_mode = &"open_world" if value else &"campaign"
			_syncing_game_mode = false
var game_mode: StringName = &"campaign":
	set(value):
		var norm_mode: StringName = &"open_world" if String(value).strip_edges().to_lower() == "open_world" else &"campaign"
		game_mode = norm_mode
		if not _syncing_game_mode:
			_syncing_game_mode = true
			is_freeroam = (norm_mode == &"open_world")
			_syncing_game_mode = false
var campaign_level_index: int = 1
var unlocked_level_index: int = 1
var campaign_checkpoint_id: StringName = &""
var campaign_level_records: Dictionary = {}  # "L01" -> {"cleared": bool, "best_time_sec": float, "clears": int}
var campaign_all_unlocked_override: bool = false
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

# ==============================================================================
# Runtime-Only Temporary Buffs & Custom GPS Waypoint (NOT persisted in to_dict)
# ==============================================================================
var weapon_overcharge_timer: float = 0.0
var weapon_overcharge_multiplier: float = 1.25
var cyber_ram_regen_boost_timer: float = 0.0
var cyber_ram_regen_boost_multiplier: float = 1.50

var custom_waypoint_active: bool = false
var custom_waypoint_pos: Vector3 = Vector3.ZERO
var custom_waypoint_label: String = ""

var pending_campaign_intro: bool = false
var cutscenes_watched: Dictionary = {}


func _ready() -> void:
	if unlocked_weapons.is_empty():
		reset_for_campaign()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if weapon_overcharge_timer > 0.0:
		weapon_overcharge_timer = maxf(0.0, weapon_overcharge_timer - delta)
	if cyber_ram_regen_boost_timer > 0.0:
		cyber_ram_regen_boost_timer = maxf(0.0, cyber_ram_regen_boost_timer - delta)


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
	if not is_finite(hp):
		hp = 0.0
	if not is_finite(armor):
		armor = 0.0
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
	if not is_finite(hp):
		hp = 0.0
	if not is_finite(armor):
		armor = 0.0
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
	if not is_finite(heat_score):
		heat_score = 0.0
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
# 12-Chapter Linear Campaign Progression & Records
# ==============================================================================

func is_campaign_mode() -> bool:
	return not is_freeroam and game_mode == &"campaign"


func set_campaign_level(level_idx: int, checkpoint_id: StringName = &"") -> void:
	var clamped: int = clampi(level_idx, 1, 12)
	is_freeroam = false
	game_mode = &"campaign"
	campaign_level_index = clamped
	campaign_checkpoint_id = sanitize_campaign_checkpoint_id(checkpoint_id)
	current_mission_id = &""
	current_objective_index = 0


func unlock_campaign_level(level_idx: int) -> void:
	unlocked_level_index = clampi(maxi(unlocked_level_index, level_idx), 1, 12)


func unlock_all_campaign_levels(persist: bool = true) -> void:
	unlocked_level_index = 12
	campaign_all_unlocked_override = true
	if persist and is_inside_tree():
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method(&"save_campaign_progress"):
			sm.call(&"save_campaign_progress")


func is_campaign_level_unlocked(level_idx: int) -> bool:
	return campaign_all_unlocked_override or clampi(level_idx, 1, 12) <= unlocked_level_index


func record_campaign_level_clear(level_id: StringName, level_idx: int, clear_time_sec: float) -> Dictionary:
	var clamped_idx: int = clampi(level_idx, 1, 12)
	var clean_key: String = String(level_id).strip_edges().to_upper()
	if clean_key.is_empty() or not CANONICAL_CAMPAIGN_LEVEL_IDS.has(clean_key):
		clean_key = "L%02d" % clamped_idx
	var safe_time: float = maxf(0.0, clear_time_sec) if is_finite(clear_time_sec) else 0.0

	var prev_clears: int = 0
	var prev_best: float = 0.0
	var existing_var: Variant = campaign_level_records.get(clean_key, null)
	if existing_var is Dictionary:
		var existing: Dictionary = existing_var as Dictionary
		prev_clears = maxi(0, SchemasScript.safe_int(existing.get("clears", 0), 0))
		prev_best = maxf(0.0, SchemasScript.safe_float(existing.get("best_time_sec", 0.0), 0.0))

	var clears: int = maxi(0, prev_clears) + 1
	var best_time: float = prev_best
	if prev_best <= 0.0:
		best_time = safe_time
	elif safe_time > 0.0:
		best_time = minf(prev_best, safe_time)

	var rec: Dictionary = {
		"cleared": true,
		"best_time_sec": best_time,
		"clears": clears,
	}
	campaign_level_records[clean_key] = rec
	unlocked_level_index = clampi(maxi(unlocked_level_index, mini(12, clamped_idx + 1)), 1, 12)

	if is_inside_tree():
		var sm: Node = get_node_or_null("/root/SaveManager")
		if sm != null and sm.has_method(&"save_campaign_progress"):
			sm.call(&"save_campaign_progress")

	return rec.duplicate(true)


func get_campaign_level_record(level_id: StringName) -> Dictionary:
	var clean_key: String = String(level_id).strip_edges().to_upper()
	if CANONICAL_CAMPAIGN_LEVEL_IDS.has(clean_key) and campaign_level_records.has(clean_key):
		var raw: Variant = campaign_level_records[clean_key]
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			return {
				"cleared": SchemasScript.safe_bool(d.get("cleared", false), false),
				"best_time_sec": maxf(0.0, SchemasScript.safe_float(d.get("best_time_sec", 0.0), 0.0)),
				"clears": maxi(0, SchemasScript.safe_int(d.get("clears", 0), 0)),
			}
	return {
		"cleared": false,
		"best_time_sec": 0.0,
		"clears": 0,
	}


static func sanitize_campaign_checkpoint_id(raw: Variant) -> StringName:
	var t: int = typeof(raw)
	if t != TYPE_STRING and t != TYPE_STRING_NAME:
		return &""
	var s: String = String(raw).strip_edges()
	if s.is_empty():
		return &""
	var cleaned: String = ""
	for i: int in range(s.length()):
		if cleaned.length() >= 64:
			break
		var code: int = s.unicode_at(i)
		if code >= 32 and code != 127:
			cleaned += char(code)
	cleaned = cleaned.strip_edges()
	return StringName(cleaned) if not cleaned.is_empty() else &""


static func sanitize_campaign_level_records(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw as Dictionary
	for k_var: Variant in src.keys():
		var kt: int = typeof(k_var)
		if kt != TYPE_STRING and kt != TYPE_STRING_NAME:
			continue
		var clean_key: String = String(k_var).strip_edges().to_upper()
		if not CANONICAL_CAMPAIGN_LEVEL_IDS.has(clean_key):
			continue
		if out.size() >= 12 and not out.has(clean_key):
			break
		var entry_var: Variant = src[k_var]
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var cleared_val: bool = SchemasScript.safe_bool(entry.get("cleared", false), false)
		var best_time_val: float = maxf(0.0, SchemasScript.safe_float(entry.get("best_time_sec", 0.0), 0.0))
		var clears_val: int = maxi(0, SchemasScript.safe_int(entry.get("clears", 0), 0))
		out[clean_key] = {
			"cleared": cleared_val,
			"best_time_sec": best_time_val,
			"clears": clears_val,
		}
	return out


# ==============================================================================
# Minigames, Stunt Jumps & NPC Interactions (Persisted in side_activity_records)
# ==============================================================================

static func _normalize_medal(medal: String) -> String:
	var lowered: String = medal.strip_edges().to_lower()
	if _MEDAL_RANKS.has(lowered):
		return lowered
	return "none"


static func _medal_rank(medal: String) -> int:
	return int(_MEDAL_RANKS.get(_normalize_medal(medal), 0))


func record_minigame_result(
	minigame_id: StringName,
	score: int,
	medal: String,
	won: bool,
	streak: int = 0,
	extra: Dictionary = {}
) -> Dictionary:
	var id_str: String = String(minigame_id).strip_edges()
	if id_str.is_empty():
		return get_minigame_record(minigame_id)

	var key: String = "minigame_" + id_str
	var rec: Dictionary = get_minigame_record(minigame_id)
	var safe_score: int = maxi(0, score)
	var safe_streak: int = maxi(0, streak)
	var norm_medal: String = _normalize_medal(medal)
	var prev_medal: String = _normalize_medal(str(rec.get("best_medal", "none")))

	rec["best_score"] = maxi(SchemasScript.safe_int(rec.get("best_score", 0), 0), safe_score)
	rec["best_medal"] = norm_medal if _medal_rank(norm_medal) > _medal_rank(prev_medal) else prev_medal
	rec["plays"] = maxi(0, SchemasScript.safe_int(rec.get("plays", 0), 0)) + 1
	rec["wins"] = maxi(0, SchemasScript.safe_int(rec.get("wins", 0), 0)) + (1 if won else 0)
	rec["best_streak"] = maxi(SchemasScript.safe_int(rec.get("best_streak", 0), 0), safe_streak)

	for ek_var: Variant in extra.keys():
		var ek_t: int = typeof(ek_var)
		if ek_t != TYPE_STRING and ek_t != TYPE_STRING_NAME:
			continue
		var ek: String = String(ek_var).strip_edges()
		if (
			ek.is_empty()
			or ek == "best_score"
			or ek == "best_medal"
			or ek == "plays"
			or ek == "wins"
			or ek == "best_streak"
		):
			continue
		var ev: Variant = extra[ek_var]
		var ev_t: int = typeof(ev)
		if ev_t == TYPE_INT:
			var iv: int = int(ev)
			if ek.begins_with("total_"):
				rec[ek] = maxi(0, SchemasScript.safe_int(rec.get(ek, 0), 0)) + maxi(0, iv)
			elif ek.begins_with("best_"):
				rec[ek] = maxi(SchemasScript.safe_int(rec.get(ek, 0), 0), maxi(0, iv))
			else:
				rec[ek] = iv
		elif ev_t == TYPE_FLOAT:
			var fv: float = float(ev)
			if is_finite(fv):
				if ek.begins_with("total_"):
					rec[ek] = maxf(0.0, SchemasScript.safe_float(rec.get(ek, 0.0), 0.0)) + maxf(0.0, fv)
				elif ek.begins_with("best_"):
					rec[ek] = maxf(SchemasScript.safe_float(rec.get(ek, 0.0), 0.0), fv)
				else:
					rec[ek] = fv
		elif ev_t == TYPE_BOOL:
			rec[ek] = bool(ev)
		elif ev_t == TYPE_STRING or ev_t == TYPE_STRING_NAME:
			rec[ek] = String(ev)

	side_activity_records[key] = rec
	return rec.duplicate(true)


func get_minigame_record(minigame_id: StringName) -> Dictionary:
	var out: Dictionary = {
		"best_score": 0,
		"best_medal": "none",
		"plays": 0,
		"wins": 0,
		"best_streak": 0,
	}
	var id_str: String = String(minigame_id).strip_edges()
	if id_str.is_empty():
		return out
	var key: String = "minigame_" + id_str
	var raw: Variant = side_activity_records.get(key, null)
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		out["best_score"] = maxi(0, SchemasScript.safe_int(d.get("best_score", 0), 0))
		out["best_medal"] = _normalize_medal(SchemasScript.safe_str(d.get("best_medal", "none"), "none"))
		out["plays"] = maxi(0, SchemasScript.safe_int(d.get("plays", 0), 0))
		out["wins"] = maxi(0, SchemasScript.safe_int(d.get("wins", 0), 0))
		out["best_streak"] = maxi(0, SchemasScript.safe_int(d.get("best_streak", 0), 0))
		for k_var: Variant in d.keys():
			var kt: int = typeof(k_var)
			if kt != TYPE_STRING and kt != TYPE_STRING_NAME:
				continue
			var ks: String = String(k_var)
			if out.has(ks) or ks.is_empty():
				continue
			var val: Variant = d[k_var]
			var vt: int = typeof(val)
			if vt == TYPE_INT:
				out[ks] = int(val)
			elif vt == TYPE_FLOAT:
				var fv: float = float(val)
				if is_finite(fv):
					out[ks] = int(fv) if (ks.begins_with("total_") and is_equal_approx(fv, roundf(fv))) else fv
			elif vt == TYPE_BOOL:
				out[ks] = bool(val)
			elif vt == TYPE_STRING or vt == TYPE_STRING_NAME:
				out[ks] = String(val)
	return out


func record_stunt_jump(jump_id: String, distance_m: float, total_jumps: int = 6) -> Dictionary:
	var summary: Dictionary = get_stunt_jump_summary()
	var clean_id: String = jump_id.strip_edges()
	var safe_total: int = maxi(1, total_jumps)
	if clean_id.is_empty() or not CANONICAL_STUNT_JUMP_IDS.has(clean_id) or not is_finite(distance_m) or distance_m < 0.0:
		return {
			"is_first_clear": false,
			"is_new_record": false,
			"is_master_complete": false,
			"prev_best": 0.0,
			"completed_count": int(summary["completed_count"]),
			"longest_jump_m": float(summary["longest_jump_m"]),
		}

	var safe_dist: float = clampf(distance_m, 0.0, 2000.0)
	var completed_ids: Array = summary["completed_ids"] as Array
	var best_distances: Dictionary = summary["best_distances"] as Dictionary
	var prev_best: float = maxf(0.0, SchemasScript.safe_float(best_distances.get(clean_id, 0.0), 0.0))
	var is_first_clear: bool = not completed_ids.has(clean_id)
	if is_first_clear:
		completed_ids.append(clean_id)

	var is_new_record: bool = (not is_first_clear) and (safe_dist > prev_best + 1.0)
	if safe_dist > prev_best:
		best_distances[clean_id] = safe_dist

	var longest_jump_m: float = maxf(float(summary["longest_jump_m"]), safe_dist)
	var completed_count: int = completed_ids.size()
	var was_master_paid: bool = bool(summary["master_bonus_paid"])
	var is_master_complete: bool = (not was_master_paid) and (completed_count >= safe_total)
	var master_bonus_paid: bool = was_master_paid or is_master_complete
	var total_landings: int = maxi(0, int(summary["total_landings"])) + 1

	side_activity_records["stunt_jumps"] = {
		"completed_ids": completed_ids,
		"completed_count": completed_count,
		"total_jumps": maxi(safe_total, completed_count),
		"master_bonus_paid": master_bonus_paid,
		"best_distances": best_distances,
		"longest_jump_m": longest_jump_m,
		"total_landings": total_landings,
	}

	return {
		"is_first_clear": is_first_clear,
		"is_new_record": is_new_record,
		"is_master_complete": is_master_complete,
		"prev_best": prev_best,
		"completed_count": completed_count,
		"longest_jump_m": longest_jump_m,
	}


func get_stunt_jump_summary() -> Dictionary:
	var completed_ids: Array = []
	var best_distances: Dictionary = {}
	var total_jumps: int = 6
	var master_bonus_paid: bool = false
	var longest_jump_m: float = 0.0
	var total_landings: int = 0

	var raw: Variant = side_activity_records.get("stunt_jumps", null)
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		var raw_ids: Variant = d.get("completed_ids", null)
		if raw_ids is Array:
			for item: Variant in (raw_ids as Array):
				var it: int = typeof(item)
				if it == TYPE_STRING or it == TYPE_STRING_NAME:
					var s: String = String(item).strip_edges()
					if CANONICAL_STUNT_JUMP_IDS.has(s) and not completed_ids.has(s):
						completed_ids.append(s)
		var raw_best: Variant = d.get("best_distances", null)
		if raw_best is Dictionary:
			var bd: Dictionary = raw_best as Dictionary
			for k_var: Variant in bd.keys():
				var kt: int = typeof(k_var)
				if kt != TYPE_STRING and kt != TYPE_STRING_NAME:
					continue
				var ks: String = String(k_var).strip_edges()
				if not CANONICAL_STUNT_JUMP_IDS.has(ks):
					continue
				var dist: float = clampf(SchemasScript.safe_float(bd[k_var], 0.0), 0.0, 2000.0)
				best_distances[ks] = dist
				longest_jump_m = maxf(longest_jump_m, dist)
		total_jumps = maxi(1, SchemasScript.safe_int(d.get("total_jumps", 6), 6))
		master_bonus_paid = SchemasScript.safe_bool(d.get("master_bonus_paid", false), false)
		longest_jump_m = maxf(longest_jump_m, clampf(SchemasScript.safe_float(d.get("longest_jump_m", 0.0), 0.0), 0.0, 2000.0))
		total_landings = maxi(0, SchemasScript.safe_int(d.get("total_landings", 0), 0))

	return {
		"completed_ids": completed_ids,
		"completed_count": completed_ids.size(),
		"total_jumps": maxi(total_jumps, completed_ids.size()),
		"master_bonus_paid": master_bonus_paid,
		"best_distances": best_distances,
		"longest_jump_m": longest_jump_m,
		"total_landings": total_landings,
	}


func record_npc_interaction(npc_id: StringName) -> int:
	var id_str: String = String(npc_id).strip_edges()
	if id_str.is_empty():
		return 0
	var map: Dictionary = {}
	var raw: Variant = side_activity_records.get("npc_interactions", null)
	if raw is Dictionary:
		var src: Dictionary = raw as Dictionary
		for k_var: Variant in src.keys():
			var kt: int = typeof(k_var)
			if kt == TYPE_STRING or kt == TYPE_STRING_NAME:
				var ks: String = String(k_var).strip_edges()
				if not ks.is_empty():
					map[ks] = maxi(0, SchemasScript.safe_int(src[k_var], 0))
	var next_count: int = maxi(0, SchemasScript.safe_int(map.get(id_str, 0), 0)) + 1
	map[id_str] = next_count
	side_activity_records["npc_interactions"] = map
	return next_count


func get_npc_interaction_count(npc_id: StringName) -> int:
	var id_str: String = String(npc_id).strip_edges()
	if id_str.is_empty():
		return 0
	var raw: Variant = side_activity_records.get("npc_interactions", null)
	if raw is Dictionary:
		return maxi(0, SchemasScript.safe_int((raw as Dictionary).get(id_str, 0), 0))
	return 0


# ==============================================================================
# Runtime-Only Temporary Buffs & Custom GPS Waypoint
# ==============================================================================

func activate_weapon_overcharge(duration_sec: float = 60.0, multiplier: float = 1.25) -> void:
	if is_finite(duration_sec) and duration_sec > 0.0:
		weapon_overcharge_timer = maxf(weapon_overcharge_timer, duration_sec)
	if is_finite(multiplier) and multiplier >= 1.0:
		weapon_overcharge_multiplier = clampf(multiplier, 1.0, 2.0)


func get_weapon_damage_multiplier() -> float:
	if (
		is_finite(weapon_overcharge_timer)
		and weapon_overcharge_timer > 0.0
		and is_finite(weapon_overcharge_multiplier)
		and weapon_overcharge_multiplier > 1.0
	):
		return weapon_overcharge_multiplier
	return 1.0


func activate_cyber_ram_regen_boost(duration_sec: float = 60.0, multiplier: float = 1.50) -> void:
	if is_finite(duration_sec) and duration_sec > 0.0:
		cyber_ram_regen_boost_timer = maxf(cyber_ram_regen_boost_timer, duration_sec)
	if is_finite(multiplier) and multiplier >= 1.0:
		cyber_ram_regen_boost_multiplier = clampf(multiplier, 1.0, 3.0)


func get_cyber_ram_regen_multiplier() -> float:
	if (
		is_finite(cyber_ram_regen_boost_timer)
		and cyber_ram_regen_boost_timer > 0.0
		and is_finite(cyber_ram_regen_boost_multiplier)
		and cyber_ram_regen_boost_multiplier > 1.0
	):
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


func mark_cutscene_watched(cutscene_id: StringName) -> void:
	if cutscene_id == &"":
		return
	cutscenes_watched[cutscene_id] = true


func has_watched_cutscene(cutscene_id: StringName) -> bool:
	if cutscene_id == &"":
		return false
	return bool(cutscenes_watched.get(cutscene_id, false))


func clear_custom_waypoint(emit_signal: bool = true) -> void:
	custom_waypoint_active = false
	custom_waypoint_pos = Vector3.ZERO
	custom_waypoint_label = ""
	if emit_signal:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.custom_waypoint_changed.emit(false, Vector3.ZERO, "")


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
	var preserved_unlocked: int = clampi(maxi(1, unlocked_level_index), 1, 12)
	var preserved_override: bool = campaign_all_unlocked_override
	var preserved_level_records: Dictionary = sanitize_campaign_level_records(campaign_level_records)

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
	game_mode = &"campaign"
	campaign_level_index = 1
	unlocked_level_index = 12 if preserved_override else preserved_unlocked
	campaign_checkpoint_id = &""
	campaign_level_records = preserved_level_records
	campaign_all_unlocked_override = preserved_override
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
	pending_campaign_intro = false
	cutscenes_watched.clear()
	clear_runtime_buffs()
	clear_custom_waypoint(custom_waypoint_active)


func reset_for_freeroam() -> void:
	reset_for_campaign()

	is_freeroam = true
	game_mode = &"open_world"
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


static func _filter_string_name_allowlist(items: Array[StringName], allowlist: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = []
	for item: StringName in items:
		if allowlist.has(item) and not out.has(item):
			out.append(item)
	return out


const _MINIGAME_INT_KEYS: Array[String] = [
	"best_score",
	"plays",
	"wins",
	"best_streak",
	"tier",
	"daemons_uploaded",
	"daemons_total",
	"duo_streak",
	"board",
	"rotations_used",
	"par_rotations",
	"correct_count",
	"question_total",
	"total_hits",
	"total_bullseyes",
]


static func _normalize_side_activity_records(raw_records: Dictionary) -> Dictionary:
	var out: Dictionary = raw_records.duplicate(true)
	for key_var: Variant in out.keys():
		var kt: int = typeof(key_var)
		if kt != TYPE_STRING and kt != TYPE_STRING_NAME:
			continue
		var key_str: String = String(key_var)
		var val: Variant = out[key_var]
		if not (val is Dictionary):
			continue
		var entry: Dictionary = val as Dictionary
		if key_str.begins_with("minigame_"):
			for int_key: String in _MINIGAME_INT_KEYS:
				if entry.has(int_key):
					entry[int_key] = maxi(0, SchemasScript.safe_int(entry[int_key], 0))
		elif key_str == "stunt_jumps":
			var filtered_ids: Array = []
			var raw_ids: Variant = entry.get("completed_ids", null)
			if raw_ids is Array:
				for item: Variant in (raw_ids as Array):
					var it: int = typeof(item)
					if it == TYPE_STRING or it == TYPE_STRING_NAME:
						var s: String = String(item).strip_edges()
						if CANONICAL_STUNT_JUMP_IDS.has(s) and not filtered_ids.has(s):
							filtered_ids.append(s)
			entry["completed_ids"] = filtered_ids
			entry["completed_count"] = filtered_ids.size()
			var raw_best: Variant = entry.get("best_distances", null)
			if raw_best is Dictionary:
				var filtered_best: Dictionary = {}
				var bd: Dictionary = raw_best as Dictionary
				for k_var: Variant in bd.keys():
					var bkt: int = typeof(k_var)
					if bkt != TYPE_STRING and bkt != TYPE_STRING_NAME:
						continue
					var ks: String = String(k_var).strip_edges()
					if CANONICAL_STUNT_JUMP_IDS.has(ks):
						filtered_best[ks] = clampf(SchemasScript.safe_float(bd[k_var], 0.0), 0.0, 2000.0)
				entry["best_distances"] = filtered_best
			if entry.has("total_jumps"):
				entry["total_jumps"] = maxi(1, SchemasScript.safe_int(entry["total_jumps"], 6))
			if entry.has("total_landings"):
				entry["total_landings"] = maxi(0, SchemasScript.safe_int(entry["total_landings"], 0))
		elif key_str == "npc_interactions":
			for npc_key: Variant in entry.keys():
				entry[npc_key] = maxi(0, SchemasScript.safe_int(entry[npc_key], 0))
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
		"game_mode": String(game_mode),
		"campaign_level_index": clampi(campaign_level_index, 1, 12),
		"unlocked_level_index": clampi(unlocked_level_index, 1, 12),
		"campaign_checkpoint_id": String(campaign_checkpoint_id),
		"campaign_level_records": sanitize_campaign_level_records(campaign_level_records),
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

	unlocked_weapons = _filter_string_name_allowlist(
		_json_to_string_name_array(data.get("unlocked_weapons", [String(SchemasScript.WEAPON_COIL_NAILER)])),
		SchemasScript.ALL_WEAPON_IDS
	)
	if unlocked_weapons.is_empty():
		unlocked_weapons.append(SchemasScript.WEAPON_COIL_NAILER)
	var loaded_weapon: StringName = SchemasScript.safe_string_name(data.get("active_weapon_id", null), unlocked_weapons[0])
	active_weapon_id = loaded_weapon if unlocked_weapons.has(loaded_weapon) else unlocked_weapons[0]

	_init_default_weapon_ammo()
	var raw_ammo: Variant = data.get("weapon_ammo", null)
	if raw_ammo is Dictionary:
		for key_variant: Variant in raw_ammo.keys():
			var wid: StringName = SchemasScript.safe_string_name(key_variant, &"")
			if wid == &"" or not SchemasScript.ALL_WEAPON_IDS.has(wid):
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

	unlocked_quickhacks = _filter_string_name_allowlist(
		_json_to_string_name_array(data.get("unlocked_quickhacks", [String(SchemasScript.HACK_SHORT_CIRCUIT)])),
		SchemasScript.ALL_QUICKHACK_IDS
	)
	if unlocked_quickhacks.is_empty():
		unlocked_quickhacks.append(SchemasScript.HACK_SHORT_CIRCUIT)
	var loaded_hack: StringName = SchemasScript.safe_string_name(data.get("active_quickhack_id", null), unlocked_quickhacks[0])
	active_quickhack_id = loaded_hack if unlocked_quickhacks.has(loaded_hack) else unlocked_quickhacks[0]

	var loaded_grenade: StringName = SchemasScript.safe_string_name(data.get("active_grenade_id", null), SchemasScript.GRENADE_EMP)
	active_grenade_id = loaded_grenade if SchemasScript.ALL_GRENADE_IDS.has(loaded_grenade) else SchemasScript.GRENADE_EMP
	max_grenade_count = maxi(1, SchemasScript.safe_int(data.get("max_grenade_count", null), 4))
	grenade_count = clampi(SchemasScript.safe_int(data.get("grenade_count", null), 4), 0, max_grenade_count)

	unlocked_vehicles = _filter_string_name_allowlist(
		_json_to_string_name_array(data.get("unlocked_vehicles", [String(SchemasScript.VEH_SPIN_SCOOTER)])),
		SchemasScript.ALL_VEHICLE_IDS
	)
	var raw_upgrades: Variant = data.get("upgrades", null)
	upgrades = raw_upgrades.duplicate(true) if raw_upgrades is Dictionary else {}

	var loaded_freeroam: bool = SchemasScript.safe_bool(data.get("is_freeroam", null), false)
	if data.has("game_mode"):
		var raw_mode_var: Variant = data.get("game_mode", null)
		var raw_mode: String = (
			String(raw_mode_var).strip_edges().to_lower()
			if (typeof(raw_mode_var) == TYPE_STRING or typeof(raw_mode_var) == TYPE_STRING_NAME)
			else ""
		)
		if raw_mode == "open_world":
			game_mode = &"open_world"
			is_freeroam = true
		elif raw_mode == "campaign":
			game_mode = &"campaign"
			is_freeroam = false
		else:
			is_freeroam = loaded_freeroam
			game_mode = &"open_world" if loaded_freeroam else &"campaign"
	else:
		is_freeroam = loaded_freeroam
		game_mode = &"open_world" if loaded_freeroam else &"campaign"

	campaign_level_index = clampi(SchemasScript.safe_int(data.get("campaign_level_index", 1), 1), 1, 12)
	if data.has("unlocked_level_index"):
		var parsed_unlocked: int = clampi(SchemasScript.safe_int(data.get("unlocked_level_index", 1), 1), 1, 12)
		unlocked_level_index = 12 if campaign_all_unlocked_override else parsed_unlocked
	else:
		unlocked_level_index = 12 if campaign_all_unlocked_override else 1
	campaign_checkpoint_id = sanitize_campaign_checkpoint_id(data.get("campaign_checkpoint_id", ""))
	campaign_level_records = sanitize_campaign_level_records(data.get("campaign_level_records", {}))

	var loaded_mission: StringName = SchemasScript.safe_string_name(data.get("current_mission_id", null), &"", true)
	current_mission_id = loaded_mission if (loaded_mission == &"" or SchemasScript.ALL_MISSION_IDS.has(loaded_mission)) else &""
	current_objective_index = maxi(0, SchemasScript.safe_int(data.get("current_objective_index", null), 0))
	completed_missions = _filter_string_name_allowlist(
		_json_to_string_name_array(data.get("completed_missions", [])),
		SchemasScript.ALL_MISSION_IDS
	)
	var raw_flags: Variant = data.get("mission_flags", null)
	mission_flags = raw_flags.duplicate(true) if raw_flags is Dictionary else {}
	var raw_audio_logs: Array[StringName] = _json_to_string_name_array(data.get("collected_audio_logs", []))
	collected_audio_logs = []
	for log_id: StringName in raw_audio_logs:
		if SchemasScript.AUDIO_LOG_CATALOG.has(log_id) and not collected_audio_logs.has(log_id):
			collected_audio_logs.append(log_id)
	var loaded_ending: StringName = SchemasScript.safe_string_name(data.get("ending_choice", null), &"", true)
	ending_choice = (
		loaded_ending
		if (
			loaded_ending == &""
			or loaded_ending == SchemasScript.ENDING_A_HARD_RESET
			or loaded_ending == SchemasScript.ENDING_B_ROOT_ACCESS
		)
		else &""
	)
	var raw_records: Variant = data.get("side_activity_records", null)
	side_activity_records = _normalize_side_activity_records(raw_records as Dictionary) if raw_records is Dictionary else {}
	enemies_eliminated_total = maxi(0, SchemasScript.safe_int(data.get("enemies_eliminated_total", null), 0))

	var loaded_preset: StringName = SchemasScript.safe_string_name(data.get("graphics_preset", null), SchemasScript.PRESET_RTX_ULTRA)
	graphics_preset = loaded_preset if SchemasScript.ALL_GRAPHICS_PRESETS.has(loaded_preset) else SchemasScript.PRESET_RTX_ULTRA
	var loaded_weather: StringName = SchemasScript.safe_string_name(data.get("weather_state", null), SchemasScript.WEATHER_LIGHT_RAIN)
	weather_state = loaded_weather if loaded_weather != &"" else SchemasScript.WEATHER_LIGHT_RAIN
	rain_wetness = clampf(SchemasScript.safe_float(data.get("rain_wetness", null), 0.65), 0.0, 1.0)

	var raw_in_vehicle: bool = SchemasScript.safe_bool(data.get("is_in_vehicle", null), false)
	var raw_vehicle_id: StringName = SchemasScript.safe_string_name(data.get("active_vehicle_id", null), &"", true)
	is_in_vehicle = raw_in_vehicle and SchemasScript.ALL_VEHICLE_IDS.has(raw_vehicle_id)
	active_vehicle_id = raw_vehicle_id if is_in_vehicle else &""
	vehicle_third_person_camera = SchemasScript.safe_bool(data.get("vehicle_third_person_camera", null), false)
	player_position = SchemasScript.array_to_vec3(data.get("player_position", null), SchemasScript.POS_BHEE_SPAWN)
	player_rotation_y = SchemasScript.safe_float(data.get("player_rotation_y", null), 0.0)
	active_radio_station = SchemasScript.safe_str(data.get("active_radio_station", null), "")
	radio_enabled = SchemasScript.safe_bool(data.get("radio_enabled", null), false)
	advisor_cues_seen = _json_to_string_name_array(data.get("advisor_cues_seen", []))
	play_time_sec = maxf(0.0, SchemasScript.safe_float(data.get("play_time_sec", null), 0.0))
	pending_campaign_intro = false
	cutscenes_watched.clear()
	clear_runtime_buffs()
	clear_custom_waypoint(custom_waypoint_active)
