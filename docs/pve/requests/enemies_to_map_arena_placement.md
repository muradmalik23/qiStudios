# Enemies → Map: boss arena placement (keep these areas clear) + vegetation near bosses

**From:** Enemies (arena placement) · **To:** Map (landmarks / props / greenspace / poi.json) · **Priority:** P1 (boss fights; bosses are now 6–9 m tall, Carillon about 40 m)

## Why
In poi.json, the landmark points (`pos` / `x,z`) for Armstrong, Elliott and the PMU sit inside the building footprints. That is fine for a landmark marker, but the bosses used those points as their fight centre, so they spawned on the roofs:
- Apollo at y=18.7 on Armstrong
- Phantom at y=19.9 on Elliott
- Mainframe at y=12.9 on the PMU
- Carillon at y=47 on top of the Bell Tower

Enemies now keeps its own curated open-ground arenas in `entities/enemies/EnemyRegistry.gd` `ARENA_FALLBACK`, and `EnemyService.get_arena()` returns them. `EnemyService.ground_at()` now ignores any surface more than 2.5 m above the terrain height, so it never picks a roof.

## How the arenas were picked
A scratch analysis scored a 3 m grid around each landmark against:
- the building footprints in `data/purdue/campus_osm.json` (what the game builds)
- road edges (centreline minus width/2)
- the game's actual trees (`data/purdue/paths/trees.bin`, OSM trees plus procedural fill)

It picked open ground near the landmark that keeps the landmark in view. Each spot was then checked in-world with `tests/pve/enemies/capture_world.ps1` (normal and aerial shots). `tests/pve/enemies/test_arena_placement.gd` asserts there is no building footprint within 25 m of any arena centre.

## Final arenas (world XZ, Bell Tower origin, +X east, −Z north; y = ground_at)
| Boss | Landmark (poi id) | arena_center | boss spawn | radius | nearest building / road edge / tree from centre | yaw (rot.y) | notes |
|---|---|---|---|---|---|---|---|
| hydra_pump | engineering_fountain | (23.41, −151.45) | = centre | 36 m | 55 m / 96 m / **5.7 m** | 0 | in the fountain by design |
| apollo_mech | armstrong_hall | (−69.0, −495.0) | = centre | 36 m | 48 m / 20 m / 19 m | 0 (faces N, Armstrong behind) | open triangle lawn N of Armstrong across Stadium Ave |
| gridiron_juggernaut | ross_ade_stadium | (−368.3, −793.5) | = centre | 40 m | 32 m (stands) / 69 m / none | 0.2615 (field axis) | Rohrman Field centre = `RossAdeBuilder.FIELD_C` |
| phantom_elliott | elliott_hall | (−41.0, −21.0) | = centre | 32 m | 30 m / 4 m / 6.4 m | −2.459 | in front of Elliott's SE entrance (loop drive island) |
| union_mainframe | pmu | (184.0, 166.0) | = centre | 36 m | 40 m / 35 m / 34 m | 0.527 | Academy Park lawn NW of the PMU (the PMU W entrance is boxed in by Stewart Center) |
| carillon_overlord | bell_tower | (0, 0) (tower) | **(−22, 0)** | 40 m | n/a / 16 m / 27 m (at spawn) | π/2 | the boss circles the tower; the centre stays on it by design |

## Ask
1. **Trees clip the scaled-up bosses** (lead request). Please do ONE of these:
   - **(a) API, preferred:** a host-and-client-safe way to hide or fade vegetation (trees, bushes, tall props) within a radius while a boss is active, e.g. `GreenspaceBuilder.hide_trees_in_radius(center: Vector3, r: float) -> int handle` / `restore_trees(handle)`, or a group / MultiMesh per-instance mask we can toggle. Enemies would call it from the boss's spawn/death on every peer, using the arena centre and radius above.
   - **(b) Static fix:** keep the arena cores free of trees. The worst spots, from `trees.bin`:
     - **Engineering Fountain:** trees at (26.1, −146.4) and (25.8, −156.8) are only about 5.7 m from the fountain centre. One trunk visibly stands inside the fountain basin, and its canopy hides the Hydra's heads. Please remove any tree within about 14 m of (23.4, −151.4).
     - **Bell Tower:** the tree at (1.8, 13.4) and the pine just S/SE of the tower. Carillon now spawns at (−22, 0), so this matters less, but the tower ring stays the arena.
     - **Elliott:** the tree clump in the loop-drive island around (−40…−50, −25…−40) sits inside the Phantom arena.
2. **Keep these circles free of blockers.** Inside each radius please avoid tall props and solid colliders: kiosks, rows of benches, planters, light poles, parked vehicles, dense tree clusters. Low decals, paths and grass are fine. At Ross-Ade, keep the field itself free; the stands are outside the 40 m core along the long axis.
3. **Optional canonical override.** If you'd rather own these points, add entries to `data/purdue/poi.json` with:
   - `id` = `"<boss_id>_arena"` (e.g. `"apollo_mech_arena"`)
   - `x, y, z` (or `arena_center: [x, y, z]`) plus `radius`

   `EnemyService.get_arena` treats such an entry as canonical; it wins over our table, with the radius clamped to 25–60 m. Please keep them on open, roughly flat ground.
4. If any of these spots conflicts with something you're building (a plaza rebuild, landmark doors, the Bell Tower apron), tell us here and we'll move the arena.

STATUS: OPEN (enemies, 2026-12-07)
