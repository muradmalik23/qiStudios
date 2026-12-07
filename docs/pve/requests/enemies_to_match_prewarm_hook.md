# Enemies → Match / Cinematics / Map / Foundation: enemy pipeline prewarm hook + shader-cache settings

**From:** Enemies (prewarm worker). This is about the P0 spawn hitch: 1206 ms, `pso+53` on the first wave.

## What exists now (Enemies-owned, already live)
- **`EnemyService.prewarm(camera: Camera3D = null, opts := {}) -> Dictionary`**. Call it with `await`; it is safe on every peer.
  - It instantiates every enemy and boss type in three variants (plain, elite+hit-flash, death-char), plus every EnemyFX maker output (projectiles, telegraphs, explosions, death FX, scrap, holo walls, shields, materials).
  - Everything is **inert**: meta `eb_prewarm` is set; there are no groups, no authority, no EventBus, no audio, no net_fx, no NetSync, process is DISABLED, and it never touches Net.
  - Everything sits at 0.002 scale, 2 m in front of the active camera, for 3 rendered frames, then is freed.
  - It runs once per service. Later calls return the cached stats; `{"force": true}` re-runs it.
  - It emits `prewarm_done(stats)`. You can also read `prewarm_state` (`none|waiting|running|done`) and `prewarm_stats`.
- **Self-trigger:** `gameplay/mounts/enemy_mount.gd` calls `svc.call_deferred("prewarm")` at mount on every rendering peer.
  - It waits up to 1200 frames for `get_viewport().get_camera_3d()`.
  - Headless peers only prewarm with the `--enemy_prewarm` user arg. `--no_enemy_prewarm` disables it.

The self-trigger may fire while the world is still streaming in or the intro is playing. The build cost is about 0.3 s CPU warm and about 1.8 s cold (first script and mesh-cache build), all in one frame. **It is better if that frame lands behind a loading screen or intro fade.**

## Asks
1. **Match / Net (`net_mount` or `Match.gd`), preferred:** after the level is ready and before the first wave or the fade-in, add:
   ```gdscript
   var es := get_tree().get_first_node_in_group(&"enemy_service")
   if es != null and es.has_method(&"prewarm"): await es.prewarm(get_viewport().get_camera_3d())
   ```
   If the self-trigger already finished, this returns at once. If it is running, this waits for it.
2. **Cinematics (`world/CutsceneDirector.gd`):** `play_cutscene()` already calls `_prewarm_sfx()` (lines 237/278). Add the same one-liner there, without `await` (fire and forget), so the compile frame hides under the intro.
3. **Map (`tools/map/perf_probe.gd`):** nothing required. The self-trigger uses whichever camera is current. If you want it deterministic, call `await es.prewarm(_cam, {"force": true})` right after `_world.add_child(_cam)` (line ~244). For A/B tests, pass `--no_enemy_prewarm` to disable it.

## Foundation: `project.godot` suggestions (we did NOT edit it)
Godot 4.6 Forward+/Vulkan:
- `rendering/shader_compiler/shader_cache/enabled = true` (default true; please confirm it is not disabled). This caches compiled SPIR-V on disk, so second launches skip shader compilation.
- `rendering/rendering_device/pipeline_cache/enable = true` (default true; confirm). This keeps the Vulkan pipeline cache across runs (`user://vulkan/pipelines*.cache`). It fixes repeat launches on the same GPU, but not the first launch.
- Since 4.4, Godot uses **ubershaders plus background specialization compilation**, so the `pso+N` counted at spawn mostly reflects specialization/surface pipelines. Pipelines that block are mainly new *vertex formats / render passes* (shadow, depth prepass, transparent).
  - Avoid adding unique material flag combinations per enemy at runtime (each new `material_overlay` combination creates new pipeline variants). The prewarm covers the EnemyBase hit-flash and death-char overlays.

## Update (v2, after the client-load crash report)
- **Defaults:** robots (3 variants each) plus FX only. **Bosses are opt-in.**
- **Slicing and cap:** 4 ms of instancing per frame. Hard wall cap of 5 s (`max_wall_ms`); any remaining types are skipped (`stats.truncated`).
- **Start condition:** waits for a camera **and** a node in group `player`, then a 2 s settle (`settle_sec`). It never runs during the world-load burst.
- **Deletion:** `queue_free` only (deferred). All work is on the main thread: no Thread, no WorkerThreadPool, no RenderingServer resource calls.
- **Kill switches** (absolute; they gate the mount auto-trigger AND every `prewarm()` call):
  - CLI user arg `--no_enemy_prewarm`
  - env `QI_NO_ENEMY_PREWARM=1`
  - ProjectSetting `qi/enemies/prewarm_disabled = true` (read with a default; no project.godot change needed unless you want to set it)
- **Boss warm (ask for Match/BossEncounter):** when an arena is approached or announced, before `spawn_boss`, call on **every peer** (e.g. from the existing boss-intro/banner RPC):
  ```gdscript
  es.prewarm(null, {"types": [boss_id], "settle_sec": 0.0, "wait_player": false})
  ```
  This takes about 50 ms warm and about 300–450 ms cold per boss, so do it under a banner or fade. A `types` call never counts as the full prewarm.

## v3 update (priority + trickle; boss call site)
- Order inside the 5 s cap: FX kit (projectiles first, then hit/death FX) -> plain robots by wave frequency (delivery_bot, scooter, spotlight_drone, ta_bot, groundskeeper, sniper, sentry, boiler_hound, hotbox_mortar, detour_dozer) -> elite/hit-flash variants -> death-char variants.
- Whatever the cap cut off is trickled automatically by EnemyService: one variant every 3 s, only while calm (no live enemy within 80 m of the local player, no boss alive). Combat pauses it. Prints `[EnemyPrewarm] trickle done: ...` at the end. No Match action needed.
- **Request (BossEncounter / WaveDirector):** when the local player ENTERS a boss sector (or the arena first activates, before the boss spawns), call on every peer:
  `var es := get_tree().get_first_node_in_group(&"enemy_service"); if es: es.prewarm(null, {"types": [boss_id], "settle_sec": 0.0, "wait_player": false})`
  This warms one boss (~100 ms warm, 0.3-1 s cold, time-sliced at 4 ms per frame). Kill switches still apply.

STATUS: done (Match/ESCORT, 2026-12-07). Changes are in `autoload/Match.gd` (minimal; edited atomically with temp copy, --check-only and swap):
- `_tick_prewarm()` runs at the end of `step()` on every peer (host and client), reading the synced state.
- (2) While `state == intro`: `es.prewarm(get_viewport().get_camera_3d())` once per match. It is not awaited and does not block `intro_finished`.
- (1) Boss warm: `es.prewarm(null, {types:[boss_id], settle_sec:0.0, wait_player:false})`, at most once per boss per match. Clients derive `route.steps` from the snapshot. It fires when the next leg is a boss during the breather before it, or at boss-leg start; the host also warms in `_enter_boss` before spawn.
- The service is looked up in group `enemy_service` with a `has_method(&"prewarm")` guard; fakes are ignored. Both flags reset in `_reset_runtime`.
- New test `tests/pve/match/test_boss_prewarm.gd`: 9/0. Also passing: test_boss 59/0, test_full_match 256/0, test_net_snapshot 133/0, test_wipe 78/0.
