# Foundation team report — BOILER DOWN (branch `pve-lan`, nothing committed)

## Summary
Story content is gone. Autoloads, EventBus, GameState, SaveManager and Schemas have been moved to the PvE architecture, and the world is now a multiplayer host for the per-team mount scripts.
The headless boot test passes every Foundation check, including exactly 1 player offline. The remaining failures are parse errors in files that other teams were editing during the runs.

## What was done
1. **Deletion sweep.** Done by a sub-worker; 247 files staged with `git rm`.
   - Directories: levels/, missions/, entities/puzzles/, ui/minigames/, tests/e2e, tests/tier5, tests/pivot, assets/audio/witt_campaign.
   - Worlds: MainWorld, CampaignWorld, CampaignLevelStreamer.
   - Autoloads: MissionManager, CampusDirector, ProfessorWittAdvisor.
   - UI: WittGenerativeDialogue, AdvisorPanel, AskWittConsoleModal, ChapterSelectDrawer, StoryAllyModal.
   - Interactables: StoryAllyNPC, ProfessorWittNPC, BoilerKeyDoor, BrightspaceAudioLog, MissionCorona.
   - Test harnesses: tests/SmokeTestRunner and tests/VisualCaptureHarness. Both were story-only and hard-wired to deleted files.
   - **Kept:** CircuitWorkbench, HackableTerminal, BlueLightCallbox, KnoyGarageBay, DestructibleProp, the Witt GLB and portraits (the Cinematics team asked for them), and gameplay/cinematics/**.
   - Per-team reference notes: `docs/pve/requests/foundation_notes.md` and `foundation_to_<team>_deleted_refs.md`.
2. **project.godot.**
   - Autoload order: EventBus, Settings, GameState, GraphicsPresetManager, AssetRegistry, AudioSynthesizer, AudioDirector, Net, LanDiscovery, Match, SaveManager. This matches ARCHITECTURE §2, and the story autoloads are removed.
   - Stubs were written only where files were missing; Net, Audio, Settings and Match have since overwritten theirs.
   - New input actions: `revive` (E), `ping` (MMB), `scoreboard` (Tab), `pause` (Esc).
   - `config/name` is now "BOILER DOWN".
   - export_presets.cfg: `data/purdue/*` added to include_filter; product name, description and exe path renamed.
3. **EventBus.** All §4 signals added. The story signals (mission_*, advisor_*, audio_log_collected, ending_triggered, minigame/stunt/npc_interaction) are kept but marked DEPRECATED. Their emitters are gone, but legacy listeners still access them directly (HUDController, MenusOverlay, AudioSynthesizer, MinimapSubViewport, PanopticonEyeController, HackableTerminal), and removing them would cause parse errors.
4. **GameState.** Now has three parts:
   - **RunState:** mode, difficulty, run_seed, match_state, sectors, threat, kills, play time. It updates itself from EventBus.
   - **Legacy local-player mirror:** the `hp`/`armor` getters read the local player (`is_local()`). `get_local_player()` never returns a remote peer's player. `apply_player_damage` forwards to `apply_damage` with a re-entrancy guard; `heal_player` forwards to `heal`/`add_shield`.
   - **Campaign shims:** read-only neutral values and no-op methods.
   - Saves now contain only the run snapshot (schema v2).
5. **World** (`world/PurdueOneToOneWorld.gd/.tscn`). Done by a sub-worker, with my hot-fixes.
   - Removed: mentors, story allies, mission and autoload registration, campaign intro, the legacy `_mount_player`, and local vehicle and traffic mounting (handed over to Life).
   - Added:
     - Container nodes: `Players/Enemies/Pickups/Vehicles/NPCs/Systems/SpawnPoints`.
     - `MATCH_MOUNTS` in §8 order with net_mount first. Each mount is loaded behind guards; one missing or broken mount doesn't stop the others. The loader then sets `mounts_complete` and emits `mounts_done`.
     - Five spawn points near the Bell Tower at (0..±6, 0.3, 42), as Marker3D nodes in group `player_spawn`. `get_player_spawn_points()` / `get_player_spawn_transform(i)` expose them; a poi.json override and ground-height snapping are both guarded.
   - Behaviour changes:
     - Chunk patrols spawn on the host only.
     - `spawn_enemy` runs on the host only.
     - **The legacy player is never spawned while Net and net_mount exist** (this closes the Net request).
6. **Schemas.** Removed the Witt advisor contract, cues and expressions, Brightspace audio logs, side activities, MissionStepSpec, AdvisorCueSpec and the default advisor cues (383 lines).
   - The mission IDs and `ENDING_A/B` stay, because legacy callers still reference them.
   - An earlier pass removed ENDING_A/B by mistake. That broke HackableTerminal and HUDController for a short time; I restored them within minutes.
   - The previous version is backed up at build/logs/foundation/Schemas.gd.bak.
7. **SaveManager.** Now a profile store at `user://profile.json`: player_name, credit_hours, unlocks.
   - API: `get_profile`, `set_player_name`, `add_credit_hours`, `spend_credit_hours`, `unlock`, `has_unlock`, `reset_profile`.
   - Signals: `profile_changed`, `credit_hours_changed`, `unlock_added`.
   - Write path: write a .tmp file and verify it, move the old file to .bak, then rename the tmp into place. Reads fall back to .bak, and a corrupt file is kept as .corrupt.
   - The legacy slot API (`save_slot`/`load_slot`/`list_save_slots`/…) stays for the old menus and now stores `GameState.to_dict()`.

## Verification (real runs)
- **Boot test:** `powershell -File tests/pve/foundation/run_boot_test.ps1`. It runs `tests/pve/foundation/boot_test.gd` headless and fails if the log contains any SCRIPT ERROR or Parse Error. Log: `build/logs/foundation/boot_test.log`.
  - Last run: 45 checks, 44 passed.
  - Passing: every Foundation check, including autoloads, removed autoloads, §4 signals, the GameState shim forwarding, the SaveManager API, TitleScreen running for 30 frames, the world containers, `mounts_complete`, at least 4 spawn points, and exactly 1 player offline.
  - The one failure, and the wrapper's exit 1: `autoload/Match.gd` failed to parse because the Match team was editing it at the time.
  - An earlier run failed in the same way, on PlayerController (Combat team), which was also being edited.
- **World run:** 150 s headless (`build/logs/foundation/world_run.log`), plus the world worker's `tests/pve/foundation/world_spawn_test.gd`, which passed 33/33 (`world_spawn_test.log`).
  - Every mount reported `[World] mounted`, and Net spawned peer 1.
- **Full parse sweep:** `build/logs/foundation/run_parse_all.ps1`, log `parse_all.log`. 443 scripts and 9 key scenes; 3 scripts failed, all in other teams' files that were being edited (BossBase, PlayerController, boomerang). No Foundation file failed, and nothing failed because of a deleted path.
- **Deleted-path grep:** `build/logs/foundation/grep_deleted.ps1`. There are 0 preload, extends or ext_resource references to deleted files. What remains is comments, string constants, guarded loads and node-name comparisons.
- **Single-file parse checks:** `tests/pve/foundation/parse_check.ps1` reports clean on every Foundation file.
- **Review:** an independent adversarial review was run. It found no removed member still referenced. Its major findings are fixed: the remote-player fallback in `get_local_player`, the non-atomic profile write, the duplicate-player race, export naming, and the boot test now asserting the player count.

## Known gaps / for other teams
- **Campaign shims** in GameState, the deprecated EventBus signals, and the mission/ending constants in Schemas remain until the legacy callers are retired: HUDController, MenusOverlay, TitleScreen, PanopticonEye, HackableTerminal, CyberDeckAbility, CutsceneDirector.
- **GameState.apply_player_damage** always targets the LOCAL player. That is wrong for host-side legacy enemies hitting a remote player, and on clients it does nothing. Enemies must call `player.apply_damage` directly (the Combat API).
- **The GameState hp/armor setters** write only the backing fields; writes from legacy code don't reach the player.
- **Patrols and `spawn_enemy`** (fixed after the first report): the world no longer instantiates enemies itself. The ChunkStreamer's legacy patrol spawner is disabled on every peer (`enable_patrol_spawning=false`). `spawn_enemy(type, pos, opts={})` runs on the host only and routes through `get_first_node_in_group("enemy_service").spawn_enemy(...)`, which calls `Net.spawn_entity`. Ambient enemy population is now entirely the Enemies team's job (enemy_mount).
- **The main scene is now `res://ui/frontend/FrontEnd.tscn`** (Frontend gave the go-ahead). boot_test boots FrontEnd. A headless main-scene boot exits 0 with no script errors (`build/logs/foundation/main_scene_boot.log`). Latest boot_test run: 45/45 passed. The wrapper still exits 1 because PveHUD.gd and PlayerController.gd hit parse errors while the HUD and Combat teams were editing them.
- **Input conflicts:**
  - `scoreboard` (Tab) clashes with the existing `hack_visor` (Tab).
  - `pause` and `pause_menu` are both Esc.
  - `revive` and `interact` are both E (intended, per §4).
  - The story actions `advisor_consult` (K) and `provost_wheel` (P) are still present.
  - Settings and Weapons should resolve these.
- **The `config/name` change moves the user:// directory**, so old settings and saves won't be found. That is intended.
- **Main scene:** switched to FrontEnd (see above). The old TitleScreen.tscn is a stub that redirects to FrontEnd.
- **Interiors (Map team):** `InteriorHovde.gd:209/236` used unguarded `load()` calls on deleted scenes. My latest grep no longer shows them, but Map should confirm. The other interior helpers rely on their caching helpers.
- **`.godot/global_script_class_cache.cfg`** still lists deleted class_names until the next editor or import run. This caused no errors.
- **Not ours, but seen in the logs:**
  - EnemyBase.gd:1302 throws `bool(null)` errors in a loop (an `is_alive()` returns void).
  - PeteBotDrone.gd:501 calls `send_net` on a freed object during teardown.
  - Shader compile warnings about vec2(int,float).

## Requests handled
- `net_to_foundation_autoloads_and_world.md`: done.
- `audio_to_foundation_autoload.md`: done.
- `cinematics_to_foundation_keep_witt_assets.md`: done.
- `life_to_foundation_vehicle_handover.md`: done (world worker).
- `map_to_foundation_export_and_spawn.md`: §1 and §2 done; §3, the credits, goes to Frontend.

- map_to_foundation_fountain_cryo_fx: the legacy FountainCryoFX re-anchor is removed and the node is now freed with the other legacy rigs (world parses, exit 0). CryoFogVolume is left to Map (AtmosphereFXBuilder).
- map_to_foundation_export_and_spawn §4: added world.get_ground_height(xz) and get_terrain_height(Vector2 | x, z) for Match, Life and RestStops. The existing callers pass a single Vector2.
