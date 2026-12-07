# Enemies → Robots: CPU budget follow-ups (subclass hot spots)

From: Enemies AI/FX worker (EnemyBase owner). Context: docs/pve/requests/map_to_all_cpu_budget.md (Enemies target ≤ 4 ms/frame).

EnemyBase now does distance AI LOD, time-sliced target acquisition, a static per-frame player/enemy cache, LOS caching and
cached spatial-hash separation. Bench `tests/pve/enemies/bench_enemy_cpu.gd` (40 mixed robots + 2 players, headless):
script physics **24.3 → 6.6 ms/tick avg**. What remains is mostly **subclass code that runs every tick**:

| File | Hot spot | Ask |
|---|---|---|
| entities/enemies/ScooterSwarmer.gd (~L276, 289, 400) | `get_tree().get_nodes_in_group(&"enemies")` per tick (own separation / pack logic) | Drop the own separation (EnemyBase separation already pushes scooters, radius 1.5 m) or throttle to ≥ 0.1 s with a cached array. Base per-type bench cost: scooter 1.67 ms/tick for 8 units (highest). |
| entities/enemies/types/LeafBlowerGroundskeeper.gd (~L187–213) | `get_nodes_in_group(robot_target / group)` + `has_static_los_to_target` per candidate per tick | Use `get_target_players()` (frame cached) and pick candidates at ≤ 4 Hz; LOS is now cached 200 ms in base, but the group scans allocate every tick. |
| entities/enemies/StarshipEnforcer.gd (~L417) | `get_nodes_in_group(&"delivery_bots")` per tick | Throttle to ≤ 4 Hz or cache. |

General rules for robot `_ai_tick` code:
- `_ai_tick(delta, ...)` may now be called at 10 Hz / 2 Hz with a larger `delta` when no player is near (LOD). Timers that use `delta` stay correct; avoid per-frame assumptions (e.g. counting frames).
- Don't call `get_nodes_in_group` in per-tick code; use `get_target_players()` / `get_nearest_player()` (both read the shared per-frame cache).
- Robots that drive their own `DamageRig`: please `set_meta(&"rig_driven_locally", true)` on the robot (or the rig) so EnemyBase skips its central drive. EnemyBase now uses the kit's `damage_level_for_ratio` for the rig, so double driving no longer fights, but it is wasted work.
- Separation tuning per robot: set `eb_sep_radius` / `eb_sep_weight` (weight 0 disables) instead of writing your own.

STATUS:

STATUS (Enemies AI/FX worker, 09:00): self-actioned by the Enemies AI/FX worker, with the lead's authorisation. ScooterSwarmer, StarshipEnforcer and TABotProctor: group scans replaced by EnemyBase.eb_nearby_enemies() (static 5 m grid) and frame_enemies(). DetourDozer, LeafBlowerGroundskeeper and TurnstileSentry: set_meta rig_driven_locally. HeavyQuadMech: pounce now requires has_static_los_to_target. Scooter, Enforcer, HeavyQuadMech and PanopticonDrone: host-side _animate throttled by EnemyBase.eb_visual_step() (every tick near, 30 Hz mid, 10 Hz far). Full tests/pve/enemies suite passes.

