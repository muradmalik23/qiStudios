# Foundation notes: story-file deletion sweep

Author: Foundation deletion sub-worker. Date: 2026-12-07. Nothing is committed; all deletions are staged with `git rm`.

## What was deleted (247 tracked files, all staged `D`)
| Target | Files |
|---|---|
| `levels/` (CampaignCatalog, CampaignStageBase, StageVistaBuilder, L01–L12) | 30 |
| `missions/` (M01–M06, MissionCatalog, FreeRoamActivities, StuntJumpManager, TargetGalleryMinigame) | 20 |
| `entities/puzzles/` | 18 |
| `ui/minigames/` | 8 |
| `tests/e2e/`, `tests/tier5/`, `tests/pivot/`, `tests/run_e2e_suite.ps1` | 29 + 6 + 4 + 1 |
| `assets/audio/witt_campaign/` (42 .ogg + .import + manifest). **Nothing kept.** Only the deleted ProfessorWittAdvisor and the deleted tests loaded it. Cinematics confirmed it may go (`cinematics_to_foundation_keep_witt_assets.md`); salvage copy is in `build/cinematics_salvage/`. | 85 |
| `world/MainWorld.gd/.tscn`, `world/CampaignWorld.gd/.tscn`, `world/streaming/CampaignLevelStreamer.gd` (+ .uid) | 8 |
| `autoload/MissionManager.gd`, `CampusDirector.gd`, `ProfessorWittAdvisor.gd` (+ .uid); the lead removed the autoload entries | 6 |
| `audio/WittGenerativeDialogue.gd`, `ui/AdvisorPanel.gd/.tscn`, `ui/AskWittConsoleModal.gd`, `ui/ChapterSelectDrawer.gd`, `ui/StoryAllyModal.gd` (+ .uid) | 11 |
| `entities/interactables/`: StoryAllyNPC, ProfessorWittNPC, BoilerKeyDoor, BrightspaceAudioLog, MissionCorona (.gd/.gd.uid/.tscn) | 15 |
| `tests/SmokeTestRunner.gd/.tscn/.uid`, `tests/VisualCaptureHarness.gd/.tscn/.uid` (see below) | 6 |

**Kept on purpose:**
- `entities/interactables/` CircuitWorkbench, HackableTerminal, BlueLightCallbox, KnoyGarageBay, DestructibleProp.
- `shaders/advisor_portrait_comm.gdshader`, still referenced (guarded) by `ui/UIThemeFactory.gd:47/647`.
- `assets/models/npc_professor_witt.glb` and `assets/textures/advisor/*`, at Cinematics' request.

**Old harnesses removed instead of patched:**
- `tests/SmokeTestRunner.gd` did `extends "res://tests/e2e/E2ETestBase.gd"`, a hard parse break. Its 11 suites were all story-era: MainWorld, missions, endings, Witt R4, CampusDirector heat/callbox, and the old save format.
- `tests/VisualCaptureHarness.gd` was hard-wired to `res://world/MainWorld.tscn` and exits 1 when it is missing. All its viewpoints are story showcases (AdvisorPanel, Witt, allies, minigames, StoryAllyModal).

Other files only sniff the *names* "SmokeTestRunner"/"VisualCaptureHarness" (HUDController, CutsceneDirector, PanopticonEye, PurdueOneToOneWorld, WaypointBeacon3D). Those are harmless string checks and owners can drop them at leisure.

## Parse-safety edits made in non-Foundation files
**None were needed.** No surviving `.gd` preloads, extends, or uses as a class any deleted file, and no surviving `.tscn`/`.tres` has an `ext_resource` (path or uid) pointing at one. I checked against 72 uids harvested from the deleted files before deleting them.

Foundation-owned edit:
- `autoload/AssetRegistry.gd` ~L1609–1610: removed the two `["res://missions/StuntJumpManager.gd", &"clear_cache"]` and `["res://missions/TargetGalleryMinigame.gd", &"clear_cache"]` entries from the `clear_caches` loop. They were already `ResourceLoader.has_cached` guarded.

## Runtime references to deleted paths, per owning team
"Guarded" means the load sits behind `ResourceLoader.exists` (directly or in a helper), so it is silent. "UNGUARDED" means a plain `load()` that prints an ERROR when reached.

### Map (`procgen/interiors/**`, `procgen/InteriorKit.gd`, `procgen/EngineeringFountainBuilder.gd`)
- **UNGUARDED:**
  - `procgen/interiors/InteriorHovde.gd:209`: `load(BOILERKEY_DOOR_SCENE_PATH)`.
  - `procgen/interiors/InteriorHovde.gd:236`: `load(AUDIO_LOG_SCENE_PATH)`.
  - Both constants are at L23–24 and point to deleted BoilerKeyDoor/BrightspaceAudioLog. They will print "Resource file not found" when the Hovde interior populates.
- Guarded, through `ResourceLoader.exists` helpers: dead code to remove.
  - InteriorBHEE.gd:32/191
  - InteriorElliott.gd:14–15/253/275
  - InteriorLawson.gd:16,18/199,283
  - InteriorMSEEKnoy.gd:22/228
  - InteriorPMU.gd:12/310
  - InteriorWALC.gd:27–28/230,259
  - InteriorBellTowerAnvil.gd:26/208
- String-only checks:
  - InteriorKit.gd:2818, 2824, 2833, 2837: `begins_with("res://levels/")`, `ends_with("BoilerKeyDoor.gd/.tscn")`.
  - InteriorElliott.gd:248, 258: node name.
- Null-guarded `/root/MissionManager` lookups at EngineeringFountainBuilder.gd:72, 125.

### HUD (`ui/HUDController.gd`, `ui/MinimapSubViewport.gd`)
- All guarded:
  - Constants L35, 38–42 (AdvisorPanel, 3 minigames, StoryAllyModal, AskWittConsoleModal).
  - Loads at L928/930, L1016 → `_instantiate_overlay_control_script` (exists-guarded, L1176), L1105/1107, L1160–1167.
- Name-string checks for "AskWittConsoleModal" at L1086, 1094, 1100, 1119, 1331, 1336.
- MinimapSubViewport.gd:777: `find_child("ProfessorWittNPC")` is a dead lookup.
- Null-guarded autoload lookups:
  - ProfessorWittAdvisor: L510, 544, 553, 1084, 1293.
  - MissionManager: L1570, 3936, 3948, 3959.

### Frontend (`ui/MenusOverlay.gd`, `ui/TitleScreen.gd`)
- **MenusOverlay:**
  - Constants L11, 13, 15, 17, 19–21. Every load or change_scene is exists-guarded: L2840/2843, 2965/2968, 2972–2977, 2692/2697, 3394/3395, 4089–4101.
  - Comparisons only: L2917–2919, 2945–2947, 3646–3648.
  - String suffix searches: L3243 (`FreeRoamActivities.gd`), L4046 (`TargetGalleryMinigame.gd`).
  - L2719 node name.
  - Null-guarded autoload lookups: MissionManager L4814, CampusDirector L4826.
- **TitleScreen:**
  - Constants L10, 11, 13.
  - `start_campaign` L212–213, `start_campaign_chapter` L245–246, freeroam L285, `_transition_to_main_world` L1334 and `_resolve_loaded_world_scene` L1339/1353 now fall back to the deleted `MAIN_WORLD_SCENE_PATH`. They all route through `_transition_to_world`, which is exists-guarded. Nothing crashes, but the **campaign/chapter buttons now show "MainWorld.tscn not yet available on disk."**
  - Chapter drawer L1056/1058 is guarded. L1066 is a node name.
  - Null-guarded autoload lookups: MissionManager L1697, ProfessorWittAdvisor L1709.

### Cinematics (`world/CutsceneDirector.gd`, `audio/CharacterVoiceSynth.gd`)
- No path refs. Null-guarded ProfessorWittAdvisor lookups at CutsceneDirector.gd:2199, 2242 and CharacterVoiceSynth.gd:685.
- The cs_01 `voice_id`s (`witt_cs01_ledger`, `witt_cs01_locks`, CutsceneDirector.gd:3016/3079) used to resolve through the deleted advisor. Verify that Witt still voices through CharacterVoiceSynth.

### Match (`world/PanopticonEyeController.gd`, `world/WaypointBeacon3D.gd`)
- No path refs.
- Null-guarded autoload lookups:
  - CampusDirector: PanopticonEye L215, 221, 372, 521, 606, 914, 930, 1378, 1395, 1434.
  - MissionManager: PanopticonEye L1503 and WaypointBeacon3D L206.
  - ProfessorWittAdvisor: PanopticonEye L671.
- Heat input and waypoints are now silently dead.

### Rest Stops (`BlueLightCallbox.gd`, `KnoyGarageBay.gd`)
- Null-guarded CampusDirector lookups: BlueLightCallbox L313, 687, 693; KnoyGarageBay L765. Callbox/garage director features are dead until they are pointed at Match.

### Unlisted owner (CircuitWorkbench, HackableTerminal, DestructibleProp)
- Null-guarded lookups:
  - MissionManager: CircuitWorkbench L113, 133; DestructibleProp L1422; HackableTerminal L2127.
  - CampusDirector: HackableTerminal L2133.
- Coordinator: assign an owner.

## Verification
- **Parse sweep:** `tests/pve/foundation/parse_all.gd`, run via `build/logs/foundation/run_parse_all.ps1`, log in `build/logs/foundation/parse_all.log`. It loaded all 193 .gd under res:// plus 9 key scenes (TitleScreen, PurdueOneToOneWorld, HUD, Player, the 5 kept interactables).
  - Result: 186/193 scripts PASS, 9/9 scenes PASS.
  - The 7 FAILs are all files other teams are editing right now: AudioSynthesizer via SFXPatches, StudentAppearance, VehicleController, PlayerAvatar, AudioTab, ShopMenu, PurdueOneToOneWorld (`_mentor_npcs`/`_story_allies`/`_run_match_mounts` missing mid-edit). The error lines mention **no** deleted path or class.
- **Final grep:** `build/logs/foundation/grep_deleted.ps1`, output `grep_deleted.txt` + `grep_deleted.autoload_lookups.txt`.
  - 76 path/name refs: 28 comments, 34 const/name strings, 11 name comparisons, 3 guarded.
  - 40 removed-autoload lookups, all null-guarded.
  - 0 `preload`/`extends`/`ext_resource` hard refs.
  - Caveat: the grep's classifier is a heuristic; the per-team triage above was done by hand.
- `.godot/global_script_class_cache.cfg` still lists the deleted `class_name`s until the next editor/import run (not run, per the lock rules). It caused no errors in the headless sweep.
