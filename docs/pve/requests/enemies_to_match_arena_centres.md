# Enemies → Match: use EnemyService.get_arena for boss arenas

**From:** Enemies (arena placement) · **To:** Match (`gameplay/match/SectorDefs.gd`, `MatchRoute.gd`, BossEncounter) · **Priority:** P1

## Why
Match spawns bosses at its own landmark points, `SectorDefs.BOSSES[*].arena` and `MatchRoute.BOSS_ARENAS`, through WaveDirector.spawn_at → EnemyApi.spawn → `EnemyService.spawn_enemy(type, pos, {boss:true})`. Several of those points are inside building footprints:
- apollo (−107,−323) and (−70,−413): Armstrong / Hampton
- elliott (−78,−65) and (−79,−58): Elliott Hall
- pmu (243,268) and (260,286): PMU

With bosses now 6–9 m tall, those points meant roof or in-wall spawns.

## Stopgap already in Enemies
`EnemyService.spawn_enemy` relocates a boss when all of these hold:
- it arrives without `x.arena_center`
- it is within 160 m of its arena or landmark
- it is not already inside half the arena radius

The boss moves onto our open-ground arena (spawn point, `x.arena_center`, `x.arena_radius`, yaw), and the move is logged as `[EnemyService] boss X: landmark spawn A -> arena B`. Pass `opts.no_arena_snap = true` to opt out.

Match's own ring, camera focus and objective markers still use the old points, though, so the fight can be off-centre from your UI.

## Ask
Read the arena from Enemies instead of the hard-coded points:
```gdscript
var svc := get_tree().get_first_node_in_group(&"enemy_spawn_api")
var ar: Dictionary = svc.get_arena(boss_id)  # {center, radius, spawn, yaw, landmark, landmark_pos, source}
var at: Vector3 = svc.ground_at(ar.spawn)
# spawn with x.arena_center = svc.ground_at(ar.center), x.arena_radius = ar.radius, yaw = ar.yaw
# (or just call svc.spawn_boss(boss_id) which does all of that)
```
Use `ar.center` / `ar.radius` for the boss ring, the focus point and the minimap marker.

Current values (table and rationale): `docs/pve/requests/enemies_to_map_arena_placement.md`.

STATUS: OPEN (enemies, 2026-12-07)
