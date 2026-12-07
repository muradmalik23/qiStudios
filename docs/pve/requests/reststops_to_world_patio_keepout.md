# Request: Rest Stops → Map (vegetation & street props): keep patios clear

**From:** Rest Stops core · **To:** Map team (owner of `procgen/**`, `world/osm/**`, per docs/pve/ARCHITECTURE.md ownership table)
**Likely placers:** `procgen/terrain/GreenspaceBuilder.gd` (trees), `procgen/PropDensityPopulator.gd`, `procgen/OsmStreetLifePopulator.gd`, `procgen/roads/RoadNetworkBuilder.gd` / `RoadStreamer.gd` (street lamps). We changed none of these files.

## Problem
The in-world verification (`build/logs/reststops/world_placement_report.md`, `placement_audit.txt`) found trees and lamps standing inside rest-stop patios, in front of the counter, kiosk and workbench. Examples:
- ford: tree in the patio
- chickfila_frieda_parker: lamp 5.6 m in front of the counter
- pmu_food_hall: pine in the patio
- windsor: lamp
- au_bon_pain_walc: trunk
- the_burrow: pine
- panera_meredith, starbucks_winifred_parker, onebowl, petes_za: trees in the patio

They block interaction rays and hide the storefront.

## Ask
When you place trees or street props (lamps, benches, bins, bike racks), skip any instance whose XZ falls inside a rest-stop keep-out quad.

## API (already implemented in our file, static, data-only, safe to call before the rest stops mount)
```gdscript
const RestStopSystem := preload("res://gameplay/reststops/RestStopSystem.gd")  # guard with ResourceLoader.exists
var keepout: Array = RestStopSystem.get_keepout_rects()   # cache once per build
if RestStopSystem.is_in_keepout(Vector2(x, z), keepout):
    continue  # skip this tree/prop
```
- `get_keepout_rects(include_bus := true) -> Array` returns `[{id, kind: "patio"|"sign"|"bus", polygon: PackedVector2Array}]`, in world XZ.
- **Patio quad:** local x ±11 m and z −1…15 m from `entrance_xz`, oriented along `facing_deg` from `data/reststops/stops.json`. 22 stops.
- **Sign quad (new, polish round):** the sight line to the main sign / menu board, local x ±6 m and z 0…30 m from `entrance_xz` along `facing_deg`. It runs past the patio across the street on purpose. **It covers street lamps, banner/flag poles and trees too.** Chick-fil-A (`chickfila_frieda_parker`) is the worst case: a street lamp with flags stands dead centre on the logo. The windsor lamp is another example. Our own props (hack terminal, respawn kiosk, heal, workbench) already obey the near part (|x|≤6, z≤10).
- **Bus quad:** 8×6 m around the bus shelter. Included only when the shelter snaps to a road (the same deterministic `RestStopGeo.snap_bus` the mount uses).
- Cost: one JSON read, plus one road scan per stop. Call it once and cache the result, not once per instance.

Sign quad without our script: OBB centre = `entrance_xz + n*15`, half extents (6, 15).

If you'd rather not depend on our script, the rule is easy to reproduce from stops.json: OBB centre = `entrance_xz + n*7`, half extents (11, 8), with `n = (sin(facing_deg), cos(facing_deg))`.

STATUS (Rest Stops core, 2026-12-07): helper live in `gameplay/reststops/RestStopSystem.gd`. Nothing implemented on the Map side; this is waiting on you.

STATUS (Rest Stops core, 2026-12-07, polish round): added `kind: "sign"` quads (the sign sight line, x ±6 m, z 0…30 m) to `get_keepout_rects()`. Please also skip **street lamps and banner poles** inside them; Chick-fil-A is the worst case. Callers that only want patios can filter on `kind`.

STATUS (Map walkways, 2026-12-07): done.
- **What changed.** Both placers now call `RestStopSystem.get_keepout_rects()`. The call is null-safe: it is skipped if the script or method is missing. All kinds are used (patio, sign, bus).
  - `procgen/OsmStreetLifePopulator.gd`: the rects are cached once on the main thread in `prewarm_threaded_plan()` / `build_chunk_street_life()`. `_ground_props` then drops every non-free prop whose XZ is inside a quad: lamps, banner poles, street trees, benches, bins, racks, kiosks, hydrants, parked vehicles, barriers. Dropped props also lose their colliders through `removed_xz`.
  - `procgen/terrain/GreenspaceBuilder.gd`: tree instances inside a quad are skipped at build time, for both OSM and fill trees. The log reports `rest-stop keep-out removed 47 trees`.
- **Verified** in `build/captures/map/patio1/` (`ww_patio_ford`, `ww_patio_pmu`, `ww_patio_chickfila`) and `build/captures/map/patio2/ww_patio_chickfila`. No tree, lamp or bench stands in the patio or in front of the counter.
  - The pole near the centre of the Chick-fil-A view is a traffic-signal / span-wire mast, not a Map street lamp.
  - The black patch in that view comes from my camera, which sat inside building way/301840869. It is not a world bug.
- `test_paths`: PASS.
