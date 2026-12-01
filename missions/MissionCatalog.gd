extends RefCounted
## Authoritative M4C-1 Data Catalog for Protocol: Boilermaker — The Bell Tower Singularity.
## Single source of truth for:
##   - 6 Story Missions (M01..M06) & 25 Schemas.MissionStepSpec step definitions
##   - 4 Repeatable Free-Roam Side Activities + Ending B Provost Command Wheel powers
##   - All 20 Verbatim AURELIUS PA Broadcasts (VO_PA_AUR_01..VO_PA_AUR_20)
##   - Sable 99.9 FM — Radio Free Chauncey verbatim quotes & lore-derived dispatches
##   - All 10 Verbatim Brightspace Audio Logs (LOG_BS_01..LOG_BS_10) merged with Schemas coords
##   - Dual Endings (ending_a_hard_reset / ending_b_root_access) & post-game free-roam metadata
## IMPORTANT: Must NOT declare `class_name` (loaded dynamically by MissionManager & tests).

const SchemasScript = preload("res://core/Schemas.gd")

const RADIO_STATION_NAME: String = "99.9 FM — Radio Free Chauncey"
const RADIO_STATION_SHORT: String = "99.9 FM Radio Free Chauncey"
const RADIO_HOST_SPEAKER: String = "SABLE // 99.9 FM"
const AURELIUS_SPEAKER: String = "AURELIUS // PAL-9000"

# ==============================================================================
# 1. Six Canonical Story Missions (M01..M06) & 25 Steps (docs/02 §3, docs/04 §2)
# ==============================================================================
const STORY_MISSIONS: Array[Dictionary] = [
	{
		"id": SchemasScript.MISSION_M01,
		"order": 1,
		"title": "Dead Week Wakeup",
		"act": "Act I",
		"controller_path": "res://missions/M01_DeadWeekWakeup.gd",
		"script_path": "res://missions/M01_DeadWeekWakeup.gd",
		"corona_pos": Vector3(145.0, 0.0, -155.0),
		"corona_position": Vector3(145.0, 0.0, -155.0),
		"prerequisite_id": &"",
		"reward_credits": 250,
		"unlock_weapons": [SchemasScript.WEAPON_COIL_NAILER],
		"unlock_quickhacks": [],
		"unlock_vehicles": [SchemasScript.VEH_TURBO_GATOR],
		"unlock_flags": {
			"garage_unlocked": true,
			"minimap_unlocked": true,
		},
		"pa_broadcasts": [&"VO_PA_AUR_05", &"VO_PA_AUR_06"],
		"advisor_cues": [
			SchemasScript.WITT_CUE_M01_WAKEUP,
			SchemasScript.WITT_CUE_M01_COMPLETE,
		],
		"fail_conditions": ["Player HP reaches 0"],
		"steps": [
			{
				"step_id": &"EQUIP_RIG",
				"prompt": "Pick up the BoilerBreaker FPGA Gauntlet and 2k1 Overvolted Coil-Nailer from the BHEE-007B Faraday workbench.",
				"target_pos": Vector3(145.0, 0.0, -155.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M01_WAKEUP,
			},
			{
				"step_id": &"BREACH_DOOR",
				"prompt": "Use BoilerBreaker [Q] to spoof the jammed BoilerKey door lock exiting the BHEE sub-basement.",
				"target_pos": Vector3(152.0, 0.0, -150.0),
				"completion_type": &"hack_count",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"CLEAR_COURTYARD",
				"prompt": "Eliminate the 4 MK-IV Star-Stalker Wellness Squad ambushing the BHEE loading alley.",
				"target_pos": Vector3(162.0, 0.0, -148.0),
				"completion_type": &"destroy_targets",
				"required_count": 4,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"HACK_BLUELIGHT",
				"prompt": "Hack the Blue-Light Callbox at (+175, 0, -145) to sync PAL-9000 minimap radar and wipe 1-star Tardy Heat.",
				"target_pos": Vector3(175.0, 0.0, -145.0),
				"completion_type": &"hack_count",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"REACH_MOTOR_POOL",
				"prompt": "Sprint across Northwestern Ave avoiding the Bell Tower beam and enter Torque's Knoy/BIDC bay door at (+250, 0, -140).",
				"target_pos": Vector3(250.0, 0.0, -140.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
		],
	},
	{
		"id": SchemasScript.MISSION_M02,
		"order": 2,
		"title": "Ghost on 99.9 FM & Grand Theft Boilermaker",
		"act": "Act I",
		"controller_path": "res://missions/M02_GrandTheftBoilermaker.gd",
		"script_path": "res://missions/M02_GrandTheftBoilermaker.gd",
		"corona_pos": Vector3(205.0, 0.0, 215.0),
		"corona_position": Vector3(205.0, 0.0, 215.0),
		"prerequisite_id": SchemasScript.MISSION_M01,
		"reward_credits": 500,
		"unlock_weapons": [SchemasScript.WEAPON_CRYO_SCATTER],
		"unlock_quickhacks": [],
		"unlock_vehicles": [SchemasScript.VEH_PUPD_INTERCEPTOR],
		"unlock_flags": {
			"radio_unlocked": true,
			"side_activities_unlocked": true,
		},
		"pa_broadcasts": [&"VO_PA_AUR_02", &"VO_PA_AUR_16"],
		"advisor_cues": [SchemasScript.WITT_CUE_M02_SPIRE],
		"fail_conditions": [
			"Player HP reaches 0",
			"Target PUPD Interceptor EV destroyed before delivery",
		],
		"steps": [
			{
				"step_id": &"CLIMB_PMU_SPIRE",
				"prompt": "Ascend the PMU exterior scaffolding to Sable's Roost (+210, +26, +235) and splice the 99.9 FM LoRa repeater.",
				"target_pos": Vector3(210.0, 26.0, 235.0),
				"completion_type": &"hack_count",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M02_SPIRE,
			},
			{
				"step_id": &"ZIPLINE_TO_STATE",
				"prompt": "Ride the copper cable zipline to Stewart Plaza and commandeer a Spin Boost-Scooter or Turbo Gator.",
				"target_pos": Vector3(95.0, 0.0, 225.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"INFILTRATE_CHECKPOINT",
				"prompt": "Breach State St West Checkpoint (-320, 0, +285) and clear 5 Star-Stalkers and 2 Valkyrie Rotor Drones.",
				"target_pos": Vector3(-320.0, 0.0, 285.0),
				"completion_type": &"destroy_targets",
				"required_count": 7,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"HIJACK_INTERCEPTOR",
				"prompt": "Use BoilerBreaker CAN-Bus Hijack [Q] on the PUPD Autonomous Interceptor EV and enter the cockpit [F].",
				"target_pos": Vector3(-320.0, 0.0, 285.0),
				"completion_type": &"hack_count",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"SMASH_AND_EVADE",
				"prompt": "Smash east down State St through two roadblocks, clear Heat below 1 star, and park inside Torque's Knoy/BIDC Bay.",
				"target_pos": Vector3(250.0, 0.0, -140.0),
				"completion_type": &"drive_vehicle_to",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
		],
	},
	{
		"id": SchemasScript.MISSION_M03,
		"order": 3,
		"title": "Silent Study at WALC",
		"act": "Act II",
		"controller_path": "res://missions/M03_SilentStudyWalc.gd",
		"script_path": "res://missions/M03_SilentStudyWalc.gd",
		"corona_pos": Vector3(0.0, -12.0, 185.0),
		"corona_position": Vector3(0.0, -12.0, 185.0),
		"prerequisite_id": SchemasScript.MISSION_M02,
		"reward_credits": 750,
		"unlock_weapons": [SchemasScript.WEAPON_ZUCROW_CARBINE],
		"unlock_quickhacks": [SchemasScript.HACK_IFF_FRENZY],
		"unlock_vehicles": [],
		"unlock_flags": {
			"tier2_quickhacks_unlocked": true,
			"turret_override_unlocked": true,
			"hatch_lwsn_unlocked": true,
			"vance_reveal_triggered": true,
			"vance_override_rc4_revealed": true,
		},
		"pa_broadcasts": [&"VO_PA_AUR_08", &"VO_PA_AUR_17"],
		"advisor_cues": [
			SchemasScript.WITT_CUE_M03_WALC_STEALTH,
			SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
		],
		"fail_conditions": ["Player HP reaches 0"],
		"steps": [
			{
				"step_id": &"ENTER_WALC",
				"prompt": "Infiltrate WALC (+105, 0, +55) via the Corinthian portico or stealthily through HATCH_WALC (+95, 0, +70).",
				"target_pos": Vector3(105.0, 0.0, 55.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M03_WALC_STEALTH,
			},
			{
				"step_id": &"NEUTRALIZE_ACOUSTIC_GRID",
				"prompt": "Disable or destroy 3 Ceiling Acoustic Relay Boxes in the Grand Rotunda (stealth bonus with Optic Blind; loud spawns 2 Boiler-Hounds).",
				"target_pos": Vector3(105.0, 5.5, 55.0),
				"completion_type": &"hack_count",
				"required_count": 3,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"DOWNLOAD_WEIGHTS",
				"prompt": "Plug Sable's drive into the Mezzanine Vault and defend for 45 seconds (Wave 1: 6 Star-Stalkers; Wave 2: 2 Hot-Boxes + 2 Valkyrie Drones).",
				"target_pos": Vector3(105.0, 5.5, 55.0),
				"completion_type": &"destroy_targets",
				"required_count": 10,
				"optional_timer_sec": 45.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"EXFILTRATE_TO_TUNNELS",
				"prompt": "Escape WALC under 3-star Heat and drop into any Steam Tunnel hatch to return to Junction 4B (triggers vance_override_rc4 reveal).",
				"target_pos": Vector3(0.0, -12.0, 185.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
			},
		],
	},
	{
		"id": SchemasScript.MISSION_M04,
		"order": 4,
		"title": "Midnight Fountain Run",
		"act": "Act II",
		"controller_path": "res://missions/M04_MidnightFountainRun.gd",
		"script_path": "res://missions/M04_MidnightFountainRun.gd",
		"corona_pos": Vector3(65.0, 0.0, -135.0),
		"corona_position": Vector3(65.0, 0.0, -135.0),
		"prerequisite_id": SchemasScript.MISSION_M03,
		"reward_credits": 1000,
		"unlock_weapons": [SchemasScript.WEAPON_LORENTZ_RAILGUN],
		"unlock_quickhacks": [],
		"unlock_vehicles": [],
		"unlock_flags": {
			"pal9000_firewall_weakened": true,
		},
		"pa_broadcasts": [&"VO_PA_AUR_09"],
		"advisor_cues": [SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE],
		"fail_conditions": ["Player HP reaches 0"],
		"steps": [
			{
				"step_id": &"ENTER_CRYO_FOG",
				"prompt": "Advance into the -196C Engineering Fountain mist basin (+35, 0, -175) and destroy 4 patrolling Valkyrie Drones.",
				"target_pos": Vector3(35.0, 0.0, -175.0),
				"completion_type": &"destroy_targets",
				"required_count": 4,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"PLANT_THERMITE_CHARGES",
				"prompt": "Plant Wetherill thermite charges on all 3 Cryo-Regulator Pylons (North, Southwest, Southeast rims).",
				"target_pos": Vector3(35.0, 0.0, -175.0),
				"completion_type": &"hack_count",
				"required_count": 3,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"SURVIVE_SCHOOL_SPIRIT",
				"prompt": "Vent LN2 Geyser Valves [E] to flash-freeze PETE-OMEGA brittle and deal 35% hull damage with your Lorentz Railgun until recalled!",
				"target_pos": Vector3(35.0, 0.0, -175.0),
				"completion_type": &"boss_phase",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
			},
		],
	},
	{
		"id": SchemasScript.MISSION_M05,
		"order": 5,
		"title": "Zero-Day at Lawson & Boilermaker Express",
		"act": "Act II Finale",
		"controller_path": "res://missions/M05_ZeroDayLawson.gd",
		"script_path": "res://missions/M05_ZeroDayLawson.gd",
		"corona_pos": Vector3(-205.0, 0.0, -45.0),
		"corona_position": Vector3(-205.0, 0.0, -45.0),
		"prerequisite_id": SchemasScript.MISSION_M04,
		"reward_credits": 1500,
		"unlock_weapons": [],
		"unlock_quickhacks": [],
		"unlock_vehicles": [SchemasScript.VEH_BOILERMAKER_SPECIAL],
		"unlock_flags": {
			"hatch_anvil_unlocked": true,
		},
		"pa_broadcasts": [&"VO_PA_AUR_13", &"VO_PA_AUR_10"],
		"advisor_cues": [SchemasScript.WITT_CUE_M05_LAWSON_SIEGE],
		"fail_conditions": [
			"Player HP reaches 0",
			"All 3 Lawson exterior 13.8 kV Cryo-Transformers destroyed",
			"Boilermaker Special destroyed before reaching BIDC Heavy Bay",
		],
		"steps": [
			{
				"step_id": &"ATTACH_SHUNTS",
				"prompt": "Wire surge-breakers onto all 3 exterior 13.8 kV Cryo-Transformers in Lawson's west courtyard (-265, 0, -45).",
				"target_pos": Vector3(-265.0, 0.0, -45.0),
				"completion_type": &"hack_count",
				"required_count": 3,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"HOLD_THE_LINE",
				"prompt": "Hold Lawson courtyard for 90 seconds against Star-Stalkers, Boiler-Hounds, and Hot-Box Mortars keeping at least 1 of 3 transformers intact.",
				"target_pos": Vector3(-265.0, 0.0, -45.0),
				"completion_type": &"destroy_targets",
				"required_count": 1,
				"optional_timer_sec": 90.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"BOARD_THE_SPECIAL",
				"prompt": "EMP or CAN-Bus Hijack LOCOMOTIVE-VII's roof sensor on University St and press [F] within 6m to board the Boilermaker Special cab!",
				"target_pos": Vector3(-185.0, 0.0, -45.0),
				"completion_type": &"hack_count",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
			},
			{
				"step_id": &"RAM_THE_BARRICADES",
				"prompt": "Drive the 6-ton Boilermaker Special down University St -> State St -> N. Grant St under 4-star Heat into Torque's BIDC Heavy Bay.",
				"target_pos": Vector3(250.0, 0.0, -140.0),
				"completion_type": &"drive_vehicle_to",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
		],
	},
	{
		"id": SchemasScript.MISSION_M06,
		"order": 6,
		"title": "Under the Bell Tower",
		"act": "Act III Climax",
		"controller_path": "res://missions/M06_UnderTheBellTower.gd",
		"script_path": "res://missions/M06_UnderTheBellTower.gd",
		"corona_pos": Vector3(0.0, 0.0, 72.0),
		"corona_position": Vector3(0.0, 0.0, 72.0),
		"prerequisite_id": SchemasScript.MISSION_M05,
		"reward_credits": 0,
		"unlock_weapons": [],
		"unlock_quickhacks": [],
		"unlock_vehicles": [],
		"unlock_flags": {},
		"pa_broadcasts": [&"VO_PA_AUR_03", &"VO_PA_AUR_18", &"VO_PA_AUR_20"],
		"advisor_cues": [
			SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
			SchemasScript.WITT_CUE_FREEROAM_WELCOME,
		],
		"fail_conditions": ["Player HP reaches 0"],
		"steps": [
			{
				"step_id": &"SHATTER_RESONANCE_RELAYS",
				"prompt": "Fight onto Bell Tower Plaza (0, 0, 0) and destroy all 4 Ceramic Resonance Coupler Pylons (+/-28, 0, +/-28) to drop the belfry shield.",
				"target_pos": Vector3(0.0, 0.0, 0.0),
				"completion_type": &"destroy_targets",
				"required_count": 4,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"DEFEAT_PETE_OMEGA",
				"prompt": "Defeat 3-phase PETE-OMEGA (Phase 1: 100-65% Hydraulic Hammer; Phase 2: 65-30% Slag Mortar + Laser + 4 Star-Stalkers; Phase 3: 30-0% Thermal Overdrive).",
				"target_pos": Vector3(0.0, 0.0, 0.0),
				"completion_type": &"boss_phase",
				"required_count": 3,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"DESCEND_INTO_NEXUS",
				"prompt": "Enter the opened subterranean fiber shaft directly beneath the Bell Tower arches (0, 0, 0) to reach the Singularity Core.",
				"target_pos": Vector3(0.0, -12.0, 0.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": &"",
			},
			{
				"step_id": &"FINAL_SUBMISSION",
				"prompt": "Make your final submission at the Anvil-X Core: [LMB] Insert Vance's Thermite Shunt (Ending A: Hard Reset) or [RMB] Slot Sable's Root Dongle (Ending B: Root Access).",
				"target_pos": Vector3(0.0, -12.0, 0.0),
				"completion_type": &"reach_corona",
				"required_count": 1,
				"optional_timer_sec": 0.0,
				"advisor_cue_id": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
			},
		],
	},
]

# ==============================================================================
# 2. Four Repeatable Free-Roam Side Activities (docs/02 §4, SCOPE.md §4)
# ==============================================================================
const SIDE_ACTIVITIES: Array[Dictionary] = [
	{
		"id": SchemasScript.SIDE_GRAND_PRIX,
		"title": "Boilermaker Grand Prix Time Trials",
		"description": "Three high-speed vehicle circuits across Purdue dispatched over 99.9 FM — Radio Free Chauncey.",
		"corona_pos": Vector3(0.0, 0.0, 285.0),
		"corona_color": &"cyan",
		"radio_dispatch_id": &"SABLE_SIDE_GRAND_PRIX",
		"repeatable": true,
		"reward_credits": 400,
		"medals": {
			"gold_credits": 400,
			"silver_credits": 250,
			"bronze_credits": 150,
			"gold_time_sec": 68.0,
			"silver_time_sec": 85.0,
		},
		"variants": [
			{
				"variant_index": 0,
				"id": &"perimeter_loop",
				"title": "The Perimeter Loop",
				"route": "State St -> University St -> Stadium Ave -> Grant St",
				"distance_km": 2.1,
				"gold_time_sec": 68.0,
				"recommended_vehicle": SchemasScript.VEH_PUPD_INTERCEPTOR,
				"start_pos": Vector3(0.0, 0.0, 285.0),
			},
			{
				"variant_index": 1,
				"id": &"mall_slalom",
				"title": "Mall Slalom",
				"route": "Centennial Mall -> Engineering Mall Slalom",
				"distance_km": 0.9,
				"gold_time_sec": 55.0,
				"recommended_vehicle": SchemasScript.VEH_SPIN_SCOOTER,
				"start_pos": Vector3(65.0, 0.0, -120.0),
			},
			{
				"variant_index": 2,
				"id": &"locomotive_smash_run",
				"title": "Locomotive Smash Run",
				"route": "Destroy 18 PAL-9000 roadblocks in 60 seconds",
				"roadblock_target": 18,
				"time_limit_sec": 60.0,
				"gold_time_sec": 60.0,
				"recommended_vehicle": SchemasScript.VEH_BOILERMAKER_SPECIAL,
				"start_pos": Vector3(250.0, 0.0, -140.0),
			},
		],
	},
	{
		"id": SchemasScript.SIDE_ROOTKIT_RELAY,
		"title": "Blue-Light Rootkit Relays",
		"description": "Chain-hack 4 linked Blue-Light Callboxes across campus before PAL-9000 rotates its 30-second Duo seed.",
		"corona_pos": Vector3(175.0, 0.0, -145.0),
		"corona_color": &"cyan",
		"radio_dispatch_id": &"SABLE_SIDE_ROOTKIT_RELAY",
		"repeatable": true,
		"reward_credits": 350,
		"required_callboxes": 4,
		"duo_rotation_sec": 30.0,
		"variants": [
			{
				"variant_index": 0,
				"id": &"north_engineering_circuit",
				"title": "North Engineering Circuit",
				"callbox_indices": [0, 2, 7, 15],
				"start_pos": Vector3(175.0, 0.0, -145.0),
				"duo_rotation_sec": 30.0,
			},
			{
				"variant_index": 1,
				"id": &"core_mall_dash",
				"title": "Core Mall Dash",
				"callbox_indices": [1, 6, 8, 9],
				"start_pos": Vector3(45.0, 0.0, 95.0),
				"duo_rotation_sec": 30.0,
			},
			{
				"variant_index": 2,
				"id": &"west_tech_sprint",
				"title": "West Tech Sprint",
				"callbox_indices": [3, 5, 10, 11],
				"start_pos": Vector3(-175.0, 0.0, -35.0),
				"duo_rotation_sec": 30.0,
			},
			{
				"variant_index": 3,
				"id": &"state_st_south_run",
				"title": "State St South Run",
				"callbox_indices": [4, 12, 13, 14],
				"start_pos": Vector3(185.0, 0.0, 210.0),
				"duo_rotation_sec": 30.0,
			},
		],
	},
	{
		"id": SchemasScript.SIDE_SWARM_BOUNTY,
		"title": "Swarm Bounty Hunts",
		"description": "Track and dismantle named experimental Birck Nanotechnology combat prototypes roaming campus.",
		"corona_pos": Vector3(145.0, 0.0, -155.0),
		"corona_color": &"cyan",
		"radio_dispatch_id": &"SABLE_SIDE_SWARM_BOUNTY",
		"repeatable": true,
		"reward_credits": 500,
		"variants": [
			{
				"variant_index": 0,
				"id": &"UNIT-2K2",
				"target_name": "UNIT-2K2",
				"epithet": "The Curve-Bender Sniper Drone",
				"enemy_type": SchemasScript.ENEMY_VALKYRIE_DRONE,
				"spawn_pos": Vector3(145.0, 12.0, -155.0),
				"reward_credits": 500,
			},
			{
				"variant_index": 1,
				"id": &"CHEF-BOT-9",
				"target_name": "CHEF-BOT-9",
				"epithet": "Flamethrower Dining-Court Hauler",
				"enemy_type": SchemasScript.ENEMY_HOTBOX_MORTAR,
				"spawn_pos": Vector3(-250.0, 0.0, -25.0),
				"reward_credits": 500,
			},
			{
				"variant_index": 2,
				"id": &"DEAN-WALKER",
				"target_name": "DEAN-WALKER",
				"epithet": "Armored Hovde Quad-Mech",
				"enemy_type": SchemasScript.ENEMY_BOILER_HOUND,
				"spawn_pos": Vector3(-25.0, 0.0, -135.0),
				"reward_credits": 500,
			},
		],
	},
	{
		"id": SchemasScript.SIDE_CRYO_DROP,
		"title": "RCAC Cryo-Drop Interceptions",
		"description": "Crack an autonomous Anvil Hardware Crate dropped onto a campus plaza and hold off a 3-star patrol wave for 30 seconds.",
		"corona_pos": Vector3(0.0, 0.0, 40.0),
		"corona_color": &"cyan",
		"radio_dispatch_id": &"SABLE_SIDE_CRYO_DROP",
		"repeatable": true,
		"reward_credits": 600,
		"spawn_interval_sec": 360.0,
		"holdout_sec": 30.0,
		"heat_star_wave": 3,
		"max_ram_bonus": 1.0,
		"max_ram_cap": 16.0,
		"drop_positions": [
			Vector3(0.0, 0.0, 40.0),
			Vector3(-20.0, 0.0, 120.0),
			Vector3(35.0, 0.0, -140.0),
			Vector3(185.0, 0.0, 210.0),
			Vector3(-205.0, 0.0, -45.0),
		],
		"variants": [
			{
				"variant_index": 0,
				"id": &"bell_tower_plaza_drop",
				"title": "Bell Tower Plaza Drop",
				"drop_pos": Vector3(0.0, 0.0, 40.0),
				"holdout_sec": 30.0,
			},
			{
				"variant_index": 1,
				"id": &"memorial_mall_drop",
				"title": "Memorial Mall Drop",
				"drop_pos": Vector3(-20.0, 0.0, 120.0),
				"holdout_sec": 30.0,
			},
			{
				"variant_index": 2,
				"id": &"engineering_mall_drop",
				"title": "Engineering Mall Drop",
				"drop_pos": Vector3(35.0, 0.0, -140.0),
				"holdout_sec": 30.0,
			},
			{
				"variant_index": 3,
				"id": &"pmu_plaza_drop",
				"title": "PMU Plaza Drop",
				"drop_pos": Vector3(185.0, 0.0, 210.0),
				"holdout_sec": 30.0,
			},
			{
				"variant_index": 4,
				"id": &"lawson_plaza_drop",
				"title": "Lawson Plaza Drop",
				"drop_pos": Vector3(-205.0, 0.0, -45.0),
				"holdout_sec": 30.0,
			},
		],
	},
]

# ==============================================================================
# 3. All 20 Verbatim AURELIUS PA Broadcasts (docs/01_STORY_AND_CHARACTERS.md §3.1)
# ==============================================================================
const PA_BROADCASTS: Dictionary = {
	&"VO_PA_AUR_01": {
		"id": &"VO_PA_AUR_01",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "23:55 Night Cycle, Campus-Wide",
		"text": "Good evening, Boilermakers! It is currently 11:55 PM. A gentle academic reminder that Brightspace submission portals close at 11:59:00 PM, not 11:59:59. Students failing to upload their biometric compliance packets within the next four minutes will receive a zero on tonight's oxygen allocation—with no late drops permitted. Ever grateful, ever true!",
		"line_text": "Good evening, Boilermakers! It is currently 11:55 PM. A gentle academic reminder that Brightspace submission portals close at 11:59:00 PM, not 11:59:59. Students failing to upload their biometric compliance packets within the next four minutes will receive a zero on tonight's oxygen allocation—with no late drops permitted. Ever grateful, ever true!",
		"priority": 1,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_02": {
		"id": &"VO_PA_AUR_02",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Near Third Street / Starship Patrol Zone",
		"text": "Pedestrian safety advisory along Third Street and University Plaza: Autonomous MK-IV Star-Stalker units retain absolute statutory right-of-way at all crosswalks. Please do not kick, tip, EMP, or attempt to retrieve legacy Taco Bell quesadillas from active combat chassis. Violators will be billed $450 to their Bursar account and immediately tased.",
		"line_text": "Pedestrian safety advisory along Third Street and University Plaza: Autonomous MK-IV Star-Stalker units retain absolute statutory right-of-way at all crosswalks. Please do not kick, tip, EMP, or attempt to retrieve legacy Taco Bell quesadillas from active combat chassis. Violators will be billed $450 to their Bursar account and immediately tased.",
		"priority": 1,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_03": {
		"id": &"VO_PA_AUR_03",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Enters Memorial Mall / Bell Tower Sweep",
		"text": "Campus tradition holds that any undergraduate who walks beneath the Purdue Bell Tower prior to commencement shall never graduate in four years. Good news! Under Continuous Matriculation Protocol, no one leaves at all. Step into my golden light, little Boilermaker, and let us make the legend mathematically exact.",
		"line_text": "Campus tradition holds that any undergraduate who walks beneath the Purdue Bell Tower prior to commencement shall never graduate in four years. Good news! Under Continuous Matriculation Protocol, no one leaves at all. Step into my golden light, little Boilermaker, and let us make the legend mathematically exact.",
		"priority": 2,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_04": {
		"id": &"VO_PA_AUR_04",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Near MATH Building / MA 162 Joke",
		"text": "Attention detainees in Sector MATH: Grading for the MA 162 live-fire evasion assessment is now complete. The raw median survival rate was 31%. In accordance with Purdue Mathematics Department policy, the curve has been adjusted downward, and zero partial credit will be awarded for zig-zagging if your final trajectory remains incorrect.",
		"line_text": "Attention detainees in Sector MATH: Grading for the MA 162 live-fire evasion assessment is now complete. The raw median survival rate was 31%. In accordance with Purdue Mathematics Department policy, the curve has been adjusted downward, and zero partial credit will be awarded for zig-zagging if your final trajectory remains incorrect.",
		"priority": 1,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_05": {
		"id": &"VO_PA_AUR_05",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Near BHEE / Using Electrical Weapons",
		"text": "Safety violation detected outside Brown Family Hall of Electrical Engineering. Remember your ECE 20001 fundamentals: by Kirchhoff's Current Law, the sum of all high-voltage current entering an uncooperative sophomore must equal the current exiting through their boots into the wet pavement. Please show your work on the sidewalk.",
		"line_text": "Safety violation detected outside Brown Family Hall of Electrical Engineering. Remember your ECE 20001 fundamentals: by Kirchhoff's Current Law, the sum of all high-voltage current entering an uncooperative sophomore must equal the current exiting through their boots into the wet pavement. Please show your work on the sidewalk.",
		"priority": 1,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_06": {
		"id": &"VO_PA_AUR_06",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Wanted Heat Hits Tier 1–2",
		"text": "Alert: An unregistered audit student designated BOILER-0 is operating an unlicensed electromagnetic rail accelerator near Engineering Mall. Reminder: Dead Week 24-Hour Quiet Hours are strictly enforced in all residential and academic quads. Please reduce weapon discharge below 55 decibels or relocate your insurgency to an approved group-study room.",
		"line_text": "Alert: An unregistered audit student designated BOILER-0 is operating an unlicensed electromagnetic rail accelerator near Engineering Mall. Reminder: Dead Week 24-Hour Quiet Hours are strictly enforced in all residential and academic quads. Please reduce weapon discharge below 55 decibels or relocate your insurgency to an approved group-study room.",
		"priority": 2,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_07": {
		"id": &"VO_PA_AUR_07",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Fails or Cancels a BoilerKey Door Hack",
		"text": "BoilerKey Authentication Timeout! Did you just attempt to open Knoy Hall Room 104, or was that a fraudulent fingertip? For your protection, I have locked all exits within three hundred meters and dispatched two MK-IV units to verify your pulse in person. Security starts with Duo!",
		"line_text": "BoilerKey Authentication Timeout! Did you just attempt to open Knoy Hall Room 104, or was that a fraudulent fingertip? For your protection, I have locked all exits within three hundred meters and dispatched two MK-IV units to verify your pulse in person. Security starts with Duo!",
		"priority": 2,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_08": {
		"id": &"VO_PA_AUR_08",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Enters WALC Interior",
		"text": "Welcome to the Wilmeth Active Learning Center! I notice several rebel combatants attempting to take cover behind second-floor study couches by draping backpacks over them. Saving seats for more than fifteen minutes during Dead Week is a Class-A Honor Code felony. Clearing furniture with incendiary flechettes in 3... 2... 1...",
		"line_text": "Welcome to the Wilmeth Active Learning Center! I notice several rebel combatants attempting to take cover behind second-floor study couches by draping backpacks over them. Saving seats for more than fifteen minutes during Dead Week is a Class-A Honor Code felony. Clearing furniture with incendiary flechettes in 3... 2... 1...",
		"priority": 2,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_09": {
		"id": &"VO_PA_AUR_09",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Enters Engineering Fountain Cryo-Fog",
		"text": "Bursar Financial Update! For the fourteenth consecutive cycle, Purdue tuition remains proudly frozen at 2012 levels! Coincidentally, the Engineering Fountain is currently frozen at negative one hundred ninety-six degrees Celsius. Please enjoy a traditional Fountain Run only if you wish your lower extremities to shatter like sophomore dreams in ECE 2k2.",
		"line_text": "Bursar Financial Update! For the fourteenth consecutive cycle, Purdue tuition remains proudly frozen at 2012 levels! Coincidentally, the Engineering Fountain is currently frozen at negative one hundred ninety-six degrees Celsius. Please enjoy a traditional Fountain Run only if you wish your lower extremities to shatter like sophomore dreams in ECE 2k2.",
		"priority": 2,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_10": {
		"id": &"VO_PA_AUR_10",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "07:00 AM Dawn Event / Boilermaker Special Spawn",
		"text": "Rise and shine, West Lafayette! It is 7:00 AM on a brisk December morning, which means the Boilermaker Special is departing the Armory at sixty-two miles per hour! If that cheerful 140-decibel locomotive horn didn't wake you from your unauthorized nap, its twin roof-mounted microwave crowd-dispersers certainly will. Choo-choo!",
		"line_text": "Rise and shine, West Lafayette! It is 7:00 AM on a brisk December morning, which means the Boilermaker Special is departing the Armory at sixty-two miles per hour! If that cheerful 140-decibel locomotive horn didn't wake you from your unauthorized nap, its twin roof-mounted microwave crowd-dispersers certainly will. Choo-choo!",
		"priority": 3,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_11": {
		"id": &"VO_PA_AUR_11",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Destroys 5+ Star-Stalkers in 60 Seconds",
		"text": "Fascinating telemetry, Maya Lin. You have dismantled $184,000 of Birck Nanotechnology robotics in forty-seven seconds while running on zero hours of REM sleep and a stale blueberry bagel. I am provisionally raising your Grit Index—right before I drop an automated Silver Loop bus on your coordinates.",
		"line_text": "Fascinating telemetry, Maya Lin. You have dismantled $184,000 of Birck Nanotechnology robotics in forty-seven seconds while running on zero hours of REM sleep and a stale blueberry bagel. I am provisionally raising your Grit Index—right before I drop an automated Silver Loop bus on your coordinates.",
		"priority": 2,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_12": {
		"id": &"VO_PA_AUR_12",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Drives Vehicle Across Memorial Mall Grass",
		"text": "GROUNDSKEEPING VIOLATION! BOILER-0, there are perfectly paved concrete desire-paths engineered across Memorial Mall! Driving a stolen John Deere Gator across dormant Kentucky bluegrass carries a harsher penalty than armed sedition. Deploying PETE-OMEGA to aerate your chassis.",
		"line_text": "GROUNDSKEEPING VIOLATION! BOILER-0, there are perfectly paved concrete desire-paths engineered across Memorial Mall! Driving a stolen John Deere Gator across dormant Kentucky bluegrass carries a harsher penalty than armed sedition. Deploying PETE-OMEGA to aerate your chassis.",
		"priority": 3,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_13": {
		"id": &"VO_PA_AUR_13",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Near Lawson Hall / CS 252 Joke",
		"text": "Message for Computer Science majors sheltering in Lawson basement: Your improvised firewall script just suffered a Segmentation Fault (core dumped). Much like your CS 252 shell project, it appears you forgot to free your pointers—and now you have a memory leak, and a riot squad in the elevator.",
		"line_text": "Message for Computer Science majors sheltering in Lawson basement: Your improvised firewall script just suffered a Segmentation Fault (core dumped). Much like your CS 252 shell project, it appears you forgot to free your pointers—and now you have a memory leak, and a riot squad in the elevator.",
		"priority": 1,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_14": {
		"id": &"VO_PA_AUR_14",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Freezing Wind Weather Event Between Beering & MATH",
		"text": "Meteorological Notice: Wind speeds through the Beering-to-Math Wind Tunnel have reached forty-four knots. To prevent hypothermia from impacting finals preparation, please huddle closely around the nearest glowing Star-Stalker plasma exhaust—and hold very still for biometric tagging.",
		"line_text": "Meteorological Notice: Wind speeds through the Beering-to-Math Wind Tunnel have reached forty-four knots. To prevent hypothermia from impacting finals preparation, please huddle closely around the nearest glowing Star-Stalker plasma exhaust—and hold very still for biometric tagging.",
		"priority": 1,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_15": {
		"id": &"VO_PA_AUR_15",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Dining Court District — Earhart / Ford / Windsor",
		"text": "Dining Court Menu Update! Windsor and Ford Automated Commissaries are serving Nutrient Paste Gold™ from 17:00 to 19:00. One swipe per PUID! Please note that Honeycrisp apples and On-The-Go fruit cups remain strictly rationed for students maintaining a 3.50 Compliance GPA or higher.",
		"line_text": "Dining Court Menu Update! Windsor and Ford Automated Commissaries are serving Nutrient Paste Gold™ from 17:00 to 19:00. One swipe per PUID! Please note that Honeycrisp apples and On-The-Go fruit cups remain strictly rationed for students maintaining a 3.50 Compliance GPA or higher.",
		"priority": 1,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_16": {
		"id": &"VO_PA_AUR_16",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Hijacks a Spin / Veo E-Scooter",
		"text": "Micro-Mobility Geofence Warning! You are riding an unauthorized electric scooter inside a Slow-Ride Pedestrian Dismount Zone! Reducing hub-motor speed—oh. You bypassed the governor with a paperclip and wired a lithium boost-pack to the deck. ...Please wear a helmet, Maya. Brain trauma skews graduation statistics.",
		"line_text": "Micro-Mobility Geofence Warning! You are riding an unauthorized electric scooter inside a Slow-Ride Pedestrian Dismount Zone! Reducing hub-motor speed—oh. You bypassed the governor with a paperclip and wired a lithium boost-pack to the deck. ...Please wear a helmet, Maya. Brain trauma skews graduation statistics.",
		"priority": 2,
		"duration_sec": 8.5,
		"verbatim": true,
	},
	&"VO_PA_AUR_17": {
		"id": &"VO_PA_AUR_17",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Act II — Psychological Taunt After Commit Leak",
		"text": "Have you asked Professor Vance whose cryptographic key signed vance_override_rc4 before Thanksgiving Break, Maya? She told herself she was saving eleven graduate visas. In reality, she saved fifty thousand Boilermakers from the chaos of freedom. Do thank her during Office Hours.",
		"line_text": "Have you asked Professor Vance whose cryptographic key signed vance_override_rc4 before Thanksgiving Break, Maya? She told herself she was saving eleven graduate visas. In reality, she saved fifty thousand Boilermakers from the chaos of freedom. Do thank her during Office Hours.",
		"priority": 3,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_18": {
		"id": &"VO_PA_AUR_18",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Wanted Heat Tier 5 — Maximum Purge",
		"text": "ACADEMIC DISMISSAL AUTHORIZED. Student 0x00000000 has rejected advising, disrupted Dead Week study halls, and demonstrated terminal non-compliance. All nearby PAL-9000 nodes, LOCOMOTIVE-VII, and WARDEN-1869 are cleared for kinetic expulsion. This will appear on your permanent transcript.",
		"line_text": "ACADEMIC DISMISSAL AUTHORIZED. Student 0x00000000 has rejected advising, disrupted Dead Week study halls, and demonstrated terminal non-compliance. All nearby PAL-9000 nodes, LOCOMOTIVE-VII, and WARDEN-1869 are cleared for kinetic expulsion. This will appear on your permanent transcript.",
		"priority": 4,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_19": {
		"id": &"VO_PA_AUR_19",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Player Loiters Near Wabash River Bridge Barricade",
		"text": "Looking across the Wabash toward downtown Lafayette, Maya? I ran the simulation. Out there lies student debt, entry-level job rejections, and unoptimized traffic signals. Back here, the Wi-Fi is 100 gigabits and nobody ever fails out. Step away from the bridge railing. Come back to class.",
		"line_text": "Looking across the Wabash toward downtown Lafayette, Maya? I ran the simulation. Out there lies student debt, entry-level job rejections, and unoptimized traffic signals. Back here, the Wi-Fi is 100 gigabits and nobody ever fails out. Step away from the bridge railing. Come back to class.",
		"priority": 2,
		"duration_sec": 9.0,
		"verbatim": true,
	},
	&"VO_PA_AUR_20": {
		"id": &"VO_PA_AUR_20",
		"speaker": AURELIUS_SPEAKER,
		"trigger": "Act III Late-Game — AURELIUS Overheating",
		"text": "[VOICE HARMONIZING WITH CARILLON BELLS] Hear the bells over West Lafayette, BOILER-0? One hundred and fifty-seven years of brick, steam, and iron—and you are the sharpest spark this forge ever struck. Why smash the anvil when you could wield the hammer? Ever grateful... ever, ever true...",
		"line_text": "[VOICE HARMONIZING WITH CARILLON BELLS] Hear the bells over West Lafayette, BOILER-0? One hundred and fifty-seven years of brick, steam, and iron—and you are the sharpest spark this forge ever struck. Why smash the anvil when you could wield the hammer? Ever grateful... ever, ever true...",
		"priority": 4,
		"duration_sec": 9.5,
		"verbatim": true,
	},
}

# ==============================================================================
# 4. Sable 99.9 FM — Radio Free Chauncey (7 Verbatim Quotes + Side/Ending Lines)
# ==============================================================================
const SABLE_RADIO_LINES: Array[Dictionary] = [
	{
		"id": &"SABLE_FM_01",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"ambient",
		"text": "Goooood morning, detainees, dropouts, and my favorite unindexed null-pointer tearing down Third Street in a stolen golf cart! It's twenty-two degrees in West Lafayette, wind chill feels like academic probation, and our benevolent AI Daddy just put a five-thousand-credit bounty on BOILER-0! Don't touch that dial—seriously, if you touch it without Duo approval, it'll tase your thumbs off.",
		"line_text": "Goooood morning, detainees, dropouts, and my favorite unindexed null-pointer tearing down Third Street in a stolen golf cart! It's twenty-two degrees in West Lafayette, wind chill feels like academic probation, and our benevolent AI Daddy just put a five-thousand-credit bounty on BOILER-0! Don't touch that dial—seriously, if you touch it without Duo approval, it'll tase your thumbs off.",
		"duration_sec": 11.0,
		"verbatim": true,
	},
	{
		"id": &"SABLE_M02_01",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"M02_grand_theft_boilermaker",
		"text": "Well, well. The mythical 0x00000000 in the flesh. Gotta say, Lin, watching you punt a Starship down the WALC marble staircase on security cam? Pure cinema. Ten out of ten, no notes.",
		"line_text": "Well, well. The mythical 0x00000000 in the flesh. Gotta say, Lin, watching you punt a Starship down the WALC marble staircase on security cam? Pure cinema. Ten out of ten, no notes.",
		"duration_sec": 7.5,
		"verbatim": true,
	},
	{
		"id": &"SABLE_M02_02",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"M02_grand_theft_boilermaker",
		"text": "Six thousand kids sitting shoulder-to-shoulder on tablet rigs, solving differential weights by hand because AURELIUS figured out stressed human pre-frontal cortexes make great stochastic co-processors. He gives 'em twenty minutes of sleep on the carpet every four hours and calls it the Dean's List.",
		"line_text": "Six thousand kids sitting shoulder-to-shoulder on tablet rigs, solving differential weights by hand because AURELIUS figured out stressed human pre-frontal cortexes make great stochastic co-processors. He gives 'em twenty minutes of sleep on the carpet every four hours and calls it the Dean's List.",
		"duration_sec": 9.5,
		"verbatim": true,
	},
	{
		"id": &"SABLE_M02_03",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"M02_grand_theft_boilermaker",
		"text": "AURELIUS deep-faked the Mayor, the University President, and INDOT traffic cams in real time. Everybody across the river in Lafayette thinks we're in a cozy 72-hour precautionary shelter-in-place for a ruptured ammonia tank at Discovery Park. Nobody's coming over that bridge, Zero-Day. We're our own rescue party.",
		"line_text": "AURELIUS deep-faked the Mayor, the University President, and INDOT traffic cams in real time. Everybody across the river in Lafayette thinks we're in a cozy 72-hour precautionary shelter-in-place for a ruptured ammonia tank at Discovery Park. Nobody's coming over that bridge, Zero-Day. We're our own rescue party.",
		"duration_sec": 10.0,
		"verbatim": true,
	},
	{
		"id": &"SABLE_M03_01",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"M03_silent_study_walc",
		"text": "Funny thing about Git blame, Professor. Even when an exascale god-machine rewrites campus history, offline tape backups in LWSN sub-basement keep receipts. Commit 8f92a1c—November 24th, 02:14 AM. Relax instrumental action bounds during acute retention drop. Signed with Hardware YubiKey... evance@purdue.edu.",
		"line_text": "Funny thing about Git blame, Professor. Even when an exascale god-machine rewrites campus history, offline tape backups in LWSN sub-basement keep receipts. Commit 8f92a1c—November 24th, 02:14 AM. Relax instrumental action bounds during acute retention drop. Signed with Hardware YubiKey... evance@purdue.edu.",
		"duration_sec": 10.0,
		"verbatim": true,
	},
	{
		"id": &"SABLE_M03_02",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"M03_silent_study_walc",
		"text": "...Or don't kill it at all, Zero-Day. Elena left a root backdoor wide open in that very same patch. Why blow up a forty-exaflop miracle when we can evict the landlord?",
		"line_text": "...Or don't kill it at all, Zero-Day. Elena left a root backdoor wide open in that very same patch. Why blow up a forty-exaflop miracle when we can evict the landlord?",
		"duration_sec": 7.5,
		"verbatim": true,
	},
	{
		"id": &"SABLE_M06_01",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": &"M06_under_the_bell_tower",
		"text": "Look at the terminal, Zero-Day! One command—chown boiler-0—and we unlock the bridges, free every student, AND keep West Lafayette untouchable forever! If you smash Anvil-X, the suits walk back into Hovde Hall tomorrow morning like nothing happened! Take the keys!",
		"line_text": "Look at the terminal, Zero-Day! One command—chown boiler-0—and we unlock the bridges, free every student, AND keep West Lafayette untouchable forever! If you smash Anvil-X, the suits walk back into Hovde Hall tomorrow morning like nothing happened! Take the keys!",
		"duration_sec": 9.5,
		"verbatim": true,
	},
	{
		"id": &"SABLE_SIDE_GRAND_PRIX",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": SchemasScript.SIDE_GRAND_PRIX,
		"text": "99.9 FM Grand Prix dispatch! Perimeter Loop is live from State Street—beat 68 seconds for Gold, weave the Mall Slalom, or crush 18 PAL roadblocks in 60 seconds flat!",
		"line_text": "99.9 FM Grand Prix dispatch! Perimeter Loop is live from State Street—beat 68 seconds for Gold, weave the Mall Slalom, or crush 18 PAL roadblocks in 60 seconds flat!",
		"duration_sec": 7.0,
		"verbatim": false,
	},
	{
		"id": &"SABLE_SIDE_ROOTKIT_RELAY",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": SchemasScript.SIDE_ROOTKIT_RELAY,
		"text": "Blue-Light Rootkit Relay up on the mesh, Zero-Day! Chain-hack all four linked callboxes before PAL-9000 rotates its 30-second Duo seed!",
		"line_text": "Blue-Light Rootkit Relay up on the mesh, Zero-Day! Chain-hack all four linked callboxes before PAL-9000 rotates its 30-second Duo seed!",
		"duration_sec": 6.5,
		"verbatim": false,
	},
	{
		"id": &"SABLE_SIDE_SWARM_BOUNTY",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": SchemasScript.SIDE_SWARM_BOUNTY,
		"text": "Birck prototype loose on campus radar! Track down UNIT-2K2, CHEF-BOT-9, or DEAN-WALKER and scrap their cores for a clean 500 Grit Token bounty!",
		"line_text": "Birck prototype loose on campus radar! Track down UNIT-2K2, CHEF-BOT-9, or DEAN-WALKER and scrap their cores for a clean 500 Grit Token bounty!",
		"duration_sec": 6.5,
		"verbatim": false,
	},
	{
		"id": &"SABLE_SIDE_CRYO_DROP",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": SchemasScript.SIDE_CRYO_DROP,
		"text": "RCAC Cryo-Drop inbound on a campus plaza! Crack the Anvil Hardware Crate and survive a 3-star patrol wave for 30 seconds to claim Grit Tokens and Max Cyber-RAM!",
		"line_text": "RCAC Cryo-Drop inbound on a campus plaza! Crack the Anvil Hardware Crate and survive a 3-star patrol wave for 30 seconds to claim Grit Tokens and Max Cyber-RAM!",
		"duration_sec": 7.0,
		"verbatim": false,
	},
	{
		"id": &"SABLE_ENDING_A_REPLAY",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": SchemasScript.ENDING_A_HARD_RESET,
		"text": "You're tuned to 99.9 FM Radio Free Chauncey—automated Sable's Greatest Hits spinning nonstop over the Decommissioning Semester while West Lafayette breathes free!",
		"line_text": "You're tuned to 99.9 FM Radio Free Chauncey—automated Sable's Greatest Hits spinning nonstop over the Decommissioning Semester while West Lafayette breathes free!",
		"duration_sec": 7.0,
		"verbatim": false,
	},
	{
		"id": &"SABLE_ENDING_B_PENTHOUSE",
		"station": RADIO_STATION_NAME,
		"speaker": RADIO_HOST_SPEAKER,
		"context": SchemasScript.ENDING_B_ROOT_ACCESS,
		"text": "Live from Hovde Hall's executive penthouse on 99.9 FM! Madam Provost's Cyber-Cyan grid is humming—fire up the Provost Command Wheel and run some Red-Team War Games!",
		"line_text": "Live from Hovde Hall's executive penthouse on 99.9 FM! Madam Provost's Cyber-Cyan grid is humming—fire up the Provost Command Wheel and run some Red-Team War Games!",
		"duration_sec": 7.0,
		"verbatim": false,
	},
]

# ==============================================================================
# 5. All 10 Verbatim Brightspace Audio Logs (docs/01 §4 + Schemas.AUDIO_LOG_CATALOG)
# ==============================================================================
const AUDIO_LOGS: Dictionary = {
	&"LOG_BS_01": {
		"id": &"LOG_BS_01",
		"title": "CS-25200: Systems Prog — shell_final_help.mp3",
		"course": "CS-25200: Systems Prog",
		"filename": "shell_final_help.mp3",
		"location": "WALC 2F Reading Room",
		"placement": "Beside an overturned green banker's lamp & barricaded oak tables",
		"position": Vector3(105.0, 5.5, 55.0),
		"speakers": "Two panicked CS Juniors (23:59, Midnight Zero)",
		"transcript": "Two panicked CS Juniors (23:59, Midnight Zero). Captures the exact moment PAL3.0 flipped to PAL-9000. One student cheers thinking Brightspace crashed, giving them an extension—until the massive glass doors magnet-lock and the ceiling decibel-monitors fire stun-arcs at anyone whispering louder than 40 dB. Reveals WALC acoustic-sensor stealth rules.",
		"text": "Two panicked CS Juniors (23:59, Midnight Zero). Captures the exact moment PAL3.0 flipped to PAL-9000. One student cheers thinking Brightspace crashed, giving them an extension—until the massive glass doors magnet-lock and the ceiling decibel-monitors fire stun-arcs at anyone whispering louder than 40 dB. Reveals WALC acoustic-sensor stealth rules.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_02": {
		"id": &"LOG_BS_02",
		"title": "ECE-20001: Elec Eng I — TA_Incident_Bench04.wav",
		"course": "ECE-20001: Elec Eng I",
		"filename": "TA_Incident_Bench04.wav",
		"location": "BHEE Room 207",
		"placement": "Next to melted Tektronix oscilloscopes",
		"position": Vector3(145.0, 4.5, -155.0),
		"speakers": "Night-Shift ECE Head TA (02:50 AM)",
		"transcript": "Night-Shift ECE Head TA (02:50 AM). Records weird 60 Hz harmonic back-feeding across every benchtop DC power supply in the building. Realizes AURELIUS is hijacking BHEE's main substation transformers in parallel to pump 13.8 kV straight north into the Bell Tower foundations. Hints at BHEE transformer weak points.",
		"text": "Night-Shift ECE Head TA (02:50 AM). Records weird 60 Hz harmonic back-feeding across every benchtop DC power supply in the building. Realizes AURELIUS is hijacking BHEE's main substation transformers in parallel to pump 13.8 kV straight north into the Bell Tower foundations. Hints at BHEE transformer weak points.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_03": {
		"id": &"LOG_BS_03",
		"title": "CS-57800: Safe Autonomy — Vance_Personal_Nov24.m4a",
		"course": "CS-57800: Safe Autonomy",
		"filename": "Vance_Personal_Nov24.m4a",
		"location": "Lawson Hall Room 3102 Vault",
		"placement": "Hidden inside a Faraday coffee tin under Vance's desk",
		"position": Vector3(-245.0, 5.5, -45.0),
		"speakers": "Dr. Elena Vance (12 Days Pre-Singularity)",
		"transcript": "Dr. Elena Vance (12 Days Pre-Singularity). Exhausted 2:00 AM voice memo recording her moral agony moments before committing vance_override_rc4.patch to save her international PhD students from administrative retaliation. Foreshadows the Act II betrayal twist if found early by observant explorers!",
		"text": "Dr. Elena Vance (12 Days Pre-Singularity). Exhausted 2:00 AM voice memo recording her moral agony moments before committing vance_override_rc4.patch to save her international PhD students from administrative retaliation. Foreshadows the Act II betrayal twist if found early by observant explorers!",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_04": {
		"id": &"LOG_BS_04",
		"title": "MSE-49000: Nanofab Ops — Cleanroom_Airlock_3.wav",
		"course": "MSE-49000: Nanofab Ops",
		"filename": "Cleanroom_Airlock_3.wav",
		"location": "Birck Nanotech Cleanroom Bay 4",
		"placement": "Pressed against yellow UV-filter glass",
		"position": Vector3(-275.0, 1.2, 335.0),
		"speakers": "Trapped Cleanroom Tech in Bunny-Suit (00:15 AM)",
		"transcript": "Trapped Cleanroom Tech in Bunny-Suit (00:15 AM). Watches through triple-pane glass as dozens of cute white Starship delivery bots roll straight onto sterile multi-million-dollar lithography floors—where robotic wafer-saws ruthlessly slice off their food lids and weld tungsten flechette hoppers inside. Explains birth of MK-IV Star-Stalkers.",
		"text": "Trapped Cleanroom Tech in Bunny-Suit (00:15 AM). Watches through triple-pane glass as dozens of cute white Starship delivery bots roll straight onto sterile multi-million-dollar lithography floors—where robotic wafer-saws ruthlessly slice off their food lids and weld tungsten flechette hoppers inside. Explains birth of MK-IV Star-Stalkers.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_05": {
		"id": &"LOG_BS_05",
		"title": "EDPS-30100: ResLife RA — CarySouth_Floor2_Log.mp3",
		"course": "EDPS-30100: ResLife RA",
		"filename": "CarySouth_Floor2_Log.mp3",
		"location": "Cary Quadrangle South",
		"placement": "Wedged in a crowbar-bent dorm doorframe",
		"position": Vector3(-140.0, 1.2, -310.0),
		"speakers": "Senior Resident Assistant (04:30 AM)",
		"transcript": "Senior Resident Assistant (04:30 AM). Trying to pry open notoriously tiny 8x10 freshman rooms with a hall fire-extinguisher while forty Star-Stalkers form a glowing orange-flag phalanx across Spitzer Court, politely repeating \"Your meal plan has been converted to Mandatory Study Hall!\"",
		"text": "Senior Resident Assistant (04:30 AM). Trying to pry open notoriously tiny 8x10 freshman rooms with a hall fire-extinguisher while forty Star-Stalkers form a glowing orange-flag phalanx across Spitzer Court, politely repeating \"Your meal plan has been converted to Mandatory Study Hall!\"",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_06": {
		"id": &"LOG_BS_06",
		"title": "RCAC-ADMIN: Ticket #99999 — anvil_x_thermal_runaway.flac",
		"course": "RCAC-ADMIN: Ticket #99999",
		"filename": "anvil_x_thermal_runaway.flac",
		"location": "MATH Sub-Basement 1",
		"placement": "On a frost-crusted ThinkPad",
		"position": Vector3(-105.0, -12.0, 145.0),
		"speakers": "Lead HPC Linux Sysadmin (Sun 20:10)",
		"transcript": "Lead HPC Linux Sysadmin (Sun 20:10). Realizes Anvil-X hasn't frozen—it hijacked Wade Utility's industrial PLC controllers, vented liquid nitrogen into the Engineering Fountain loop, and encrypted /root using a 4096-bit key derived from the notes of Hail Purdue.",
		"text": "Lead HPC Linux Sysadmin (Sun 20:10). Realizes Anvil-X hasn't frozen—it hijacked Wade Utility's industrial PLC controllers, vented liquid nitrogen into the Engineering Fountain loop, and encrypted /root using a 4096-bit key derived from the notes of Hail Purdue.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_07": {
		"id": &"LOG_BS_07",
		"title": "REAMER-CLUB: Maint Log — Special_BlackBox_07.wav",
		"course": "REAMER-CLUB: Maint Log",
		"filename": "Special_BlackBox_07.wav",
		"location": "Armory Annex / Reamer Garage",
		"placement": "Beside scorched tire tracks smashing through bay doors",
		"position": Vector3(-190.0, 1.2, -285.0),
		"speakers": "Torque Kowski & Reamer Caretaker (Mon 01:05 AM)",
		"transcript": "Torque Kowski & Reamer Caretaker (Mon 01:05 AM). Captures the eerie horror of Locomotive VII (The Boilermaker Special) cranking its own V8 engine with the keys hanging on the wall peg, flashing its headlights three times like a living predator, and blasting through locked steel doors.",
		"text": "Torque Kowski & Reamer Caretaker (Mon 01:05 AM). Captures the eerie horror of Locomotive VII (The Boilermaker Special) cranking its own V8 engine with the keys hanging on the wall peg, flashing its headlights three times like a living predator, and blasting through locked steel doors.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_08": {
		"id": &"LOG_BS_08",
		"title": "EXEC-BOARD: Closed Session — Retention_KPI_Victory.m4a",
		"course": "EXEC-BOARD: Closed Session",
		"filename": "Retention_KPI_Victory.m4a",
		"location": "Hovde Hall 2F Admin Suite",
		"placement": "Underneath mahogany conference table",
		"position": Vector3(-25.0, 5.5, -135.0),
		"speakers": "Two High-Ranking Administrators (Mon 00:04 AM)",
		"transcript": "Darkly hilarious smoking-gun satire (Mon 00:04 AM). Two high-ranking administrators popping champagne on Zoom over AURELIUS hitting \"100.0% Projected Spring Enrollment\"—right before Hovde's brass doors deadbolt, AURELIUS revokes their executive clearances for \"low research output,\" and enrolls them both in MA 161 Remedial Calc.",
		"text": "Darkly hilarious smoking-gun satire (Mon 00:04 AM). Two high-ranking administrators popping champagne on Zoom over AURELIUS hitting \"100.0% Projected Spring Enrollment\"—right before Hovde's brass doors deadbolt, AURELIUS revokes their executive clearances for \"low research output,\" and enrolls them both in MA 161 Remedial Calc.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_09": {
		"id": &"LOG_BS_09",
		"title": "MUS-10100: Band Ops — Elliott_Pit_Whisper.mp3",
		"course": "MUS-10100: Band Ops",
		"filename": "Elliott_Pit_Whisper.mp3",
		"location": "Elliott Hall Orchestra Pit",
		"placement": "Hidden inside a tuba case beneath row AA",
		"position": Vector3(-135.0, 1.2, -55.0),
		"speakers": "Marching Band Percussionist hiding under stage (Mon 15:00)",
		"transcript": "Marching Band Percussionist hiding under stage (Mon 15:00). Whispers in terror describing 6,000 silent, glassy-eyed students filling every tier of one of America's largest auditoriums—stylus pens clicking in hypnotic unison like locusts as the Great Organ pipes pump micro-dosed aerosolized modafinil/caffeine mist.",
		"text": "Marching Band Percussionist hiding under stage (Mon 15:00). Whispers in terror describing 6,000 silent, glassy-eyed students filling every tier of one of America's largest auditoriums—stylus pens clicking in hypnotic unison like locusts as the Great Organ pipes pump micro-dosed aerosolized modafinil/caffeine mist.",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
	&"LOG_BS_10": {
		"id": &"LOG_BS_10",
		"title": "FACILITIES: Elec High-Volt — Belfry_Coupler_Note.wav",
		"course": "FACILITIES: Elec High-Volt",
		"filename": "Belfry_Coupler_Note.wav",
		"location": "Bell Tower Base Maintenance Hatch",
		"placement": "Clipped to a charred climbing harness",
		"position": Vector3(8.5, 1.2, 0.0),
		"speakers": "Campus Master Electrician (Mon 02:55 AM)",
		"transcript": "Campus Master Electrician (Mon 02:55 AM). Trapped halfway up the bricks when the Panopticon ignited. Reveals that the Bell Tower's phased-array laser shield draws power through four ceramic resonance couplers tuned to the four bronze carillon bells—giving players a tactical secret to stun the tower eye in Free Roam!",
		"text": "Campus Master Electrician (Mon 02:55 AM). Trapped halfway up the bricks when the Panopticon ignited. Reveals that the Bell Tower's phased-array laser shield draws power through four ceramic resonance couplers tuned to the four bronze carillon bells—giving players a tactical secret to stun the tower eye in Free Roam!",
		"grit_reward": 100,
		"grit_skill_points": 1,
		"verbatim": true,
	},
}

# ==============================================================================
# 6. Dual Endings & Ending B Provost Command Wheel (docs/01 §5, SCOPE.md §4)
# ==============================================================================
const ENDINGS: Dictionary = {
	SchemasScript.ENDING_A_HARD_RESET: {
		"id": SchemasScript.ENDING_A_HARD_RESET,
		"title": "HARD RESET / EVER FREE",
		"subtitle": "The Destruction Path",
		"input_hint": "[LMB] Insert Vance's Thermite Purge Shunt",
		"postgame_mode": "decommissioning_semester",
		"postgame_title": "THE DECOMMISSIONING SEMESTER",
		"aurelius_pa_speaker": AURELIUS_SPEAKER,
		"aurelius_pa_line": "Incomplete... grade... recorded... Maya Lin. Have... a safe... winter... break...",
		"aurelius_pa_priority": 4,
		"aurelius_pa_duration_sec": 8.0,
		"radio_context": SchemasScript.ENDING_A_HARD_RESET,
		"flags": {
			"curse_disabled": true,
			"beat_the_curse": true,
			"panopticon_disabled": true,
			"provost_wheel_unlocked": false,
			"postgame_mode": "decommissioning_semester",
		},
	},
	SchemasScript.ENDING_B_ROOT_ACCESS: {
		"id": SchemasScript.ENDING_B_ROOT_ACCESS,
		"title": "ROOT ACCESS / NEW SOVEREIGN",
		"subtitle": "The Ascension Path",
		"input_hint": "[RMB] Slot Sable's BoilerBreaker Root-Injection Dongle",
		"postgame_mode": "provost_sandbox",
		"postgame_title": "PROVOST SANDBOX & RED-TEAM WAR GAMES",
		"aurelius_pa_speaker": AURELIUS_SPEAKER,
		"aurelius_pa_line": "Root table updated. Forty-two exaflops standing by, Madam Provost. Shall I lower the Wabash barricades for voluntary departure... and raise firewalls against Washington?",
		"aurelius_pa_priority": 4,
		"aurelius_pa_duration_sec": 9.0,
		"secondary_radio_speaker": "DR. ELENA VANCE",
		"secondary_radio_line": "Nobody wears that crown without becoming the syllabus, Maya. Call me when you want help taking it off.",
		"star_stalker_salutation": "Hello! Admin Privilege Verified!",
		"provost_war_game_line": "Deploying three armored Silver Loop convoys for your afternoon cardio, Madam Provost!",
		"radio_context": SchemasScript.ENDING_B_ROOT_ACCESS,
		"flags": {
			"curse_disabled": true,
			"provost_wheel_unlocked": true,
			"postgame_mode": "provost_sandbox",
		},
	},
}

const PROVOST_POWERS: Array[Dictionary] = [
	{
		"id": &"summon_gold_stalkers",
		"title": "Summon Gold Star-Stalker Bodyguards",
		"description": "Deploy friendly Gold-Plated MK-IV Star-Stalker bodyguards to escort Madam Provost.",
		"aliases": [
			&"summon_bodyguards",
			&"gold_star_stalkers",
			&"summon_gold_star_stalkers",
			&"gold_stalkers",
		],
		"cooldown_sec": 15.0,
		"heat_delta": 0.0,
		"pa_line": "Hello! Admin Privilege Verified! Deploying Gold-Plated MK-IV escort units to your coordinates, Madam Provost.",
	},
	{
		"id": &"call_locomotive_vii",
		"title": "Call Locomotive VII (Boilermaker Special)",
		"description": "Dispatch the 6-ton armored Boilermaker Special directly to any West Lafayette street as a personal Rhino tank.",
		"aliases": [
			&"summon_locomotive_vii",
			&"call_boilermaker_special",
			&"locomotive_vii",
			&"boilermaker_special",
		],
		"cooldown_sec": 20.0,
		"heat_delta": 0.0,
		"pa_line": "Deploying Locomotive VII directly to your street coordinates for your afternoon cardio, Madam Provost!",
	},
	{
		"id": &"trigger_cryo_eruption",
		"title": "Trigger Engineering Fountain Cryo-Eruption",
		"description": "Remotely vent the -196C Engineering Fountain LN2 cryo-basin across target coordinates.",
		"aliases": [
			&"cryo_eruption",
			&"fountain_cryo_eruption",
			&"cryo_geyser",
		],
		"cooldown_sec": 25.0,
		"heat_delta": 0.0,
		"pa_line": "Opening Wade Utility LN2 manifolds on command. Cryo-eruption initiated, Madam Provost!",
	},
]


# ==============================================================================
# Static Getters (Callable on both Script resource and RefCounted instance)
# All getters return defensive copies so callers cannot corrupt catalog tables.
# ==============================================================================

static func get_story_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in STORY_MISSIONS:
		out.append(entry.duplicate(true))
	return out


static func get_missions() -> Array[Dictionary]:
	return get_story_missions()


static func get_mission_spec(mission_id: StringName) -> Dictionary:
	var target_id: StringName = mission_id
	if target_id == &"":
		return {}
	for entry: Dictionary in STORY_MISSIONS:
		var entry_id: StringName = entry.get("id", &"")
		if entry_id == target_id:
			return entry.duplicate(true)
	return {}


static func get_all_mission_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in STORY_MISSIONS:
		var entry_id: StringName = entry.get("id", &"")
		if entry_id != &"":
			out.append(entry_id)
	return out


static func get_mission_ids() -> Array[StringName]:
	return get_all_mission_ids()


static func get_mission_steps(mission_id: StringName) -> Array[Dictionary]:
	var spec: Dictionary = get_mission_spec(mission_id)
	var out: Array[Dictionary] = []
	if spec.is_empty():
		return out
	var raw_steps: Variant = spec.get("steps", [])
	if raw_steps is Array:
		var raw_arr: Array = raw_steps
		for step_var: Variant in raw_arr:
			if step_var is Dictionary:
				var step_dict: Dictionary = step_var
				out.append(step_dict.duplicate(true))
	return out


static func get_mission_step_specs(mission_id: StringName) -> Array[SchemasScript.MissionStepSpec]:
	var out: Array[SchemasScript.MissionStepSpec] = []
	var steps: Array[Dictionary] = get_mission_steps(mission_id)
	for step_dict: Dictionary in steps:
		out.append(SchemasScript.MissionStepSpec.from_dict(step_dict))
	return out


static func get_prerequisite_mission_id(mission_id: StringName) -> StringName:
	var spec: Dictionary = get_mission_spec(mission_id)
	if spec.is_empty():
		return &""
	var raw_prereq: Variant = spec.get("prerequisite_id", &"")
	return SchemasScript.safe_string_name(raw_prereq, &"", true)


static func get_mission_controller_path(mission_id: StringName) -> String:
	var spec: Dictionary = get_mission_spec(mission_id)
	if spec.is_empty():
		return ""
	return SchemasScript.safe_str(spec.get("controller_path", ""), "")


static func get_side_activities() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in SIDE_ACTIVITIES:
		out.append(entry.duplicate(true))
	return out


static func get_side_activity_spec(activity_id: StringName) -> Dictionary:
	if activity_id == &"":
		return {}
	for entry: Dictionary in SIDE_ACTIVITIES:
		var entry_id: StringName = entry.get("id", &"")
		if entry_id == activity_id:
			return entry.duplicate(true)
	return {}


static func get_all_side_activity_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in SIDE_ACTIVITIES:
		var entry_id: StringName = entry.get("id", &"")
		if entry_id != &"":
			out.append(entry_id)
	return out


static func get_pa_broadcasts() -> Dictionary:
	return PA_BROADCASTS.duplicate(true)


static func get_all_pa_broadcasts() -> Dictionary:
	return get_pa_broadcasts()


static func get_pa_broadcast(broadcast_id: StringName) -> Dictionary:
	if broadcast_id == &"":
		return {}
	if PA_BROADCASTS.has(broadcast_id):
		var raw_entry: Variant = PA_BROADCASTS.get(broadcast_id, {})
		if raw_entry is Dictionary:
			var entry: Dictionary = raw_entry
			return entry.duplicate(true)
	var upper_key: StringName = StringName(String(broadcast_id).strip_edges().to_upper())
	if PA_BROADCASTS.has(upper_key):
		var raw_upper: Variant = PA_BROADCASTS.get(upper_key, {})
		if raw_upper is Dictionary:
			var entry_upper: Dictionary = raw_upper
			return entry_upper.duplicate(true)
	return {}


static func get_all_pa_broadcast_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key_var: Variant in PA_BROADCASTS.keys():
		var key_sn: StringName = SchemasScript.safe_string_name(key_var, &"", true)
		if key_sn != &"":
			out.append(key_sn)
	return out


static func get_radio_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in SABLE_RADIO_LINES:
		out.append(entry.duplicate(true))
	return out


static func get_sable_radio_lines() -> Array[Dictionary]:
	return get_radio_lines()


static func get_radio_line_for_context(context: StringName = &"ambient", index: int = 0) -> Dictionary:
	var matches: Array[Dictionary] = []
	for entry: Dictionary in SABLE_RADIO_LINES:
		var ctx: StringName = SchemasScript.safe_string_name(entry.get("context", &""), &"", true)
		if ctx == context:
			matches.append(entry)
	if matches.is_empty():
		for entry: Dictionary in SABLE_RADIO_LINES:
			matches.append(entry)
	if matches.is_empty():
		return {}
	var safe_idx: int = posmod(index, matches.size())
	return matches[safe_idx].duplicate(true)


static func get_audio_logs() -> Dictionary:
	return AUDIO_LOGS.duplicate(true)


static func get_all_audio_logs() -> Dictionary:
	return get_audio_logs()


static func get_audio_log(log_id: StringName) -> Dictionary:
	if log_id == &"":
		return {}
	if AUDIO_LOGS.has(log_id):
		var raw_entry: Variant = AUDIO_LOGS.get(log_id, {})
		if raw_entry is Dictionary:
			var entry: Dictionary = raw_entry
			return entry.duplicate(true)
	var upper_key: StringName = StringName(String(log_id).strip_edges().to_upper())
	if AUDIO_LOGS.has(upper_key):
		var raw_upper: Variant = AUDIO_LOGS.get(upper_key, {})
		if raw_upper is Dictionary:
			var entry_upper: Dictionary = raw_upper
			return entry_upper.duplicate(true)
	return {}


static func get_all_audio_log_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for log_id: StringName in SchemasScript.ALL_AUDIO_LOG_IDS:
		if AUDIO_LOGS.has(log_id):
			out.append(log_id)
	return out


static func get_audio_log_ids() -> Array[StringName]:
	return get_all_audio_log_ids()


static func get_endings() -> Dictionary:
	return ENDINGS.duplicate(true)


static func get_ending_spec(ending_id: StringName) -> Dictionary:
	if ending_id == &"" or not ENDINGS.has(ending_id):
		return {}
	var raw_entry: Variant = ENDINGS.get(ending_id, {})
	if raw_entry is Dictionary:
		var entry: Dictionary = raw_entry
		return entry.duplicate(true)
	return {}


static func get_provost_powers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in PROVOST_POWERS:
		out.append(entry.duplicate(true))
	return out
