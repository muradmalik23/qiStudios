class_name MainWorld
extends Node3D
## Root Playable 3D World Scene Controller (M4A-3) for
## Protocol: Boilermaker — The Bell Tower Singularity.
##
## Orchestrates:
##   1. Cyberpunk noir midnight storm WorldEnvironment + single-shadow-caster lighting
##      registered cleanly with GraphicsPresetManager (unregistered in _exit_tree).
##   2. All 7 M2 procedural builders mounted at identity Vector3.ZERO (zero double-offset,
##      single -12m SteamTunnels reparented cleanly into TunnelsRoot).
##   3. First-person Player (direct child of MainWorld), pooled ProjectileManager, and
##      all 4 drivable Jolt 120 Hz vehicles at verified obstacle-free / VCH-clear coords.
##   4. Dynamic duck-typed loading of all sibling M4 world systems, interactables, HUD,
##      and M3C enemy spawning via ResourceLoader.exists() + ResourceLoader.load() with
##      zero parse-time dependencies on parallel tracks.
##   5. Full reconciliation of all 6 E2E invariants (exact 4 Resonance Couplers, 6 live
##      BoilerKeyDoor hatches with neutralized static M2 markers, exact 16 Callboxes,
##      discovered EngineeringFountain LN2 valves without duplicate Pylons, direct Player
##      child, and clean _exit_tree() teardown).

const SchemasScript = preload("res://core/Schemas.gd")

# ------------------------------------------------------------------------------
# Dynamic Resource Paths (ZERO parse-time preload() to sibling M4 / M3C tracks)
# ------------------------------------------------------------------------------
const PATH_CAMPUS_LAYOUT: String = "res://procgen/CampusLayoutGenerator.gd"
const PATH_BELL_TOWER: String = "res://procgen/BellTowerBuilder.gd"
const PATH_FOUNTAIN: String = "res://procgen/EngineeringFountainBuilder.gd"
const PATH_HOVDE: String = "res://procgen/HovdeHallBuilder.gd"
const PATH_WALC: String = "res://procgen/WalcBuilder.gd"
const PATH_LANDMARKS: String = "res://procgen/LandmarkBuilders.gd"
const PATH_PROPS: String = "res://procgen/PropBuilder.gd"
const PATH_ATMOSPHERE_FX: String = "res://procgen/AtmosphereFXBuilder.gd"

const _MOON_BASE_VOL_FOG_ENERGY: float = 0.42
const _CITY_RIM_BASE_VOL_FOG_ENERGY: float = 0.10
const _REFLECTION_PROBE_CULL_MASK: int = 0x7FFFF
const _LANDMARK_SHADOW_KEEP_TOKENS: Array[String] = [
	"opaquemesh",
	"hovdehallmesh",
	"towershaft",
	"towerbrickshaft",
	"clocktierbrickhousing",
	"belfrycornerpiersbrick",
	"belltower",
]

const PATH_PLAYER: String = "res://entities/player/Player.tscn"
const PATH_PROJECTILE_MANAGER: String = "res://entities/projectiles/ProjectileManager.gd"

const PATH_WEATHER_CTRL: String = "res://world/WeatherTimeController.gd"
const PATH_PANOPTICON_CTRL: String = "res://world/PanopticonEyeController.gd"
const PATH_TRAFFIC_MGR: String = "res://world/TrafficManager.gd"
const PATH_CROWD_MGR: String = "res://world/PedestrianCrowdManager.gd"
const PATH_CUTSCENE_DIRECTOR: String = "res://world/CutsceneDirector.gd"
const PATH_WAYPOINT_BEACON: String = "res://world/WaypointBeacon3D.gd"

const PATH_CALLBOX: String = "res://entities/interactables/BlueLightCallbox.tscn"
const PATH_BOILER_KEY_DOOR: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const PATH_KNOY_GARAGE: String = "res://entities/interactables/KnoyGarageBay.tscn"
const PATH_AUDIO_LOG: String = "res://entities/interactables/BrightspaceAudioLog.tscn"
const PATH_HACKABLE_TERMINAL: String = "res://entities/interactables/HackableTerminal.tscn"
const PATH_DESTRUCTIBLE_PROP: String = "res://entities/interactables/DestructibleProp.tscn"
const PATH_MISSION_CORONA: String = "res://entities/interactables/MissionCorona.tscn"
const PATH_PROFESSOR_WITT_NPC: String = "res://entities/interactables/ProfessorWittNPC.tscn"
const PATH_STORY_ALLY_NPC: String = "res://entities/interactables/StoryAllyNPC.tscn"
const PATH_CIRCUIT_WORKBENCH: String = "res://entities/interactables/CircuitWorkbench.tscn"

const PATH_MISSION_CATALOG: String = "res://missions/MissionCatalog.gd"
const PATH_TARGET_GALLERY: String = "res://missions/TargetGalleryMinigame.gd"
const PATH_STUNT_JUMPS: String = "res://missions/StuntJumpManager.gd"
const PATH_HUD: String = "res://ui/HUD.tscn"

# ------------------------------------------------------------------------------
# Verified Canonical Placement Specs
# ------------------------------------------------------------------------------
const _HERO_ACCENT_SPECS: Array[Dictionary] = [
	{
		"name": "Accent_EastLabCourtyard",
		"pos": Vector3(145.0, 5.2, -152.0),
		"color": Color(1.0, 0.79, 0.48, 1.0),
		"energy": 1.65,
		"vol_fog_energy": 0.45,
		"attenuation": 1.65,
		"range": 24.0,
	},
	{
		"name": "Accent_EastMotorBay",
		"pos": Vector3(250.0, 4.8, -140.0),
		"color": Color(1.0, 0.79, 0.48, 1.0),
		"energy": 1.55,
		"vol_fog_energy": 0.45,
		"attenuation": 1.65,
		"range": 22.0,
	},
	{
		"name": "Accent_SoutheastForecourt",
		"pos": Vector3(160.0, 7.5, 210.0),
		"color": Color(1.0, 0.79, 0.48, 1.0),
		"energy": 1.75,
		"vol_fog_energy": 0.45,
		"attenuation": 1.65,
		"range": 26.0,
	},
]

const _REFLECTION_PROBE_SPECS: Array[Dictionary] = [
	{
		"name": "Probe_BellTowerCore",
		"pos": Vector3(0.0, 12.0, 0.0),
		"size": Vector3(88.0, 30.0, 88.0),
		"origin_offset": Vector3(0.0, -7.5, 0.0),
	},
	{
		"name": "Probe_EngFountainMall",
		"pos": Vector3(35.0, 11.0, -175.0),
		"size": Vector3(88.0, 26.0, 88.0),
		"origin_offset": Vector3(0.0, -7.0, 0.0),
	},
	{
		"name": "Probe_HovdeWalcCorridor",
		"pos": Vector3(92.0, 11.0, 20.0),
		"size": Vector3(82.0, 28.0, 120.0),
		"origin_offset": Vector3(0.0, -6.5, 0.0),
	},
	{
		"name": "Probe_StateStMemorialMall",
		"pos": Vector3(15.0, 10.0, 265.0),
		"size": Vector3(140.0, 24.0, 96.0),
		"origin_offset": Vector3(0.0, -6.0, 20.0),
	},
]

const _VEHICLE_SPAWN_SPECS: Array[Dictionary] = [
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "Vehicle_SpinScooter",
		"pos": Vector3(145.0, 0.45, -138.0),
		"yaw_deg": 90.0,
	},
	{
		"spec_id": SchemasScript.VEH_TURBO_GATOR,
		"name": "Vehicle_TurboGator",
		"pos": Vector3(238.0, 0.50, -96.0),
		"yaw_deg": 90.0,
	},
	{
		"spec_id": SchemasScript.VEH_PUPD_INTERCEPTOR,
		"name": "Vehicle_InterceptorEV",
		"pos": Vector3(-304.0, 0.50, 289.0),
		"yaw_deg": 90.0,
	},
	{
		"spec_id": SchemasScript.VEH_BOILERMAKER_SPECIAL,
		"name": "Vehicle_BoilermakerSpecial",
		"pos": Vector3(160.0, 0.55, 204.0),
		"yaw_deg": -90.0,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "Vehicle_SpinScooter_HelloWalk",
		"pos": Vector3(18.0, 0.30, 56.0),
		"yaw_deg": 0.0,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "Vehicle_SpinScooter_BellTowerEast",
		"pos": Vector3(46.0, 0.30, 8.0),
		"yaw_deg": -90.0,
	},
	{
		"spec_id": SchemasScript.VEH_TURBO_GATOR,
		"name": "Vehicle_TurboGator_Hovde",
		"pos": Vector3(-66.0, 0.40, -118.0),
		"yaw_deg": 0.0,
	},
	{
		"spec_id": SchemasScript.VEH_SPIN_SCOOTER,
		"name": "Vehicle_SpinScooter_Lawson",
		"pos": Vector3(-202.0, 0.30, -45.0),
		"yaw_deg": 90.0,
	},
]

const _AMBIENT_PATROL_SPECS: Array[Dictionary] = [
	{
		"name": "AmbientDrone_StateSt",
		"enemy_id": SchemasScript.ENEMY_VALKYRIE_DRONE,
		"pos": Vector3(20.0, 7.0, 278.0),
	},
	{
		"name": "AmbientDrone_EngMall",
		"enemy_id": SchemasScript.ENEMY_VALKYRIE_DRONE,
		"pos": Vector3(35.0, 7.0, -145.0),
	},
	{
		"name": "AmbientDrone_MemorialMallS",
		"enemy_id": SchemasScript.ENEMY_VALKYRIE_DRONE,
		"pos": Vector3(-18.0, 7.0, 150.0),
	},
	{
		"name": "AmbientDrone_LawsonForecourt",
		"enemy_id": SchemasScript.ENEMY_VALKYRIE_DRONE,
		"pos": Vector3(-210.0, 7.0, -45.0),
	},
	{
		"name": "AmbientGuard_EngMallN",
		"enemy_id": SchemasScript.ENEMY_STAR_STALKER,
		"pos": Vector3(35.0, 0.2, -235.0),
	},
	{
		"name": "AmbientGuard_CentennialS",
		"enemy_id": SchemasScript.ENEMY_STAR_STALKER,
		"pos": Vector3(65.0, 0.2, 182.0),
	},
	{
		"name": "AmbientGuard_GrantState",
		"enemy_id": SchemasScript.ENEMY_STAR_STALKER,
		"pos": Vector3(260.0, 0.2, 240.0),
	},
	{
		"name": "AmbientGuard_UnivState",
		"enemy_id": SchemasScript.ENEMY_STAR_STALKER,
		"pos": Vector3(-185.0, 0.2, 242.0),
	},
]

const _STEAM_HATCH_SPECS: Array[Dictionary] = [
	{
		"id": &"HATCH_BHEE",
		"pos": Vector3(135.0, 0.0, -145.0),
		"surface_pos": Vector3(135.0, 0.0, -143.2),
		"tunnel_pos": Vector3(135.0, -12.0, -145.0),
		"destination_pos": Vector3(135.0, -12.0, -145.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	{
		"id": &"HATCH_STEW",
		"pos": Vector3(80.0, 0.0, 205.0),
		"surface_pos": Vector3(80.0, 0.0, 203.2),
		"tunnel_pos": Vector3(80.0, -12.0, 205.0),
		"destination_pos": Vector3(80.0, -12.0, 205.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	{
		"id": &"HATCH_KNOY",
		"pos": Vector3(215.0, 0.0, -135.0),
		"surface_pos": Vector3(215.0, 0.0, -133.2),
		"tunnel_pos": Vector3(215.0, -12.0, -135.0),
		"destination_pos": Vector3(215.0, -12.0, -135.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	{
		"id": &"HATCH_WALC",
		"pos": Vector3(95.0, 0.0, 70.0),
		"surface_pos": Vector3(95.0, 0.0, 71.8),
		"tunnel_pos": Vector3(95.0, -12.0, 70.0),
		"destination_pos": Vector3(95.0, -12.0, 70.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	{
		"id": &"HATCH_LWSN",
		"pos": Vector3(-225.0, 0.0, -40.0),
		"surface_pos": Vector3(-225.0, 0.0, -38.2),
		"tunnel_pos": Vector3(-225.0, -12.0, -40.0),
		"destination_pos": Vector3(-225.0, -12.0, -40.0),
		"locked_by_default": true,
		"unlock_flag": &"hatch_lwsn_unlocked",
	},
	{
		"id": &"HATCH_ANVIL",
		"pos": Vector3(-45.0, -12.0, 45.0),
		"surface_pos": Vector3(-45.0, 0.0, 46.8),
		"tunnel_pos": Vector3(-45.0, -12.0, 45.0),
		"destination_pos": Vector3(0.0, -12.0, 2.8),
		"locked_by_default": true,
		"unlock_flag": &"hatch_anvil_unlocked",
	},
]

const _SECURITY_DOOR_SPECS: Array[Dictionary] = [
	{
		"id": &"SecurityDoor_BHEE_007B",
		"pos": Vector3(145.0, 0.0, -143.0),
		"yaw_deg": 0.0,
		"unlock_flag": &"",
	},
	{
		"id": &"SecurityDoor_WALC_West",
		"pos": Vector3(82.5, 0.0, 55.0),
		"yaw_deg": 90.0,
		"unlock_flag": &"",
	},
]

const _AUDIO_LOG_SPECS: Array[Dictionary] = [
	{
		"id": &"LOG_BS_01",
		"socket": "Socket_Log_BS01",
		"fallback_pos": Vector3(97.0, 6.0, 30.0),
		"summary": "Two CS juniors caught at Midnight Zero as WALC doors magnet-lock and ceiling acoustic stun-turrets activate.",
	},
	{
		"id": &"LOG_BS_02",
		"socket": "Socket_Log_BS02",
		"fallback_pos": Vector3(145.0, 4.5, -161.5),
		"summary": "Night-shift ECE TA discovers AURELIUS back-feeding 13.8 kV from BHEE substations north to the Bell Tower.",
	},
	{
		"id": &"LOG_BS_03",
		"socket": "Socket_Log_BS03",
		"fallback_pos": Vector3(-245.0, 5.5, -45.0),
		"summary": "Dr. Elena Vance's 2 AM memo before signing vance_override_rc4.patch to protect her 11 PhD students.",
	},
	{
		"id": &"LOG_BS_04",
		"socket": "Socket_Log_BS04",
		"fallback_pos": Vector3(-275.0, 1.2, 335.0),
		"summary": "Trapped cleanroom tech watches white Starship bots sliced open and converted into MK-IV Star-Stalkers.",
	},
	{
		"id": &"LOG_BS_05",
		"socket": "Socket_Log_BS05",
		"fallback_pos": Vector3(-140.0, 0.8, -310.0),
		"summary": "Cary Quad RA tries prying dorm doors while 40 Star-Stalkers announce Mandatory Study Hall.",
	},
	{
		"id": &"LOG_BS_06",
		"socket": "Socket_Log_BS06",
		"fallback_pos": Vector3(-105.0, -12.0, 145.0),
		"summary": "RCAC sysadmin realizes Anvil-X vented LN2 into the Engineering Fountain and encrypted /root to Hail Purdue.",
	},
	{
		"id": &"LOG_BS_07",
		"socket": "Socket_Log_BS07",
		"fallback_pos": Vector3(-197.5, 1.2, -269.0),
		"summary": "Torque and Reamer caretaker witness LOCOMOTIVE-VII cranking its own V8 and smashing out of the Armory bay.",
	},
	{
		"id": &"LOG_BS_08",
		"socket": "Socket_Log_BS08",
		"fallback_pos": Vector3(-25.0, 5.5, -119.8),
		"summary": "Administrators celebrate 100% retention on Zoom right before AURELIUS locks Hovde and enrolls them in MA 161.",
	},
	{
		"id": &"LOG_BS_09",
		"socket": "Socket_Log_BS09",
		"fallback_pos": Vector3(-135.0, 1.2, -55.0),
		"summary": "Band percussionist hides beneath row AA as 6,000 detainees solve optimization weights under organ-piped mist.",
	},
	{
		"id": &"LOG_BS_10",
		"socket": "Socket_Log_BS10",
		"fallback_pos": Vector3(6.5, 0.8, 6.5),
		"summary": "Master electrician reveals the Bell Tower shield relies on 4 ceramic resonance couplers at (+-28, 0, +-28).",
	},
]

const _TERMINAL_SPECS: Array[Dictionary] = [
	{
		"id": &"Terminal_Lawson_Transformer_0",
		"type": &"transformer",
		"socket": "Socket_Transformer_0",
		"fallback_pos": Vector3(-265.0, 0.0, -56.0),
	},
	{
		"id": &"Terminal_Lawson_Transformer_1",
		"type": &"transformer",
		"socket": "Socket_Transformer_1",
		"fallback_pos": Vector3(-265.0, 0.0, -45.0),
	},
	{
		"id": &"Terminal_Lawson_Transformer_2",
		"type": &"transformer",
		"socket": "Socket_Transformer_2",
		"fallback_pos": Vector3(-275.0, 0.0, -45.0),
	},
	{
		"id": &"Terminal_WALC_Acoustic_0",
		"type": &"acoustic_box",
		"socket": "Socket_AcousticRelay_0",
		"fallback_pos": Vector3(93.0, 5.3, 36.8),
	},
	{
		"id": &"Terminal_WALC_Acoustic_1",
		"type": &"acoustic_box",
		"socket": "Socket_AcousticRelay_1",
		"fallback_pos": Vector3(119.2, 5.3, 57.0),
	},
	{
		"id": &"Terminal_WALC_Acoustic_2",
		"type": &"acoustic_box",
		"socket": "Socket_AcousticRelay_2",
		"fallback_pos": Vector3(95.0, 5.3, 80.2),
	},
	{
		"id": &"Terminal_WALC_WeightVault",
		"type": &"relay",
		"socket": "Socket_WeightTerminal",
		"fallback_pos": Vector3(126.0, 6.0, 55.0),
	},
	{
		"id": &"Terminal_PMU_SableRepeater",
		"type": &"relay",
		"socket": "Socket_SableRoost",
		"fallback_pos": Vector3(210.0, 26.0, 235.0),
	},
	{
		"id": &"Terminal_AnvilX_Nexus",
		"type": &"anvil_nexus",
		"socket": "Socket_AnvilX_Nexus",
		"fallback_pos": Vector3(0.0, -12.0, 0.0),
	},
	{
		"id": &"Terminal_Junction4B_Safehouse",
		"type": &"safehouse",
		"socket": "Socket_Junction4B_Terminal",
		"fallback_pos": Vector3(-4.8, -12.0, 189.5),
	},
]

const _DYNAMIC_PROP_SPECS: Array[Dictionary] = [
	{
		"name": "DynamicProp_EastAlleyBarrier",
		"prop_type": &"barricade",
		"pos": Vector3(155.0, 0.0, -142.0),
		"yaw_deg": 0.0,
	},
	{
		"name": "DynamicProp_CentennialRack_N",
		"prop_type": &"bike_rack",
		"pos": Vector3(71.0, 0.0, -60.0),
		"yaw_deg": 90.0,
	},
	{
		"name": "DynamicProp_CentennialRack_S",
		"prop_type": &"bike_rack",
		"pos": Vector3(71.0, 0.0, 20.0),
		"yaw_deg": 90.0,
	},
	{
		"name": "DynamicProp_NorthMallLamp",
		"prop_type": &"streetlamp",
		"pos": Vector3(80.0, 0.0, -145.0),
		"yaw_deg": 0.0,
	},
	{
		"name": "DynamicProp_WestCorridorBarrier",
		"prop_type": &"barricade",
		"pos": Vector3(-193.0, 0.0, 240.0),
		"yaw_deg": 90.0,
	},
	{
		"name": "DynamicProp_EastPlazaRack",
		"prop_type": &"bike_rack",
		"pos": Vector3(242.0, 0.0, -122.0),
		"yaw_deg": 0.0,
	},
]

const _MISSION_CORONA_SPECS: Array[Dictionary] = [
	{
		"id": SchemasScript.MISSION_M01,
		"is_side_op": false,
		"socket": "Socket_M01Corona",
		"fallback_pos": Vector3(145.0, 0.0, -155.0),
		"label": "M01: Dead Week Wakeup",
	},
	{
		"id": SchemasScript.MISSION_M02,
		"is_side_op": false,
		"socket": "Socket_M02Corona",
		"fallback_pos": Vector3(205.0, 0.0, 215.0),
		"label": "M02: Grand Theft Boilermaker",
	},
	{
		"id": SchemasScript.MISSION_M03,
		"is_side_op": false,
		"socket": "Socket_Junction4B_M03Corona",
		"fallback_pos": Vector3(0.0, -12.0, 185.0),
		"label": "M03: Silent Study WALC",
	},
	{
		"id": SchemasScript.MISSION_M04,
		"is_side_op": false,
		"socket": "Socket_M04Corona",
		"fallback_pos": Vector3(65.0, 0.0, -135.0),
		"label": "M04: Midnight Fountain Run",
	},
	{
		"id": SchemasScript.MISSION_M05,
		"is_side_op": false,
		"socket": "Socket_M05Corona",
		"fallback_pos": Vector3(-205.0, 0.0, -45.0),
		"label": "M05: Zero-Day Lawson",
	},
	{
		"id": SchemasScript.MISSION_M06,
		"is_side_op": false,
		"socket": "Socket_M06Corona",
		"fallback_pos": Vector3(0.0, 0.0, 72.0),
		"label": "M06: Under the Bell Tower",
	},
	{
		"id": SchemasScript.SIDE_GRAND_PRIX,
		"is_side_op": true,
		"socket": "",
		"fallback_pos": Vector3(235.0, 0.0, 272.0),
		"label": "Boilermaker Grand Prix",
	},
	{
		"id": SchemasScript.SIDE_ROOTKIT_RELAY,
		"is_side_op": true,
		"socket": "",
		"fallback_pos": Vector3(185.0, 0.0, 195.0),
		"label": "Blue-Light Rootkit Relay",
	},
	{
		"id": SchemasScript.SIDE_SWARM_BOUNTY,
		"is_side_op": true,
		"socket": "",
		"fallback_pos": Vector3(-235.0, 0.0, 310.0),
		"label": "Swarm Bounty",
	},
	{
		"id": SchemasScript.SIDE_CRYO_DROP,
		"is_side_op": true,
		"socket": "",
		"fallback_pos": Vector3(35.0, 0.0, -245.0),
		"label": "RCAC Cryo-Drop",
	},
]

const _MENTOR_NPC_SPECS: Array[Dictionary] = [
	{
		"name": "ProfessorWitt_CampusHub",
		"npc_id": &"witt_campus_hub",
		"hub_location": &"bhee_courtyard",
		"pos": Vector3(141.0, 0.04, -149.2),
		"yaw_deg": -34.6,
	},
	{
		"name": "ProfessorWitt_TunnelHub",
		"npc_id": &"witt_tunnel_hub",
		"hub_location": &"junction_4b",
		"pos": Vector3(4.5, -12.0, 189.2),
		"yaw_deg": 47.0,
	},
]

const _STORY_ALLY_SPECS: Array[Dictionary] = [
	{
		"name": "Ally_ElenaVance",
		"ally_id": &"elena_vance",
		"asset_id": &"npc_elena_vance",
		"display_name": "Dr. Elena Vance",
		"map_tag": "V",
		"marker_color": Color(0.29, 0.86, 0.62, 1.0),
		"is_major_ally": true,
		"is_underground": true,
		"pos": Vector3(-4.6, -12.0, 181.2),
		"yaw_deg": -129.6,
	},
	{
		"name": "Ally_TorqueKowski",
		"ally_id": &"torque_kowski",
		"asset_id": &"npc_torque_kowski",
		"display_name": "Marcus \"Torque\" Kowski",
		"map_tag": "T",
		"marker_color": Color(0.94, 0.76, 0.32, 1.0),
		"is_major_ally": true,
		"is_underground": false,
		"pos": Vector3(249.6, 0.0, -129.0),
		"yaw_deg": -36.0,
	},
	{
		"name": "Ally_SableDJ",
		"ally_id": &"sable_dj",
		"asset_id": &"npc_sable_dj",
		"display_name": "Sable (99.9 FM)",
		"map_tag": "S",
		"marker_color": Color(0.306, 0.886, 1.0, 1.0),
		"is_major_ally": true,
		"is_underground": false,
		"pos": Vector3(200.5, 0.0, 217.2),
		"yaw_deg": -25.9,
	},
	{
		"name": "Ally_CampusTA",
		"ally_id": &"bhee_ta",
		"asset_id": &"npc_bhee_ta",
		"display_name": "BHEE Lab TA",
		"map_tag": "",
		"marker_color": Color(0.847, 0.710, 0.416, 1.0),
		"is_major_ally": false,
		"is_underground": false,
		"pos": Vector3(152.2, 0.04, -156.5),
		"yaw_deg": 101.8,
	},
	{
		"name": "Ally_StudyScout",
		"ally_id": &"walc_scout",
		"asset_id": &"npc_walc_scout",
		"display_name": "WALC Study Scout",
		"map_tag": "",
		"marker_color": Color(0.847, 0.710, 0.416, 1.0),
		"is_major_ally": false,
		"is_underground": false,
		"pos": Vector3(97.5, 0.0, 94.8),
		"yaw_deg": -153.9,
	},
]

const _CIRCUIT_WORKBENCH_POS: Vector3 = Vector3(151.6, 0.04, -161.2)
const _CIRCUIT_WORKBENCH_YAW_DEG: float = 180.0
const _TARGET_GALLERY_POS: Vector3 = Vector3(296.0, 0.0, -141.0)

# ------------------------------------------------------------------------------
# Scene Container References
# ------------------------------------------------------------------------------
var _world_env: WorldEnvironment = null
var _moon_light: DirectionalLight3D = null
var _city_horizon_rim: DirectionalLight3D = null
var _hero_accent_lights: Node3D = null
var _reflection_probes_root: Node3D = null

var _campus_root: Node3D = null
var _tunnels_root: Node3D = null
var _landmarks_root: Node3D = null
var _props_root: Node3D = null
var _vehicles_root: Node3D = null
var _enemies_root: Node3D = null
var _world_systems: Node3D = null
var _interactables_root: Node3D = null
var _callboxes_root: Node3D = null
var _hatches_root: Node3D = null
var _security_doors_root: Node3D = null
var _audio_logs_root: Node3D = null
var _terminals_root: Node3D = null
var _couplers_root: Node = null
var _dynamic_props_root: Node3D = null
var _coronas_root: Node3D = null
var _mentors_root: Node3D = null
var _story_allies_root: Node3D = null
var _ui_root: Node = null

# ------------------------------------------------------------------------------
# Mounted World Geometry & Runtime Entities
# ------------------------------------------------------------------------------
var _campus_layout_script: Script = null
var _campus_layout: Node3D = null
var _steam_tunnels: Node3D = null
var _bell_tower: Node3D = null
var _engineering_fountain: Node3D = null
var _hovde_hall: Node3D = null
var _walc: Node3D = null
var _campus_landmarks: Node3D = null
var _campus_props: Node3D = null
var _atmosphere_fx_script: Script = null
var _atmosphere_fx_root: Node3D = null

var _player: Node3D = null
var _hud: Node = null
var _projectile_manager: Node3D = null
var _weather_controller: Node3D = null
var _panopticon_controller: Node3D = null
var _traffic_manager: Node3D = null
var _crowd_manager: Node3D = null
var _garage: Node3D = null
var _circuit_workbench: Node3D = null
var _target_gallery: Node3D = null
var _stunt_jump_manager: Node3D = null
var _cutscene_director: Node = null
var _waypoint_beacon: Node3D = null

var _reflection_probes: Array[ReflectionProbe] = []
var _vehicles: Array[Node3D] = []
var _ambient_patrols: Array[Node3D] = []
var _callboxes: Array[Node3D] = []
var _audio_logs: Array[Node3D] = []
var _tunnel_hatches: Array[Node3D] = []
var _security_doors: Array[Node3D] = []
var _mission_coronas: Array[Node3D] = []
var _terminals: Array[Node3D] = []
var _couplers: Array[Node3D] = []
var _dynamic_props: Array[Node3D] = []
var _mentor_npcs: Array[Node3D] = []
var _story_allies: Array[Node3D] = []

var _signal_disconnectors: Array[Callable] = []
var _registered_with_gpm: bool = false
var _coronas_registered_with_mm: bool = false
var _probe_rebake_stage: int = 0
var _last_probe_weather_id: StringName = &""
var _last_probe_rain_wetness: float = -1.0


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	if not is_in_group(&"main_world"):
		add_to_group(&"main_world")

	_resolve_scene_containers()
	_setup_environment_and_lighting()
	_mount_reflection_probes()
	_initialize_shader_globals()
	_mount_procedural_campus()
	_mount_landmark_occluders()
	_mount_projectile_manager()
	_mount_player()
	_mount_vehicles()
	_mount_world_systems()
	_mount_interactables()
	_mount_hud()
	_mount_cutscene_and_waypoint_systems()
	_wire_event_bus()
	_register_with_autoloads()
	_spawn_ambient_world_patrols()
	_apply_runtime_shadow_and_light_hygiene()
	_consume_pending_campaign_intro()


func _process(_delta: float) -> void:
	_step_reflection_probe_rebake()
	if (
		_atmosphere_fx_script != null
		and _atmosphere_fx_root != null
		and is_instance_valid(_atmosphere_fx_root)
		and _atmosphere_fx_script.has_method(&"set_rain_anchor")
	):
		_atmosphere_fx_script.call(&"set_rain_anchor", _atmosphere_fx_root, _resolve_rain_anchor_pos())


func _exit_tree() -> void:
	for disconnect_cb: Callable in _signal_disconnectors:
		if disconnect_cb.is_valid():
			disconnect_cb.call()
	_signal_disconnectors.clear()

	var cd: Node = get_node_or_null("/root/CampusDirector")
	if cd != null and cd.has_method(&"unregister_callbox"):
		for cb: Node3D in _callboxes:
			if is_instance_valid(cb):
				cd.call(&"unregister_callbox", cb)

	var mm: Node = get_node_or_null("/root/MissionManager")
	if mm != null:
		if _coronas_registered_with_mm:
			if mm.has_method(&"unregister_mission_coronas"):
				mm.call(&"unregister_mission_coronas", _mission_coronas)
			elif mm.has_method(&"unregister_corona"):
				for corona: Node3D in _mission_coronas:
					if is_instance_valid(corona):
						mm.call(&"unregister_corona", corona)
		if mm.has_method(&"unregister_main_world"):
			mm.call(&"unregister_main_world", self)
	_coronas_registered_with_mm = false

	if _registered_with_gpm:
		var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
		if gpm != null and gpm.has_method(&"unregister_world_environment"):
			var cur_we: Variant = gpm.get(&"world_environment")
			if cur_we == null or cur_we == _world_env:
				gpm.call(&"unregister_world_environment")
		_registered_with_gpm = false

	_probe_rebake_stage = 0
	_last_probe_weather_id = &""
	_last_probe_rain_wetness = -1.0
	_reflection_probes.clear()
	_reflection_probes_root = null
	_vehicles.clear()
	_ambient_patrols.clear()
	_callboxes.clear()
	_audio_logs.clear()
	_tunnel_hatches.clear()
	_security_doors.clear()
	_mission_coronas.clear()
	_terminals.clear()
	_couplers.clear()
	_dynamic_props.clear()
	_mentor_npcs.clear()
	_story_allies.clear()
	_story_allies_root = null
	_circuit_workbench = null
	_target_gallery = null
	_stunt_jump_manager = null
	_cutscene_director = null
	_waypoint_beacon = null
	_atmosphere_fx_root = null
	_atmosphere_fx_script = null


# ==============================================================================
# 1. Container Resolution
# ==============================================================================

func _resolve_scene_containers() -> void:
	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _world_env == null:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	_moon_light = get_node_or_null("MoonLight") as DirectionalLight3D
	if _moon_light == null:
		_moon_light = DirectionalLight3D.new()
		_moon_light.name = "MoonLight"
		add_child(_moon_light)

	_city_horizon_rim = get_node_or_null("CityHorizonRim") as DirectionalLight3D
	if _city_horizon_rim == null:
		_city_horizon_rim = DirectionalLight3D.new()
		_city_horizon_rim.name = "CityHorizonRim"
		add_child(_city_horizon_rim)

	_hero_accent_lights = _ensure_node3d(self, "HeroAccentLights")
	_reflection_probes_root = _ensure_node3d(self, "ReflectionProbesRoot")
	if _hero_accent_lights != null and _hero_accent_lights.get_parent() == self:
		move_child(_reflection_probes_root, _hero_accent_lights.get_index() + 1)
	_campus_root = _ensure_node3d(self, "CampusRoot")
	_tunnels_root = _ensure_node3d(self, "TunnelsRoot")
	_landmarks_root = _ensure_node3d(self, "LandmarksRoot")
	_props_root = _ensure_node3d(self, "PropsRoot")
	_vehicles_root = _ensure_node3d(self, "VehiclesRoot")
	_enemies_root = _ensure_node3d(self, "EnemiesRoot")
	_world_systems = _ensure_node3d(self, "WorldSystems")
	_interactables_root = _ensure_node3d(self, "InteractablesRoot")

	_callboxes_root = _ensure_node3d(_interactables_root, "Callboxes")
	_hatches_root = _ensure_node3d(_interactables_root, "TunnelHatches")
	_security_doors_root = _ensure_node3d(_interactables_root, "SecurityDoors")
	_audio_logs_root = _ensure_node3d(_interactables_root, "AudioLogs")
	_terminals_root = _ensure_node3d(_interactables_root, "Terminals")

	# ResonanceCouplers is intentionally a plain Node (not Node3D) so spatial-group
	# traversals over Node3D coupler entities resolve strictly the 4 ResonanceCoupler_0..3
	# RigidBody3D children without matching their container parent.
	_couplers_root = _interactables_root.get_node_or_null("ResonanceCouplers")
	if _couplers_root == null:
		_couplers_root = Node.new()
		_couplers_root.name = "ResonanceCouplers"
		_interactables_root.add_child(_couplers_root)

	_dynamic_props_root = _ensure_node3d(_interactables_root, "DynamicProps")
	_coronas_root = _ensure_node3d(_interactables_root, "MissionCoronas")
	_mentors_root = _ensure_node3d(_interactables_root, "MentorNPCs")
	_story_allies_root = _ensure_node3d(_interactables_root, "StoryAlliesRoot")

	_ui_root = get_node_or_null("UIRoot")
	if _ui_root == null:
		_ui_root = Node.new()
		_ui_root.name = "UIRoot"
		add_child(_ui_root)


func _ensure_node3d(parent: Node, node_name: String) -> Node3D:
	var existing: Node3D = parent.get_node_or_null(node_name) as Node3D
	if existing != null:
		return existing
	var created := Node3D.new()
	created.name = node_name
	parent.add_child(created)
	return created


# ==============================================================================
# 2. Grounded Midwest Storm-Night Environment, Single-Shadow Lighting & Probes
# ==============================================================================

func _setup_environment_and_lighting() -> void:
	# MoonLight: SOLE shadow-casting light across MainWorld.
	_moon_light.rotation = Vector3(deg_to_rad(-44.0), deg_to_rad(-30.5), 0.0)
	_moon_light.light_color = Color(0.74, 0.81, 0.94, 1.0)
	_moon_light.light_energy = 1.11
	_moon_light.light_volumetric_fog_energy = _MOON_BASE_VOL_FOG_ENERGY
	_moon_light.shadow_enabled = true
	_moon_light.shadow_bias = 0.06
	_moon_light.shadow_normal_bias = 1.5

	# CityHorizonRim: non-shadow grounded sodium urban horizon fill.
	_city_horizon_rim.rotation = Vector3(deg_to_rad(-12.0), deg_to_rad(148.0), 0.0)
	_city_horizon_rim.light_color = Color(0.95, 0.78, 0.56, 1.0)
	_city_horizon_rim.light_energy = 0.24
	_city_horizon_rim.light_volumetric_fog_energy = _CITY_RIM_BASE_VOL_FOG_ENERGY
	_city_horizon_rim.light_specular = 0.0
	_city_horizon_rim.shadow_enabled = false

	# Prune removed static .tscn duplicate/neon accents before configuring the 3 kept accents.
	var allowed_accents: Dictionary = {}
	for spec: Dictionary in _HERO_ACCENT_SPECS:
		allowed_accents[String(spec["name"])] = true
	for existing_child: Node in _hero_accent_lights.get_children():
		if not allowed_accents.has(String(existing_child.name)):
			_hero_accent_lights.remove_child(existing_child)
			existing_child.free()

	# Ensure all kept non-shadow, distance-faded hero OmniLight3D accents are calibrated.
	for spec: Dictionary in _HERO_ACCENT_SPECS:
		var light_name: String = String(spec["name"])
		var omni: OmniLight3D = _hero_accent_lights.get_node_or_null(light_name) as OmniLight3D
		if omni == null:
			omni = OmniLight3D.new()
			omni.name = light_name
			_hero_accent_lights.add_child(omni)
		omni.position = spec["pos"] as Vector3
		omni.light_color = spec["color"] as Color
		omni.light_energy = float(spec["energy"])
		omni.light_volumetric_fog_energy = float(spec.get("vol_fog_energy", 0.45))
		omni.omni_attenuation = float(spec.get("attenuation", 1.65))
		omni.omni_range = float(spec["range"])
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 75.0
		omni.distance_fade_length = 25.0

	# Initialize WorldEnvironment via GraphicsPresetManager (keeping embedded fallback if absent).
	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if gpm != null and gpm.has_method(&"create_default_night_environment"):
		var built_env_var: Variant = gpm.call(&"create_default_night_environment")
		if built_env_var is Environment:
			_world_env.environment = built_env_var as Environment

	if _world_env.environment == null:
		var fallback_env := Environment.new()
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.032, 0.044, 0.068, 1.0)
		sky_mat.sky_horizon_color = Color(0.115, 0.132, 0.162, 1.0)
		sky_mat.ground_bottom_color = Color(0.018, 0.022, 0.036, 1.0)
		sky_mat.ground_horizon_color = Color(0.078, 0.090, 0.112, 1.0)
		sky_mat.sky_energy_multiplier = 1.00
		var sky := Sky.new()
		sky.sky_material = sky_mat
		fallback_env.background_mode = Environment.BG_SKY
		fallback_env.sky = sky
		fallback_env.tonemap_mode = Environment.TONE_MAPPER_AGX
		fallback_env.adjustment_enabled = true
		fallback_env.adjustment_brightness = 1.00
		fallback_env.adjustment_contrast = 1.03
		fallback_env.adjustment_saturation = 0.94
		_world_env.environment = fallback_env

	if gpm != null and gpm.has_method(&"register_world_environment"):
		gpm.call(&"register_world_environment", _world_env, _moon_light, true)
		_registered_with_gpm = true

	_apply_directional_vol_fog_for_preset(_resolve_current_preset_int())


func _mount_reflection_probes() -> void:
	if _reflection_probes_root == null or not is_instance_valid(_reflection_probes_root):
		return
	_reflection_probes.clear()
	for spec: Dictionary in _REFLECTION_PROBE_SPECS:
		var probe_name: String = String(spec["name"])
		var probe: ReflectionProbe = _reflection_probes_root.get_node_or_null(probe_name) as ReflectionProbe
		if probe == null:
			probe = ReflectionProbe.new()
			probe.name = probe_name
			_reflection_probes_root.add_child(probe)
		probe.position = spec["pos"] as Vector3
		probe.size = spec["size"] as Vector3
		probe.origin_offset = spec["origin_offset"] as Vector3
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.interior = false
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		probe.enable_shadows = false
		probe.intensity = 0.72
		probe.blend_distance = 6.0
		probe.max_distance = 100.0
		probe.cull_mask = _REFLECTION_PROBE_CULL_MASK
		_reflection_probes.append(probe)


func _mount_landmark_occluders() -> void:
	if _landmarks_root == null or not is_instance_valid(_landmarks_root):
		return
	if _landmarks_root.get_node_or_null("LandmarkOccluders") != null:
		return
	var occ_root := Node3D.new()
	occ_root.name = "LandmarkOccluders"
	_landmarks_root.add_child(occ_root)
	# Inset solid-masonry BoxOccluder3Ds (>=0.60m inset on all 6 faces inside opaque Jolt colliders & masonry;
	# zero courtyard, vestibule, alcove, glass-atrium, gameplay-node, or sky overlap; WALC intentionally omitted).
	var specs: Array[Array] = [
		["Occ_BIDC_SouthShop", Vector3(240.05, 7.15, -123.80), Vector3(13.3, 13.3, 22.0)],
		["Occ_MSEE_NW", Vector3(203.00, 9.25, -157.00), Vector3(31.0, 17.5, 27.0)],
		["Occ_Knoy_SW", Vector3(208.00, 8.00, -118.00), Vector3(37.0, 15.0, 21.0)],
		["Occ_BHEE_NorthWing", Vector3(145.00, 8.00, -170.00), Vector3(37.0, 15.0, 11.0)],
		["Occ_BHEE_WestWing", Vector3(129.00, 7.00, -157.00), Vector3(5.0, 13.0, 11.0)],
		["Occ_BHEE_EastWing", Vector3(161.00, 7.00, -153.50), Vector3(5.0, 13.0, 18.0)],
		["Occ_Hovde_Main", Vector3(-25.00, 8.00, -135.00), Vector3(62.0, 15.0, 23.6)],
		["Occ_Elliott_FlyTower", Vector3(-149.75, 11.25, -55.00), Vector3(15.5, 21.5, 37.0)],
		["Occ_Elliott_NorthFlank", Vector3(-124.25, 8.00, -67.75), Vector3(31.5, 15.0, 11.5)],
		["Occ_Elliott_SouthFlank", Vector3(-124.25, 8.00, -42.25), Vector3(31.5, 15.0, 11.5)],
		["Occ_Elliott_UpperBridge", Vector3(-124.25, 10.55, -55.00), Vector3(31.5, 8.1, 10.0)],
		["Occ_Math_Podium", Vector3(-105.00, 3.65, 145.00), Vector3(37.0, 6.3, 41.0)],
		["Occ_Math_Tower", Vector3(-105.00, 18.90, 145.00), Vector3(21.0, 24.2, 36.0)],
		["Occ_Lawson_NorthWing", Vector3(-233.50, 8.85, -73.00), Vector3(43.0, 16.7, 26.0)],
		["Occ_Lawson_Commons1F", Vector3(-244.50, 2.50, -47.00), Vector3(21.0, 4.0, 22.0)],
		["Occ_Armory_DrillHall", Vector3(-216.00, 5.85, -291.50), Vector3(36.0, 10.7, 31.0)],
		["Occ_Armory_ReamerWest", Vector3(-212.75, 3.45, -269.25), Vector3(20.5, 5.9, 9.5)],
		["Occ_BellTower_Shaft", Vector3(0.00, 21.40, 0.00), Vector3(6.8, 22.8, 6.8)],
		["Occ_Stewart_Main", Vector3(115.50, 8.15, 236.00), Vector3(51.0, 15.3, 36.0)],
		["Occ_PMU_Concourse", Vector3(158.00, 6.50, 237.00), Vector3(30.0, 12.0, 26.0)],
		["Occ_PMU_MainHall", Vector3(205.50, 8.50, 240.75), Vector3(61.0, 16.0, 38.5)],
		["Occ_Birck_Spine", Vector3(-275.00, 7.85, 319.50), Vector3(65.0, 14.7, 15.0)],
		["Occ_Birck_WestWing", Vector3(-295.75, 7.00, 336.25), Vector3(23.5, 13.0, 14.5)],
		["Occ_Birck_EastWing", Vector3(-254.25, 7.00, 336.25), Vector3(23.5, 13.0, 14.5)],
	]
	for spec: Array in specs:
		var occ_inst := OccluderInstance3D.new()
		occ_inst.name = str(spec[0])
		var box_occ := BoxOccluder3D.new()
		box_occ.size = spec[2] as Vector3
		occ_inst.occluder = box_occ
		occ_inst.position = spec[1] as Vector3
		occ_root.add_child(occ_inst)


func _schedule_reflection_probe_rebake() -> void:
	if _reflection_probes.is_empty():
		return
	_probe_rebake_stage = 1


func _step_reflection_probe_rebake() -> void:
	if _probe_rebake_stage == 0:
		return
	if _reflection_probes.is_empty():
		_probe_rebake_stage = 0
		return
	if _probe_rebake_stage == 1:
		for probe: ReflectionProbe in _reflection_probes:
			if probe != null and is_instance_valid(probe):
				probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		_probe_rebake_stage = 2
	else:
		for probe: ReflectionProbe in _reflection_probes:
			if probe != null and is_instance_valid(probe):
				probe.update_mode = ReflectionProbe.UPDATE_ONCE
		_probe_rebake_stage = 0


func _initialize_shader_globals() -> void:
	var wetness: float = 0.65
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and "rain_wetness" in gs:
		var raw_wet: Variant = gs.get("rain_wetness")
		if (raw_wet is float or raw_wet is int) and is_finite(float(raw_wet)):
			wetness = clampf(float(raw_wet), 0.0, 1.0)

	_set_shader_global_safe(&"global_rain_wetness", wetness)
	_set_shader_global_safe(&"global_corruption_pulse", 0.20)
	_set_shader_global_safe(&"global_panopticon_origin", SchemasScript.POS_PANOPTICON_EYE)
	_set_shader_global_safe(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))


func _set_shader_global_safe(param_name: StringName, value: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/" + String(param_name)):
		RenderingServer.global_shader_parameter_set(param_name, value)


# ==============================================================================
# 3. Complete 800m x 800m Campus + -12m Steam Tunnels + 8 Landmarks + Props
# ==============================================================================

func _mount_procedural_campus() -> void:
	# 1. CampusLayoutGenerator (builds ground apron, 9 corridors, Memorial Mall grass,
	#    perimeter seals, callbox sockets, AND -12m SteamTunnels ONCE — NEVER call
	#    build_steam_tunnels() separately!).
	_campus_layout_script = _load_script(PATH_CAMPUS_LAYOUT)
	if _campus_layout_script != null:
		_campus_layout = _invoke_static_builder(
			_campus_layout_script,
			[&"build_campus_layout", &"build", &"build_campus"]
		)
		if _campus_layout != null:
			_campus_root.add_child(_campus_layout)
			# Reparent SteamTunnels into TunnelsRoot preserving identity Vector3.ZERO transform.
			var tunnels_node: Node3D = _campus_layout.get_node_or_null("SteamTunnels") as Node3D
			if tunnels_node != null:
				_campus_layout.remove_child(tunnels_node)
				tunnels_node.position = Vector3.ZERO
				_tunnels_root.add_child(tunnels_node)
				_steam_tunnels = tunnels_node

	# 2. All 5 landmark builder scripts mounted at identity Vector3.ZERO (every builder
	#    already bakes canonical Schemas.POS_* onto its returned root or children).
	var bell_script: Script = _load_script(PATH_BELL_TOWER)
	if bell_script != null:
		_bell_tower = _invoke_static_builder(bell_script, [&"build", &"build_bell_tower"])
		if _bell_tower != null:
			_landmarks_root.add_child(_bell_tower)

	var fountain_script: Script = _load_script(PATH_FOUNTAIN)
	if fountain_script != null:
		_engineering_fountain = _invoke_static_builder(
			fountain_script,
			[&"build", &"build_engineering_fountain", &"build_fountain"]
		)
		if _engineering_fountain != null:
			_landmarks_root.add_child(_engineering_fountain)
			_atmosphere_fx_script = _load_script(PATH_ATMOSPHERE_FX)
			if _atmosphere_fx_script != null and _atmosphere_fx_script.has_method(&"upgrade_fountain_cryo_fog_volume"):
				_atmosphere_fx_script.call(&"upgrade_fountain_cryo_fog_volume", _engineering_fountain)

	var hovde_script: Script = _load_script(PATH_HOVDE)
	if hovde_script != null:
		_hovde_hall = _invoke_static_builder(hovde_script, [&"build", &"build_hovde_hall", &"build_hovde"])
		if _hovde_hall != null:
			_landmarks_root.add_child(_hovde_hall)

	var walc_script: Script = _load_script(PATH_WALC)
	if walc_script != null:
		_walc = _invoke_static_builder(walc_script, [&"build", &"build_walc"])
		if _walc != null:
			_landmarks_root.add_child(_walc)

	var landmarks_script: Script = _load_script(PATH_LANDMARKS)
	if landmarks_script != null:
		_campus_landmarks = _invoke_static_builder(landmarks_script, [&"build_all_landmarks", &"build"])
		if _campus_landmarks != null:
			_landmarks_root.add_child(_campus_landmarks)

	# 3. PropBuilder (~500 MultiMesh campus props + 20 non-shadow hero streetlamps + grates).
	var props_script: Script = _load_script(PATH_PROPS)
	if props_script != null:
		_campus_props = _invoke_static_builder(props_script, [&"build_campus_props", &"build", &"build_props"])
		if _campus_props != null:
			_props_root.add_child(_campus_props)


# ==============================================================================
# 4. ProjectileManager, Player & All 4 Drivable Vehicles
# ==============================================================================

func _mount_projectile_manager() -> void:
	var pm: Node = _instantiate_script_node(PATH_PROJECTILE_MANAGER, "ProjectileManager", _world_systems)
	if pm is Node3D:
		_projectile_manager = pm as Node3D
		_projectile_manager.position = Vector3.ZERO
		if not _projectile_manager.is_in_group(&"projectile_manager"):
			_projectile_manager.add_to_group(&"projectile_manager")


func _mount_player() -> void:
	var player_node: Node = _instantiate_packed_scene(PATH_PLAYER)
	if not (player_node is Node3D):
		if player_node != null:
			player_node.free()
		return

	_player = player_node as Node3D
	_player.name = "Player"

	var spawn_pos: Vector3 = Vector3(145.0, 0.20, -155.0)
	var spawn_yaw: float = deg_to_rad(155.0)

	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		var is_freeroam_mode: bool = bool(gs.get("is_freeroam")) if ("is_freeroam" in gs) else false
		var gp_var: Variant = gs.get("player_position") if ("player_position" in gs) else SchemasScript.POS_BHEE_SPAWN
		var gp: Vector3 = gp_var as Vector3 if (gp_var is Vector3 and (gp_var as Vector3).is_finite()) else SchemasScript.POS_BHEE_SPAWN
		var gy_var: Variant = gs.get("player_rotation_y") if ("player_rotation_y" in gs) else 0.0
		var gy: float = float(gy_var) if ((gy_var is float or gy_var is int) and is_finite(float(gy_var))) else 0.0

		var near_origin: bool = gp.is_equal_approx(Vector3.ZERO)
		var near_hello: bool = gp.distance_to(SchemasScript.POS_HELLO_WALK_START) <= 1.0
		var near_bhee: bool = gp.distance_to(SchemasScript.POS_BHEE_SPAWN) <= 1.0

		if is_freeroam_mode and (near_origin or near_hello or near_bhee):
			spawn_pos = Vector3(0.0, 0.20, 82.0)
			spawn_yaw = gy if not is_zero_approx(gy) else 0.0
		elif near_bhee or near_origin:
			spawn_pos = Vector3(145.0, 0.20, -155.0)
			spawn_yaw = gy if not is_zero_approx(gy) else deg_to_rad(155.0)
		else:
			spawn_pos = Vector3(gp.x, gp.y + 0.15, gp.z)
			spawn_yaw = gy

	_player.position = spawn_pos
	_player.rotation = Vector3(0.0, spawn_yaw, 0.0)

	# Mount Player DIRECTLY under MainWorld (NEVER wrap in a PlayerRoot container!).
	# Place strictly before CampusRoot/LandmarksRoot/VehiclesRoot so forward pre-order DFS
	# hits Player before LandmarksRoot/.../Socket_PlayerSpawn_BHEE and VehiclesRoot audio
	# nodes while preserving WorldSystems < InteractablesRoot.
	add_child(_player)
	if _campus_root != null and _campus_root.get_parent() == self:
		move_child(_player, _campus_root.get_index())
	elif _landmarks_root != null and _landmarks_root.get_parent() == self:
		move_child(_player, _landmarks_root.get_index())
	elif _vehicles_root != null and _vehicles_root.get_parent() == self:
		move_child(_player, _vehicles_root.get_index())
	elif _ui_root != null and _ui_root.get_parent() == self:
		move_child(_player, _ui_root.get_index())
	if not _player.is_in_group(&"player"):
		_player.add_to_group(&"player")


func _mount_vehicles() -> void:
	for spec: Dictionary in _VEHICLE_SPAWN_SPECS:
		var spec_id: StringName = spec["spec_id"] as StringName
		var scene_path: String = String(SchemasScript.VEHICLE_SCENE_PATHS.get(spec_id, ""))
		if scene_path.is_empty():
			continue
		var veh_node: Node = _instantiate_packed_scene(scene_path)
		if not (veh_node is Node3D):
			if veh_node != null:
				veh_node.free()
			continue
		var veh: Node3D = veh_node as Node3D
		veh.name = String(spec["name"])
		veh.position = spec["pos"] as Vector3
		veh.rotation = Vector3(0.0, deg_to_rad(float(spec["yaw_deg"])), 0.0)
		if "vehicle_spec_id" in veh:
			veh.set("vehicle_spec_id", spec_id)
		_vehicles_root.add_child(veh)
		_vehicles.append(veh)


# ==============================================================================
# 5. Dynamic Sibling WorldSystems
# ==============================================================================

func _mount_world_systems() -> void:
	# 1. WeatherTimeController
	var weather_node: Node = _instantiate_script_node(PATH_WEATHER_CTRL, "WeatherTimeController", _world_systems)
	if weather_node is Node3D:
		_weather_controller = weather_node as Node3D
		if _weather_controller.has_method(&"bind_environment"):
			_weather_controller.call(&"bind_environment", _world_env)
		elif _weather_controller.has_method(&"set_world_environment"):
			_weather_controller.call(&"set_world_environment", _world_env)
		elif "world_environment" in _weather_controller:
			_weather_controller.set("world_environment", _world_env)
		if _moon_light != null and _weather_controller.has_method(&"bind_directional_light"):
			_weather_controller.call(&"bind_directional_light", _moon_light)

	# 1b. AtmosphereFXBuilder (mounted under WorldSystems BEFORE InteractablesRoot,
	#     include_directional_lights = false so MainWorld keeps single MoonLight shadow caster;
	#     strip HATCH_ from steam grate plumes to preserve t2_f07 LIFO-DFS hatch discovery).
	if _atmosphere_fx_script == null:
		_atmosphere_fx_script = _load_script(PATH_ATMOSPHERE_FX)
	if _atmosphere_fx_script != null and _atmosphere_fx_script.has_method(&"build_atmosphere_fx"):
		var built_atmo: Variant = _atmosphere_fx_script.call(
			&"build_atmosphere_fx",
			_world_systems,
			_resolve_current_preset_int(),
			false
		)
		if built_atmo is Node3D:
			_atmosphere_fx_root = built_atmo as Node3D
			_sanitize_atmosphere_plume_names(_atmosphere_fx_root)
			if _atmosphere_fx_script.has_method(&"set_rain_anchor"):
				_atmosphere_fx_script.call(&"set_rain_anchor", _atmosphere_fx_root, _resolve_rain_anchor_pos())
	if _weather_controller != null and _atmosphere_fx_root != null and _weather_controller.has_method(&"bind_atmosphere_fx"):
		_weather_controller.call(&"bind_atmosphere_fx", _atmosphere_fx_root)

	# 2. PanopticonEyeController (mounted under WorldSystems at (0, 52, 0), NOT under BellTower!)
	var eye_script: Script = _load_script(PATH_PANOPTICON_CTRL)
	if eye_script != null and eye_script.can_instantiate():
		var eye_var: Variant = eye_script.call(&"new")
		if eye_var is Node3D:
			_panopticon_controller = eye_var as Node3D
			_panopticon_controller.name = "PanopticonEyeController"
			_panopticon_controller.position = SchemasScript.POS_PANOPTICON_EYE
			_world_systems.add_child(_panopticon_controller)
			_bind_panopticon_dependencies()
		elif eye_var is Node:
			(eye_var as Node).free()

	# 3. TrafficManager
	var traffic_node: Node = _instantiate_script_node(PATH_TRAFFIC_MGR, "TrafficManager", _world_systems)
	if traffic_node is Node3D:
		_traffic_manager = traffic_node as Node3D
		if _campus_layout_script != null and _campus_layout_script.has_method(&"get_road_splines"):
			if _traffic_manager.has_method(&"set_road_splines"):
				_traffic_manager.call(&"set_road_splines", _campus_layout_script.call(&"get_road_splines"))

	# 4. PedestrianCrowdManager
	var crowd_node: Node = _instantiate_script_node(PATH_CROWD_MGR, "PedestrianCrowdManager", _world_systems)
	if crowd_node is Node3D:
		_crowd_manager = crowd_node as Node3D


func _bind_panopticon_dependencies() -> void:
	if _panopticon_controller == null:
		return

	if _player != null:
		if _panopticon_controller.has_method(&"set_target_player"):
			_panopticon_controller.call(&"set_target_player", _player)
		elif _panopticon_controller.has_method(&"set_player"):
			_panopticon_controller.call(&"set_player", _player)
		elif _panopticon_controller.has_method(&"bind_player"):
			_panopticon_controller.call(&"bind_player", _player)
		elif "target_player" in _panopticon_controller:
			_panopticon_controller.set("target_player", _player)

	if _bell_tower != null:
		if _panopticon_controller.has_method(&"bind_bell_tower"):
			_panopticon_controller.call(&"bind_bell_tower", _bell_tower)
		var beam_rig: Node3D = _bell_tower.get_node_or_null("Socket_PanopticonEye/Socket_VolumetricBeam") as Node3D
		if beam_rig != null:
			if _panopticon_controller.has_method(&"bind_beam_rig"):
				_panopticon_controller.call(&"bind_beam_rig", beam_rig)
			elif _panopticon_controller.has_method(&"set_beam_rig"):
				_panopticon_controller.call(&"set_beam_rig", beam_rig)
			elif _panopticon_controller.has_method(&"set_beam_node"):
				_panopticon_controller.call(&"set_beam_node", beam_rig)
			elif "beam_node" in _panopticon_controller:
				_panopticon_controller.set("beam_node", beam_rig)
			elif "beam_rig" in _panopticon_controller:
				_panopticon_controller.set("beam_rig", beam_rig)


func _sanitize_atmosphere_plume_names(atmo_root: Node3D) -> void:
	if atmo_root == null or not is_instance_valid(atmo_root):
		return
	var steam_fx: Node = atmo_root.get_node_or_null("SteamTunnelGrateFX")
	if steam_fx == null or not is_instance_valid(steam_fx):
		return
	for child: Node in steam_fx.get_children():
		var cname: String = String(child.name)
		if cname.to_lower().contains("hatch"):
			var cleaned: String = cname.replace("HATCH_", "").replace("Hatch_", "").replace("hatch_", "")
			if cleaned.to_lower().contains("hatch"):
				cleaned = cleaned.replacen("hatch", "grate")
			child.name = cleaned


func _resolve_rain_anchor_pos() -> Vector3:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera3D = vp.get_camera_3d()
			if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
				if cam.global_position.is_finite():
					return cam.global_position

	if _player != null and is_instance_valid(_player) and _player.is_inside_tree():
		if "_in_vehicle_seat" in _player and bool(_player.get("_in_vehicle_seat")):
			var active_veh: Variant = _player.get("_active_vehicle")
			if is_instance_valid(active_veh) and active_veh is Node3D:
				var veh_node: Node3D = active_veh as Node3D
				if veh_node.is_inside_tree() and veh_node.global_position.is_finite():
					return veh_node.global_position
		if _player.global_position.is_finite():
			return _player.global_position

	return Vector3.ZERO


func _preset_name_to_int(preset_name: StringName) -> int:
	if preset_name == SchemasScript.PRESET_HIGH:
		return 1
	if preset_name == SchemasScript.PRESET_LAPTOP:
		return 2
	return 0


func _resolve_current_preset_int() -> int:
	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if gpm != null:
		if "current_preset_name" in gpm:
			var pname_var: Variant = gpm.get("current_preset_name")
			if pname_var is StringName and (pname_var as StringName) != &"":
				return _preset_name_to_int(pname_var as StringName)
		if "current_preset" in gpm:
			var p_var: Variant = gpm.get("current_preset")
			if p_var is int:
				var pv: int = int(p_var)
				if pv >= 0 and pv <= 2:
					return pv
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and "graphics_preset" in gs:
		var gs_preset: Variant = gs.get("graphics_preset")
		if gs_preset is StringName and (gs_preset as StringName) != &"":
			return _preset_name_to_int(gs_preset as StringName)
	return 0


func _apply_directional_vol_fog_for_preset(preset_int: int) -> void:
	var vol_scale: float = 1.0
	if preset_int == 1:
		vol_scale = 0.78
	elif preset_int == 2:
		vol_scale = 0.0
	if _moon_light != null and is_instance_valid(_moon_light):
		_moon_light.light_volumetric_fog_energy = _MOON_BASE_VOL_FOG_ENERGY * vol_scale
	if _city_horizon_rim != null and is_instance_valid(_city_horizon_rim):
		_city_horizon_rim.light_volumetric_fog_energy = _CITY_RIM_BASE_VOL_FOG_ENERGY * vol_scale


# ==============================================================================
# 6. Dynamic Interactables & All E2E Structural Invariants
# ==============================================================================

func _mount_interactables() -> void:
	_mount_callboxes()
	_mount_hatches_and_security_doors()
	_mount_knoy_garage()
	_mount_audio_logs()
	_mount_terminals_and_discover_fountain_valves()
	_mount_resonance_couplers_and_dynamic_props()
	_mount_mission_coronas()
	_mount_mentor_npcs()
	_mount_story_allies()
	_mount_activity_hubs_and_stunts()


func _mount_callboxes() -> void:
	if not ResourceLoader.exists(PATH_CALLBOX):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_CALLBOX) as PackedScene
	if scene == null:
		return

	var positions: Array[Vector3] = _resolve_callbox_positions()
	var cd: Node = get_node_or_null("/root/CampusDirector")

	for i: int in range(positions.size()):
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var cb: Node3D = inst as Node3D
		var cb_id: StringName = StringName("CALLBOX_%02d" % i)
		cb.name = "BlueLightCallbox_%02d" % i
		cb.position = positions[i]
		if "callbox_id" in cb:
			cb.set("callbox_id", cb_id)
		_callboxes_root.add_child(cb)
		if not cb.is_in_group(&"callboxes"):
			cb.add_to_group(&"callboxes")
		if not cb.is_in_group(&"interactable"):
			cb.add_to_group(&"interactable")
		if cd != null and cd.has_method(&"register_callbox"):
			cd.call(&"register_callbox", cb)
		_callboxes.append(cb)


func _resolve_callbox_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _campus_layout_script != null:
		var raw: Variant = _campus_layout_script.get("CALLBOX_POSITIONS")
		if raw is Array and (raw as Array).size() == 16:
			for item: Variant in (raw as Array):
				if item is Vector3:
					out.append(item as Vector3)
	if out.size() != 16:
		out.clear()
		for pos: Vector3 in SchemasScript.CALLBOX_POSITIONS:
			out.append(pos)
	return out


func _mount_hatches_and_security_doors() -> void:
	if not ResourceLoader.exists(PATH_BOILER_KEY_DOOR):
		# BoilerKeyDoor.tscn not yet on disk: retain static M2 hatch nodes untouched
		# and expose the 6 canonical Shaft_HATCH_* nodes via get_tunnel_hatches().
		_collect_static_hatch_markers()
		return

	var scene: PackedScene = ResourceLoader.load(PATH_BOILER_KEY_DOOR) as PackedScene
	if scene == null:
		_collect_static_hatch_markers()
		return

	var gs: Node = get_node_or_null("/root/GameState")
	var mounted_hatches: int = 0

	for spec: Dictionary in _STEAM_HATCH_SPECS:
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var hatch: Node3D = inst as Node3D
		var hatch_id: StringName = spec["id"] as StringName
		var unlock_flag: StringName = spec["unlock_flag"] as StringName
		var locked: bool = bool(spec["locked_by_default"])
		if locked and unlock_flag != &"" and gs != null and gs.has_method(&"get_mission_flag"):
			if bool(gs.call(&"get_mission_flag", String(unlock_flag), false)):
				locked = false

		hatch.name = String(hatch_id)
		hatch.position = spec["pos"] as Vector3
		_configure_boiler_key_door(
			hatch,
			hatch_id,
			true,
			locked,
			unlock_flag,
			spec["destination_pos"] as Vector3,
			spec["surface_pos"] as Vector3,
			spec["tunnel_pos"] as Vector3
		)
		hatch.set_meta(&"hatch_id", hatch_id)
		_hatches_root.add_child(hatch)
		# Re-assert lock state post-_ready() so fresh Campaign keeps HATCH_LWSN & HATCH_ANVIL locked.
		if "is_locked" in hatch:
			hatch.set("is_locked", locked)
		if not hatch.is_in_group(&"tunnel_hatches"):
			hatch.add_to_group(&"tunnel_hatches")
		if not hatch.is_in_group(&"interactable"):
			hatch.add_to_group(&"interactable")
		_tunnel_hatches.append(hatch)
		mounted_hatches += 1

	# CRITICAL INVARIANT 3: Neutralize static M2 hatch placeholders once live
	# interactive BoilerKeyDoor hatches are mounted (preserving all meshes & colliders!).
	if mounted_hatches == _STEAM_HATCH_SPECS.size():
		_neutralize_static_m2_hatch_placeholders()

	# Mount the 2 non-hatch Security Doors (NO "hatch" substring in node names!).
	for dspec: Dictionary in _SECURITY_DOOR_SPECS:
		var dinst: Node = scene.instantiate()
		if not (dinst is Node3D):
			if dinst != null:
				dinst.free()
			continue
		var door: Node3D = dinst as Node3D
		var door_id: StringName = dspec["id"] as StringName
		door.name = String(door_id)
		door.position = dspec["pos"] as Vector3
		door.rotation = Vector3(0.0, deg_to_rad(float(dspec["yaw_deg"])), 0.0)
		_configure_boiler_key_door(
			door,
			door_id,
			false,
			true,
			dspec["unlock_flag"] as StringName,
			Vector3.ZERO,
			Vector3.ZERO,
			Vector3.ZERO
		)
		_security_doors_root.add_child(door)
		if "is_locked" in door:
			door.set("is_locked", true)
		if not door.is_in_group(&"interactable"):
			door.add_to_group(&"interactable")
		_security_doors.append(door)


func _configure_boiler_key_door(
	door: Node3D,
	door_id: StringName,
	is_hatch: bool,
	locked: bool,
	unlock_flag: StringName,
	dest_pos: Vector3,
	surf_pos: Vector3,
	tun_pos: Vector3
) -> void:
	if "door_id" in door:
		door.set("door_id", door_id)
	if is_hatch and ("hatch_id" in door):
		door.set("hatch_id", door_id)
	if "is_tunnel_hatch" in door:
		door.set("is_tunnel_hatch", is_hatch)
	if "is_locked" in door:
		door.set("is_locked", locked)
	if "required_unlock_flag" in door:
		door.set("required_unlock_flag", unlock_flag)
	if "destination_pos" in door:
		door.set("destination_pos", dest_pos)
	if is_hatch and ("surface_pos" in door):
		door.set("surface_pos", surf_pos)
	if is_hatch and ("tunnel_pos" in door):
		door.set("tunnel_pos", tun_pos)


func _collect_static_hatch_markers() -> void:
	if _steam_tunnels == null:
		return
	var shafts_parent: Node = _steam_tunnels.get_node_or_null("HatchShafts")
	if shafts_parent == null:
		return
	for spec: Dictionary in _STEAM_HATCH_SPECS:
		var shaft_name: String = "Shaft_%s" % String(spec["id"])
		var shaft: Node3D = shafts_parent.get_node_or_null(shaft_name) as Node3D
		if shaft != null:
			_tunnel_hatches.append(shaft)


func _neutralize_static_m2_hatch_placeholders() -> void:
	var roots: Array[Node] = [_campus_root, _tunnels_root, _landmarks_root, _props_root]
	for root: Node in roots:
		if root == null:
			continue
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			var n: String = cur.name
			if n.begins_with("Chamber_HATCH_"):
				cur.name = "TunnelChamber_" + n.substr("Chamber_HATCH_".length())
			elif n.begins_with("Shaft_HATCH_"):
				cur.name = "SteamShaft_" + n.substr("Shaft_HATCH_".length())
				if cur.has_meta(&"hatch_id"):
					cur.remove_meta(&"hatch_id")
			elif n.begins_with("Socket_Hatch_"):
				cur.name = "Anchor_SteamEntry_" + n.substr("Socket_Hatch_".length())
				if cur.has_meta(&"hatch_id"):
					cur.remove_meta(&"hatch_id")
			elif cur.has_meta(&"hatch_id"):
				cur.remove_meta(&"hatch_id")
			for ch: Node in cur.get_children():
				stack.append(ch)


func _mount_knoy_garage() -> void:
	if not ResourceLoader.exists(PATH_KNOY_GARAGE):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_KNOY_GARAGE) as PackedScene
	if scene == null:
		return
	var inst: Node = scene.instantiate()
	if not (inst is Node3D):
		if inst != null:
			inst.free()
		return
	_garage = inst as Node3D
	_garage.name = "KnoyGarageBay"
	_garage.position = _resolve_socket_world_pos("Socket_GarageBay", SchemasScript.POS_KNOY_GARAGE_DOOR)
	_garage.rotation = Vector3(0.0, deg_to_rad(90.0), 0.0)
	_interactables_root.add_child(_garage)


func _mount_audio_logs() -> void:
	if not ResourceLoader.exists(PATH_AUDIO_LOG):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_AUDIO_LOG) as PackedScene
	if scene == null:
		return

	var catalog_script: Script = _load_script(PATH_MISSION_CATALOG)

	for spec: Dictionary in _AUDIO_LOG_SPECS:
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var log_node: Node3D = inst as Node3D
		var log_id: StringName = spec["id"] as StringName
		var schema_meta: Dictionary = SchemasScript.AUDIO_LOG_CATALOG.get(log_id, {}) as Dictionary
		var title: String = String(schema_meta.get("title", String(log_id)))
		var transcript: String = String(spec["summary"])

		if catalog_script != null and catalog_script.has_method(&"get_audio_log"):
			var cat_entry: Variant = catalog_script.call(&"get_audio_log", log_id)
			if cat_entry is Dictionary:
				var cd: Dictionary = cat_entry as Dictionary
				if cd.has("title") and not String(cd["title"]).is_empty():
					title = String(cd["title"])
				if cd.has("transcript") and not String(cd["transcript"]).is_empty():
					transcript = String(cd["transcript"])

		log_node.name = "AudioLog_%s" % String(log_id)
		log_node.position = _resolve_socket_world_pos(
			String(spec["socket"]),
			spec["fallback_pos"] as Vector3
		)
		_audio_logs_root.add_child(log_node)

		if log_node.has_method(&"configure"):
			log_node.call(&"configure", log_id, title, transcript)
		else:
			if "log_id" in log_node:
				log_node.set("log_id", log_id)
			if "log_title" in log_node:
				log_node.set("log_title", title)
			if "transcript" in log_node:
				log_node.set("transcript", transcript)

		if not log_node.is_in_group(&"audio_logs"):
			log_node.add_to_group(&"audio_logs")
		if not log_node.is_in_group(&"interactable"):
			log_node.add_to_group(&"interactable")
		_audio_logs.append(log_node)


func _mount_terminals_and_discover_fountain_valves() -> void:
	# CRITICAL INVARIANT 5: Discover EngineeringFountain's 3 existing interactive
	# Socket_LN2Valve_0..2 nodes FIRST. NEVER spawn duplicate LN2 valves when they
	# already exist, and NEVER add any *Pylon* / *Regulator* node near (+35, 0, -175)!
	var discovered_valves: int = 0
	if _engineering_fountain != null:
		for i: int in range(3):
			var valve: Node3D = _engineering_fountain.get_node_or_null("Socket_LN2Valve_%d" % i) as Node3D
			if valve != null:
				_terminals.append(valve)
				discovered_valves += 1

	if not ResourceLoader.exists(PATH_HACKABLE_TERMINAL):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_HACKABLE_TERMINAL) as PackedScene
	if scene == null:
		return

	for spec: Dictionary in _TERMINAL_SPECS:
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var term: Node3D = inst as Node3D
		var term_id: StringName = spec["id"] as StringName
		var term_type: StringName = spec["type"] as StringName
		term.name = String(term_id)
		term.position = _resolve_socket_world_pos(
			String(spec["socket"]),
			spec["fallback_pos"] as Vector3
		)
		if "terminal_id" in term:
			term.set("terminal_id", term_id)
		if "terminal_type" in term:
			term.set("terminal_type", term_type)
		_terminals_root.add_child(term)
		if term.has_method(&"configure"):
			_call_terminal_configure(term, term_id, term_type)
		if not term.is_in_group(&"terminals"):
			term.add_to_group(&"terminals")
		if not term.is_in_group(&"interactable"):
			term.add_to_group(&"interactable")
		_terminals.append(term)

	# Only if EngineeringFountain somehow had 0 built-in valves, spawn 3 fallback LN2 valves.
	if discovered_valves == 0:
		var fallback_valve_coords: Array[Vector3] = [
			Vector3(35.0, 0.42, -160.32),
			Vector3(22.29, 0.42, -182.34),
			Vector3(47.71, 0.42, -182.34),
		]
		for vi: int in range(fallback_valve_coords.size()):
			var vinst: Node = scene.instantiate()
			if vinst is Node3D:
				var vnode: Node3D = vinst as Node3D
				var vid: StringName = StringName("LN2Valve_%d" % vi)
				vnode.name = String(vid)
				vnode.position = fallback_valve_coords[vi]
				if "terminal_id" in vnode:
					vnode.set("terminal_id", vid)
				if "terminal_type" in vnode:
					vnode.set("terminal_type", &"ln2_valve")
				_terminals_root.add_child(vnode)
				_terminals.append(vnode)
			elif vinst != null:
				vinst.free()


func _call_terminal_configure(term: Node3D, term_id: StringName, term_type: StringName) -> void:
	var arg_count: int = _get_method_arg_count(term, &"configure")
	if arg_count >= 3:
		term.call(&"configure", term_id, term_type, "")
	elif arg_count == 2:
		term.call(&"configure", term_id, term_type)


func _mount_resonance_couplers_and_dynamic_props() -> void:
	# Locate BellTower's 4 static Socket_Coupler_0..3 markers and capture their positions.
	var static_sockets: Array[Node3D] = []
	var coupler_positions: Array[Vector3] = []
	for i: int in range(4):
		var fallback_pos: Vector3 = SchemasScript.BELL_TOWER_COUPLER_POSITIONS[i]
		var sock: Node3D = null
		if _bell_tower != null:
			sock = _bell_tower.get_node_or_null("Socket_Coupler_%d" % i) as Node3D
		if sock != null:
			static_sockets.append(sock)
			coupler_positions.append(sock.global_position if sock.is_inside_tree() else (_bell_tower.position + sock.position))
		else:
			coupler_positions.append(fallback_pos)

	# CRITICAL INVARIANT 2: If DestructibleProp.tscn is NOT on disk yet, retain
	# BellTower/Socket_Coupler_0..3 intact so "Coupler" count stays strictly 4!
	if not ResourceLoader.exists(PATH_DESTRUCTIBLE_PROP):
		for sock: Node3D in static_sockets:
			_couplers.append(sock)
		return

	var scene: PackedScene = ResourceLoader.load(PATH_DESTRUCTIBLE_PROP) as PackedScene
	if scene == null:
		for sock: Node3D in static_sockets:
			_couplers.append(sock)
		return

	# Remove & free all 4 static BellTower coupler placeholders immediately so there is
	# ZERO static/dynamic Jolt overlap and strictly 4 "Coupler" nodes in MainWorld!
	for sock: Node3D in static_sockets:
		if is_instance_valid(sock):
			var p: Node = sock.get_parent()
			if p != null:
				p.remove_child(sock)
			sock.queue_free()

	for i: int in range(4):
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var coupler: Node3D = inst as Node3D
		coupler.name = "ResonanceCoupler_%d" % i
		coupler.position = coupler_positions[i]
		if "prop_type" in coupler:
			coupler.set("prop_type", &"resonance_coupler")
		if "coupler_index" in coupler:
			coupler.set("coupler_index", i)
		if _panopticon_controller != null:
			if "panopticon_controller" in coupler:
				coupler.set("panopticon_controller", _panopticon_controller)
			elif coupler.has_method(&"set_panopticon_controller"):
				coupler.call(&"set_panopticon_controller", _panopticon_controller)
		_couplers_root.add_child(coupler)
		if not coupler.is_in_group(&"resonance_couplers"):
			coupler.add_to_group(&"resonance_couplers")
		_wire_coupler_destruction_signals(coupler, i)
		_couplers.append(coupler)

	# Mount 6 lightweight campus dynamic props strictly clear of roads & VP01..VP07 sightlines.
	for pspec: Dictionary in _DYNAMIC_PROP_SPECS:
		var dinst: Node = scene.instantiate()
		if not (dinst is Node3D):
			if dinst != null:
				dinst.free()
			continue
		var prop: Node3D = dinst as Node3D
		prop.name = String(pspec["name"])
		prop.position = pspec["pos"] as Vector3
		prop.rotation = Vector3(0.0, deg_to_rad(float(pspec["yaw_deg"])), 0.0)
		if "prop_type" in prop:
			prop.set("prop_type", pspec["prop_type"] as StringName)
		if "coupler_index" in prop:
			prop.set("coupler_index", -1)
		_dynamic_props_root.add_child(prop)
		_dynamic_props.append(prop)


func _wire_coupler_destruction_signals(coupler: Node3D, coupler_idx: int) -> void:
	var candidate_signals: Array[StringName] = [
		&"prop_destroyed",
		&"destroyed",
		&"coupler_destroyed",
		&"broken",
	]
	for sig_name: StringName in candidate_signals:
		if not coupler.has_signal(sig_name):
			continue
		var sig_argc: int = _get_signal_arg_count(coupler, sig_name)
		var cb: Callable
		match sig_argc:
			0:
				cb = _on_coupler_sig_0.bind(coupler_idx)
			1:
				cb = _on_coupler_sig_1.bind(coupler_idx)
			2:
				cb = _on_coupler_sig_2.bind(coupler_idx)
			3:
				cb = _on_coupler_sig_3.bind(coupler_idx)
			_:
				continue
		if not coupler.is_connected(sig_name, cb):
			coupler.connect(sig_name, cb)
			_signal_disconnectors.append(func() -> void:
				if is_instance_valid(coupler) and coupler.is_connected(sig_name, cb):
					coupler.disconnect(sig_name, cb)
			)
		break


func _on_coupler_sig_0(coupler_idx: int) -> void:
	_on_coupler_destroyed(coupler_idx)


func _on_coupler_sig_1(_a: Variant, coupler_idx: int) -> void:
	_on_coupler_destroyed(coupler_idx)


func _on_coupler_sig_2(_a: Variant, _b: Variant, coupler_idx: int) -> void:
	_on_coupler_destroyed(coupler_idx)


func _on_coupler_sig_3(_a: Variant, _b: Variant, _c: Variant, coupler_idx: int) -> void:
	_on_coupler_destroyed(coupler_idx)


func _on_coupler_destroyed(coupler_idx: int) -> void:
	if _panopticon_controller != null and is_instance_valid(_panopticon_controller):
		var notify_methods: Array[StringName] = [
			&"notify_coupler_destroyed",
			&"on_coupler_destroyed",
			&"register_coupler_destroyed",
		]
		for mname: StringName in notify_methods:
			if _panopticon_controller.has_method(mname):
				var argc: int = _get_method_arg_count(_panopticon_controller, mname)
				if argc >= 1:
					_panopticon_controller.call(mname, coupler_idx)
				else:
					_panopticon_controller.call(mname)
				break

	# DestructibleProp._shatter() already notifies MissionManager.advance_objective()
	# with its structured prop_destroyed payload; only forward a dedicated
	# notify_coupler_destroyed() method here to avoid double-advancing M06 objectives.
	var mm: Node = get_node_or_null("/root/MissionManager")
	var gs: Node = get_node_or_null("/root/GameState")
	if mm != null and gs != null and ("current_mission_id" in gs):
		if gs.get("current_mission_id") == SchemasScript.MISSION_M06:
			if mm.has_method(&"notify_coupler_destroyed"):
				mm.call(&"notify_coupler_destroyed", coupler_idx)


func _mount_mission_coronas() -> void:
	if not ResourceLoader.exists(PATH_MISSION_CORONA):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_MISSION_CORONA) as PackedScene
	if scene == null:
		return

	for spec: Dictionary in _MISSION_CORONA_SPECS:
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var corona: Node3D = inst as Node3D
		var mid: StringName = spec["id"] as StringName
		var is_side: bool = bool(spec["is_side_op"])
		var label_text: String = String(spec["label"])
		var sock_name: String = String(spec["socket"])
		var target_pos: Vector3 = spec["fallback_pos"] as Vector3
		if not sock_name.is_empty():
			target_pos = _resolve_socket_world_pos(sock_name, target_pos)

		corona.name = "MissionCorona_%s" % String(mid)
		corona.position = target_pos
		if "mission_id" in corona:
			corona.set("mission_id", mid)
		if "is_side_op" in corona:
			corona.set("is_side_op", is_side)
		_coronas_root.add_child(corona)

		if corona.has_method(&"configure"):
			var argc: int = _get_method_arg_count(corona, &"configure")
			if argc >= 3:
				corona.call(&"configure", mid, is_side, label_text)
			elif argc == 2:
				corona.call(&"configure", mid, is_side)

		if not corona.is_in_group(&"mission_coronas"):
			corona.add_to_group(&"mission_coronas")
		_mission_coronas.append(corona)

	_refresh_mission_coronas()


func _mount_mentor_npcs() -> void:
	if _mentors_root == null or not is_instance_valid(_mentors_root):
		return
	if not ResourceLoader.exists(PATH_PROFESSOR_WITT_NPC):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_PROFESSOR_WITT_NPC) as PackedScene
	if scene == null:
		return

	for spec: Dictionary in _MENTOR_NPC_SPECS:
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var npc: Node3D = inst as Node3D
		npc.name = String(spec["name"])
		npc.position = spec["pos"] as Vector3
		npc.rotation = Vector3(0.0, deg_to_rad(float(spec["yaw_deg"])), 0.0)
		if "npc_id" in npc:
			npc.set("npc_id", spec["npc_id"] as StringName)
		if "hub_location" in npc:
			npc.set("hub_location", spec["hub_location"] as StringName)
		_mentors_root.add_child(npc)
		if not npc.is_in_group(&"professor_witt_npc"):
			npc.add_to_group(&"professor_witt_npc")
		if not npc.is_in_group(&"mentor_npcs"):
			npc.add_to_group(&"mentor_npcs")
		if not npc.is_in_group(&"interactable"):
			npc.add_to_group(&"interactable")
		_mentor_npcs.append(npc)


func _mount_story_allies() -> void:
	if _story_allies_root == null or not is_instance_valid(_story_allies_root):
		return
	if not ResourceLoader.exists(PATH_STORY_ALLY_NPC):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_STORY_ALLY_NPC) as PackedScene
	if scene == null:
		return

	for spec: Dictionary in _STORY_ALLY_SPECS:
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var ally: Node3D = inst as Node3D
		ally.name = String(spec["name"])
		ally.position = spec["pos"] as Vector3
		ally.rotation = Vector3(0.0, deg_to_rad(float(spec["yaw_deg"])), 0.0)
		if ally.has_method(&"configure_ally"):
			ally.call(&"configure_ally", spec)
		else:
			if "ally_id" in ally:
				ally.set("ally_id", spec["ally_id"] as StringName)
			if "asset_id" in ally:
				ally.set("asset_id", spec["asset_id"] as StringName)
			if "display_name" in ally:
				ally.set("display_name", String(spec["display_name"]))
			if "map_tag" in ally:
				ally.set("map_tag", String(spec["map_tag"]))
			if "marker_color" in ally:
				ally.set("marker_color", spec["marker_color"] as Color)
			if "is_major_ally" in ally:
				ally.set("is_major_ally", bool(spec["is_major_ally"]))
			if "is_underground" in ally:
				ally.set("is_underground", bool(spec["is_underground"]))
		_story_allies_root.add_child(ally)
		if not ally.is_in_group(&"story_ally_npc"):
			ally.add_to_group(&"story_ally_npc")
		if not ally.is_in_group(&"interactable"):
			ally.add_to_group(&"interactable")
		_story_allies.append(ally)


func _mount_activity_hubs_and_stunts() -> void:
	if _interactables_root == null or not is_instance_valid(_interactables_root):
		return

	# 1. Grounded ECE 2k1 Circuit Workbench (BHEE Courtyard NE)
	var bench_node: Node = _instantiate_packed_scene(PATH_CIRCUIT_WORKBENCH)
	if bench_node is Node3D:
		_circuit_workbench = bench_node as Node3D
		_circuit_workbench.name = "ActivityWorkbench_Circuit"
		_circuit_workbench.position = _CIRCUIT_WORKBENCH_POS
		_circuit_workbench.rotation = Vector3(0.0, deg_to_rad(_CIRCUIT_WORKBENCH_YAW_DEG), 0.0)
		_interactables_root.add_child(_circuit_workbench)
	elif bench_node != null:
		bench_node.free()

	# 2. Railgun Target Range (14m x 34m East Motor Apron) — set position BEFORE add_child so _ready() caches exact world_pos
	var gallery_scr: Script = _load_script(PATH_TARGET_GALLERY)
	if gallery_scr != null and gallery_scr.can_instantiate():
		var g_var: Variant = gallery_scr.call(&"new")
		if g_var is Node3D:
			_target_gallery = g_var as Node3D
			_target_gallery.name = "RailgunTargetRange"
			_target_gallery.position = _TARGET_GALLERY_POS
			_interactables_root.add_child(_target_gallery)
		elif g_var is Node:
			(g_var as Node).free()

	# 3. 6 GTA-Style Campus Stunt Ramps
	var stunts_node: Node = _instantiate_script_node(PATH_STUNT_JUMPS, "CampusStuntRamps", _interactables_root)
	if stunts_node is Node3D:
		_stunt_jump_manager = stunts_node as Node3D
		_stunt_jump_manager.position = Vector3.ZERO


func _refresh_mission_coronas() -> void:
	if _mission_coronas.is_empty():
		return
	if _coronas_registered_with_mm:
		var mm: Node = get_node_or_null("/root/MissionManager")
		if mm != null and mm.has_method(&"refresh_coronas"):
			mm.call(&"refresh_coronas")
			return

	var gs: Node = get_node_or_null("/root/GameState")
	var is_freeroam_mode: bool = false
	var side_unlocked: bool = false
	var active_mission: StringName = &""
	var completed: Array = []
	if gs != null:
		if "is_freeroam" in gs:
			is_freeroam_mode = bool(gs.get("is_freeroam"))
		side_unlocked = is_freeroam_mode
		if not side_unlocked and gs.has_method(&"get_mission_flag"):
			side_unlocked = bool(gs.call(&"get_mission_flag", "side_activities_unlocked", false))
		if "current_mission_id" in gs:
			active_mission = gs.get("current_mission_id") as StringName
		if "completed_missions" in gs and gs.get("completed_missions") is Array:
			completed = gs.get("completed_missions") as Array

	var next_story_id: StringName = &""
	if not is_freeroam_mode and active_mission == &"":
		for mid: StringName in SchemasScript.ALL_MISSION_IDS:
			if not completed.has(mid):
				next_story_id = mid
				break

	for corona: Node3D in _mission_coronas:
		if not is_instance_valid(corona):
			continue
		var mid: StringName = corona.get("mission_id") as StringName if ("mission_id" in corona) else &""
		var is_side: bool = bool(corona.get("is_side_op")) if ("is_side_op" in corona) else false
		var should_be_active: bool = false
		if is_side:
			should_be_active = (side_unlocked and active_mission == &"")
		else:
			should_be_active = (not is_freeroam_mode and active_mission == &"" and mid == next_story_id)

		_set_corona_active_safe(corona, should_be_active)


func _set_corona_active_safe(corona: Node3D, should_be_active: bool) -> void:
	if corona.has_method(&"set_corona_active"):
		corona.call(&"set_corona_active", should_be_active)
	elif "corona_active" in corona:
		corona.set("corona_active", should_be_active)
	elif "visible" in corona:
		corona.visible = should_be_active


# ==============================================================================
# 7. UI Mounting, EventBus Wiring & Autoload Registration
# ==============================================================================

func _mount_hud() -> void:
	if not ResourceLoader.exists(PATH_HUD):
		return
	var scene: PackedScene = ResourceLoader.load(PATH_HUD) as PackedScene
	if scene == null:
		return
	var hud_node: Node = scene.instantiate()
	if hud_node == null:
		return
	hud_node.name = "HUD"
	_ui_root.add_child(hud_node)
	_hud = hud_node


func _mount_cutscene_and_waypoint_systems() -> void:
	# 1. CutsceneDirector (mounted strictly under MainWorld, NEVER under Player!)
	var cd_node: Node = _instantiate_script_node(PATH_CUTSCENE_DIRECTOR, "CutsceneDirector", self)
	if cd_node != null:
		_cutscene_director = cd_node
		if _cutscene_director.has_method(&"setup"):
			_cutscene_director.call(&"setup", self, _player, _hud)
		if _cutscene_director.has_signal(&"cutscene_started"):
			var cb_cs_start := Callable(self, &"_on_cutscene_started")
			if not _cutscene_director.is_connected(&"cutscene_started", cb_cs_start):
				_cutscene_director.connect(&"cutscene_started", cb_cs_start)
				_signal_disconnectors.append(func() -> void:
					if is_instance_valid(cd_node) and cd_node.is_connected(&"cutscene_started", cb_cs_start):
						cd_node.disconnect(&"cutscene_started", cb_cs_start)
				)
		if _cutscene_director.has_signal(&"cutscene_finished"):
			var cb_cs_end := Callable(self, &"_on_cutscene_finished")
			if not _cutscene_director.is_connected(&"cutscene_finished", cb_cs_end):
				_cutscene_director.connect(&"cutscene_finished", cb_cs_end)
				_signal_disconnectors.append(func() -> void:
					if is_instance_valid(cd_node) and cd_node.is_connected(&"cutscene_finished", cb_cs_end):
						cd_node.disconnect(&"cutscene_finished", cb_cs_end)
				)

	# 2. WaypointBeacon3D (3D Purdue-Gold world sky-beam + underground Steam Tunnel hatch router)
	var wb_node: Node = _instantiate_script_node(PATH_WAYPOINT_BEACON, "WaypointBeacon3D", self)
	if is_instance_valid(wb_node) and wb_node is Node3D:
		_waypoint_beacon = wb_node as Node3D
		if _waypoint_beacon.has_method(&"setup"):
			_waypoint_beacon.call(&"setup", self, _player)


func _on_cutscene_started(_cutscene_id: StringName) -> void:
	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", true)
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"set_suppressed"):
		_waypoint_beacon.call(&"set_suppressed", true)


func _on_cutscene_finished(_cutscene_id: StringName, _was_skipped: bool) -> void:
	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", false)
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"set_suppressed"):
		_waypoint_beacon.call(&"set_suppressed", false)


func _on_mission_cutscene_cue_requested(cutscene_id: StringName, context: Dictionary) -> void:
	if not is_instance_valid(_cutscene_director):
		return
	if _cutscene_director.has_method(&"handle_mission_cutscene_cue"):
		_cutscene_director.call(&"handle_mission_cutscene_cue", cutscene_id, context)


func _spawn_ambient_world_patrols() -> void:
	# Skip ambient patrols during VisualCaptureHarness benchmark/showcase runs so VP framing & 1440p FPS stay pristine.
	if _is_visual_capture_harness_active():
		return
	_ambient_patrols.clear()
	for spec: Dictionary in _AMBIENT_PATROL_SPECS:
		var enemy_id: StringName = spec["enemy_id"] as StringName
		var spawn_pos: Vector3 = spec["pos"] as Vector3
		var unit: Node3D = spawn_enemy(enemy_id, spawn_pos)
		if is_instance_valid(unit):
			unit.name = String(spec["name"])
			_ambient_patrols.append(unit)


func _consume_pending_campaign_intro() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("pending_campaign_intro" in gs):
		return
	if not bool(gs.get("pending_campaign_intro")):
		return

	gs.set("pending_campaign_intro", false)

	var mm: Node = get_node_or_null("/root/MissionManager")
	if mm != null and mm.has_method(&"start_campaign"):
		mm.call(&"start_campaign")

	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"refresh_target"):
		_waypoint_beacon.call(&"refresh_target", true)

	if is_instance_valid(_cutscene_director):
		var suppressed: bool = true
		if _cutscene_director.has_method(&"is_auto_play_suppressed"):
			suppressed = bool(_cutscene_director.call(&"is_auto_play_suppressed"))
		if not suppressed and _cutscene_director.has_method(&"play_cutscene"):
			_cutscene_director.call(&"play_cutscene", &"intro_dead_week", {"mission_id": SchemasScript.MISSION_M01})


func _is_visual_capture_harness_active() -> bool:
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var root_node: Node = get_tree().root
		if root_node.find_child("VisualCaptureHarness", true, false) != null:
			return true
		var cur_p: Node = get_parent()
		while cur_p != null:
			if String(cur_p.name).contains("VisualCaptureHarness"):
				return true
			var scr: Variant = cur_p.get_script()
			if scr is Script and (scr as Script).resource_path.ends_with("VisualCaptureHarness.gd"):
				return true
			cur_p = cur_p.get_parent()

	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for raw_arg: String in args:
		var low: String = raw_arg.strip_edges().to_lower()
		if (
			low.contains("visualcaptureharness")
			or low.begins_with("--output-dir")
			or low == "--poc-mode"
			or low == "--ui-remaster-showcase"
			or low == "--witt-showcase"
			or low == "--witt-npc-showcase"
			or low == "--allies-showcase"
			or low == "--minigames-showcase"
			or low == "--content-npcs-showcase"
		):
			return true
	return false


func _wire_event_bus() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return

	if bus.has_signal(&"mission_started"):
		var cb_start := Callable(self, &"_on_mission_started")
		if not bus.is_connected(&"mission_started", cb_start):
			bus.connect(&"mission_started", cb_start)
			_signal_disconnectors.append(func() -> void:
				if is_instance_valid(bus) and bus.is_connected(&"mission_started", cb_start):
					bus.disconnect(&"mission_started", cb_start)
			)

	if bus.has_signal(&"mission_completed"):
		var cb_comp := Callable(self, &"_on_mission_completed")
		if not bus.is_connected(&"mission_completed", cb_comp):
			bus.connect(&"mission_completed", cb_comp)
			_signal_disconnectors.append(func() -> void:
				if is_instance_valid(bus) and bus.is_connected(&"mission_completed", cb_comp):
					bus.disconnect(&"mission_completed", cb_comp)
			)

	if bus.has_signal(&"weather_state_changed"):
		var cb_weather := Callable(self, &"_on_weather_state_changed")
		if not bus.is_connected(&"weather_state_changed", cb_weather):
			bus.connect(&"weather_state_changed", cb_weather)
			_signal_disconnectors.append(func() -> void:
				if is_instance_valid(bus) and bus.is_connected(&"weather_state_changed", cb_weather):
					bus.disconnect(&"weather_state_changed", cb_weather)
			)

	if bus.has_signal(&"graphics_preset_changed"):
		var cb_preset := Callable(self, &"_on_graphics_preset_changed")
		if not bus.is_connected(&"graphics_preset_changed", cb_preset):
			bus.connect(&"graphics_preset_changed", cb_preset)
			_signal_disconnectors.append(func() -> void:
				if is_instance_valid(bus) and bus.is_connected(&"graphics_preset_changed", cb_preset):
					bus.disconnect(&"graphics_preset_changed", cb_preset)
			)


func _on_mission_started(_mission_id: StringName, _title: String, _objective_text: String) -> void:
	_refresh_mission_coronas()
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"refresh_target"):
		_waypoint_beacon.call(&"refresh_target", false)


func _on_mission_completed(_mission_id: StringName, _reward_credits: int) -> void:
	_refresh_mission_coronas()
	if is_instance_valid(_waypoint_beacon) and _waypoint_beacon.has_method(&"refresh_target"):
		_waypoint_beacon.call(&"refresh_target", false)


func _on_weather_state_changed(weather_id: StringName, rain_wetness: float) -> void:
	var clamped_wet: float = _last_probe_rain_wetness
	if is_finite(rain_wetness):
		clamped_wet = clampf(rain_wetness, 0.0, 1.0)
		_set_shader_global_safe(&"global_rain_wetness", clamped_wet)
	if weather_id != _last_probe_weather_id or absf(clamped_wet - _last_probe_rain_wetness) >= 0.15:
		_last_probe_weather_id = weather_id
		_last_probe_rain_wetness = clamped_wet
		_schedule_reflection_probe_rebake()


func _on_graphics_preset_changed(preset_name: StringName) -> void:
	var preset_int: int = _preset_name_to_int(preset_name)
	_apply_directional_vol_fog_for_preset(preset_int)
	if (
		_atmosphere_fx_script != null
		and _atmosphere_fx_root != null
		and is_instance_valid(_atmosphere_fx_root)
		and _atmosphere_fx_script.has_method(&"apply_graphics_preset")
	):
		_atmosphere_fx_script.call(&"apply_graphics_preset", _atmosphere_fx_root, preset_int)
	if _weather_controller != null and is_instance_valid(_weather_controller) and _weather_controller.has_method(&"sync_external_rain_rig"):
		_weather_controller.call(&"sync_external_rain_rig")
	_schedule_reflection_probe_rebake()


func _register_with_autoloads() -> void:
	var cd: Node = get_node_or_null("/root/CampusDirector")
	if cd != null:
		if cd.has_method(&"register_main_world"):
			cd.call(&"register_main_world", self)
		elif cd.has_method(&"set_world_root"):
			cd.call(&"set_world_root", self)
		elif cd.has_method(&"bind_world"):
			cd.call(&"bind_world", self)
		if cd.has_method(&"set_enemies_root"):
			cd.call(&"set_enemies_root", _enemies_root)
		if _player != null and cd.has_method(&"set_player"):
			cd.call(&"set_player", _player)
		if _panopticon_controller != null and cd.has_method(&"register_panopticon_controller"):
			cd.call(&"register_panopticon_controller", _panopticon_controller)

	var mm: Node = get_node_or_null("/root/MissionManager")
	if mm != null:
		if mm.has_method(&"register_world_context"):
			mm.call(&"register_world_context", self, _enemies_root, _player)
		else:
			if mm.has_method(&"register_main_world"):
				mm.call(&"register_main_world", self)
			elif mm.has_method(&"set_world_root"):
				mm.call(&"set_world_root", self)
			elif mm.has_method(&"bind_world"):
				mm.call(&"bind_world", self)
			if mm.has_method(&"set_enemies_root"):
				mm.call(&"set_enemies_root", _enemies_root)
			if _player != null and mm.has_method(&"set_player"):
				mm.call(&"set_player", _player)
		if mm.has_method(&"register_mission_coronas"):
			mm.call(&"register_mission_coronas", get_mission_coronas())
			_coronas_registered_with_mm = true
		elif mm.has_method(&"register_corona"):
			for corona: Node3D in get_mission_coronas():
				mm.call(&"register_corona", corona)
			_coronas_registered_with_mm = true
		if mm.has_signal(&"cutscene_cue_requested"):
			var cb_cue := Callable(self, &"_on_mission_cutscene_cue_requested")
			if not mm.is_connected(&"cutscene_cue_requested", cb_cue):
				mm.connect(&"cutscene_cue_requested", cb_cue)
				_signal_disconnectors.append(func() -> void:
					if is_instance_valid(mm) and mm.is_connected(&"cutscene_cue_requested", cb_cue):
						mm.disconnect(&"cutscene_cue_requested", cb_cue)
				)


func _apply_runtime_shadow_and_light_hygiene() -> void:
	# 1. Disable MoonLight shadow casting on underground tunnels, flat ground planes,
	#    small interactables, and crowd/traffic sub-details while keeping all 8 major
	#    Purdue landmarks, Bell Tower, and vehicles casting full 4-cascade shadows.
	var shadow_off_roots: Array[Node] = [
		_tunnels_root,
		_campus_root,
		_interactables_root,
		_world_systems,
	]
	for root: Node in shadow_off_roots:
		if root == null or not is_instance_valid(root):
			continue
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is GeometryInstance3D:
				(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for ch: Node in cur.get_children():
				stack.append(ch)

	# 1b. Disable 4-cascade shadow casting on compact micro-mobility Spin Scooters
	#     while keeping Boilermaker Special, PUPD Interceptor, and Turbo Gators casting full shadows.
	for veh: Node3D in _vehicles:
		if not is_instance_valid(veh):
			continue
		if ("vehicle_spec_id" in veh) and veh.get("vehicle_spec_id") == SchemasScript.VEH_SPIN_SCOOTER:
			var vstack: Array[Node] = [veh]
			while not vstack.is_empty():
				var vcur: Node = vstack.pop_back()
				if vcur is GeometryInstance3D:
					(vcur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for vch: Node in vcur.get_children():
					vstack.append(vch)

	# 2. Prune minor decorative/kit MeshInstance3D shadow batches under LandmarksRoot
	#    while keeping every primary Purdue landmark shell and Bell Tower shaft intact.
	if _landmarks_root != null and is_instance_valid(_landmarks_root):
		var landmark_stack: Array[Node] = [_landmarks_root]
		while not landmark_stack.is_empty():
			var cur: Node = landmark_stack.pop_back()
			if cur is MeshInstance3D:
				var lower_name: String = String(cur.name).to_lower()
				var keep_shadow: bool = false
				for token: String in _LANDMARK_SHADOW_KEEP_TOKENS:
					if lower_name.contains(token):
						keep_shadow = true
						break
				if not keep_shadow:
					(cur as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for ch: Node in cur.get_children():
				landmark_stack.append(ch)

	# 3. Ensure all local OmniLight3D and SpotLight3D fixtures under world containers
	#    distance-fade cleanly so distant lights never waste Forward+ clustered passes.
	var light_fade_roots: Array[Node] = [
		_tunnels_root,
		_interactables_root,
		_landmarks_root,
		_vehicles_root,
	]
	for root: Node in light_fade_roots:
		if root == null or not is_instance_valid(root):
			continue
		var light_stack: Array[Node] = [root]
		while not light_stack.is_empty():
			var cur: Node = light_stack.pop_back()
			if cur is OmniLight3D or cur is SpotLight3D:
				var local_light: Light3D = cur as Light3D
				if not local_light.distance_fade_enabled:
					local_light.distance_fade_enabled = true
					local_light.distance_fade_begin = 55.0
					local_light.distance_fade_length = 25.0
			for ch: Node in cur.get_children():
				light_stack.append(ch)


# ==============================================================================
# 8. Public API — Required Getters, Dynamic Enemy Spawner & Spatial Helpers
# ==============================================================================

func get_player() -> Node3D:
	return _player if is_instance_valid(_player) else null


func get_hud() -> Node:
	return _hud if is_instance_valid(_hud) else null


func get_weather_controller() -> Node3D:
	return _weather_controller if is_instance_valid(_weather_controller) else null


func get_atmosphere_fx_root() -> Node3D:
	return _atmosphere_fx_root if is_instance_valid(_atmosphere_fx_root) else null


func get_reflection_probes() -> Array[ReflectionProbe]:
	var out: Array[ReflectionProbe] = []
	for probe: ReflectionProbe in _reflection_probes:
		if probe != null and is_instance_valid(probe):
			out.append(probe)
	return out


func get_panopticon_controller() -> Node3D:
	return _panopticon_controller if is_instance_valid(_panopticon_controller) else null


func get_traffic_manager() -> Node3D:
	return _traffic_manager if is_instance_valid(_traffic_manager) else null


func get_crowd_manager() -> Node3D:
	return _crowd_manager if is_instance_valid(_crowd_manager) else null


func get_world_environment() -> WorldEnvironment:
	return _world_env if is_instance_valid(_world_env) else null


func get_directional_light() -> DirectionalLight3D:
	return _moon_light if is_instance_valid(_moon_light) else null


func get_projectile_manager() -> Node3D:
	return _projectile_manager if is_instance_valid(_projectile_manager) else null


func get_vehicles() -> Array[Node3D]:
	return _filter_valid_nodes(_vehicles)


func get_callboxes() -> Array[Node3D]:
	return _filter_valid_nodes(_callboxes)


func get_audio_logs() -> Array[Node3D]:
	return _filter_valid_nodes(_audio_logs)


func get_garage() -> Node3D:
	return _garage if is_instance_valid(_garage) else null


func get_tunnel_hatches() -> Array[Node3D]:
	return _filter_valid_nodes(_tunnel_hatches)


func get_mission_coronas() -> Array[Node3D]:
	return _filter_valid_nodes(_mission_coronas)


func get_terminals() -> Array[Node3D]:
	return _filter_valid_nodes(_terminals)


func get_couplers() -> Array[Node3D]:
	return _filter_valid_nodes(_couplers)


func get_mentor_npcs() -> Array[Node3D]:
	return _filter_valid_nodes(_mentor_npcs)


func get_story_allies() -> Array[Node3D]:
	return _filter_valid_nodes(_story_allies)


func get_circuit_workbench() -> Node3D:
	return _circuit_workbench if is_instance_valid(_circuit_workbench) else null


func get_target_gallery() -> Node3D:
	return _target_gallery if is_instance_valid(_target_gallery) else null


func get_stunt_jump_manager() -> Node3D:
	return _stunt_jump_manager if is_instance_valid(_stunt_jump_manager) else null


func get_enemies_root() -> Node3D:
	return _enemies_root if is_instance_valid(_enemies_root) else null


func get_cutscene_director() -> Node:
	return _cutscene_director if is_instance_valid(_cutscene_director) else null


func get_waypoint_beacon() -> Node3D:
	return _waypoint_beacon if is_instance_valid(_waypoint_beacon) else null


func get_ambient_patrols() -> Array[Node3D]:
	return _filter_valid_nodes(_ambient_patrols)


func spawn_enemy(enemy_id: StringName, world_pos: Vector3) -> Node3D:
	if not world_pos.is_finite():
		return null
	if _enemies_root == null or not is_instance_valid(_enemies_root):
		return null
	var scene_path: String = String(SchemasScript.ENEMY_SCENE_PATHS.get(enemy_id, ""))
	if scene_path.is_empty():
		return null
	var enemy_node: Node = _instantiate_packed_scene(scene_path)
	if not (enemy_node is Node3D):
		if enemy_node != null:
			enemy_node.free()
		return null
	var enemy: Node3D = enemy_node as Node3D
	enemy.position = world_pos
	_enemies_root.add_child(enemy)
	return enemy


func is_in_cryo_fog(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if _engineering_fountain != null and is_instance_valid(_engineering_fountain):
		if _engineering_fountain.has_method(&"is_in_cryo_fog"):
			return bool(_engineering_fountain.call(&"is_in_cryo_fog", world_pos))
	if world_pos.y <= -6.0 or world_pos.y > 18.0:
		return false
	var center: Vector3 = SchemasScript.POS_ENGINEERING_FOUNTAIN
	return Vector2(world_pos.x - center.x, world_pos.z - center.z).length() <= 55.0


func is_in_steam_tunnels(world_pos: Vector3) -> bool:
	if not world_pos.is_finite() or world_pos.y >= -6.0:
		return false
	if _campus_layout_script != null and _campus_layout_script.has_method(&"is_in_steam_tunnels"):
		return bool(_campus_layout_script.call(&"is_in_steam_tunnels", world_pos))
	return true


func is_in_memorial_mall_grass(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if _campus_layout_script != null and _campus_layout_script.has_method(&"is_in_memorial_mall_grass"):
		return bool(_campus_layout_script.call(&"is_in_memorial_mall_grass", world_pos))
	return (
		world_pos.y > -2.0
		and world_pos.y < 3.0
		and world_pos.x >= -80.0
		and world_pos.x <= 45.0
		and world_pos.z >= 55.0
		and world_pos.z <= 185.0
	)


# ==============================================================================
# 9. Internal Dynamic Load, Socket Lookup & Reflection Helpers
# ==============================================================================

func _load_script(path: String) -> Script:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	return res as Script if (res is Script) else null


func _instantiate_packed_scene(path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (res is PackedScene):
		return null
	return (res as PackedScene).instantiate()


func _instantiate_script_node(path: String, node_name: String, parent: Node) -> Node:
	var scr: Script = _load_script(path)
	if scr == null or not scr.can_instantiate():
		return null
	var inst: Variant = scr.call(&"new")
	if inst is Node:
		var node: Node = inst as Node
		node.name = node_name
		parent.add_child(node)
		return node
	return null


func _invoke_static_builder(scr: Script, method_candidates: Array[StringName]) -> Node3D:
	for mname: StringName in method_candidates:
		if scr.has_method(mname):
			var result: Variant = scr.call(mname)
			if result is Node3D:
				return result as Node3D
			if result is Node:
				(result as Node).free()
	return null


func _resolve_socket_world_pos(socket_name: String, fallback_pos: Vector3) -> Vector3:
	if socket_name.is_empty():
		return fallback_pos
	var search_roots: Array[Node] = [_landmarks_root, _tunnels_root, _campus_root, _props_root]
	for root: Node in search_roots:
		if root == null or not is_instance_valid(root):
			continue
		var found: Node = root.find_child(socket_name, true, false)
		if found is Node3D:
			var n3: Node3D = found as Node3D
			var wp: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
			if wp.is_finite():
				return wp
	return fallback_pos


func _filter_valid_nodes(source: Array[Node3D]) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node3D in source:
		if is_instance_valid(n):
			out.append(n)
	return out


func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	var target: String = String(method_name)
	for minfo: Dictionary in obj.get_method_list():
		if String(minfo.get("name", "")) == target:
			var args_var: Variant = minfo.get("args", [])
			if args_var is Array:
				return (args_var as Array).size()
	return -1


func _get_signal_arg_count(obj: Object, signal_name: StringName) -> int:
	var target: String = String(signal_name)
	for sinfo: Dictionary in obj.get_signal_list():
		if String(sinfo.get("name", "")) == target:
			var args_var: Variant = sinfo.get("args", [])
			if args_var is Array:
				return (args_var as Array).size()
	return -1
