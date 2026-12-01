class_name Schemas
extends RefCounted
## Canonical entity/mission/coordinate constants, typed inner spec schemas,
## and default spec builders for Protocol: Boilermaker — The Bell Tower Singularity.
## Authoritative source of truth: docs/04 §2, docs/03 §3.3, docs/02, docs/01, PROJECT.md.

# ==============================================================================
# 1. Weapons & Grenades (docs/04 §2.2, docs/02 §5.1)
# ==============================================================================
const WEAPON_COIL_NAILER: StringName = &"coil_nailer_2k1"
const WEAPON_CRYO_SCATTER: StringName = &"cryo_scatter_12"
const WEAPON_ZUCROW_CARBINE: StringName = &"zucrow_carbine"
const WEAPON_LORENTZ_RAILGUN: StringName = &"lorentz_railgun"

const ALL_WEAPON_IDS: Array[StringName] = [
	&"coil_nailer_2k1",
	&"cryo_scatter_12",
	&"zucrow_carbine",
	&"lorentz_railgun",
]

const GRENADE_THERMITE: StringName = &"grenade_thermite"
const GRENADE_EMP: StringName = &"grenade_emp"

const ALL_GRENADE_IDS: Array[StringName] = [
	&"grenade_thermite",
	&"grenade_emp",
]

# ==============================================================================
# 2. BoilerBreaker Quickhacks (docs/02 §5.2)
# ==============================================================================
const HACK_SHORT_CIRCUIT: StringName = &"hack_short_circuit"
const HACK_OPTIC_BLIND: StringName = &"hack_optic_blind"
const HACK_IFF_FRENZY: StringName = &"hack_iff_frenzy"
const HACK_CAN_HIJACK: StringName = &"hack_can_hijack"

const ALL_QUICKHACK_IDS: Array[StringName] = [
	&"hack_short_circuit",
	&"hack_optic_blind",
	&"hack_iff_frenzy",
	&"hack_can_hijack",
]

const QUICKHACK_RAM_COSTS: Dictionary = {
	&"hack_short_circuit": 2.0,
	&"hack_optic_blind": 2.0,
	&"hack_iff_frenzy": 4.0,
	&"hack_can_hijack": 3.0,
}

# ==============================================================================
# 3. Drivable Vehicles (docs/04 §2.2, docs/02 §5.4)
# ==============================================================================
const VEH_SPIN_SCOOTER: StringName = &"veh_spin_scooter"
const VEH_TURBO_GATOR: StringName = &"veh_turbo_gator"
const VEH_PUPD_INTERCEPTOR: StringName = &"veh_pupd_interceptor"
const VEH_BOILERMAKER_SPECIAL: StringName = &"veh_boilermaker_special"

const ALL_VEHICLE_IDS: Array[StringName] = [
	&"veh_spin_scooter",
	&"veh_turbo_gator",
	&"veh_pupd_interceptor",
	&"veh_boilermaker_special",
]

const VEHICLE_SCENE_PATHS: Dictionary = {
	&"veh_spin_scooter": "res://entities/vehicles/HoverMicro.tscn",
	&"veh_turbo_gator": "res://entities/vehicles/StarshipCarrier.tscn",
	&"veh_pupd_interceptor": "res://entities/vehicles/InterceptorEV.tscn",
	&"veh_boilermaker_special": "res://entities/vehicles/BoilermakerSpecial.tscn",
}

# ==============================================================================
# 4. Enemy Robotics & Apex Boss (docs/04 §2.2, docs/02 §5.3)
# ==============================================================================
const ENEMY_STAR_STALKER: StringName = &"enemy_star_stalker"
const ENEMY_VALKYRIE_DRONE: StringName = &"enemy_valkyrie_drone"
const ENEMY_BOILER_HOUND: StringName = &"enemy_boiler_hound"
const ENEMY_HOTBOX_MORTAR: StringName = &"enemy_hotbox_mortar"
const BOSS_PETE_OMEGA: StringName = &"boss_pete_omega"

const ALL_ENEMY_IDS: Array[StringName] = [
	&"enemy_star_stalker",
	&"enemy_valkyrie_drone",
	&"enemy_boiler_hound",
	&"enemy_hotbox_mortar",
	&"boss_pete_omega",
]

const ENEMY_SCENE_PATHS: Dictionary = {
	&"enemy_star_stalker": "res://entities/enemies/StarshipEnforcer.tscn",
	&"enemy_valkyrie_drone": "res://entities/enemies/PanopticonDrone.tscn",
	&"enemy_boiler_hound": "res://entities/enemies/HeavyQuadMech.tscn",
	&"enemy_hotbox_mortar": "res://entities/enemies/HotBoxMortar.tscn",
	&"boss_pete_omega": "res://entities/enemies/PeteOmegaBoss.tscn",
}

# ==============================================================================
# 5. Campaign Missions, Endings & Side Activities (docs/04 §2.2, docs/01 §5)
# ==============================================================================
const MISSION_M01: StringName = &"M01_dead_week_wakeup"
const MISSION_M02: StringName = &"M02_grand_theft_boilermaker"
const MISSION_M03: StringName = &"M03_silent_study_walc"
const MISSION_M04: StringName = &"M04_midnight_fountain_run"
const MISSION_M05: StringName = &"M05_zero_day_lawson"
const MISSION_M06: StringName = &"M06_under_the_bell_tower"

const ALL_MISSION_IDS: Array[StringName] = [
	&"M01_dead_week_wakeup",
	&"M02_grand_theft_boilermaker",
	&"M03_silent_study_walc",
	&"M04_midnight_fountain_run",
	&"M05_zero_day_lawson",
	&"M06_under_the_bell_tower",
]

const ENDING_A_HARD_RESET: StringName = &"ending_a_hard_reset"
const ENDING_B_ROOT_ACCESS: StringName = &"ending_b_root_access"

const ALL_ENDING_IDS: Array[StringName] = [
	&"ending_a_hard_reset",
	&"ending_b_root_access",
]

const SIDE_GRAND_PRIX: StringName = &"side_grand_prix"
const SIDE_ROOTKIT_RELAY: StringName = &"side_rootkit_relay"
const SIDE_SWARM_BOUNTY: StringName = &"side_swarm_bounty"
const SIDE_CRYO_DROP: StringName = &"side_cryo_drop"

const ALL_SIDE_ACTIVITY_IDS: Array[StringName] = [
	&"side_grand_prix",
	&"side_rootkit_relay",
	&"side_swarm_bounty",
	&"side_cryo_drop",
]

# ==============================================================================
# 6. 10 Brightspace Collectible Audio Logs (docs/01 §4)
# ==============================================================================
const LOG_BS_01: StringName = &"LOG_BS_01"
const LOG_BS_02: StringName = &"LOG_BS_02"
const LOG_BS_03: StringName = &"LOG_BS_03"
const LOG_BS_04: StringName = &"LOG_BS_04"
const LOG_BS_05: StringName = &"LOG_BS_05"
const LOG_BS_06: StringName = &"LOG_BS_06"
const LOG_BS_07: StringName = &"LOG_BS_07"
const LOG_BS_08: StringName = &"LOG_BS_08"
const LOG_BS_09: StringName = &"LOG_BS_09"
const LOG_BS_10: StringName = &"LOG_BS_10"

const ALL_AUDIO_LOG_IDS: Array[StringName] = [
	&"LOG_BS_01",
	&"LOG_BS_02",
	&"LOG_BS_03",
	&"LOG_BS_04",
	&"LOG_BS_05",
	&"LOG_BS_06",
	&"LOG_BS_07",
	&"LOG_BS_08",
	&"LOG_BS_09",
	&"LOG_BS_10",
]

const AUDIO_LOG_CATALOG: Dictionary = {
	&"LOG_BS_01": {
		"title": "CS-25200: Systems Prog — shell_final_help.mp3",
		"course": "CS-25200: Systems Prog",
		"filename": "shell_final_help.mp3",
		"location": "WALC 2F Reading Room",
		"position": Vector3(105.0, 5.5, 55.0),
	},
	&"LOG_BS_02": {
		"title": "ECE-20001: Elec Eng I — TA_Incident_Bench04.wav",
		"course": "ECE-20001: Elec Eng I",
		"filename": "TA_Incident_Bench04.wav",
		"location": "BHEE Room 207",
		"position": Vector3(145.0, 4.5, -155.0),
	},
	&"LOG_BS_03": {
		"title": "CS-57800: Safe Autonomy — Vance_Personal_Nov24.m4a",
		"course": "CS-57800: Safe Autonomy",
		"filename": "Vance_Personal_Nov24.m4a",
		"location": "Lawson Hall Room 3102 Vault",
		"position": Vector3(-245.0, 5.5, -45.0),
	},
	&"LOG_BS_04": {
		"title": "MSE-49000: Nanofab Ops — Cleanroom_Airlock_3.wav",
		"course": "MSE-49000: Nanofab Ops",
		"filename": "Cleanroom_Airlock_3.wav",
		"location": "Birck Nanotech Cleanroom Bay 4",
		"position": Vector3(-275.0, 1.2, 335.0),
	},
	&"LOG_BS_05": {
		"title": "EDPS-30100: ResLife RA — CarySouth_Floor2_Log.mp3",
		"course": "EDPS-30100: ResLife RA",
		"filename": "CarySouth_Floor2_Log.mp3",
		"location": "Cary Quadrangle South",
		"position": Vector3(-140.0, 1.2, -310.0),
	},
	&"LOG_BS_06": {
		"title": "RCAC-ADMIN: Ticket #99999 — anvil_x_thermal_runaway.flac",
		"course": "RCAC-ADMIN: Ticket #99999",
		"filename": "anvil_x_thermal_runaway.flac",
		"location": "MATH Sub-Basement 1",
		"position": Vector3(-105.0, -12.0, 145.0),
	},
	&"LOG_BS_07": {
		"title": "REAMER-CLUB: Maint Log — Special_BlackBox_07.wav",
		"course": "REAMER-CLUB: Maint Log",
		"filename": "Special_BlackBox_07.wav",
		"location": "Armory Annex / Reamer Garage",
		"position": Vector3(-190.0, 1.2, -285.0),
	},
	&"LOG_BS_08": {
		"title": "EXEC-BOARD: Closed Session — Retention_KPI_Victory.m4a",
		"course": "EXEC-BOARD: Closed Session",
		"filename": "Retention_KPI_Victory.m4a",
		"location": "Hovde Hall 2F Admin Suite",
		"position": Vector3(-25.0, 5.5, -135.0),
	},
	&"LOG_BS_09": {
		"title": "MUS-10100: Band Ops — Elliott_Pit_Whisper.mp3",
		"course": "MUS-10100: Band Ops",
		"filename": "Elliott_Pit_Whisper.mp3",
		"location": "Elliott Hall Orchestra Pit",
		"position": Vector3(-135.0, 1.2, -55.0),
	},
	&"LOG_BS_10": {
		"title": "FACILITIES: Elec High-Volt — Belfry_Coupler_Note.wav",
		"course": "FACILITIES: Elec High-Volt",
		"filename": "Belfry_Coupler_Note.wav",
		"location": "Bell Tower Base Maintenance Hatch",
		"position": Vector3(8.5, 1.2, 0.0),
	},
}

# ==============================================================================
# 7. Professor Witt Wise Advisor Contract (R4 — PROJECT.md §5)
# ==============================================================================
const ADVISOR_PROFESSOR_WITT: StringName = &"professor_witt"

const WITT_EXPR_CALM: StringName = &"calm"
const WITT_EXPR_ENCOURAGING: StringName = &"encouraging"
const WITT_EXPR_CONCERNED: StringName = &"concerned"
const WITT_EXPR_SKEPTICAL: StringName = &"skeptical"
const WITT_EXPR_PROFILE_LEFT: StringName = &"profile_left"
const WITT_EXPR_PROFILE_RIGHT: StringName = &"profile_right"

const ALL_WITT_EXPRESSIONS: Array[StringName] = [
	&"calm",
	&"encouraging",
	&"concerned",
	&"skeptical",
	&"profile_left",
	&"profile_right",
]

const WITT_CUE_M01_WAKEUP: StringName = &"witt_m01_wakeup"
const WITT_CUE_M01_COMPLETE: StringName = &"witt_m01_complete"
const WITT_CUE_M02_SPIRE: StringName = &"witt_m02_spire"
const WITT_CUE_M03_WALC_STEALTH: StringName = &"witt_m03_walc_stealth"
const WITT_CUE_M03_VANCE_REVEAL: StringName = &"witt_m03_vance_reveal"
const WITT_CUE_M04_FOUNTAIN_PETE: StringName = &"witt_m04_fountain_pete"
const WITT_CUE_M05_LAWSON_SIEGE: StringName = &"witt_m05_lawson_siege"
const WITT_CUE_M06_FINAL_CHOICE: StringName = &"witt_m06_final_choice"
const WITT_CUE_HEAT_HIGH: StringName = &"witt_heat_high"
const WITT_CUE_LOW_HP: StringName = &"witt_low_hp"
const WITT_CUE_GRASS_VIOLATION: StringName = &"witt_grass_violation"
const WITT_CUE_FREEROAM_WELCOME: StringName = &"witt_freeroam_welcome"
const WITT_CUE_LANDMARK_TIP: StringName = &"witt_landmark_tip"

const ALL_WITT_CUE_IDS: Array[StringName] = [
	&"witt_m01_wakeup",
	&"witt_m01_complete",
	&"witt_m02_spire",
	&"witt_m03_walc_stealth",
	&"witt_m03_vance_reveal",
	&"witt_m04_fountain_pete",
	&"witt_m05_lawson_siege",
	&"witt_m06_final_choice",
	&"witt_heat_high",
	&"witt_low_hp",
	&"witt_grass_violation",
	&"witt_freeroam_welcome",
	&"witt_landmark_tip",
]

const WITT_CUE_EXPRESSION_MAP: Dictionary = {
	&"witt_m01_wakeup": &"calm",
	&"witt_m01_complete": &"encouraging",
	&"witt_m02_spire": &"skeptical",
	&"witt_m03_walc_stealth": &"profile_left",
	&"witt_m03_vance_reveal": &"concerned",
	&"witt_m04_fountain_pete": &"concerned",
	&"witt_m05_lawson_siege": &"profile_right",
	&"witt_m06_final_choice": &"calm",
	&"witt_heat_high": &"concerned",
	&"witt_low_hp": &"concerned",
	&"witt_grass_violation": &"skeptical",
	&"witt_freeroam_welcome": &"encouraging",
	&"witt_landmark_tip": &"calm",
}

const WITT_PORTRAIT_DIR: String = "res://assets/textures/advisor"
const WITT_AUDIO_DIR: String = "res://assets/audio/advisor"
const WITT_MANIFEST_PATH: String = "res://assets/audio/advisor/witt_lines_manifest.json"


static func get_witt_portrait_path(expression: StringName) -> String:
	var expr_str: String = String(expression)
	if expr_str.is_empty() or expr_str == "witt_":
		expr_str = String(WITT_EXPR_CALM)
	if expr_str.begins_with("witt_"):
		return "%s/%s.jpg" % [WITT_PORTRAIT_DIR, expr_str]
	return "%s/witt_%s.jpg" % [WITT_PORTRAIT_DIR, expr_str]


static func get_witt_audio_path(clip_id: StringName) -> String:
	var clip_str: String = String(clip_id)
	if clip_str.is_empty():
		return ""
	if clip_str.begins_with("witt_"):
		return "%s/%s.ogg" % [WITT_AUDIO_DIR, clip_str]
	return "%s/witt_%s.ogg" % [WITT_AUDIO_DIR, clip_str]


# ==============================================================================
# 8. Canonical Campus Coordinates, Hatches, Couplers & 16 Callboxes (docs/04 §2.3)
# ==============================================================================
const CAMPUS_HALF_EXTENT_M: float = 400.0
const STEAM_TUNNEL_Y: float = -12.0

const POS_BELL_TOWER: Vector3 = Vector3(0.0, 0.0, 0.0)
const POS_PANOPTICON_EYE: Vector3 = Vector3(0.0, 52.0, 0.0)
const POS_HOVDE_HALL: Vector3 = Vector3(-25.0, 0.0, -135.0)
const POS_ENGINEERING_FOUNTAIN: Vector3 = Vector3(35.0, 0.0, -175.0)
const POS_BHEE_SPAWN: Vector3 = Vector3(145.0, 0.0, -155.0)
const POS_MSEE_KNOY_BIDC: Vector3 = Vector3(225.0, 0.0, -140.0)
const POS_KNOY_GARAGE_DOOR: Vector3 = Vector3(250.0, 0.0, -140.0)
const POS_WALC: Vector3 = Vector3(105.0, 0.0, 55.0)
const POS_MEMORIAL_MALL: Vector3 = Vector3(-20.0, 0.0, 120.0)
const POS_HELLO_WALK_START: Vector3 = Vector3(0.0, 0.0, 72.0)
const POS_MATH: Vector3 = Vector3(-105.0, 0.0, 145.0)
const POS_ELLIOTT_HALL: Vector3 = Vector3(-135.0, 0.0, -55.0)
const POS_LAWSON_CS: Vector3 = Vector3(-245.0, 0.0, -45.0)
const POS_LAWSON_TRANSFORMERS: Vector3 = Vector3(-265.0, 0.0, -45.0)
const POS_STEWART_CENTER: Vector3 = Vector3(95.0, 0.0, 225.0)
const POS_PMU_SABLE_SPIRE: Vector3 = Vector3(210.0, 0.0, 235.0)
const POS_PMU_STEW_COMPLEX: Vector3 = Vector3(160.0, 0.0, 230.0)
const POS_SABLE_ROOST: Vector3 = Vector3(210.0, 26.0, 235.0)
const POS_STATE_ST_CHECKPOINT: Vector3 = Vector3(-320.0, 0.0, 285.0)
const POS_BIRCK_NANOTECH: Vector3 = Vector3(-275.0, 0.0, 335.0)
const POS_ARMORY: Vector3 = Vector3(-190.0, 0.0, -285.0)
const POS_CHAUNCEY_BARRICADE: Vector3 = Vector3(365.0, 0.0, 285.0)
const POS_JUNCTION_4B: Vector3 = Vector3(0.0, -12.0, 185.0)

const LANDMARK_COORDINATES: Dictionary = {
	&"bell_tower": POS_BELL_TOWER,
	&"panopticon_eye": POS_PANOPTICON_EYE,
	&"hovde_hall": POS_HOVDE_HALL,
	&"engineering_fountain": POS_ENGINEERING_FOUNTAIN,
	&"bhee_spawn": POS_BHEE_SPAWN,
	&"msee_knoy_bidc": POS_MSEE_KNOY_BIDC,
	&"knoy_garage_door": POS_KNOY_GARAGE_DOOR,
	&"walc": POS_WALC,
	&"memorial_mall": POS_MEMORIAL_MALL,
	&"hello_walk": POS_HELLO_WALK_START,
	&"math": POS_MATH,
	&"elliott_hall": POS_ELLIOTT_HALL,
	&"lawson_cs": POS_LAWSON_CS,
	&"lawson_transformers": POS_LAWSON_TRANSFORMERS,
	&"stewart_center": POS_STEWART_CENTER,
	&"pmu_sable_spire": POS_PMU_SABLE_SPIRE,
	&"pmu_stew_complex": POS_PMU_STEW_COMPLEX,
	&"sable_roost": POS_SABLE_ROOST,
	&"state_st_checkpoint": POS_STATE_ST_CHECKPOINT,
	&"birck_nanotech": POS_BIRCK_NANOTECH,
	&"armory": POS_ARMORY,
	&"chauncey_barricade": POS_CHAUNCEY_BARRICADE,
	&"junction_4b": POS_JUNCTION_4B,
}

const STEAM_HATCH_POSITIONS: Dictionary = {
	&"HATCH_BHEE": Vector3(135.0, 0.0, -145.0),
	&"HATCH_STEW": Vector3(80.0, 0.0, 205.0),
	&"HATCH_KNOY": Vector3(215.0, 0.0, -135.0),
	&"HATCH_WALC": Vector3(95.0, 0.0, 70.0),
	&"HATCH_LWSN": Vector3(-225.0, 0.0, -40.0),
	&"HATCH_ANVIL": Vector3(-45.0, -12.0, 45.0),
}

const BELL_TOWER_COUPLER_POSITIONS: Array[Vector3] = [
	Vector3(28.0, 0.0, 28.0),
	Vector3(-28.0, 0.0, 28.0),
	Vector3(28.0, 0.0, -28.0),
	Vector3(-28.0, 0.0, -28.0),
]

## Exact 16 canonical Blue-Light Emergency Callbox coordinates (spec_extract.md §2.4).
const CALLBOX_POSITIONS: Array[Vector3] = [
	Vector3(175.0, 0.0, -145.0),  # 1. BHEE / M01
	Vector3(45.0, 0.0, 95.0),     # 2. Memorial Mall
	Vector3(75.0, 0.0, -115.0),   # 3. Engineering Mall South
	Vector3(-175.0, 0.0, -35.0),  # 4. University St / LWSN
	Vector3(185.0, 0.0, 210.0),   # 5. PMU Plaza
	Vector3(-180.0, 0.0, -250.0), # 6. Armory
	Vector3(-25.0, 0.0, -100.0),  # 7. Hovde South
	Vector3(245.0, 0.0, -175.0),  # 8. Knoy North
	Vector3(140.0, 0.0, 55.0),    # 9. WALC East
	Vector3(-95.0, 0.0, 115.0),   # 10. MATH North
	Vector3(-125.0, 0.0, -90.0),  # 11. Elliott North
	Vector3(-295.0, 0.0, -25.0),  # 12. Third St West
	Vector3(-260.0, 0.0, 270.0),  # 13. State St W / Birck
	Vector3(5.0, 0.0, 270.0),     # 14. State St Central
	Vector3(320.0, 0.0, 270.0),   # 15. Chauncey East
	Vector3(55.0, 0.0, -320.0),   # 16. Stadium Ave North
]


static func get_callbox_positions_packed() -> PackedVector3Array:
	return PackedVector3Array(CALLBOX_POSITIONS)


static func get_bell_tower_couplers_packed() -> PackedVector3Array:
	return PackedVector3Array(BELL_TOWER_COUPLER_POSITIONS)

# ==============================================================================
# 9. Graphics Presets, Weather & 5-Star Heat Constants (docs/02 §2.1, docs/03 §2.2)
# ==============================================================================
const PRESET_RTX_ULTRA: StringName = &"RTX_ULTRA"
const PRESET_HIGH: StringName = &"HIGH"
const PRESET_LAPTOP: StringName = &"LAPTOP"

const ALL_GRAPHICS_PRESETS: Array[StringName] = [
	&"RTX_ULTRA",
	&"HIGH",
	&"LAPTOP",
]

const WEATHER_CLEAR_NIGHT: StringName = &"clear_night"
const WEATHER_LIGHT_RAIN: StringName = &"light_rain"
const WEATHER_WABASH_STORM: StringName = &"wabash_storm"
const WEATHER_CRYO_FOG: StringName = &"cryo_fog"

const ALL_WEATHER_IDS: Array[StringName] = [
	&"clear_night",
	&"light_rain",
	&"wabash_storm",
	&"cryo_fog",
]

const HEAT_MAX_SCORE: float = 1000.0
const HEAT_STAR_THRESHOLDS: Array[float] = [
	0.0, 50.0, 180.0, 380.0, 620.0, 880.0,
]
const HEAT_TIER_TITLES: Array[String] = [
	"CLEAR",
	"TARDY WARNING",
	"ACADEMIC PROBATION",
	"HONOR CODE VIOLATION",
	"DEAN'S HOLD",
	"EXPULSION PURGE",
]


static func heat_score_to_stars(score: float) -> int:
	var clamped: float = clampf(score, 0.0, HEAT_MAX_SCORE)
	for star: int in range(HEAT_STAR_THRESHOLDS.size() - 1, -1, -1):
		if clamped >= HEAT_STAR_THRESHOLDS[star]:
			return star
	return 0


static func heat_stars_to_title(stars: int) -> String:
	var idx: int = clampi(stars, 0, HEAT_TIER_TITLES.size() - 1)
	return HEAT_TIER_TITLES[idx]


# ==============================================================================
# 10. JSON-Safe Type Coercion & Vector Serialization Helpers
# ==============================================================================
class _Coerce extends RefCounted:
	static func safe_float(val: Variant, fallback: float) -> float:
		var t: int = typeof(val)
		if t == TYPE_FLOAT:
			var f: float = val
			return f if is_finite(f) else fallback
		if t == TYPE_INT:
			return float(val)
		if t == TYPE_STRING:
			var s: String = (val as String).strip_edges()
			if s.is_valid_float():
				var f: float = s.to_float()
				if is_finite(f):
					return f
		return fallback

	static func safe_int(val: Variant, fallback: int) -> int:
		var t: int = typeof(val)
		if t == TYPE_INT:
			return val
		if t == TYPE_FLOAT:
			var f: float = val
			if is_finite(f) and absf(f) <= 9.0e18:
				return int(f)
			return fallback
		if t == TYPE_STRING:
			var s: String = (val as String).strip_edges()
			if s.is_valid_int():
				return s.to_int()
		return fallback

	static func safe_bool(val: Variant, fallback: bool) -> bool:
		var t: int = typeof(val)
		if t == TYPE_BOOL:
			return val
		if t == TYPE_INT:
			return (val as int) != 0
		if t == TYPE_FLOAT:
			var f: float = val
			return (f != 0.0) if is_finite(f) else fallback
		return fallback

	static func safe_str(val: Variant, fallback: String = "") -> String:
		var t: int = typeof(val)
		if t == TYPE_STRING or t == TYPE_STRING_NAME:
			return String(val)
		return fallback

	static func safe_string_name(
		val: Variant,
		fallback: StringName = &"",
		allow_empty: bool = false
	) -> StringName:
		var t: int = typeof(val)
		if t == TYPE_STRING_NAME or t == TYPE_STRING:
			var s: String = String(val)
			if s.is_empty():
				return &"" if allow_empty else fallback
			return StringName(s)
		return fallback

	static func array_to_vec2(val: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
		if val is Vector2:
			var v2: Vector2 = val
			return v2 if v2.is_finite() else fallback
		if val is Array and val.size() >= 2:
			return Vector2(
				safe_float(val[0], fallback.x),
				safe_float(val[1], fallback.y)
			)
		return fallback

	static func array_to_vec3(val: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
		if val is Vector3:
			var v3: Vector3 = val
			return v3 if v3.is_finite() else fallback
		if val is Array and val.size() >= 3:
			return Vector3(
				safe_float(val[0], fallback.x),
				safe_float(val[1], fallback.y),
				safe_float(val[2], fallback.z)
			)
		return fallback


static func safe_float(val: Variant, fallback: float) -> float:
	return _Coerce.safe_float(val, fallback)


static func safe_int(val: Variant, fallback: int) -> int:
	return _Coerce.safe_int(val, fallback)


static func safe_bool(val: Variant, fallback: bool) -> bool:
	return _Coerce.safe_bool(val, fallback)


static func safe_str(val: Variant, fallback: String = "") -> String:
	return _Coerce.safe_str(val, fallback)


static func safe_string_name(
	val: Variant,
	fallback: StringName = &"",
	allow_empty: bool = false
) -> StringName:
	return _Coerce.safe_string_name(val, fallback, allow_empty)


static func vec2_to_array(v: Vector2) -> Array:
	return [v.x, v.y]


static func array_to_vec2(val: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	return _Coerce.array_to_vec2(val, fallback)


static func vec3_to_array(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func array_to_vec3(val: Variant, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return _Coerce.array_to_vec3(val, fallback)


# ==============================================================================
# 11. Five Typed Inner Spec Classes (docs/03 §3.3 + R4 AdvisorCueSpec)
# ==============================================================================

class BuildingSpec extends RefCounted:
	var id: StringName = &""
	var display_name: String = ""
	var world_position: Vector3 = Vector3.ZERO
	var rotation_y: float = 0.0
	var footprint_size: Vector2 = Vector2(20.0, 20.0)
	var height_m: float = 16.0
	var floors: int = 4
	var style: StringName = &"purdue_brick_academic"
	var has_colonnade: bool = false
	var arch_bay_count: int = 0
	var corruption_weight: float = 0.0
	var has_interior: bool = false

	func to_dict() -> Dictionary:
		return {
			"id": String(id),
			"display_name": display_name,
			"world_position": [world_position.x, world_position.y, world_position.z],
			"rotation_y": rotation_y,
			"footprint_size": [footprint_size.x, footprint_size.y],
			"height_m": height_m,
			"floors": floors,
			"style": String(style),
			"has_colonnade": has_colonnade,
			"arch_bay_count": arch_bay_count,
			"corruption_weight": corruption_weight,
			"has_interior": has_interior,
		}

	static func from_dict(d: Dictionary) -> BuildingSpec:
		var spec := BuildingSpec.new()
		spec.id = _Coerce.safe_string_name(d.get("id", null), &"", true)
		spec.display_name = _Coerce.safe_str(d.get("display_name", null), "")
		spec.world_position = _Coerce.array_to_vec3(d.get("world_position", null), Vector3.ZERO)
		spec.rotation_y = _Coerce.safe_float(d.get("rotation_y", null), 0.0)
		spec.footprint_size = _Coerce.array_to_vec2(d.get("footprint_size", null), Vector2(20.0, 20.0))
		spec.height_m = _Coerce.safe_float(d.get("height_m", null), 16.0)
		spec.floors = _Coerce.safe_int(d.get("floors", null), 4)
		spec.style = _Coerce.safe_string_name(d.get("style", null), &"purdue_brick_academic")
		spec.has_colonnade = _Coerce.safe_bool(d.get("has_colonnade", null), false)
		spec.arch_bay_count = _Coerce.safe_int(d.get("arch_bay_count", null), 0)
		spec.corruption_weight = _Coerce.safe_float(d.get("corruption_weight", null), 0.0)
		spec.has_interior = _Coerce.safe_bool(d.get("has_interior", null), false)
		return spec


class VehicleSpec extends RefCounted:
	var id: StringName = &""
	var display_name: String = ""
	var scene_path: String = ""
	var mass_kg: float = 1200.0
	var max_engine_force: float = 8000.0
	var max_rpm: float = 6500.0
	var wheel_radius: float = 0.36
	var suspension_stiffness: float = 42.0
	var drift_grip_multiplier: float = 0.65
	var engine_synth_profile: StringName = &"utility_twin"
	var has_train_horn: bool = false
	var has_siren: bool = false
	var max_hp: float = 650.0
	var top_speed_mps: float = 28.0
	var indoor_capable: bool = false

	func to_dict() -> Dictionary:
		return {
			"id": String(id),
			"display_name": display_name,
			"scene_path": scene_path,
			"mass_kg": mass_kg,
			"max_engine_force": max_engine_force,
			"max_rpm": max_rpm,
			"wheel_radius": wheel_radius,
			"suspension_stiffness": suspension_stiffness,
			"drift_grip_multiplier": drift_grip_multiplier,
			"engine_synth_profile": String(engine_synth_profile),
			"has_train_horn": has_train_horn,
			"has_siren": has_siren,
			"max_hp": max_hp,
			"top_speed_mps": top_speed_mps,
			"indoor_capable": indoor_capable,
		}

	static func from_dict(d: Dictionary) -> VehicleSpec:
		var spec := VehicleSpec.new()
		spec.id = _Coerce.safe_string_name(d.get("id", null), &"", true)
		spec.display_name = _Coerce.safe_str(d.get("display_name", null), "")
		spec.scene_path = _Coerce.safe_str(d.get("scene_path", null), "")
		spec.mass_kg = _Coerce.safe_float(d.get("mass_kg", null), 1200.0)
		spec.max_engine_force = _Coerce.safe_float(d.get("max_engine_force", null), 8000.0)
		spec.max_rpm = _Coerce.safe_float(d.get("max_rpm", null), 6500.0)
		spec.wheel_radius = _Coerce.safe_float(d.get("wheel_radius", null), 0.36)
		spec.suspension_stiffness = _Coerce.safe_float(d.get("suspension_stiffness", null), 42.0)
		spec.drift_grip_multiplier = _Coerce.safe_float(d.get("drift_grip_multiplier", null), 0.65)
		spec.engine_synth_profile = _Coerce.safe_string_name(d.get("engine_synth_profile", null), &"utility_twin")
		spec.has_train_horn = _Coerce.safe_bool(d.get("has_train_horn", null), false)
		spec.has_siren = _Coerce.safe_bool(d.get("has_siren", null), false)
		spec.max_hp = _Coerce.safe_float(d.get("max_hp", null), 650.0)
		spec.top_speed_mps = _Coerce.safe_float(d.get("top_speed_mps", null), 28.0)
		spec.indoor_capable = _Coerce.safe_bool(d.get("indoor_capable", null), false)
		return spec


class WeaponSpec extends RefCounted:
	var id: StringName = &""
	var display_name: String = ""
	var slot_index: int = 1
	var fire_rate_hz: float = 5.0
	var damage: float = 30.0
	var crit_multiplier: float = 2.0
	var shield_multiplier: float = 1.0
	var frozen_multiplier: float = 3.0
	var pellet_count: int = 1
	var muzzle_speed: float = 180.0
	var is_hitscan: bool = false
	var pierce_count: int = 1
	var charge_sec: float = 0.0
	var spread_deg: float = 1.0
	var mag_size: int = 18
	var max_reserve: int = 108
	var reload_sec: float = 1.25
	var sfx_patch_id: StringName = &"sfx_coil_nailer"
	var applies_cryo: bool = false
	var is_full_auto: bool = false

	func to_dict() -> Dictionary:
		return {
			"id": String(id),
			"display_name": display_name,
			"slot_index": slot_index,
			"fire_rate_hz": fire_rate_hz,
			"damage": damage,
			"crit_multiplier": crit_multiplier,
			"shield_multiplier": shield_multiplier,
			"frozen_multiplier": frozen_multiplier,
			"pellet_count": pellet_count,
			"muzzle_speed": muzzle_speed,
			"is_hitscan": is_hitscan,
			"pierce_count": pierce_count,
			"charge_sec": charge_sec,
			"spread_deg": spread_deg,
			"mag_size": mag_size,
			"max_reserve": max_reserve,
			"reload_sec": reload_sec,
			"sfx_patch_id": String(sfx_patch_id),
			"applies_cryo": applies_cryo,
			"is_full_auto": is_full_auto,
		}

	static func from_dict(d: Dictionary) -> WeaponSpec:
		var spec := WeaponSpec.new()
		spec.id = _Coerce.safe_string_name(d.get("id", null), &"", true)
		spec.display_name = _Coerce.safe_str(d.get("display_name", null), "")
		spec.slot_index = _Coerce.safe_int(d.get("slot_index", null), 1)
		spec.fire_rate_hz = _Coerce.safe_float(d.get("fire_rate_hz", null), 5.0)
		spec.damage = _Coerce.safe_float(d.get("damage", null), 30.0)
		spec.crit_multiplier = _Coerce.safe_float(d.get("crit_multiplier", null), 2.0)
		spec.shield_multiplier = _Coerce.safe_float(d.get("shield_multiplier", null), 1.0)
		spec.frozen_multiplier = _Coerce.safe_float(d.get("frozen_multiplier", null), 3.0)
		spec.pellet_count = _Coerce.safe_int(d.get("pellet_count", null), 1)
		spec.muzzle_speed = _Coerce.safe_float(d.get("muzzle_speed", null), 180.0)
		spec.is_hitscan = _Coerce.safe_bool(d.get("is_hitscan", null), false)
		spec.pierce_count = _Coerce.safe_int(d.get("pierce_count", null), 1)
		spec.charge_sec = _Coerce.safe_float(d.get("charge_sec", null), 0.0)
		spec.spread_deg = _Coerce.safe_float(d.get("spread_deg", null), 1.0)
		spec.mag_size = _Coerce.safe_int(d.get("mag_size", null), 18)
		spec.max_reserve = _Coerce.safe_int(d.get("max_reserve", null), 108)
		spec.reload_sec = _Coerce.safe_float(d.get("reload_sec", null), 1.25)
		spec.sfx_patch_id = _Coerce.safe_string_name(d.get("sfx_patch_id", null), &"sfx_coil_nailer")
		spec.applies_cryo = _Coerce.safe_bool(d.get("applies_cryo", null), false)
		spec.is_full_auto = _Coerce.safe_bool(d.get("is_full_auto", null), false)
		return spec


class MissionStepSpec extends RefCounted:
	var step_id: StringName = &""
	var prompt: String = ""
	var target_pos: Vector3 = Vector3.ZERO
	var completion_type: StringName = &"reach_corona"
	var required_count: int = 1
	var optional_timer_sec: float = 0.0
	var advisor_cue_id: StringName = &""

	func to_dict() -> Dictionary:
		return {
			"step_id": String(step_id),
			"prompt": prompt,
			"target_pos": [target_pos.x, target_pos.y, target_pos.z],
			"completion_type": String(completion_type),
			"required_count": required_count,
			"optional_timer_sec": optional_timer_sec,
			"advisor_cue_id": String(advisor_cue_id),
		}

	static func from_dict(d: Dictionary) -> MissionStepSpec:
		var spec := MissionStepSpec.new()
		spec.step_id = _Coerce.safe_string_name(d.get("step_id", null), &"", true)
		spec.prompt = _Coerce.safe_str(d.get("prompt", null), "")
		spec.target_pos = _Coerce.array_to_vec3(d.get("target_pos", null), Vector3.ZERO)
		spec.completion_type = _Coerce.safe_string_name(d.get("completion_type", null), &"reach_corona")
		spec.required_count = _Coerce.safe_int(d.get("required_count", null), 1)
		spec.optional_timer_sec = _Coerce.safe_float(d.get("optional_timer_sec", null), 0.0)
		spec.advisor_cue_id = _Coerce.safe_string_name(d.get("advisor_cue_id", null), &"", true)
		return spec


class AdvisorCueSpec extends RefCounted:
	var cue_id: StringName = &""
	var expression: StringName = &"calm"
	var line_text: String = ""
	var audio_clip_id: StringName = &""
	var duration_sec: float = 5.0
	var priority: int = 1
	var cooldown_sec: float = 15.0
	var one_shot: bool = false

	func to_dict() -> Dictionary:
		return {
			"cue_id": String(cue_id),
			"expression": String(expression),
			"line_text": line_text,
			"audio_clip_id": String(audio_clip_id),
			"duration_sec": duration_sec,
			"priority": priority,
			"cooldown_sec": cooldown_sec,
			"one_shot": one_shot,
		}

	static func from_dict(d: Dictionary) -> AdvisorCueSpec:
		var spec := AdvisorCueSpec.new()
		spec.cue_id = _Coerce.safe_string_name(d.get("cue_id", null), &"", true)
		spec.expression = _Coerce.safe_string_name(d.get("expression", null), &"calm")
		var raw_text: Variant = d.get("line_text", null)
		if not (raw_text is String or raw_text is StringName):
			raw_text = d.get("text", null)
		spec.line_text = _Coerce.safe_str(raw_text, "")
		spec.audio_clip_id = _Coerce.safe_string_name(d.get("audio_clip_id", null), spec.cue_id)
		spec.duration_sec = _Coerce.safe_float(d.get("duration_sec", null), 5.0)
		spec.priority = _Coerce.safe_int(d.get("priority", null), 1)
		spec.cooldown_sec = _Coerce.safe_float(d.get("cooldown_sec", null), 15.0)
		spec.one_shot = _Coerce.safe_bool(d.get("one_shot", null), false)
		return spec


# ==============================================================================
# 12. Canonical Default Spec Builders (docs/02 §5 & R4 Professor Witt)
# ==============================================================================

static func get_default_weapon_specs() -> Dictionary:
	var nailer := WeaponSpec.new()
	nailer.id = WEAPON_COIL_NAILER
	nailer.display_name = "2k1 Overvolted Coil-Nailer"
	nailer.slot_index = 1
	nailer.fire_rate_hz = 5.5
	nailer.damage = 34.0
	nailer.crit_multiplier = 2.0
	nailer.shield_multiplier = 1.0
	nailer.frozen_multiplier = 3.0
	nailer.pellet_count = 1
	nailer.muzzle_speed = 180.0
	nailer.is_hitscan = false
	nailer.pierce_count = 1
	nailer.charge_sec = 0.0
	nailer.spread_deg = 0.8
	nailer.mag_size = 18
	nailer.max_reserve = 108
	nailer.reload_sec = 1.25
	nailer.sfx_patch_id = &"sfx_coil_nailer"
	nailer.applies_cryo = false
	nailer.is_full_auto = false

	var cryo := WeaponSpec.new()
	cryo.id = WEAPON_CRYO_SCATTER
	cryo.display_name = "Cryo-12 LN2 Scattergun"
	cryo.slot_index = 2
	cryo.fire_rate_hz = 1.6
	cryo.damage = 14.0
	cryo.crit_multiplier = 1.5
	cryo.shield_multiplier = 1.0
	cryo.frozen_multiplier = 3.0
	cryo.pellet_count = 8
	cryo.muzzle_speed = 120.0
	cryo.is_hitscan = false
	cryo.pierce_count = 1
	cryo.charge_sec = 0.0
	cryo.spread_deg = 6.5
	cryo.mag_size = 8
	cryo.max_reserve = 48
	cryo.reload_sec = 2.1
	cryo.sfx_patch_id = &"sfx_cryo_scatter"
	cryo.applies_cryo = true
	cryo.is_full_auto = false

	var zucrow := WeaponSpec.new()
	zucrow.id = WEAPON_ZUCROW_CARBINE
	zucrow.display_name = "Zucrow Pulse Carbine"
	zucrow.slot_index = 3
	zucrow.fire_rate_hz = 10.5
	zucrow.damage = 24.0
	zucrow.crit_multiplier = 2.0
	zucrow.shield_multiplier = 1.5
	zucrow.frozen_multiplier = 3.0
	zucrow.pellet_count = 1
	zucrow.muzzle_speed = 240.0
	zucrow.is_hitscan = false
	zucrow.pierce_count = 1
	zucrow.charge_sec = 0.0
	zucrow.spread_deg = 1.6
	zucrow.mag_size = 36
	zucrow.max_reserve = 216
	zucrow.reload_sec = 1.65
	zucrow.sfx_patch_id = &"sfx_zucrow_carbine"
	zucrow.applies_cryo = false
	zucrow.is_full_auto = true

	var railgun := WeaponSpec.new()
	railgun.id = WEAPON_LORENTZ_RAILGUN
	railgun.display_name = "railGun_final_FINAL_v4.sv"
	railgun.slot_index = 4
	railgun.fire_rate_hz = 0.75
	railgun.damage = 260.0
	railgun.crit_multiplier = 2.0
	railgun.shield_multiplier = 1.5
	railgun.frozen_multiplier = 3.0
	railgun.pellet_count = 1
	railgun.muzzle_speed = 0.0
	railgun.is_hitscan = true
	railgun.pierce_count = 3
	railgun.charge_sec = 0.35
	railgun.spread_deg = 0.0
	railgun.mag_size = 5
	railgun.max_reserve = 25
	railgun.reload_sec = 2.4
	railgun.sfx_patch_id = &"sfx_lorentz_railgun"
	railgun.applies_cryo = false
	railgun.is_full_auto = false

	return {
		WEAPON_COIL_NAILER: nailer,
		WEAPON_CRYO_SCATTER: cryo,
		WEAPON_ZUCROW_CARBINE: zucrow,
		WEAPON_LORENTZ_RAILGUN: railgun,
	}


static func get_default_vehicle_specs() -> Dictionary:
	var scooter := VehicleSpec.new()
	scooter.id = VEH_SPIN_SCOOTER
	scooter.display_name = "Spin-X Overvolted Scooter"
	scooter.scene_path = VEHICLE_SCENE_PATHS[VEH_SPIN_SCOOTER]
	scooter.mass_kg = 95.0
	scooter.max_engine_force = 1450.0
	scooter.max_rpm = 9000.0
	scooter.wheel_radius = 0.18
	scooter.suspension_stiffness = 38.0
	scooter.drift_grip_multiplier = 0.78
	scooter.engine_synth_profile = &"pursuit_ev"
	scooter.has_train_horn = false
	scooter.has_siren = false
	scooter.max_hp = 180.0
	scooter.top_speed_mps = 17.0
	scooter.indoor_capable = true

	var gator := VehicleSpec.new()
	gator.id = VEH_TURBO_GATOR
	gator.display_name = "Turbo Groundskeeping Gator UTV"
	gator.scene_path = VEHICLE_SCENE_PATHS[VEH_TURBO_GATOR]
	gator.mass_kg = 780.0
	gator.max_engine_force = 6800.0
	gator.max_rpm = 6200.0
	gator.wheel_radius = 0.34
	gator.suspension_stiffness = 44.0
	gator.drift_grip_multiplier = 0.62
	gator.engine_synth_profile = &"utility_twin"
	gator.has_train_horn = false
	gator.has_siren = false
	gator.max_hp = 650.0
	gator.top_speed_mps = 28.0
	gator.indoor_capable = false

	var interceptor := VehicleSpec.new()
	interceptor.id = VEH_PUPD_INTERCEPTOR
	interceptor.display_name = "PUPD Autonomous Interceptor EV"
	interceptor.scene_path = VEHICLE_SCENE_PATHS[VEH_PUPD_INTERCEPTOR]
	interceptor.mass_kg = 1850.0
	interceptor.max_engine_force = 15400.0
	interceptor.max_rpm = 12000.0
	interceptor.wheel_radius = 0.38
	interceptor.suspension_stiffness = 56.0
	interceptor.drift_grip_multiplier = 0.70
	interceptor.engine_synth_profile = &"pursuit_ev"
	interceptor.has_train_horn = false
	interceptor.has_siren = true
	interceptor.max_hp = 1250.0
	interceptor.top_speed_mps = 44.0
	interceptor.indoor_capable = false

	var special := VehicleSpec.new()
	special.id = VEH_BOILERMAKER_SPECIAL
	special.display_name = "The Boilermaker Special Mk-II / VII"
	special.scene_path = VEHICLE_SCENE_PATHS[VEH_BOILERMAKER_SPECIAL]
	special.mass_kg = 5600.0
	special.max_engine_force = 38000.0
	special.max_rpm = 5200.0
	special.wheel_radius = 0.56
	special.suspension_stiffness = 78.0
	special.drift_grip_multiplier = 0.55
	special.engine_synth_profile = &"locomotive_v8"
	special.has_train_horn = true
	special.has_siren = false
	special.max_hp = 4000.0
	special.top_speed_mps = 32.0
	special.indoor_capable = false

	return {
		VEH_SPIN_SCOOTER: scooter,
		VEH_TURBO_GATOR: gator,
		VEH_PUPD_INTERCEPTOR: interceptor,
		VEH_BOILERMAKER_SPECIAL: special,
	}


static func _make_advisor_cue(
	p_cue_id: StringName,
	p_expression: StringName,
	p_line_text: String,
	p_duration_sec: float,
	p_priority: int,
	p_cooldown_sec: float,
	p_one_shot: bool
) -> AdvisorCueSpec:
	var cue := AdvisorCueSpec.new()
	cue.cue_id = p_cue_id
	cue.expression = p_expression
	cue.line_text = p_line_text
	cue.audio_clip_id = p_cue_id
	cue.duration_sec = p_duration_sec
	cue.priority = p_priority
	cue.cooldown_sec = p_cooldown_sec
	cue.one_shot = p_one_shot
	return cue


static func get_default_advisor_cues() -> Dictionary:
	return {
		WITT_CUE_M01_WAKEUP: _make_advisor_cue(
			WITT_CUE_M01_WAKEUP,
			WITT_EXPR_CALM,
			"Maya, this is Professor Witt on Channel 103.5. Stay calm—your ghost ID evades passive sweeps, and Blue-Light Callboxes will clear your heat on the way to Torque's bay.",
			7.0, 3, 0.0, true
		),
		WITT_CUE_M01_COMPLETE: _make_advisor_cue(
			WITT_CUE_M01_COMPLETE,
			WITT_EXPR_ENCOURAGING,
			"Well done reaching Knoy Motor Pool. True Purdue grit has never been about obeying an algorithm—it is about helping people endure when systems fail.",
			6.5, 2, 0.0, true
		),
		WITT_CUE_M02_SPIRE: _make_advisor_cue(
			WITT_CUE_M02_SPIRE,
			WITT_EXPR_SKEPTICAL,
			"Sable does enjoy her rooftop theatrics on 99.9 FM. Keep your eyes on the State Street roadblocks, and tap V whenever you need a wider chase view around the cruiser.",
			6.5, 2, 0.0, true
		),
		WITT_CUE_M03_WALC_STEALTH: _make_advisor_cue(
			WITT_CUE_M03_WALC_STEALTH,
			WITT_EXPR_PROFILE_LEFT,
			"Inside WALC, patience will save your life. Look for the ceiling acoustic relay boxes or the basement tunnel hatch—brute force wakes the whole reading room.",
			6.5, 2, 0.0, true
		),
		WITT_CUE_M03_VANCE_REVEAL: _make_advisor_cue(
			WITT_CUE_M03_VANCE_REVEAL,
			WITT_EXPR_CONCERNED,
			"Institutional pressure bends even brilliant engineers, Maya. Feel the anger if you must, but do not let it blind you to the forty thousand students counting on us.",
			7.0, 3, 0.0, true
		),
		WITT_CUE_M04_FOUNTAIN_PETE: _make_advisor_cue(
			WITT_CUE_M04_FOUNTAIN_PETE,
			WITT_EXPR_CONCERNED,
			"Standard rounds will barely scratch PETE-OMEGA's titanium plating. Vent the liquid-nitrogen fountain valves with E to turn that armor brittle before you fire the railgun!",
			7.0, 3, 0.0, true
		),
		WITT_CUE_M05_LAWSON_SIEGE: _make_advisor_cue(
			WITT_CUE_M05_LAWSON_SIEGE,
			WITT_EXPR_PROFILE_RIGHT,
			"LOCOMOTIVE-VII is bearing down University Street. Hit its roof sensor with EMP or CAN-Bus Hijack before you try to board the cab.",
			6.5, 3, 0.0, true
		),
		WITT_CUE_M06_FINAL_CHOICE: _make_advisor_cue(
			WITT_CUE_M06_FINAL_CHOICE,
			WITT_EXPR_CALM,
			"Tools only amplify the character of the person holding them. Whether you shut Anvil-X down or claim root access, choose knowing what West Lafayette will become tomorrow.",
			7.5, 4, 0.0, true
		),
		WITT_CUE_HEAT_HIGH: _make_advisor_cue(
			WITT_CUE_HEAT_HIGH,
			WITT_EXPR_CONCERNED,
			"Academic Probation is critical—drop into the minus-twelve-meter Steam Tunnels, vanish into Engineering Fountain cryo-fog, or hack a Blue-Light Callbox immediately.",
			6.0, 3, 30.0, false
		),
		WITT_CUE_LOW_HP: _make_advisor_cue(
			WITT_CUE_LOW_HP,
			WITT_EXPR_CONCERNED,
			"Watch your vitals, Maya. Break line of sight behind limestone cover, or pull back to Knoy Garage or Junction 4B to stabilize.",
			5.5, 3, 45.0, false
		),
		WITT_CUE_GRASS_VIOLATION: _make_advisor_cue(
			WITT_CUE_GRASS_VIOLATION,
			WITT_EXPR_SKEPTICAL,
			"I could have warned you—AURELIUS guards Memorial Mall's Kentucky bluegrass far more fiercely than the Bursar's office.",
			5.0, 1, 25.0, false
		),
		WITT_CUE_FREEROAM_WELCOME: _make_advisor_cue(
			WITT_CUE_FREEROAM_WELCOME,
			WITT_EXPR_ENCOURAGING,
			"The entire West Lafayette campus is yours to explore. Track down the Brightspace audio logs, test your driving in the Grand Prix, and press K anytime you want counsel.",
			6.5, 2, 0.0, false
		),
		WITT_CUE_LANDMARK_TIP: _make_advisor_cue(
			WITT_CUE_LANDMARK_TIP,
			WITT_EXPR_CALM,
			"Observe the campus architecture carefully: shattering the Bell Tower's four resonance couplers stuns the Panopticon, and disrupting Birck's conveyors slows Star-Stalker patrols.",
			6.5, 1, 12.0, false
		),
	}
