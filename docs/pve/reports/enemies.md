# ENEMIES & BOSSES: team report

Owner: Enemies lead. Branch `pve-lan`. Date: 2026-12-07. Engine: Godot 4.6.3.

This report only states what was verified. Unverified items are flagged as such.

## 1. Summary

| Area | State |
|---|---|
| Networked `EnemyBase` | Done. AI, physics and damage run on the host only. `NetSync` (MultiplayerSynchronizer) carries `net_pos`, `net_yaw`, `hp`, `shield`, `ai_state`, `net_flags`, `net_phase` and `net_aux`. Clients interpolate and play animations and FX. Robots target the `player_alive` group and damage players only through `player.apply_damage`. Kills emit `EventBus.enemy_killed(type, killer, pos, bounty, weakpoint)`. No CampusDirector, MissionManager or GameState damage couplings remain. Taunt barks go through `AudioDirector.bark` with per-unit and global cooldowns. |
| Spawning | Every spawn path (`spawn_enemy`, `spawn_boss`, `spawn_adds`) goes through `Net.spawn_entity(&"enemy", data)`. The local fallback only runs offline or headless, and is refused while remote peers exist. `gameplay/mounts/enemy_mount.gd` registers the spawnables and mounts EnemyService and EnemyProjectiles. |
| Registry and scaling | `EnemyRegistry.gd` holds GDD §3 costs, caps and tiers, plus §8 per-player HP multipliers, max alive and spawn budget, and aliases (`pete_omega` → `gridiron_juggernaut`, `drone` → `spotlight_drone`, and others). |
| Robots | 10 of 10: 4 reskins and 6 new types. |
| Bosses | 6 of 6, each with phases, telegraphs, weakpoints, an arena from `data/purdue/poi.json` with a registry fallback, and cyberpunk dressing. |
| Tests | 22 headless tests in `tests/pve/enemies/`, **all PASS**. Last full run: 2026-12-07 ~05:44, logs in `build/logs/enemies/lead/`. |
| LAN | 4 real-world 2-player runs with live robots (see §4). |

## 2. Units

The **Test** column lists files in `tests/pve/enemies/`. The **Screens** column lists files in `build/screens/enemies/`.

| Unit (GDD) | Script | Test | Screens | Notes |
|---|---|---|---|---|
| Delivery Bot (StarshipEnforcer reskin) | `StarshipEnforcer.gd` | `test_delivery_bot` | `delivery_bot.png` | Kamikaze plus blast with LOS check |
| Spotlight Drone (PanopticonDrone) | `PanopticonDrone.gd` | `test_spotlight_drone` | `spotlight_drone.png` | Spotlight mark via `get_accuracy_spread_scale`; EMP-safe |
| Boiler Hound (HeavyQuadMech) | `HeavyQuadMech.gd` | `test_boiler_hound` | `boiler_hound_v2*.png` | 0.45 s jaw windup, LOS melee, 3 s pin immunity |
| HotBox Mortar | `HotBoxMortar.gd` | `test_hotbox_mortar` | `hotbox_mortar_v3.png` | `emp_open_hatch(sec)` |
| Scooter Swarmer | `types/ScooterSwarmer.gd` | `test_scooter` | `scooter.png` | Contact-ram warning |
| TA-Bot Proctor | `types/TABotProctor.gd` | `test_ta_bot` | `ta_bot*.png` | Shield bubble; the pulse skips bosses and other TAs |
| Detour Dozer | `types/DetourDozer.gd` | `test_detour_dozer` | `detour_dozer*.png` | |
| Leaf-Blower Groundskeeper | `types/LeafBlowerGroundskeeper.gd` | `test_groundskeeper` | `groundskeeper*.png` | Aim freezes before firing; LOS |
| Turnstile Sentry (hackable) | `types/TurnstileSentry.gd` | `test_sentry` | `sentry*.png` | 25 DPS; spread tightens 4°→1.4° over 1 s; 0.8 s spin-up |
| PowerPoint Sniper | `types/PowerPointSniper.gd` | `test_sniper` | `sniper.png` | 70 dmg; 1.1 s tracking, then a 0.6 s strobe lock |
| Hydra Pump @ Engineering Fountain | `bosses/HydraPump.gd` | `test_hydra_pump` | `hydra_pump*.png` | Live adds capped at 4 + (players − 1) |
| Apollo Mech @ Armstrong Hall | `bosses/ApolloMech.gd` | `test_apollo_mech` | `apollo_mech*.png` | |
| Gridiron Juggernaut @ Ross-Ade | `bosses/GridironJuggernaut.gd` (`PeteOmegaBoss` is a shim) | `test_gridiron_juggernaut`, `test_w07_sonic` | `gridiron_juggernaut*.png` | Charge lane follows the telegraph; a stagger cancels the attack; laser 48 DPS |
| Phantom of Elliott | `bosses/PhantomOfElliott.gd` | `test_phantom_elliott` | `phantom_elliott_p*.png` | |
| Union Mainframe @ PMU | `bosses/UnionMainframe.gd` | `test_union_mainframe` | `union_mainframe*.png` | Pete-Bot assists when ≤ 1 player is **alive** |
| Carillon Overlord @ Bell Tower (final) | `bosses/CarillonOverlord.gd` | `test_carillon_overlord` (+showcase) | `carillon_overlord*.png` | Bounty 500; finale hooks requested from Match |

Shared code:
- `EnemyBase.gd`, `bosses/BossBase.gd` (`test_boss_base`, `test_net_base`).
- `EnemyProjectiles.gd`: AoE LOS. Blasts under 4 m radius are fully blocked by cover; larger ones leak 25%.
- EnemyFX (`test_fx`, `test_fx_kill`): scrap ragdoll capped at 60 pieces, boss death sequence, telegraph kit. Screens: `fx_*.png`.

## 3. Review fixes

### AI behavior review

| Item | Result |
|---|---|
| Sentry DPS 75 → 25 with a spread ramp; Sniper 110 → 70 with a 0.6 s lock flash | Done, tested |
| AoE requires LOS by default (`damage_players_in_radius`, EnemyProjectiles) | Done |
| Hound windup, telegraph, LOS and pin immunity | Done |
| Delivery Bot LOS | Done |
| Groundskeeper aim freeze | Done |
| Cached target scans, plus a throttle of 0.2 s + jitter (a lost target forces a rescan) | Done |
| Gridiron charge no longer steers; stagger cancels the attack; laser 70 → 48 DPS | Done |
| Apollo and Hydra component HP scale with player count | Done |
| TA telegraph lock | Done |
| Boss `fight_time` keeps running during stuns, so enrage timers can't be stalled | Done |

### Adversarial review

| Item | Result |
|---|---|
| P1: a boss falling below the kill plane counted as defeated, a free win | Fixed. Bosses are recovered to the arena centre, never freed. |
| P1: Union Mainframe softlocked with 2 connected players and 1 alive | Fixed. Solo assist now uses alive players. |
| P1: `boss_spawned` and `boss_defeated` fired twice on clients | Fixed. They are emitted on the host only, and Match mirrors them. |
| P2: freed-target guard in `_cached_target_valid` | Fixed |
| P2: host-only status mutators | Fixed |
| P2: holo barrier flickered while a boss was stunned | Fixed |
| P2: Hydra adds had no cap | Fixed |
| P2: AoE on vehicles and decoys skips LOS | **Not fixed** (see §5) |

### Weapons team requests

| Item | Result |
|---|---|
| BRITTLE shatter 4 s cooldown and `can_shatter()` | Done |
| Boss BRITTLE: ×1.5 damage, speed ≥ 0.5, never locked | Done |
| `pve_aggro_radius_mult` (Library Mode) | Done |
| Status API | Done |
| EMP gadgets | Done |

New test for these: `test_brittle_aggro`.

### Real-world LAN findings

| Item | Result |
|---|---|
| Robots spawned over unstreamed terrain fell forever (28 in one run) | Fixed on the Enemies side with a streaming hold (gravity pauses when there is no ground within 80 m), plus a kill plane at y −120. Request to Match/Map: `requests/enemies_to_match_unstreamed_spawns.md`. |

## 4. LAN verification

Command: `tools\run_lan_test.ps1 -Port 0 -Timeout 180 -ExtraArgs "--enemy_smoke=10"`. This is a real Purdue world with 2 peers. The smoke hook in `EnemyService.gd` is inert without the flag.

- Runs `lan_20261207_044458`, `_051101` and `_051642`. On every run the host spawned 10/10 robots through Net. The client saw the same alive count with moving positions and changing hp and ai_state. Robots damaged **both** players (the client player's hp dropped, down to 0 and respawn).
- `entities/enemies` and `entities/bosses` contributed **0 errors** to the logs. The only enemy lines were AudioDirector "unknown sound id" warnings (quiet fallback) and the expected fell-out warnings.
- Run `_051101` ended with exit code 0xC0000005 on both processes **after** `NET_SUMMARY`, during shutdown. An immediate rerun was clean, and the cause is unknown. It may be engine teardown; it is not attributed to enemy code.
- Run `lan_20261207_054915` used `--enemy_smoke=10 --enemy_smoke_boss=gridiron_juggernaut`, after all the fixes above. Both runs PASS with 0 enemy/boss errors. The Gridiron Juggernaut spawned through Net at its poi arena `ross_ade` (-371.6, 4.9, -819.2), and the client reported the identical pos, hp (7140, 2p-scaled), phase and state for 60 s. **Not verified on a client:** phase transitions and attacks. The players were about 900 m away, so the boss stayed idle. No robots fell out of the world in this run.

## 5. Known gaps

- **Audio:** many bark pools and SFX ids are not registered yet. `requests/enemies_to_audio_robot_bark_pools.md` is open, so those play a quiet fallback. Barks are local per peer.
- **Combat hooks pending** (`requests/enemies_to_combat_player_cc_hooks.md`, `enemies_to_combat_hold_interact.md`):
  - `apply_pin`/`clear_pin`, `apply_screen_effect(&"blue_screen")`, and the low_gravity/graded/blur statuses
  - hold-interact for Union terminals and Sentry hacking
  - accurate `get_aim_direction` for remote players
  - Until these land, the units guard the calls with `has_method` and fall back.
- **Match:** Carillon finale hooks are pending (`enemies_to_match_carillon_finale.md`). Robots removed by the kill plane leave without `enemy_killed`.
- **AI:**
  - The boss scheduler keeps running during stuns.
  - Robots have no separation steering, so they can clump.
  - The Hound sidesteps only after being hit.
  - A phase-skip burst runs every phase-entry routine in one frame.
  - Only units that call the helper honour the Spotlight mark.
  - Drone reinforcements and the Detour Dozer have no navmesh re-path.
  - AoE on vehicles and decoys does not check LOS.
  - LOS can be stale between throttled scans, up to about 0.3 s.
- **Placement:**
  - Ross-Ade coordinates disagree: poi `pos`, poi `footprint_center` and the registry fallback differ by up to 100 m.
  - The Armstrong arena centre, taken from poi `armstrong_hall`, may sit inside the building.
  - Neither has been checked in the real world.
- **Untested:**
  - The Hound's first point-blank melee once missed (possibly an LOS false negative).
  - The CPU-particle FX path.
  - Delivery Bot LOS against a real wall.
  - Boss phase visuals on a real client beyond the LAN check in §4.

## 6. How to run

- Tests: `Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/<test>.gd`. Each prints PASS/FAIL lines and a final `RESULT:`.
- LAN smoke: add `-ExtraArgs "--enemy_smoke=N [--enemy_smoke_boss=<boss_id>]"` to `tools\run_lan_test.ps1`.

## 7. Polish round (AAA pass, 2026-12-07)

Lead: Enemies. Workers: B1 (Gridiron, Carillon), B2 (Apollo, Hydra), B3 (Phantom, Union), R1 (scooter, ta_bot, sniper), R2 (groundskeeper, sentry, dozer), kit artist, AI/FX, Arena, Prewarm.

### Screenshots (real world, Vulkan; `tests/pve/enemies/capture_world.ps1`)
- **BEFORE:** `build/screens/enemies/world/before/`, `r1_before/`, `r2_before/`, `kit_before/`, `b3_before/`
- **AFTER:**
  - bosses: `b1_after2/`, `b2_after3/`, `b3_after2/`, `arena_after/`, `arena_after2/`
  - robots: `r1_after/`, `r1_after_showcase/`, `r2_after2/`, `kit_after/`, `kit_close/`
  - damage state: `build/screens/enemies/dmg_delivery_bot_15_day.png`

### Boss scale and silhouette (player = 1.8 m)
| Boss | Before | After | VisualRoot MIs | Notes |
|---|---|---|---|---|
| Gridiron Juggernaut | ~4.5 m, on the field | 9.3 m | ~51 | curved 3-plate pauldrons, emissive floodlight lens grids, pulsing chest core; collision refit; opaque field overlay removed (only a neon ring plus a 50-line aligned to the real Ross-Ade axis) |
| Carillon Overlord | on top of the Bell Tower (y 47) | ~60 m beside the tower | ~79 | spawn (-22,0,0) clear of trees; phase halos |
| Apollo Mech | on Armstrong's roof (y 18.7) | 9.8 m, ground y 2.1 | 23 | emissive seams, brighter hull, fresnel holo wall |
| Hydra Pump | heads hidden in the canopy | 15.2 m, heads at 12.6 m | 70 (was 189) | DRY LEDGE labels toned down |
| Phantom of Elliott | on Elliott's roof (y 19.9) | 9.0 m on the ground | 38 | shader cloak, organ-pipe halo |
| Union Mainframe | on the PMU roof (y 12.9) | 8.3 m body / 11.9 m with mast | 57 | big shoulder rack pods (now hittable), asymmetric crown, cable mane; arena MIs 1197→443 |

### Robot detail pass
- `EnemyMeshKit.gd` adds:
  - bevelled boxes and cylinders, trims, decals and decal text
  - eyes with bezels
  - cached PBR materials (clearcoat, roughness/metal variation)
  - a DamageRig: sparks, smoke, eye flicker and jitter at 60%/30% HP
  - `should_animate()` for off-screen/distance gating
- All 10 robots were redressed. The mortar hull was repainted. The drone visual is ×1.3. The TA hex shield is now a shader.
- A heavy smoke column appears at ≤30% HP and reads in daylight.
- R1 found and fixed a merge bug: PrimitiveMeshes must be de-indexed before append_from with kit meshes.

### AI gaps closed
- **Separation steering:** 5 m static spatial hash; `test_separation`.
- **Boss stun freeze:** the scheduler freezes during stun via BossBase `after(sec, fn, run_while_stunned=false)`, plus `is_scheduler_frozen()` gates in the own timers of HydraPump, UnionMainframe and CarillonOverlord; `test_boss_stun_scheduler`.
- **AoE LOS:** applies to vehicles and decoys; HeavyQuadMech pounce needs static LOS; `test_aoe_los_extras`.
- **Re-pathing:** Dozer `_repath_toward` and drone drop-point probing; `test_repath`.
- **Taunt target:** a freed taunt target is now guarded (Weapons request).

### CPU (`tests/pve/enemies/bench_enemy_cpu.gd`: headless, 40 mixed robots, 2 players, 120 Hz)
| | avg ms/tick | p95 |
|---|---|---|
| Before | 24.3 | 13.1 |
| After | **2.82** | ~4.1 |

The target was ≤4 ms per frame (about 2 ms per tick at 120 Hz). We met the frame budget but not the ~2 ms tick goal.

What changed:
- distance-LOD ticking (60/30/10 Hz, far+idle units sleep)
- time-sliced acquire_target
- static per-frame player/enemy caches
- 200 ms LOS cache
- no group scans in per-tick code
- host cosmetics throttled
- scooter animation gated

Most of the old average was synchronous sfx baking under the Dummy audio driver, not AI.

### Arena placement (`EnemyRegistry.ARENA_FALLBACK` + `EnemyService.get_arena`/`ground_at`)
- Apollo: Armstrong roof (-99.6, 18.7, -404) → lawn (-69, 2.1, -495).
- Phantom: Elliott roof (-78, 19.9, -65) → (-41, -0.5, -21).
- Union: PMU roof (243, 12.9, 268) → Academy Park (184, -1.7, 166).
- Gridiron: → Ross-Ade field centre (-368.3, 4.9, -793.5).
- Carillon: spawn moved to (-22, 0.1, 0).
- Hydra: unchanged.

`ground_at` ignores roofs and decks more than 2.5 m above the terrain. `test_arena_placement` covers this.

### Spawn hitch (P0 from Map perf)
- **EnemyPrewarm:**
  - main thread only; starts after the local player exists plus 2 s
  - FX first, then robots by wave frequency
  - 4 ms slices, 5 s cap, then trickles the rest only while calm
  - bosses are opt-in at arena activation
- **Kill switches:** `--no_enemy_prewarm`, `QI_NO_ENEMY_PREWARM=1`, `qi/enemies/prewarm_disabled`.
- **Spawn queue:** `EnemyService.queue_spawn` (3 per frame).
- **perf_probe, Vulkan 1080p:**
  - Map baseline: 1206 ms (+53 PSOs).
  - Prewarm off: 406 ms enemy hitch, 45 hitches.
  - Prewarm v1: no enemy hitch, max 90 ms (not enemy-related), 1% low 67 fps vs 42.
  - v3 (5 s cap plus a trickle while calm): max 108 ms, 38 hitches, 1% low 39.4 fps. The trickle compiled while the player moved, a regression.
  - v4 (landed: intro window up to 20 s, FX interleaved with the top robots, trickle only while stationary or in a modal): test_prewarm PASS, headless LAN smoke PASS (prewarm 4.6 s). The v4 perf_probe was still running at the freeze.
  - Result in build/logs/enemies/perf_enemies_pw_after4_*.log.
- Logs: `build/logs/enemies/perf_enemies_pw_*.log`.

### Requests filed this round
- `enemies_to_map_arena_placement.md`: keep arena cores free of props; tree suppression.
- `enemies_to_match_arena_centres.md`
- `enemies_to_map_world_labels_in_boss_arenas.md`: stacked no-depth POI labels draw over Apollo and Gridiron.
- `enemies_to_match_prewarm_hook.md`
- `enemies_to_match_queue_spawn.md`
- `enemies_to_robots_cpu_budget.md`

### Remaining gaps (honest)
1. CPU is 2.82 ms/tick against the ~2 ms target. The rest is mostly `move_and_slide` plus per-unit script overhead.
2. Until Map acts, trees, lampposts and POI labels still clutter some boss shots: Hydra's third head, Union's lamppost, labels over Apollo and Gridiron.
3. WaveDirector still spawns whole squads in one frame (about 5–7 ms per robot when warm) until Match adopts `queue_spawn`.
4. Boss prewarm depends on Match calling it when a boss sector starts.
5. A cold first material compile still costs 330–900 ms on a cold client. The fix is the pipeline-cache/ubershader settings suggested to Match.
6. Gridiron's emissives read modestly at 26 m in flat daylight; dusk or bloom helps.
7. The scooter is small at range.
8. Godot sometimes crashes on shutdown after a capture (-1073741819), after the PNGs are written.
9. The windowed LAN client drops during load in 2 of 3 runs. The control set shows this happens with prewarm on or off, so prewarm is not the cause; it is a Net/Match/Frontend issue.
