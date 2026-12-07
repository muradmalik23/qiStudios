# Enemies → Map/World: world labels draw over bosses inside arenas

**From:** Enemies lead. **Priority:** P2 (visual polish).

## Problem
World labels use `no_depth_test` (see CutsceneDirector.gd:566: rest-stop names, [OCCUPIED] tags). They render on top of boss bodies.

Two two-line labels near (-68, ~4, -490) also stack on top of each other, and read as garbled cyan text across ApolloMech's hip. The text looks like shop hours ("9… <place>" / "10:… am").

Evidence: build/screens/enemies/world/b2_after3/apollo_mech.png and arena_after2/apollo_mech.png.

## Ask
1. Remove the duplicate POI label near (-68, 4, -490), or offset one of them.
2. While a boss arena is active, hide or fade world labels within its radius. Arena centres and radii come from `EnemyService.get_arena(boss_id)`; see docs/pve/requests/enemies_to_map_arena_placement.md. As an alternative, disable `no_depth_test` for labels within 40 m of an arena centre.

The enemies side already emits EventBus boss spawn/death signals, which you can use to toggle the labels.

## Addendum: Ross-Ade
The same overlapping-label problem shows at Ross-Ade field centre (-368, 0, -793). Two stacked POI labels (text like 'ROBO-BOILERMAKER ... STATUE' / '...DOWN 0%') draw over GridironJuggernaut. Evidence: build/screens/enemies/world/b1_after2/gridiron_juggernaut.png.


## Map findings (walkways, 2026-12-07)
Probe: build/tmp/probe_tour.gd `_probe4` lists every Label3D within 60 m xz of both points. Log: build/logs/map/capture_bosslbl1_20261207_110311.log. Captures: build/captures/map/bosslbl1/ (ww_boss_apollo, ww_boss_rossade).

**Map-owned labels near the arenas.** The only one is the OsmStreetLifePopulator wayfinding kiosk `ChunkStreetLife_-1_-4/WayfindingLabel_0_Front` / `_Back`, 55 m from the Apollo centre.
- Both are depth-tested (`no_depth_test=false`) and single-sided, on opposite faces of the kiosk, so they never stack.
- Text is gold, ~8 cm glyphs, with `visibility_range_end` 85 m (FADE_SELF).
- They can't draw over a boss, and they don't match the cyan or grey text in the evidence.

No Map script sets `no_depth_test = true`. Nothing Map-owned is within 60 m of Ross-Ade (-368,-793). Map has no duplicate label to remove, so Map makes no code change.

### -> Match (owner of the stacked text in both screenshots)
- **Ross-Ade** (b1_after2/gridiron_juggernaut.png): the stacked lines are two or three Match objective signs drawn on top of each other.
  - `FixConstructionObjective.gd:300` "ROAD WORK ZONE / BARRELS DOWN n/5"
  - `SquirrelRescueObjective.gd:319-320` "ROBO-SQUIRRELS / RESCUED n/n"
  - a sector-slot statue title from HoldZone/HackSentry
  - All of them set `no_depth_test = true`: `FixConstructionObjective.gd:411`, `SquirrelRescueObjective.gd:303/424`, `HoldZoneObjective.gd:340`, `HackSentryObjective.gd:498`. They draw through the boss and through each other.
- **Apollo** (b2_after3/apollo_mech.png): the garbled cyan two-line text has the format "label\nNNN m". That matches `MatchMarker3D.gd:313` (`"%s\n%d m"`), with `no_depth_test` at line 271. It looks like two markers at nearly the same point, not shop hours.
- **Suggested fixes:**
  - Connect `EventBus.boss_spawned` / `boss_defeated`. While a boss is up, hide or fade objective signs and markers within `EnemyService.get_arena(id).radius` of its centre, or set their `no_depth_test=false` there.
  - Offset co-located objective signs vertically so they don't overlap.

### -> RestStops / Cinematics
These labels are `no_depth_test`:
- `RestStop.gd:176` (map_icon, e.g. the "SAXBYS [OCCUPIED]" tag visible in apollo_mech.png)
- `MapIconBuilder.gd:82/95/128`

Apply the same arena-radius hide. `CutsceneDirector.gd:604-621` already culls these during cutscenes, and could do the same on boss_spawned.

STATUS (walkways/Map): investigated. Map owns no offending label, so no Map change is needed. The request is routed to Match (main culprit) and RestStops (secondary).
