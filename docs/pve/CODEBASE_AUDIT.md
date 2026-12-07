I didn't write audit_codebase.md: I'm a read-only subagent, so the full report is below. Line refs are approximate to within a few lines. Everything is confirmed by reading code; nothing was run in Godot.

# qiStudios keep/delete/refactor audit (branch pve-lan, Godot 4.6)

## 0. Summary
- **Boot flow:** project.godot main scene = res://ui/TitleScreen.tscn. Autoloads, in order: EventBus, GameState, GraphicsPresetManager, AssetRegistry, AudioSynthesizer, CampusDirector, MissionManager, SaveManager, ProfessorWittAdvisor.
- **No `scenes/` dir exists.** Scenes sit next to their scripts.
- **Removing autoloads causes no parse errors.** Every reference to MissionManager, CampusDirector or ProfessorWittAdvisor uses `get_node_or_null("/root/X")` plus `has_method`/`call` (duck typing). A grep for direct `X.method()` calls found only comments. Removing them only loses behavior. The real hard dependencies are the preload/load paths listed in section 9.
- **Biggest LAN blocker:** GameState is a singleton holding one player's hp, armor, ammo, weapons, position and upgrades. Enemies damage the player by calling `GameState.apply_player_damage` directly. This has to become per-peer player state.

## 1. Map / campus generation and streaming (all KEEP)
- **Open-world scene:** res://world/PurdueOneToOneWorld.tscn + .gd (~2341 lines). TitleScreen.gd L10–12 defines OPEN_WORLD; `start_free_roam()` L261–288 loads it.
- **PurdueOneToOneWorld.gd `_ready` (L351–377)** runs these in order:
  - `OsmCampusLoader.ensure_loaded` (world/osm/OsmCampusLoader.gd + purdue_osm_1to1.json)
  - env/lighting and reflection probes
  - `_mount_base_ground` L741, which calls `procgen/OsmGroundAndRoadsBuilder.build_campus_ground_and_roads()`
  - ProjectileManager L750
  - `_mount_player` L759
  - `_mount_world_systems` L815: WeatherTimeController, AtmosphereFXBuilder, PanopticonEyeController
  - `_mount_chunk_streamer` L903
  - `_mount_interior_streamer` L1022
  - `_mount_vehicles` L1582 (`_VEHICLE_SPAWN_SPECS` L107+, 12 vehicles)
  - `_mount_interactables` L1609
  - HUD L1790
  - cutscene/waypoint L1801
  - EventBus wiring L1850
  - `_register_with_autoloads` L1927
  - `_consume_pending_campaign_intro` L1964
- **Story-coupled pieces in PurdueOneToOneWorld:**
  - `_mount_mentor_npcs` L1651: 2 ProfessorWittNPCs → DELETE
  - StoryAllyNPC ×5 at L1718 → DELETE
  - 16 BlueLightCallboxes at L1615 register with CampusDirector → KEEP only if repurposed (heal/ammo station)
  - `_register_with_autoloads` L1927–1961: CampusDirector (register_main_world, set_enemies_root, set_player, register_panopticon_controller) and MissionManager (register_world_context, cutscene_cue_requested)
  - `_consume_pending_campaign_intro` L1964–1985 → REFACTOR (see section 6)
  - `_mount_player` L772–798: one player only, spawn (0,0.3,42), reads gs.player_position → needs per-peer spawn points
  - `spawn_enemy` L2127 → good base for a wave spawner
- **world/streaming/ChunkStreamer3D.gd (1421 lines) — KEEP:**
  - 160 m chunks (CHUNK_SIZE_M from OsmCampusLoader). Rings: active 260 m, preload 360 m, evict 410 m. Max 1 mount per frame. `_process` L92.
  - `_mount_chunk` L709 calls `OsmBuildingExtruder.build_chunk_buildings` L746, `OsmStreetLifePopulator.build_chunk_street_life` L776, and `spawn_chunk_patrols` L848/L952. Liberation tracker L681.
  - Emits chunk_loaded/chunk_evicted and keeps damaged bots across eviction.
  - **LAN note:** streaming is centered on one player. For co-op it must stream around all peers (union of rings), and the host must own enemy spawning.
- **InteriorStreamer3D.gd — KEEP:** aligns 8 interiors (procgen/interiors/*, PurdueInteriorBuilder) to OSM portals (`_PORTAL_ALIGNMENT_DEFS` L95) with 16/24 m hysteresis. Good for dining-hall rest stops: PMU and WALC interiors already exist.
- **CampaignLevelStreamer.gd → DELETE.** It preloads levels/CampaignCatalog.gd at L7 and reads hp at L1149/L1382.
- **procgen/* → KEEP all:** ArchPrimitives, AtmosphereFXBuilder, BellTowerBuilder, CampusInfillBuilder, CampusLayoutGenerator, the Landmark/Hovde/WALC/Fountain builders, InteriorKit, Osm*, PropBuilder, PropDensityPopulator, PurdueInteriorBuilder, RobotMeshBuilder, VehicleMeshBuilder, interiors/*. Small fixes:
  - OsmStreetLifePopulator L195–196 emits the "RESISTANCE NET" aurelius_broadcast (story bark) → REFACTOR/remove.
  - EngineeringFountainBuilder references MissionManager → strip.
  - InteriorKit L2818/2824 checks the `res://levels/` path prefix → harmless, but clean up.
- **world/MainWorld.gd/.tscn (legacy 800 m world) → DELETE.**
  - Has mission/catalog/gallery/stunt paths at L55–72, MissionManager×6, CampusDirector×3, and an intro call at L2243.
  - Mine it for pieces if needed; otherwise remove it from TitleScreen L10.
- **world/CampaignWorld.gd/.tscn → DELETE.** Preloads CampaignCatalog at L10; mounts CutsceneDirector ~L356.

## 2. Player, weapons, damage pipeline
- **entities/player/PlayerController.gd (1876 lines) — REFACTOR for LAN:**
  - Local mirror vars `_local_hp`/armor at L102–105, hydrated from GameState at L173–176.
  - `apply_damage` L1627–1675 calls `gs.apply_player_damage` (L1651) and falls back to local math. Applies the faraday_plating upgrade from gs.upgrades.
  - `consult_advisor` ~L1051 calls ProfessorWittAdvisor → DELETE that input path.
  - `respawn()` L1678 is **never called at runtime**, so there is no death/down/respawn flow. Co-op needs down/revive.
- **WeaponRig.gd and CyberDeckAbility.gd → KEEP mechanics, REFACTOR state.** They read and write active weapon, ammo, quickhacks and RAM through the GameState singleton (GameState L64–75: weapons/ammo/quickhacks/grenades/upgrades/grit_tokens). Move this to per-player state.
- **FirstPersonCamera3D, Player.tscn, ProjectileManager → KEEP.**
- **autoload/GameState.gd:**
  - hp=100/max_hp=100/armor=50/max_armor=100 at L43–46.
  - `set_health` L166.
  - `apply_player_damage` L177–199: armor absorbs first, then emits EventBus player_damaged + player_health_changed.
  - `heal_player` L202.
- **Callers of `gs.apply_player_damage` that bypass the player node** (all must route to `target_player.apply_damage()` on the host):
  - ProjectileManager L1843–1844
  - HeavyQuadMech L695
  - PanopticonDrone L646, L657
  - HotBoxMortar L742
  - PeteOmegaBoss L2090
  - StarshipEnforcer L568, L580, L694
  - levels/stages/L07 L1757 (deleted along with levels/)
- **Readers of hp/armor and player_health_changed listeners:**
  - HUDController `_hydrate_from_gamestate` L1418–1435 (gs.get("hp")), `_on_player_health_changed` L1975, binding at L1357 → keep, but bind to the local peer.
  - ProfessorWittAdvisor L1065 (listener), L1436–1438, L2131, L2199 (low-HP cue) → DELETE
  - MissionManager `_on_player_health_changed` L2200 (fail_mission) → DELETE
  - missions/M01–M06 → DELETE
  - SaveManager L1754 → REFACTOR
  - CampaignLevelStreamer L1149/L1382 → DELETE
  - StoryAllyNPC L676–679 (heal) → DELETE
- **GameState field split:**
  - Story fields to delete: campaign_* (L96–100), current_mission_id, completed_missions, mission_flags, collected_audio_logs, ending_choice, advisor_cues_seen, pending_campaign_intro (L138), cutscenes_watched, `reset_for_campaign` L994.
  - Keep: heat L55–59 (could drive threat level), weapons/ammo/upgrades/grit_tokens (grit = shop currency), `reset_for_freeroam` L1084 (becomes reset_for_run).

## 3. Enemies, bosses, vehicles, NPCs
- **entities/enemies — KEEP all:**
  - EnemyBase.gd: targets group "player"; death SFX L1541–1543; `_play_sfx_3d` L1910; grit tokens ~L1526; touches CampusDirector for heat/pursuit; boss_health_changed signal.
  - Regular enemies: HeavyQuadMech, HotBoxMortar, PanopticonDrone, StarshipEnforcer.
  - **Boss:** PeteOmegaBoss.gd (~2100+ lines). Summons StarshipEnforcer ~L120. Uses `sfx_carillon_curse`, `emp_blast` and `train_horn`. It's a good template for the cyberpunk bosses, but its name and lore are story-flavored.
  - Fix needed: each enemy's direct GameState damage call (section 2) plus CampusDirector heat reporting.
- **world/PanopticonEyeController.gd → REFACTOR (could be a boss or threat-level controller).**
  - CampusDirector×11, MissionManager, ProfessorWittAdvisor references.
  - At max heat, a curse fires every **2.5 s** (CURSE_AUDIO_COOLDOWN_SEC L51). Each one emits an AURELIUS broadcast (L658–668), the carillon SFX and a Witt `trigger_cue("witt_heat_high")` (L669–672). **This is a major repetition source.**
- **Vehicles — KEEP:**
  - entities/vehicles/VehicleController.gd plus BaseVehicle, BoilermakerSpecial, HoverMicro, InterceptorEV, StarshipCarrier (.tscn).
  - VehicleController writes GameState vehicle state (set_vehicle_state) → per-peer in LAN.
  - Also keep audio/EngineAudioNode3D and procgen/VehicleMeshBuilder.
- **NPCs:**
  - KEEP: world/PedestrianCrowdManager.gd, world/TrafficManager.gd, street life from OsmStreetLifePopulator.
  - DELETE: entities/interactables/ProfessorWittNPC.gd, StoryAllyNPC.gd (+ ui/StoryAllyModal).

## 4. Audio
- **AudioSynthesizer (autoload) — REFACTOR.**
  - `_ready` L100–134 creates SynthVoicePool, SynthwaveSequencer (auto_connect=false), AureliusVocoder and an AdvisorVoicePlayer, then calls `SFXPatches.bake_all_wavs`. EventBus wiring L672–696.
  - `play_advisor_voice` L313 (Witt).
  - Brightspace chime L303.
- **Where music starts:** audio/SynthwaveSequencer.gd (543 lines) `_ready()` L112–116 calls `start()` (L140). The sequencer is a child of the autoload, so **music starts at engine boot**, before the title screen. TitleScreen `_start_ambient_audio` L1547 only calls set_music_intensity(0).
- **Why the music repeats:** the whole track is one **32-step loop**: 2 bars at 122 BPM, about 3.9 s.
  - Fixed BASS/ARP/LEAD arrays at L21–42 plus a 4-note bell motif.
  - `_render_live_chunk` L455–541 uses `step_idx = floor(clk / SAMPLES_PER_16TH) % 32`.
  - No song sections, no pattern variation, no randomization. Only heat stars change layer gains.
  - Fix: add multiple patterns/sections (intro, verse, combat, boss, rest-stop), choose them per state, and transpose/mutate every N bars.
- **Why voice lines and SFX repeat:**
  1. `_next_sable_radio_line` L548 cycles **5 fixed** SABLE_RADIO_LINES round-robin.
  2. PA_BROADCAST_LINES L39–60 are hardcoded story lines (mention Maya/BOILER-0) → delete.
  3. `_handle_aurelius_broadcast` L650 sends **every** aurelius_broadcast to the vocoder with no global rate limit and no dedupe.
  4. CampusDirector barks on short cooldowns: VO_PA_AUR_12 grass violation (L766, 15 s); VO_PA_AUR_18 curse (L816, 12 s). `play_pa_broadcast` L1354 / emit L1349. Callbox cooldown 90 s (L25).
  5. PanopticonEyeController curse broadcast every 2.5 s at max heat (above), which also re-triggers the Witt heat cue.
  6. player_damaged SFX (L829) plays on **every hit with no cooldown**. The signal is emitted from GameState.apply_player_damage and also from the PlayerController fallback, so it can double-fire.
  7. weapon_fired SFX (L758) has only ±3% pitch jitter from the LCG at L644, and there's a single fixed patch per event.
  8. OsmStreetLifePopulator L195–196 emits a "RESISTANCE NET" broadcast per chunk mount, so it repeats as chunks stream in.
  9. WittGenerativeDialogue (L1944–1955) only tracks the last mission/objective/lore key. There's no history buffer of spoken lines.
- **Other aurelius_broadcast emitters:** MissionManager.play_pa_broadcast L1876, StoryAllyNPC L1771, StoryAllyModal L458, CircuitWorkbench L112, BrightspaceAudioLog L350, KnoyGarageBay L311/L405, BoilerKeyDoor L493, CutsceneDirector L2219. Most get deleted along with the story.
- **Recommended fix:** a central bark manager with per-line and global cooldowns plus a no-repeat history (shuffle-bag), and a cooldown or rate limit on the hit SFX.
- **audio/ dir classification:**
  - KEEP: SFXPatches, SynthVoicePool, EngineAudioNode3D, AureliusVocoder (fine for robot/boss PA), CharacterVoiceSynth (`speak` L599; needed for the intro cutscene).
  - REFACTOR: SynthwaveSequencer.
  - DELETE: WittGenerativeDialogue (only used by the advisor and Ask-Witt).

## 5. CutsceneDirector / Witt intro
- **File:** world/CutsceneDirector.gd (~9.4k lines). `play_cutscene(id, ctx)` L325. The cutscene ID list starts at L39 (`intro_dead_week`) and L49 (`cs_01_dead_week_awakening`).
- **Intro definition:** L2516–2517 maps both IDs to `_build_cs_01_dead_week_awakening()` at L2656 (header L2653: "12 shots, 75 s, 4 acts"). It uses Witt (CharacterVoiceSynth plus ProfessorWittAdvisor refs, 2 of them) and AURELIUS vocoder lines (L2219).
- **Trigger:**
  1. TitleScreen `start_campaign()` L196 / `start_campaign_chapter()` L228 set `gs.pending_campaign_intro`.
  2. PurdueOneToOneWorld `_consume_pending_campaign_intro` L1964–1985 calls `mm.start_campaign()`, then `play_cutscene(&"intro_dead_week", {"mission_id": MISSION_M01})`. MainWorld L2243 does the same.
- **Refactor:**
  - Keep only cs_01 (rewrite it for the PvE premise) and delete all other cutscene builders.
  - Remove the mission_id context.
  - Trigger it from a GameState flag set by the new "Start" (host) flow.
  - In LAN, the host broadcasts the start and each client plays it locally; add a skip vote.
  - ui/CutsceneOverlay.gd → KEEP (subtitle/letterbox).

## 6. UI
- **ui/TitleScreen.gd (1709 lines)/.tscn → REFACTOR.**
  - Replace campaign/chapter/free-roam buttons with Host / Join / Settings / Quit.
  - Story functions: `start_campaign` L196, `start_campaign_chapter` L228, chapter drawer L883/L1050.
  - Keep graphics menu mount L1074, `_transition_to_world` L1312 (change_scene L1326), and `_resolve_loaded_world_scene` L1337.
  - Remove `_mission_manager`/`_save_manager`/`_professor_witt_advisor` helpers at L1694/1700/1706, plus MAIN_WORLD and CAMPAIGN_WORLD at L10–12.
- **ui/HUDController.gd (4762 lines) + HUD.tscn → REFACTOR.**
  - Keep health/armor/ammo/heat/crosshair/minimap. Story parts to cut:
    - AdvisorPanel/StoryAllyModal/AskWittConsoleModal paths L35/41/42
    - MissionManager×5, ProfessorWittAdvisor×5
    - advisor/mission objective panels ~L1016, L1086–1119, L1629
  - Add teammate health bars.
- **ui/MenusOverlay.gd → REFACTOR.**
  - CAMPAIGN_WORLD, ChapterSelectDrawer and MissionCatalog paths at L11–17.
  - Pause-menu chapter-select button L1966.
  - change_scene at L798, L2844, L2968, L2981.
  - CampusDirector×3, MissionManager×2.
  - Garage/upgrade catalog ~L234, L3575 → **reuse as the dining-hall weapon shop UI.**
- **KEEP:** ui/GraphicsMenu.gd, MinimapSubViewport, UIThemeFactory, CutsceneOverlay. AureliusBanner is optional (boss/PA banner).
- **DELETE:** AdvisorPanel (.gd/.tscn), AskWittConsoleModal, ChapterSelectDrawer, StoryAllyModal, minigames/* (BoilerKeyBreach, BoilermakerTrivia, CircuitOverclock, MinigameModalBase — only used by story interactables).

## 7. Autoloads
- **EventBus → KEEP.** Prune story signals (mission_*, advisor_*, audio_log, cutscene_cue). Also the natural place for a network relay.
- **GameState → REFACTOR.** Strip story fields and split into a per-peer PlayerState plus a shared RunState (wave, threat, shop currency).
- **GraphicsPresetManager → KEEP.**
- **AssetRegistry → KEEP.** Remove the missions/StuntJumpManager and TargetGalleryMinigame clear_cache entries at L1609–1610. They're loaded by path and will error or warn once the files are deleted.
- **AudioSynthesizer → REFACTOR** (section 4).
- **CampusDirector → REFACTOR into a WaveDirector/ThreatDirector.**
  - Keep: heat/wanted, pursuit spawning, enemy scene map L160–169, callbox registry.
  - Remove: PA story barks (L766, L816, L1349–1354), the MissionCatalog load at L1844, MissionManager and ProfessorWittAdvisor references.
- **MissionManager (~3020 lines) → DELETE.**
- **SaveManager → REFACTOR or slim down.** Reads MissionManager, CampusDirector, ProfessorWittAdvisor and hp (L1754). For PvE, keep only settings, unlocks and currency.
- **ProfessorWittAdvisor → DELETE.** Loads WittGenerativeDialogue and AskWittConsoleModal at L27–28; cue constants L42–60.

## 8. Remaining directories
- **entities/interactables:**
  - KEEP: DestructibleProp (strip MissionManager), BlueLightCallbox (repurpose as heal/resupply; strip CampusDirector or point it at the new director).
  - REFACTOR → shop candidate: KnoyGarageBay (CampusDirector; barks at L311/L405).
  - DELETE: BoilerKeyDoor, BrightspaceAudioLog, CircuitWorkbench, HackableTerminal, MissionCorona, ProfessorWittNPC, StoryAllyNPC.
- **entities/puzzles/* → DELETE all:** ConduitNode, FaradayCube(+Dispenser), FloorPedestalPad, LaserRelayPuzzle, LevelAirlockElevator, PhaseFieldGate, PowerConduitLine, PuzzleSignboard3D. They're campaign-stage puzzles.
- **levels/* → DELETE:** CampaignCatalog, CampaignStageBase, components/StageVistaBuilder, stages/L01–L12. Delete together with CampaignWorld and CampaignLevelStreamer because of the hard preloads.
- **missions/* → DELETE:**
  - M01–M06, MissionCatalog, FreeRoamActivities, StuntJumpManager, TargetGalleryMinigame.
  - TargetGallery and StuntJump are optional side activities, but they're coupled to CampusDirector, MissionManager, AssetRegistry and MainWorld.
- **world/:**
  - KEEP: WeatherTimeController, PedestrianCrowdManager, TrafficManager, osm/*, streaming/ChunkStreamer3D, streaming/InteriorStreamer3D.
  - REFACTOR: PanopticonEyeController, PurdueOneToOneWorld, CutsceneDirector, WaypointBeacon3D (uses MissionManager `get_active_mission_step_info`/`get_next_campaign_mission_info` ×3; turn it into a generic objective/rest-stop marker).
  - DELETE: MainWorld, CampaignWorld, CampaignLevelStreamer.
- **materials/MaterialLibrary.gd, shaders/ → KEEP.**
- **core/:** InputBootstrap, MathGeo, PhysicsLayers → KEEP. Schemas → REFACTOR: prune MISSION_*, WITT_CUE_*, WITT_CUE_EXPRESSION_MAP and campaign IDs. Many files reference `SchemasScript.X` constants, so prune only after deleting their users.
- **tests/ → mostly DELETE or REWRITE:**
  - Delete: e2e/t1/t2_campaign_advisor_ui, pivot/PivotDualModeSuite, CapturePivotShowcase.
  - Rewrite: the Tier suites that touch campaign code.
  - Keep and adapt: t1/t2_campus_systems, t1/t2_combat_vehicles, t1/t2_engine_world, E2ERunner, E2ETestBase, SmokeTestRunner, VisualCaptureHarness.
- **assets/, build/, docs/, qa_captures/, .tools/ → not audited in detail.** qa_captures and build are likely disposable artifacts.

## 9. What breaks when the autoloads and story files are removed
- **Parse/load-level breaks (must fix in the same change):**
  - CampaignWorld.gd L10 and CampaignLevelStreamer.gd L7: preload levels/CampaignCatalog.gd → delete them together.
  - ProfessorWittAdvisor L27–28: loads WittGenerativeDialogue/AskWittConsoleModal → delete together.
  - MenusOverlay L11–17: path constants for CampaignWorld/ChapterSelectDrawer/MissionCatalog → load() at runtime fails when used.
  - HUDController L35/41/42: modal paths.
  - MainWorld L55–72: delete the file.
  - AssetRegistry L1609–1610: clear_cache paths.
  - TitleScreen L10–12: scene constants.
  - CampusDirector L1844: loads MissionCatalog.
  - Anything that preloads core/Schemas still works, but removed constants become parse errors. Prune Schemas last.
- **Silent behavior loss (null-guarded, no crash), by removed autoload:**
  - **MissionManager:**
    - Nothing calls `register_world_context` anymore (PurdueOneToOneWorld L1927+).
    - WaypointBeacon shows nothing; HUD objective panel stays empty.
    - Pause-menu chapter select is dead.
    - The intro trigger in `_consume_pending_campaign_intro` calls mm.start_campaign first. Check its guard so the cutscene still plays without mm.
  - **CampusDirector:**
    - Heat/wanted and pursuit spawns stop; enemies no longer report heat or kills (EnemyBase).
    - Callboxes do nothing; the PanopticonEye loses heat input (11 refs).
    - Grass/curse PA barks stop (good). KnoyGarageBay and FreeRoamActivities lose functionality.
    - So replace it rather than just delete it.
  - **ProfessorWittAdvisor:**
    - PlayerController consult_advisor does nothing.
    - HUD advisor panel stays empty; low-HP/heat cues stop (good).
    - CutsceneDirector's 2 advisor refs are guarded. Verify the intro still voices Witt through CharacterVoiceSynth/AudioSynthesizer.play_advisor_voice (L313), which doesn't need the advisor autoload.
