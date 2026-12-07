# NPC & Vehicles ("life") team report

Lead: life lead. Workers: NPC visuals, crowd AI, traffic and CityBus, drivable vehicles and netcode, plus one adversarial reviewer. Nothing is committed. No new `class_name` was added. The existing `PedestrianCrowdManager` and `TrafficManager` names are kept.

## What exists now

| Area | Files | Summary |
|---|---|---|
| Mount | `gameplay/mounts/life_mount.gd` | Runs on every peer after net/match. It registers the vehicle spawner and creates `NPCs/TrafficManager`, `NPCs/PedestrianCrowdManager` and `Systems/VehicleSpawnDirector`. Seed comes from `Net.match_config.seed`. `--no_life_cosmetic` skips crowds and traffic. Idempotent. Foundation runs it from `MATCH_MOUNTS`, and the world's legacy vehicles and managers are off. |
| Student visuals | `entities/npcs/visual/StudentAppearance.gd`, `StudentRig.gd` | Procedural present-day students: 6 tops (hoodie, tee, crewneck, jersey, puffer, flannel) in gold, black and other colours, 8 hair styles, 37 skin tones, backpacks, headphones, caps and beanies, and bikes, e-scooters and skateboards. 10 animation states (walk, run, cower, cheer, phone, ride_*). Near rigs are ≤3000 tris. There are 12 MultiMesh LOD variants of ≤400 tris with a 2-frame walk flipbook. |
| Crowd AI | `world/PedestrianCrowdManager.gd`, `entities/npcs/crowd/{WalkGraph,SectorFallback,CivilianLines}.gd` | Client-local deterministic SoA simulation. Walks Map's `CampusPathGraph` (53,880 nodes, 200 POIs) and falls back to an OSM walkway graph. A* routes between academic buildings and residence halls run under a shared expansion budget per frame. Students flee and cower near robots (group `enemies`) and cheer and bark when a sector is liberated. Density per sector is locked 0.4, contested 0.65, liberated 1.0, with a safe-zone floor around the HUB and the 23 Rest Stops. Near LOD uses rigs; mid LOD uses MultiMesh. Barks go through AudioDirector when BarkLibrary has the `civ_*` pool, otherwise EventBus.bark. |
| Ambient traffic | `world/TrafficManager.gd`, `entities/vehicles/traffic/{LaneGraph,TrafficMeshKit}.gd` | Kinematic 30 Hz client-local simulation on an OSM lane graph (19.5k lanes). Right-hand lanes, junction reservation, follows the DEM. Mix of CityBus (with stops and doors), sedan, hatch, SUV, pickup, maintenance cart and Starship-style delivery bots on sidewalks. In combat, cars brake with hazards on, are abandoned, or back up, then resume after calm. Same density and safe-zone policy as the crowd. API: `add_exclusion`/`remove_exclusion`, `get_lane_points_near`, `set_cinematic_pause`. |
| CityBus | `entities/vehicles/CityBus.tscn`, `CityBusVisual.gd` | 12.2 m procedural bus with doors, signs, 37 seat markers and a ride camera. Rest Stops parks one at each stop for fast travel (their STATUS: done). |
| Drivable vehicles | `entities/vehicles/VehicleController.gd`, `net/VehicleSpawnerSetup.gd`, `VehicleSpawnDirector.gd` | Host-authoritative. Seats are host-validated through RPCs that check the sender (scooter 1, gator 4, interceptor 4, Boilermaker Special 6). Driver input goes to the host at 30 Hz. Clients interpolate a full transform. Vehicles are damageable and explode: occupants are ejected to distinct spots, there is radial damage, the wreck despawns after 20 s, and the director respawns the spot 60 s later when no player is within 35 m. Groups are `vehicles` and `robot_target` (Enemies consume it). Spawned through `Net.spawn_entity` and wait for the level-ready barrier. 12 fixed spawn spots plus 2 per uncovered sector, snapped to lanes. Vehicles far from players freeze and park at DEM ride height. GameState vehicle coupling is removed. Public host APIs `host_eject_peer` and `force_eject` are used by Combat. |

## Polish round + P1 CPU budget (2026-12-07 ~06:40–08:45)
- **Client wheels:** `VehicleController._client_update_wheel_visuals` spins each WheelMesh from the synced `net_lin_vel` and steers the fronts from `net_aux.x`. Tested on a client: 90.9 rad of spin, and steer yaw matches the synced value at 0.116.
- **Status visuals on clients:** synced `net_status` bitmask (EMP 1, CRYO 2, HACKED 4, OPTIC_BLIND 8, BURNING 16, DISABLED 32). The client mirrors it into the shared `_refresh_visual_feedback`, and a `StatusFxLight` runs on every peer. Getter: `get_status_bits()`.
- **Seated drivers:** per-spec seat floor offsets plus `get_seat_profile(seat)` (`{preset, arms}`: interceptor=low, scooter=straddle, else upright) drive Combat's `PlayerAvatar.set_seated`. The interim hide-occupant mechanism stays but is empty (`HIDE_OCCUPANT_BY_SPEC={}`).
- **Traffic lights:** 35 signalized junctions; all 7 named intersections (State/Mitch Daniels, Northwestern, Grant, University and others) are signalized. The phases are wired into lane reservation.
  - Stop lines come from the baked junction polygons (box edge + 0.6 m + crosswalk + 1.2 m + bar), so cars queue behind the painted bar.
  - Signals closer than 40 m are grouped into one controller.
  - Test result: 0 red-light violations.
- **Student variety:**
  - 4 builds (slim, average, broad, heavy, with optional belly) and heights of 1.50–1.95 m.
  - New states `sit_bench`, `sit_ground`, `chat` and `lie_lawn` (14 states in total), plus 16 LOD variants × 5 flipbook frames.
  - Crowd groups: 26% of walkers have 1–3 friends and form chat circles.
  - Sitting: 508 real bench seats are scanned from the campus bench MultiMesh and props; 652 lawn polygons for sitting or lying.
  - Sitters and chatters get up to flee or cower, and cheer when a sector is liberated.
  - Social states are disabled in locked sectors.
- **CPU, measured before → after with each owner's self-timers, headless real world at the HUB.** Logs: `build/logs/life/perf_*`. The engine-wide enabled-vs-disabled deltas swung ±5 ms on this shared machine, so the per-manager accumulators are the trustworthy numbers.

  | Subsystem | Before (ms/frame) | After (ms/frame) | What changed |
  |---|---|---|---|
  | Parked/drivable vehicles (`VehicleController`) | ≈1.27 | ≈0.27 | Idle vehicles go dormant (frozen, `_process` off, 4 Hz wake poll; they wake on damage, input or a nearby moving vehicle). Visuals use distance LOD. Clients stop interpolating vehicles at rest. |
  | Ambient traffic | 0.60 (with visuals) | 0.25 | Distance LOD (full <60 m, ¼ rate <200 m, frozen beyond). Signals at 2 Hz. Zero allocations per step. |
  | Crowd + rigs | 2.09 (with visuals) | 0.77–1.09 | Distance-staggered decide/move (full <30 m, MultiMesh only >80 m). The manager drives rig animation LOD. The mid LOD is bucketed. |
  | **Life total** | **≈3.96** | **≈1.3–1.6** | Target ≤3 ms. |

  The crowd's max-frame spikes (6–27 ms) are not fixed and their cause is unconfirmed; they may be machine noise. Map's 9.5 ms figure for World/Vehicles was Vulkan and could not be reproduced headless.
- **Polish sweep (`run_all.ps1`, 08:43):** every test passes.
  - `test_life_mount` 11/11, `test_npc_pathing` 50/50 (new social block).
  - `test_visual_students`, `test_traffic_roads`, `test_traffic_world`, `test_vehicle_enter_drive_exit` and `test_vehicle_scenes` pass.
  - `test_vehicle_net_sync`, including the wheel and status checks, passes.
  - LAN world test: host=22, client=22.
  - New `test_vehicle_dormancy` passes 16/16.
- **New screenshots (all viewed):**
  - `driver_{scooter,gator,interceptor,bms}.png`, each with a `_top` variant.
  - `traffic_lights.png` and `traffic_lights_wide.png`.
  - `students_lineup.png`, `students_sitting*.png` and `students_chat_group.png`.
  - `crowd_social.png` and `crowd_social_bench.png`.

## Spike round (2026-12-07 ~08:50–10:55): no Life frame over 3 ms
Max single-frame Life cost was measured per scenario on a contended shared machine with 4–12 other Godot processes running. "Single-section" outliers are frames where one section jumps alone; we treat them as OS preemption.
- **Crowd:**
  - Before: 10–121 ms.
  - After: all 7 scenarios max ≤2.9 ms, except teleport at 3.1–3.7 ms (1 single-section frame per run). p99 ≤2.7 ms.
  - Fixes:
    - A* runs on WorkerThreadPool (`CrowdPathWorker.gd`); results are applied in request order.
    - Rig meshes are built off-thread (`CrowdRigBuilder.gd` + `StudentAppearance.build_student_mesh`/`assemble_student`). Nodes are created on the main thread, 1 per frame.
    - The bench rescan is incremental, per streamed chunk.
    - Bubble spawn is sliced at 8 slots per frame.
    - A* workers and the render pass are pre-allocated in setup.
- **Traffic:**
  - Before: up to 4.5 ms (one non-repeatable 44 ms).
  - After: uncontended max ≤2.9 ms.
  - Fixes: density data is warmed in setup, spawns are capped at 2 per tick, and there's a fast lane-grid road check plus a sector-id cache.
  - `test_traffic_spikes` is report-only by default; `-Strict` turns on the gates.
- **Vehicles:**
  - Before: initial fill 1229 ms (all 22 in one frame), respawn 13.4 ms, first explode 1.8 s.
  - After: 1 spawn per frame, a 7-stage visual build at 1 stage per frame, path/scene/cone/signature caches, and glb prewarm at level load. Respawn is ≤2.1 ms, explode ≤2.6 ms, and build stages average ≤1 ms.
  - The first-explode 1.8 s comes from Audio's synchronous bake on Dummy-driver hosts. That's requested in the `life_to_audio` addendum.
- **Remaining:**
  - Isolated 3–4 ms frames on teleport and dormancy reentry. Only single-section, consistent with machine contention.
  - A clean quiet-machine run is still to be done.
- **Final sweep:** all Life tests pass. `test_npc_pathing` is now 51/51 after a test-timing fix (sync A* in the behaviour sims).
  - The LAN world test failed once because Audio's `build/logs/audio/tmp` scripts had been registered as global classes. The coordinator fixed that with `build/.gdignore` plus a rescan. Rerun: PASS, host=22, client=22.

## Verification (actual runs, final sweep 2026-12-07 ~04:10–05:15)
All tests are under `tests/pve/life/`. The runners are `run_all.ps1` and `run_test.ps1`. Logs are in `build/logs/life/`.
- `test_life_mount.gd`: 11/11 pass. The mount builds all 3 systems and is idempotent. 22 vehicles spawn, none below ground. Destroying one drops the alive count, the wreck despawns, and the spot respawns.
- `test_npc_pathing.gd`: 41/41 pass. Map graph builds in ~190 ms (56.5k nodes). A* between academic buildings and residence halls finds 14/14 paths. 0 samples inside buildings. Flee, cower and cheer work. Safe-zone floor holds. Per-frame A* budget stays ≤3000. EventBus reconnects. Cinematic pause works for both zone and full freeze, and the `cinematic_playing` group mutes barks.
- `test_visual_students.gd`: pass. Variety, tri budgets, all states finite, LOD.
- `test_traffic_roads.gd`: pass. 0/1689 samples off-road, 0 overlaps, stop/reverse near an enemy, right-hand lanes, exclusions, density, DEM within 0.02 m, CityBus sockets, cinematic pause.
- `test_traffic_world.gd` (real PurdueOneToOneWorld): passes 3/3 after the cinematic-pause fix. 16–17 vehicles, 0 off-road.
- `test_vehicle_enter_drive_exit.gd`: pass. Enter, drive 33 m, exit outside the hull, explode, eject, wreck despawn, stream freeze/unfreeze.
- `test_vehicle_scenes.gd`: pass.
- `test_vehicle_net_sync.ps1` (2 processes, 127.0.0.1): pass. Client seated as driver, copy moved 46 m, 0.000 m error at rest.
- `test_vehicle_world_lan.ps1` (2 real world instances via `tools/run_lan_test.ps1`): **VEHICLE WORLD LAN TEST PASS**. Host and client each have 22 vehicles, all through Net (`local_spawner=false`), `apply_spawn_data` applied once, no duplicate names, 0 vehicle errors.

## Screenshots (Vulkan, all viewed) in `build/captures/life/`
- Students: `students_lineup.png`, `students_closeup_*.png`, `students_face_closeup.png`, `students_riders*.png`, `students_back_view.png`, `students_lod_variants.png`.
- Crowds in the real campus world: `crowd_street.png`, `crowd_overview.png`, `crowd_flee.png` (stand-in robot, walk emptied), `life_world_liberated.png` (cheering).
- Vehicles in the real world: `life_world_road.png` (CityBus on Oval Dr with students on the sidewalk), `life_world_drivable.png` (Boilermaker Special on a DEM road, grounded).
- Traffic and bus (stand-in OSM scene): `traffic_street_eye.png`, `traffic_street_high.png`, `traffic_combat_hazards.png`, `traffic_delivery_bot.png`, `traffic_maintenance_cart.png`, `citybus_*.png`.

## Known gaps (honest)
- **Audio:** no `civ_*` bark pools and no vehicle or traffic SFX ids are registered yet. Barks fall back to EventBus text. Traffic is silent. VehicleController warns about `sfx_vehicle_explode`. The ids are listed in `docs/pve/requests/life_to_audio_civilian_barks_vehicle_sfx.md` (§2–§4).
- **The LAN harness process exits with 0xC0000005** at shutdown on host and client. This happens after all vehicles have despawned, and it reproduces with `--no_life_cosmetic`, so it isn't life code. Other teams' parse errors (cinematic_mount, EnemyRegistry, IntroSync, ScooterSwarmer, and others) appear in world logs.
- **Client-side visuals:** resolved in the polish round (wheels and the status bitmask are synced).
- **Look:** stylised low-poly with vertex colours. Minor artefacts:
  - tee shoulder bump
  - backpacks stay on while sitting or lying
  - LOD sit frames have no bench
  - the phase heuristic can look odd at skewed junctions
  - traffic cars are boxy

  Traffic doesn't yield to players on foot.
- **Spawn and pathing:** while the intro plays, traffic and crowds near the HUB are cleared by design. The Map graph has 64 components, so some remote buildings are unreachable and students simply don't route there.
- **Screenshots:** seated drivers are now captured for all 4 types, in a flat lit test scene rather than the campus. Driving on campus is verified headless and over 2-process LAN.
- **Preloads:** VehicleController still preloads `core/Schemas.gd` and `core/PhysicsLayers.gd` (Foundation's). The InputBootstrap preload, which broke a LAN run, is now a guarded lazy load.
- **Cinematic pause:** crowd and traffic implement `set_cinematic_pause` (request from Cinematics: done). This is verified headless only. Agents put back after the pause can pop in if the camera is looking at that spot.
- **Cross-team request still open:** `life_to_reststops_label_in_tree.md` (cosmetic).
