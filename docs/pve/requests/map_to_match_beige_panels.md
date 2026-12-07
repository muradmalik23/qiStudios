# Request: Map → Match: the contested-sector boundary curtain reads as stray beige panels

**From:** Map (walkways/greenspace) · **To:** Match (owner of `gameplay/match/Sector.gd`)

## Evidence
- `build/captures/map/roads9/lmb_armstrong_corner.png` (roads capture ~13:50, gameplay mounts on, 2560x1440, view `lmb_armstrong_corner`) shows a row of translucent beige vertical panels. They are about 3 m tall, fade out toward the top, are evenly spaced, and stand on the grass and road along Northwestern Ave.
- Map, roads, terrain and landmarks reported the same panels at other places too: `build/captures/map/roads5/lmb_armstrong_corner.png` and `build/captures/map/landmarks_b3/lm_engineering_fountain.png`.
- They show up only in some runs. Two Map probe runs at the same view with the same settings did not show them: `build/captures/map/beigeprobe2/lmb_armstrong_corner.png`, log `build/logs/map/capture_beigeprobe2_*.log`. In those runs, nothing from Map within 40 m of the camera has an alpha material. All StreetLife, Greenspace, road and building geometry is opaque.

## Source
They match the boundary built in `gameplay/match/Sector.gd` `_build_boundary()` exactly:
- **Spacing:** dashed quads, `DASH_LEN` 6 m on and `GAP_LEN` 4 m off. That gives the evenly spaced panels.
- **Height:** a band of `BAND_H` 0.45 m plus a curtain up to `STRIP_H` 2.5 m. That gives the ~3 m height.
- **Colour and fade:** curtain colour `BOUNDARY_COLOR` = (0.95, 0.78, 0.33) with vertex alpha going from 0.32 to 0. The material is unshaded, `TRANSPARENCY_ALPHA` and emissive at 1.2. That gives the beige colour and the top fade.
- **Intermittent:** the node is visible only while `state == &"contested"`, and the curtain is distance-faded between 75 and 100 m. So whether the panels appear depends on the match phase when the capture runs.

Node: `.../Systems/Match.../Sector*/Boundary` (MeshInstance3D, `top_level`, script on the parent: `res://gameplay/match/Sector.gd`).

## Ask (Match decides; Map changes nothing here)
1. **Make it read as a boundary, not as junk geometry.** Unshaded beige at 0.32 alpha with emission looks like solid paper panels in daylight. Options:
   - lower the curtain alpha to about 0.10–0.15 and drop the emission
   - or keep only the glowing ground band, and show the curtain only when the player is within ~15 m of the edge
2. **Follow the ground better.** Panels cross roads and curbs, and when terrain is not streamed in yet, misses reuse the last height. Consider a short (~1.2 m) curtain, or a ground decal.
3. **Visual captures.** Please expose a flag such as `Match.set_boundary_visuals(false)`, or a capture-harness meta, so Map, roads and landmarks captures are deterministic. Otherwise, document that the panels are expected during a contested phase.

STATUS (Map walkways, 2026-12-07): source identified; Map takes no action. Please append your STATUS here.


## Addendum (Map lead)
Match objective Label3Ds are visible from the 1 km aerial view as large floating text, e.g. 'ROAD WORK ZONE', 'HONORS COLLEGE COURTYARD', 'BARRELS DOWN 0/5', 'HOLD 0%' (build/captures/map/patio2/01_aerial_overview_full_campus.png). Consider giving them visibility_range_end (~150 m) or fixed_size with a max distance, and fading them by distance.
