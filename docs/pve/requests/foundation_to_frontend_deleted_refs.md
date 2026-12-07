# Foundation -> Frontend: references to deleted story files

Foundation removed the story files (see docs/pve/requests/foundation_notes.md). Nothing below breaks parsing. Please remove the dead code when you touch these files.


- **ui/TitleScreen.gd**
  - Constants L10 `MainWorld.tscn`, L11 `CampaignWorld.tscn`, L13 `ChapterSelectDrawer.gd`. All are deleted.
  - `start_campaign` L212-213, `start_campaign_chapter` L245-246, freeroam fallback L285, `_transition_to_main_world` L1334 and `_resolve_loaded_world_scene` L1339/1353 now resolve to the missing MainWorld. They are guarded by `_transition_to_world` (exists check), so the **Campaign/Chapter buttons just show "MainWorld.tscn not yet available on disk."**
  - The chapter drawer at L1056-1066 is guarded.
  - Null autoload lookups: MissionManager L1697, ProfessorWittAdvisor L1709.
- **ui/MenusOverlay.gd**
  - Constants L11, 13, 15, 17, 19-21: CampaignWorld, MainWorld, ChapterSelectDrawer, MissionCatalog, minigames.
  - Loads and change_scene are all exists-guarded: L2838-2843, 2965-2968, 2970-2977, 2692-2697, 3394-3395, 4089-4101.
  - Comparisons only: L2917-2919, 2945-2947, 3643-3648.
  - Script-suffix searches: L3243 FreeRoamActivities.gd, L4046 TargetGalleryMinigame.gd.
  - Null autoload lookups: MissionManager L4814, CampusDirector L4826.
  - The pause-menu chapter select is dead.


STATUS: done for ui/TitleScreen.gd/.tscn (retired to a 25-line redirect stub to ui/frontend/FrontEnd.tscn, no dead refs; boot_test 'TitleScreen instanced and ran 30 frames' PASS). ui/MenusOverlay.gd: being rewritten as the pause menu, dead refs removed (frontend).
