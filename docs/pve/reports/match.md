# MATCH & SECTORS: team report

Owner: Match & Sectors lead. Scope: `autoload/Match.gd`, `gameplay/match/**`, `gameplay/mounts/match_mount.gd`, `world/WaypointBeacon3D.gd`, `world/PanopticonEyeController.gd`, `tests/pve/match/**`.
Contract: `gameplay/match/CONTRACT.md`. Economy reasoning: `gameplay/match/ECONOMY_TUNING.md`.

## What exists

| Area | Files | Notes |
|---|---|---|
| State machine | `autoload/Match.gd`, `MatchRoute.gd`, `Results.gd` | Host-authoritative lobby→intro→sector(⇄breather)→boss→extract→results/failed. Snapshot RPC (reliable) plus 5 Hz tick (unreliable_ordered), with an epoch tag. Late-join snapshot. peer_disconnected cleanup. Intro waits for `intro_finished()` (host only, idempotent), with a 150 s safety. No announcer lines or sector activation during the intro. |
| Route | `MatchRoute.gd` | Pool S1,S3–S7 (S2 is the hub/final). S4 or S5 is always present, S6 is never first, nearest-neighbour order. Short = 2 sectors + Union Mainframe. Full = 3 sectors + mid-boss + Carillon Overlord. Dead = 4 sectors + 2 mid-bosses + Carillon. |
| Travel | `Match.gd` | At breather end the squad is moved ("CityBus express") to the next leg's drop point, boss arena edge, or hub. Ground check, a streamer prime with a 3 s hold, and a fall guard (y < −80 → last destination). |
| Sectors | `SectorDefs.gd`, `Sector.gd` | 7 real-OSM polygons (S1 Eng Mall, S2 Academic Core, S3 Union/State St, S4 North Res, S5 SW Res, S6 Athletics, S7 West Quad). Each sector is locked/contested/liberated, with 3 deterministic objectives picked from 6–7 slots and a gold dashed boundary while contested. `data/purdue/poi.json` overrides are supported. |
| Objectives | `objectives/*.gd`, `ObjectiveFactory.gd` | Hack sentry (14 s hold, 7 s once softened; flips sentries for 30 s). Fix construction (5 barrel clusters that spawn scooters). Squirrel rescue (6 fleeing cores, 25 BB each). Hold zone (60 s, 75 s for finales). Escort the Boilermaker Special (S3 State St, 474 m at 3.4 m/s, stall and repair). |
| Waves | `WaveDirector.gd`, `EnemyApi.gd`, `RaidResponder.gd` | Budget (40+12/min)×scaling (solo 25+8/min, cap ramp). Breather is 0 for the first 45 s, then 0.1. Boss intensity 0.2/0.35/0.45. Objective squads count 1.5× against ambient. Spawns are out of sight 35–75 m from players, inside the sector, with a ground-ray streaming check, safe-zone exclusion and type/net caps. RaidResponder answers Rest Stops' raid and capture signals. Kill-plane removals count as `removed_unkilled`. Squads are spawned across frames via `EnemyService.queue_spawn` (at most 3 per frame), with a local 3-per-tick fallback, cancel on reset and an epoch guard against late callbacks. Perf probe `build/logs/map/perf_wd_queue_1080_20261207_104252.log` shows no >50 ms hitch caused by wave spawns; the remaining enemy hitches come from Enemies' prewarm. |
| Economy | `Economy.gd`, `EconomySim.gd` | Authoritative per-peer ledger, mirrored to `player.add_boiler_bucks`. Payouts are tuned by Monte Carlo (deviates from GDD values; see ECONOMY_TUNING.md). Boss kills pay no bounty (team payout only). Wipe −20%, late-join grant, transfers. |
| Boss / extraction | `BossEncounter.gd`, `ExtractionController.gd`, `BoilermakerSpecial.gd` | "Retake the Exam": the first wipe heals the boss by 50% of damage dealt, a 2nd wipe fails (Dead Week included). A boss that vanishes without dying respawns. Carillon `get_spawn_rate_mult` is honored and Hail Purdue is requested on its defeat. Extraction: the train arrives on the real service road NW of the Bell Tower, players board, it departs. |
| Presentation | `MatchMarker3D.gd`, `MarkerManager.gd`, `SectorMapData.gd`, `ObjectiveInteractor.gd`, `AnnouncerLines.gd`, `world/WaypointBeacon3D.gd`, `world/PanopticonEyeController.gd` | 7 marker kinds (beam, ring, progress arc, distance label). Minimap sector colours plus colourblind palettes. Hold-to-interact with `Match.request_hold` RPC validation. The 16 GDD announcer lines verbatim plus 42 original AURELIUS lines, with a priority queue (3.5 s gap, de-dupe). The Bell Tower final-exam line plays only for the Carillon; a Short-mode Union final gets its own line. Objective world labels: one per objective, max 2 lines, fixed screen size, shown only while the objective is active in a contested sector, visible within 20 m (fade 14–20 m, hidden under 3 m), with a 4 s done flash. Markers carry no duplicate text. The Panopticon Eye is repurposed as a threat/boss/victory visual. |

## Verified, and how
- **Unit and integration suites:** 15 suites run headless via `tests/pve/match/run_all.ps1` (each with a timeout, timestamped logs in `build/logs/match/all_*`). Final run (log `build/logs/match/run_all_state_final2.out.log`): all 15 suites pass, with clean exits:

  | Suite | Result |
  |---|---|
  | route | 63206 checks |
  | sectors | 13892 |
  | objectives | 287 |
  | wave_director | 109 |
  | wave_raid | 38 |
  | economy | 129 |
  | economy_sim | ALL PASS |
  | escort | 37 |
  | boss | 59 |
  | extraction | 28 |
  | markers | 138 |
  | announcer | 129 |
  | full_match | 256 |
  | wipe | 78 |
  | net_snapshot | 133 |

- **Full simulated matches** (`test_full_match`): Full with 1 player and 3 players, and Short with 2 players, all reach results. Economy checkpoints match the Economy payout math. Results keys match the Frontend request. No announcer lines during the intro.
- **Wipes** (`test_wipe`): a sector wipe costs −20% BB and respawns at the rest stop. The boss retake heals 50%, a second wipe fails.
- **Net sync** (`test_net_snapshot`): host plus simulated client through `var_to_bytes`. Node names match. Results arrive before the results state.
- **Real offline world run:** `--match_autoplay --match_debug`, short mode, seed 7. Logs: `build/logs/match/realrun_autoplay_short2.log`, `realrun_stream_hold.log`.
  - Match mounts via MATCH_MOUNTS and runs real Sector.gd objectives, S4 → S6 → Union Mainframe → extraction → results at t≈200 s.
  - WaveDirector spawned real enemies through EnemyService (alive counts went 1→19).
  - Travel teleports worked. No SCRIPT ERROR from Match-owned files.
- **Real 2-instance LAN** (`tools/run_lan_test.ps1`, `build/logs/net/lan_20261207_061943_*`): host and client both exit 0.
  - The client's `[Match] (client)` diagnostics mirror the host's state, sector, objectives and markers.
  - Enemies replicate (5→32 on the client), and the boss id shows on the client.
- **Economy sim:** 200 seeds × modes × 1–5 players. Full p50 total is 6763–7453 BB against the 6500–7500 target. Details in ECONOMY_TUNING.md.
- **Reviews:**
  - An independent adversarial code review found 4 major issues (escort repair by disconnected peers, no disconnect handling, any client could end the intro, a stale snapshot leaking into the next match) and many minor ones. All were fixed.
  - A pacing review estimated runs 15–40% too long. Fixes: travel teleport, shorter holds, faster escort, longer hack, breather wave pause, solo ramp, announcer queue, second Dead Week mid-boss.

## Screenshots
- `build/logs/match/markers_eye_calm.png`, `markers_eye_threat.png`, `markers_eye_boss.png`: marker kinds and Eye modes in a test scene (Vulkan).
- Real Vulkan run, seed 7, short mode, autoplay, 1600x900. Log: `build/logs/match/realcap_20261207_110456.log`; PNGs: `build/logs/match/real_01..17_*.png`. Earlier iterations are in `realcap_prev*/`.
  - `real_01_a_objective_S4_squirrel_rescue.png`: rendered dorm street with a single "ROBO-SQUIRRELS / RESCUED 0/6" label.
  - `real_03` (S4 hold) and `real_06` (S6 hold): one clean label each. Earlier runs had stacked or overprinted labels; these are fixed.
  - `real_08` (S6 squirrels plus combat: kill feed, +BB) and `real_10` (hack sentry at 6 m: readable label 1.2 m above the prop, enemies on the road).
  - `real_13_boss_union_mainframe.png`: boss model, arena walls, boss bar.
  - `real_15_c_extract.png`: Boilermaker Special at the extraction point with a clean HUD. The label pile-up from completed objectives is gone.
  - Enemies alive per shot (from the log): S4 4→16, S6 10–14, boss 9.

## Known gaps (honest)
1. **No human playtest.** All pacing numbers are arithmetic or simulated. The post-fix target (Full ~33–37 min) is an estimate, not measured. Autoplay runs prove flow, not fun.
2. **The real PlayerController failed to parse** in some of our real runs (another team mid-edit). Combat-driven objective holds with real players are therefore covered only by tests with fake players and by the interactor unit test, not by an end-to-end human run.
3. **Travel streaming:** there is no sanctioned preload API. `match_to_map_stream_preload.md` asks for one. The hold/prime branch has not run in a real game, because the ground was already streamed. The fall guard is a backstop. Pinning a remote client's player may not replicate.
4. **Audio:**
   - `hail_purdue_real` music and the train whistle/bell sounds are not registered (`match_to_audio_train_sfx.md`), so stand-ins are used (`train_horn`, `bell_toll`, the boss_down stinger).
   - AudioDirector only accepts fixed music states, so the extract/victory music hints fall back.
5. **Economy deviates from the GDD:** mid-boss 900 (GDD 1500), final boss 0 BB plus Credit Hours. Kill-rate assumptions need telemetry from real play.
6. **`test_full_match` shutdown crash:** an intermittent access violation after all checks pass. Root cause: the Audio team's HailPurdueArrangement worker thread is not joined before the engine exits. Worked around in tests (`MatchTestKit.join_audio_threads()`, 8/8 clean exits) and reported in `match_to_audio_thread_join_exit.md`. Until Audio fixes it, quitting the game during or right after the Carillon fight may still crash on exit.
7. **EventBus signals:** `extraction_started` and `train_departed` do not exist on EventBus yet (`match_to_foundation_signals_mount.md`). Those emits are no-ops until Foundation adds them.
8. **Unverified art:** the S3 escort is always the S3 finale. Sector slot positions were checked against OSM footprints, not against repo collision. The train and the boundary are now checked in a real render (see Screenshots), but only in short mode with seed 7.
9. **Unsupported geography:** the Phantom of Elliott's arena (Elliott Hall) is in S2 at the S7 border, so S7's boss fight happens just across the boundary.

10. **Visual nits seen in the final capture:**
    - The per-core "SQUIRREL" tags are tiny and faint at 13 m.
    - The sector boundary reads as separate gold dashed panels at 30–60 m, not a continuous wall.
    - Map-owned landmark labels ("FORD [OCCUPIED]", "BURROW POP-UP [OCCUPIED]") sometimes sit near our banner; those are not ours.
11. **Capture-tool caveats:** autoplay skips the intro, so objective shots are gated to t≥20 s. At t≈5 s the world's visuals and sky were not loaded yet, even though collision was. One capture attempt crashed during world load with an access violation and no log output while ~12 other Godot processes ran (`realcap_20261207_095304.log`). The retry was clean, and the crash hasn't reproduced.
12. **Perf:** `spawn_squad` still spawns its first member synchronously (~5–7 ms) so callers get a node back. BossEncounter's alive gate ignores queued members.
13. **Foreign errors seen in logs** (not Match-owned): CutsceneOverlay `_layout_sub_bg`, and transient mid-edit parse errors from other teams.

## Cross-team requests
- **Filed:** match_to_enemies_spawn_api, match_to_reststops_sectors_raids, match_to_hud_minimap_objectives, match_to_combat_bb_wipe_holds, match_to_cinematics_intro_hooks, match_to_foundation_signals_mount, match_to_map_poi_bounds, match_to_audio_announcer_music, match_to_audio_train_sfx, match_to_map_stream_preload, match_to_hud_banner_wording, match_to_audio_thread_join_exit.
- **Answered (STATUS appended):** frontend_to_match_results_api, life_to_match_sector_defs, cinematics_to_match_intro, cinematics_to_match_hold_announcer_during_intro, audio_to_match_double_triggers, enemies_to_match_carillon_finale, enemies_to_match_unstreamed_spawns, foundation_to_match_deleted_refs, reststops_to_match_hooks, audio_to_match_announcer_single_owner, enemies_to_match_arena_centres, reststops_to_match_objective_labels, enemies_to_match_queue_spawn, enemies_to_match_prewarm_hook (Match warms enemy pipelines during the intro and each boss during the breather before its leg, on every peer; new test_boss_prewarm 9/0).
