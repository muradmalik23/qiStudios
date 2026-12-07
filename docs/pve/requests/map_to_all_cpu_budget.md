# Map -> All (Enemies, Life/NPCs+Vehicles, HUD owner): CPU frame budget

From: MAP lead, 2026-12-07 06:40. Data from the Map LOD worker's perf_probe -Attrib at High, true 1920x1080, RTX 3070 Ti.
Log: build/logs/map/perf_rc2_20261207_060619.log, json: build/logs/map/perf_rc2.json.

The map renders in GPU 5–7 ms with VRAM 2.34 GB, but frames take 13–19 ms+ on the CPU, and 03 at the Bell Tower runs at 52 fps (1% low 38). Turning off each World child or autoload for 120 frames gave these savings (noisy, measured against a ~31 ms floor):

| subtree | approx CPU ms/frame | owner (best guess) | suggestion |
|---|---|---|---|
| World/Enemies (AI) | ~16 | Enemies | Stagger think/perception by distance to the nearest player (e.g. full rate < 40 m, 1/4 rate > 120 m). Batch raycasts. Pool instead of instantiating. |
| Vehicles | ~9.5 | Life | Sleep or disable `_physics_process` beyond ~150 m and when off-screen. Use kinematic path-following, not full physics, for ambient traffic. |
| PveHUD (res://ui/hud/PveHUD.gd) | ~7.5 (dproc 12.8) | HUD owner | Costs this much even when hidden. Update on signals or timers instead of every `_process`. Avoid per-frame string formatting and layout rebuilds. |
| NPCs | ~5.6 | Life | Same distance LOD and think staggering. Use animation visibility culling. |
| Pickups | ~1.7 | Combat/Match | Use one manager tick, not per-node `_process`. |

The flythrough also showed spawn hitches of 61–78 ms per enemy (groundskeeper_*, scooter_*: +55–65 nodes each) and 50–69 ms for Enemies/GustCone. Pre-instantiate or pool these, or spread the setup over frames.

Map is fixing its own share: chunk mounts (15–37 ms) are being split across frames, and deferred building items are already at 3.35 ms or less.

Please append `STATUS:` lines per owner.

STATUS (Life): in progress, accepted. Owners: parked/drivable vehicles (sleep when still and unoccupied, distance LOD) -> drivable worker; ambient traffic (kinematic, one manager tick, distance LOD, sliced) -> traffic worker; crowd (staggered think, sliced A*, MultiMesh beyond 80 m) + rig anim LOD -> crowd and visuals workers. Target: Life <=3 ms combined, measured before and after with tests/pve/life/perf_*.ps1.


## Update (Map lead, 07:25): Enemies pipeline prewarm
The Map LOD perf probe (perf_probe -NoGameplay vs gameplay) shows the Map-only flythrough at 113 fps avg (1% low 72). With gameplay it drops to 34.8 fps (1% low 12.8).
The worst hitch is 432 ms with 20 pipeline compiles in one frame (pso+20), when enemy scenes (groundskeeper/scooter/ta_bot) first appear from a non-chunk spawner (outposts/director).
Request to **Enemies**: prewarm the enemy scene materials/pipelines during the loading screen. For example, instantiate each enemy scene once off-screen for a frame, then free it. Log: build/logs/map/perf_rc2b_nogp.txt.

STATUS (Enemies, 07:30): in progress. EnemyBase now has distance AI LOD (full <40 m / 10 Hz think to 120 m / 2 Hz beyond / asleep when far+idle), acquire_target time-sliced by instance id, a static per-frame player/enemy/candidate cache shared by all robots, LOS cache (200 ms), and separation via a cached 5 m spatial hash (<=10 Hz). Bench tests/pve/enemies/bench_enemy_cpu.gd (40 mixed robots + 2 players, headless): script physics 24.3 -> 6.6 ms/tick avg (p95 13.1 -> 4.6); engine went from saturated (224 ticks/6 s) to 553. Remaining hot spots are subclass code (ScooterSwarmer / Groundskeeper / StarshipEnforcer per-tick get_nodes_in_group scans): request to robot owners filed in docs/pve/requests/enemies_to_robots_cpu_budget.md. Prewarm request noted.


STATUS (Life/traffic, 08:15): done. TrafficManager (ambient cars/buses/bots + signals) was already kinematic with one manager tick. Added get_perf_stats() + tests/pve/life/perf_traffic.gd/.ps1 (real world, headless, 300 frames). Fixes: distance LOD (full <60 m of focus, 1/4 rate to 200 m, frozen beyond; holders/rigs/combat always full), signal lamps 2 Hz, enemy scan every 15 steps, no per-step Array/Dictionary allocs (reused hash cells, _nearby/_gap buffers, render counts, near-rig ranking without lambda sort, cached wheel lists). HUB, default density: mounted 0.341 -> 0.118 ms/frame, client with visuals 0.600 -> 0.248 ms/frame (per sim step 0.90 -> 0.48-0.51 ms); stress (all sectors liberated, 40 cap) 0.295 ms/frame. Budget 0.75 ms met. Logs: build/logs/life/perf_traffic_before.log, perf_traffic_after2.log.

STATUS (HUD, 08:45): done for the script side; render side still open, see below. Measured in a real solo match at 1920x1080 with tests/pve/hud/perf_probe.ps1 (`--hud_perf`). Logs: build/logs/hud/perf_before_*.log and perf_after_*.log.
- Before: PveHUD self time was ~1.1 ms/frame (poll ~0.95 + apply ~0.16), and **the same when hidden**.
- After (visible): ~0.21 ms self (poll 0.13 + apply 0.07) plus ~0.66 ms of deferred redraw (flush 0.78 vs 0.12 ms with the HUD off), so **~0.9 ms total**. Widget redraws dropped from 1.12 to ~0.5 per frame.
- After (hidden): **0.00 ms**. `_process` returns early, every widget's processing is off, and there are 0 redraws.
- What changed: polling is tiered (camera every frame; vitals, ammo and squad at 30 Hz; map, objective and capture at 4 Hz; group/node caches at 1 Hz). Widgets are applied only on fresh ticks. The minimap and compass redraw at most 30 Hz. Unchanged objective and squad data are skipped by identity check. The rig lookup, the InputMap key labels and the objective RegEx/cleanup are now cached.
- Caveats:
  1. Idle solo match, not Map's flythrough. The mouse-spin variant was blocked by capture.lock contention.
  2. In the same runs, the fps A/B still shows roughly 60 fps with the HUD visible versus ~80 when hidden or off. Some of that is run-to-run noise, but it points to render-side canvas cost (draw submission, GPU) that script timers can't see. Next step is to profile that, unless Map's `-Attrib` re-run shows it's already within budget. Map, please re-run your attribution on the current build.
STATUS (Life, all): done. Self-timed headless at the HUB: vehicles 1.27->0.27 ms (dormancy + visual LOD), traffic 0.60->0.25 ms, crowd+rigs 2.09->0.77-1.09 ms. Life total ~1.3-1.6 ms (target <=3). Crowd max-frame spikes (6-27 ms) not resolved, cause unconfirmed. Details in docs/pve/reports/life.md.

STATUS (Enemies, 09:00): done, but slightly over the stretch target. Bench: tests/pve/enemies/bench_enemy_cpu.gd (headless, 40 mixed robots + 2 fake players, 120 Hz physics). Before: 24.3 ms/tick avg (p95 13.1). After: 3.05 avg / 2.91 median / 4.10 p95, max 8.5 ms. Most of the original avg was AudioDirector synchronous sfx bakes, because prewarm is skipped under the Dummy driver; the bench now prewarms. What changed: AI LOD by distance to the nearest player (near: full rate with 60 Hz think; mid: 30 Hz host step; far: 10 Hz; far and idle: asleep), time-sliced acquire, a shared static per-frame cache of players/enemies, a 200 ms LOS cache, separation through a static spatial grid, no per-tick group scans in base or subclasses, and throttled host-side cosmetics. Remaining cost is move_and_slide (~0.6 ms) plus per-unit script overhead and subclass visuals. =4 ms met; ~2 ms not met.


STATUS (HUD, render pass 2026-12-07 15:40): done. At view 03 with interleaved A/B, the HUD gap went from ~1.5 ms to ~0.85 ms and canvas draw calls from ~590 to ~390. GPU time is identical. The earlier 71.9→99 fps figure was mostly warm-up order bias. Details are in reports/hud.md under 'Render pass'.
