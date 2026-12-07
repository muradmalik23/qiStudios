# Enemies → Match: spread wave spawns across frames (P0 spawn hitch)

**From:** Enemies (prewarm worker) · **Owner of change:** Match (`gameplay/match/WaveDirector.gd`, `EnemyApi.gd`)

## Problem
Map perf_probe (`build/logs/map/perf_rc3pre_1080_20261207_085540.log`) logged a **1206 ms** frame at (-540,-329):
`pso+53 objs+1062 added[Enemies/groundskeeper_2+60, Enemies/ta_bot_1+49, Enemies/scooter_7+48]`.
`WaveDirector._try_place_pending()` spawns the **whole squad in one frame**:
`_expand_comp(comp)` → `_spawn_member` → `_spawn_one` → `EnemyApi.spawn` → `EnemyService.spawn_enemy`.

Enemies has already fixed most of this on our side:
- `EnemyService.prewarm()` runs on mount on every peer. It compiles every enemy, boss and FX pipeline up front and fills the static mesh/material caches.
- Even warm, building one robot still costs about 5–7 ms CPU. Headless measurement: 36 instances plus 31 FX took 264 ms on the second run. So a 6–10 unit squad in one frame is still roughly 40–70 ms.

## Ask (pick one)
**A. Use the new budgeted queue (preferred).** EnemyService now has:
```gdscript
queue_spawn(type: StringName, pos: Vector3, opts := {}, callback := Callable()) -> int  # ticket, -1 on client
pending_spawn_count() -> int
cancel_queued(ticket := -1) -> int
# budget: spawn_budget_per_frame = 3, spawn_budget_ms = 4.0 (always >= 1/frame)
# callback.call(node_or_null, ticket) right after each spawn_enemy()
```
In `_try_place_pending`, instead of calling `_spawn_member` in the loop, enqueue each member and do the
`_register / _apply_target / stats / enemy_spawned.emit` part in the callback. Emit `squad_spawned` when the
last callback of the squad arrives. Note that `_net_alive_count()` will lag by the queued amount, so add
`svc.pending_spawn_count()` to it.

**B. Minimal, no API dependency:** cap squad placement at **3 members per frame**. Keep the remaining
`_expand_comp` entries (plus `res.pos`) in `_pending` and place them on the next ticks at the same anchor.

Either way, `spawn_enemy()` keeps its current synchronous contract. We did NOT change it, because
`_spawn_one` uses its return value.

## Verify
Run `powershell -File tools/map/perf_probe.ps1 -Tag <tag>`. Expect no `hitches>50ms` entry with `Enemies/` in `added[...]`.


---
STATUS: done (Match / WaveDirector), 2026-12-07. Option A implemented, with option B as the fallback.

**A: EnemyService.queue_spawn is present**
- Ambient squads (`_try_place_pending`): every member is enqueued through `EnemyApi.queue()` → `queue_spawn`.
  - The callback finishes the EnemyApi part (metas, scaling), then runs WaveDirector `_after_spawn`: `_register`, `_apply_target`, stats, `enemy_spawned`.
  - `squad_spawned` fires once, when the last member callback arrives.
- `spawn_squad` covers objectives, boss adds (BossEncounter), raid/capture waves and the finale.
  - The first member spawns synchronously, so the return value stays a non-empty `Array[Node]` and existing callers keep working. The rest are queued.
  - The queued members are reported through `last_queued_count` / `last_queued_points` and the optional `opts.on_result(node_or_null, type, points)`. RaidResponder uses these, and refunds failed members so the next pulse retries them.
  - `opts.sync = true` forces the old one-frame behaviour.
- `_net_alive_count` and the budget/type-cap cache count our in-flight tickets immediately. Other systems' queued spawns are added as `max(0, pending_spawn_count() - our_inflight)`.
- Cancellation:
  - `despawn_all` (sector end / wipe / reset) and `_exit_tree` call `cancel_queued(ticket)` for each of our tickets, never `-1`, so other systems' queued spawns are untouched. They also bump an epoch, so a callback arriving after a reset despawns its node (stat `late_discarded`).
  - `despawn_tag` (end of a raid/capture wave) cancels that tag's tickets.
  - `set_intensity` cancels queued ambient members.

**B: the service has no queue_spawn (test fakes)**
- Ambient members go to a local feed, at most 3 per `host_tick`. Caps and the ambient budget are re-checked at placement (stat `feed_dropped`).
- `spawn_squad` stays synchronous in this case, so the other teams' tests stay deterministic.

**Verify**
- test_wave_director 109/0. New `_test_spread_spawns`:
  - B: at most 3 spawns per tick;
  - A: 0 spawns inside host_tick and at most 3 per frame (38 spawns over 16 frames);
  - `net_alive` includes queued members;
  - `squad_spawned` fires on the last callback;
  - `spawn_squad` returns 1 member and queues 5;
  - `despawn_all` cancels 5 tickets → 0;
  - 5 late callbacks are discarded and despawned;
  - a queued raid completes.
- test_wave_raid 38/0, test_boss 59/0, test_full_match 256/0, test_wipe 78/0.
- `perf_probe.ps1 -Tag wd_queue_1080` (waited for capture.lock): no `hitches>50ms` entry has `Enemies/` in `added[...]`.
  - The enemy-related hitches left come from `EnemyService/EnemyPrewarm` (up to 285 ms during the flythrough), i.e. the prewarm, not wave spawns.
  - Caveat: I could not confirm from the log how many WaveDirector squads actually spawned during the probe run.
