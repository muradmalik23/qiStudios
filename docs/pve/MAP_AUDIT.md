# Purdue open-world map: discontinuity audit

## Method
- I wrote a throwaway SceneTree script (`tests/audit_capture/capture_map.gd`, now deleted). It instantiated `res://world/PurdueOneToOneWorld.tscn`, called `ChunkStreamer3D.force_update_streaming(focus, true)` for each viewpoint, waited 18 frames, and saved a PNG.
- The capture ran in Godot 4.6.3 on Vulkan, non-headless, at 1600x900 with `--audio-driver Dummy`. To make shots readable it added an audit sun light and turned off fog and glow.
- 26 shots were saved in this folder. Each viewpoint had 10–19 chunks loaded and 0 pending.
- Data source is `world/osm/purdue_osm_1to1.json`: origin at the Bell Tower, +X east, -Z north. It holds 456 buildings, 483 roads, 2380 walkways and 907 plazas.

## Architecture (as built)
| Layer | Built by | Where |
|---|---|---|
| Ground, roads, walkways, plazas, curbs, markings | One whole-campus build at load | `PurdueOneToOneWorld.gd:741-747` calls `OsmGroundAndRoadsBuilder.build_campus_ground_and_roads()` |
| Ground render | 4x4 flat sector meshes; the default surface is a beige "concrete apron" | `OsmGroundAndRoadsBuilder.gd:24-28, 496-559, 515-533, 3063-3093` |
| Ground physics | A single BoxShape, 1500 x 1550 m, top at Y=0 | `OsmGroundAndRoadsBuilder.gd:14-22, 212-223` |
| Buildings and street props | Streamed per 160 m chunk; each building belongs to the chunk containing its center | `OsmCampusLoader.gd:5, 592, 853-857`; `ChunkStreamer3D.gd:709-743`; `OsmBuildingExtruder.gd:63-70` |
| Streaming radii | 260 m active, 360 m preload, 410 m evict; nothing replaces evicted buildings | `ChunkStreamer3D.gd:23-25` |

Because the ground is one global, perfectly flat build, there are **no chunk-seam height steps**. Shots 18 and 25 confirm no visible sector or chunk seam. The discontinuities come from four other sources:
- **streaming:** buildings vanish entirely past the evict radius;
- **map edge:** the map ends in a hard edge;
- **vector geometry:** roads and walkways are built as independent ribbons and decals stacked with tiny Y offsets;
- **data:** gaps in the OSM data.

## Screenshot catalog
| File | Findings |
|---|---|
| 01_aerial_overview_full_campus | Buildings exist only within about 400 m of the focus; the rest of the map is bare ground with roads. Most of campus and the town render as beige concrete. A hard rectangular map edge drops into void. |
| 02_aerial_bell_tower_core | The far half of the map has no buildings, and a flat skyline-silhouette card sits on the horizon. Every roof is the same slate-blue. |
| 03_ground_bell_tower | Limestone walkway border strips draw white lines straight across the plaza paving. A vehicle prop is parked on the plaza. Grass patches are flat cut-outs with no edging or curb. |
| 04_ground_engineering_mall | Walkway border strips intersect messily at joins. The paving pattern changes abruptly where walkway ribbons overlap plaza polygons. |
| 05_aerial_engineering_mall | The mall layout is decent. Rooftop HVAC units are identical copies and disappear past 260 m (`visibility_range_end`, extruder:240). The far field is empty. |
| 06_ground_memorial_mall | A flat lawn with no relief. Walkway texture seams and border strip lines are visible. |
| 07_aerial_memorial_mall | Same as 06: overlapping walkway ribbons and border-line clutter at junctions. |
| 08_ground_pmu_front | The PMU is a generic white limestone box with grid windows. It looks nothing like the real collegiate Gothic PMU. Neighbors are generic brick boxes. |
| 09_aerial_pmu | Generic slate roof footprint. No courtyard or towers. |
| 10_ground_state_grant_intersection | Road surfaces meet flat concrete, so there is no sidewalk or curb read. |
| 11_topdown_state_grant_intersection | **Road width bulges or notches** where consecutive ways join (N and S legs, from end caps or perpendicular end vertices). The junction pad is a different, darker asphalt tone than the legs. Repeated crosswalks appear mid-block. A road stub (dark rectangle, top right) ends abruptly into a building. |
| 12_ground_mitch_daniels_univ_st | Mitch Daniels Blvd is present (the renamed W State St). Flat, with stepwise road edges. |
| 13_topdown_mitch_daniels_univ_st | **Stair-step width changes** along Mitch Daniels Blvd (at about x=380 and x=830 px), where ways of different width butt together with no taper. A notch appears at the T-junction with University St. The south side street meets the boulevard through a concrete gap, so the T-junction was not detected and no pad was made. A diagonal taper sits at the east end. |
| 14_ground_northwestern_stadium | Multi-way junction viewed at ground level. Overlapping asphalt tones. |
| 15_topdown_northwestern_stadium | **Worst intersection.** Several ribbons overlap with differing tones. Lane dashes and a 20 m crosswalk run diagonally through the shared junction area. A parallel carriageway leaves a concrete sliver between ribbons. Islands are flat concrete triangles. A parking aisle overlaps the road edge (bottom left). |
| 16_ground_northwestern_grant | Same class of junction issues. Curbs run straight across the crossing. |
| 17_ground_streaming_cutoff_mitch_daniels_west | Reads well up close, with a curb, bus shelter and lamps. Down the street, buildings stop and the road runs into the empty horizon. |
| 18_aerial_ground_sector_seam_x-280_z-85 | No sector seam. The whole West Lafayette residential grid is concrete apron with no lawns, yards or curbs. Service-road ribbons end abruptly mid-lot (bottom left). Houses render as institutional brick boxes. |
| 19_aerial_map_edge_east | **Roads end abruptly** where the OSM bounding box clips them, as dead stubs on concrete. Past the data, the concrete apron continues to a hard edge, then a fog or void band, then floating skyline cards. |
| 20_aerial_map_edge_south | Same as 19: clipped road stubs, hard apron edge, void. |
| 21_aerial_walkway_joins_walc | Walkway border strips form a criss-cross grid of white lines over the paving. Identical HVAC clusters on every roof. Skyline cards are visible. |
| 22_aerial_parking_grant_garage | The garage is a solid flat-roofed box with no parking decks. It sits at the map edge with bare concrete and void beyond. |
| 23_ground_dsai_hall | DSAI Hall is present (recent building, so the data is current), but it uses the generic facade kit. |
| 24_topdown_engineering_mall_walks | The radial walkway layout is good. Darker inner-ring patches show two overlapping ground polygons (park-mall and grass) with mismatched tone. |
| 25_aerial_chunk_boundary_x160_z160 | No seam at the chunk boundary. A service road crosses the lawn and dead-ends inside a walkway. A walkway has an abrupt width change. |
| 26_night_ground_state_street_pmu | At night the lamps read fine. The flat concrete base and abrupt road ends are still visible. |

## Defect catalog and root causes
1. **Buildings vanish beyond about 410 m, and HVAC units pop at 260 m.** There is no far LOD or impostor layer. Chunks are evicted whole (`ChunkStreamer3D.gd:23-25, 709-743`), and the HVAC multimesh has `visibility_range_end=260` (`OsmBuildingExtruder.gd:240`).
2. **Default ground is concrete; the map ends in void.**
   - The base surface is a "concrete apron" everywhere OSM has no grass polygon (`OsmGroundAndRoadsBuilder.gd:515-533, 3063-3093`).
   - The apron is a fixed 1500x1550 m rectangle (`:14-22, 212-223`) with no terrain skirt.
   - Roads clipped by the OSM bbox end as stubs.
3. **Road intersections are broken: bulges, notches, missing pads, overlapping ribbons.**
   - Junction detection uses only vertices that fall in the same 2 m quantized cell (`roundi(x*0.5)`, `:1059-1071, 1104-1150`). It misses vertices that straddle a cell boundary and T-junctions without a shared vertex.
   - Pads are 10-gon circles with radius `max_half_w` (`:1265-1294`). They don't fill corner wedges or width flares.
   - Every way end gets a round 8-gon end cap (`:1312-1338`), which makes blobs at splits.
   - End vertices use a perpendicular instead of a miter, and miters are clamped to 0.5–2.0 (`_compute_polyline_miters`, `:3310-3337`). Ribbons notch at way joins and pinch at bends.
   - Consecutive ways of different width butt together with no taper, which gives the stair-steps in 13.
4. **Walkway overlap and border-strip clutter.**
   - Each walkway segment is an independent ribbon quad, with no polygon union and no junction mesh (`:861-981`).
   - Prominent walks get 0.2 m limestone border strips on both sides (`:934-979`), so white lines cut across every crossing and through plazas.
5. **Curbs and markings are discontinuous.**
   - Curbs are built per segment from that segment's normal, with no miter (`:1379-1476`, `_emit_beveled_curb_span` at `:1479`). They leave gaps and overlaps at bends.
   - Curbs are suppressed only inside other roads, so they run across walkway crossings and driveways.
   - Dash phase resets for every OSM way (`cum_d=0`, `:1576-1794`).
   - Supplemental crosswalks are added only for the first 2 roads at a junction (`mini(r_ids.size(),2)`, `:1768`).
   - Lane markings are not clipped against junction polygons, which is why dashes cross the intersection in 15.
6. **Ground layering uses micro Y offsets, which risks z-fighting and tone mismatch.**
   - Class levels: apron 0, grass 0.008, park 0.0092, plaza 0.016, walk 0.024, junction cap 0.0319, road 0.032, markings 0.038 (`:31-48`).
   - Same-class tie-breaks are tiny: plazas `idx%29*0.00003` (`:717`), walks `%17*0.00002` (`:889`), roads `rank*0.00007+r_idx%19*0.000003` (`:1307`). These offsets fall below depth precision at distance.
   - Overlapping polygons with different materials show as tone patches (11, 15, 24).
7. **The terrain is perfectly flat.** The data has no elevation, so Slayter Hill and the slope toward the Wabash are missing. Buildings sit at `_FOUNDATION_Y=-0.30` (`OsmBuildingExtruder.gd:36`). No building floats or sinks today, but nothing is snapped to the ground, so adding terrain would break that.
8. **Buildings don't match the real campus.** All buildings use the same facade kit and slate roof. Landmarks (PMU, garages, Hovde, residential houses) are generic boxes. The footprints are accurate, and current buildings such as DSAI Hall and Mitch Daniels Blvd are present.

## The 6 worst defects (ranked)
1. **Roads have bulges, notches, stair-step widths, missing T-junctions and overlapping ribbons** (11, 13, 15). Root cause: the per-way ribbon approach with quantized-vertex junction detection, circular pads and caps, perpendicular end vertices, and no width tapers (`OsmGroundAndRoadsBuilder.gd:1059-1150, 1265-1338, 3310-3337`).
2. **Buildings vanish beyond 410 m and HVAC units pop at 260 m** (01, 02, 05, 17). Root cause: chunk eviction with no far LOD (`ChunkStreamer3D.gd:23-25`, `OsmBuildingExtruder.gd:240`).
3. **Concrete everywhere, a hard map edge and void, and clipped road stubs** (01, 18, 19, 20, 22). Root cause: the concrete apron default plus a fixed apron rectangle, with no skirt or terrain (`:14-22, 212-223, 515-533, 3063-3093`).
4. **Walkways overlap and border strips draw white lines across joins and plazas** (03, 04, 07, 21). Root cause: per-segment ribbons that are never unioned, with border strips on every segment (`:861-981`).
5. **Curbs, dashes and crosswalks are discontinuous, and markings bleed through junctions** (11, 15, 16). Root cause: per-segment unmitered curbs, dash phase reset per way, a cap of 2 crosswalks per junction, and no marking clip (`:1379-1479, 1576-1794, 1768`).
6. **The ground is flat, stacked Y-offset decals, and buildings are generic** (06, 08, 24). Root cause: no DEM, micro-offset layering (`:31-48, 717, 889, 1307`), and one shared facade and roof kit.

## Recommended rebuild
1. **One continuous ground.**
   - Build a heightmap terrain from Indiana or USGS 3DEP LiDAR DEM (about 1 m) and cover a larger area than the campus.
   - Use a terrain skirt or distant low-res terrain plus a horizon backdrop instead of a void edge.
   - Make grass or soil the default surface, and draw paved areas only where data says so.
   - Paint or cut vector features into the terrain material (splat or virtual texture, or decals projected onto the terrain) instead of stacking Y-offset slabs.
2. **Roads as a graph.**
   - Snap nodes within a tolerance, split segments at T-junctions and crossings, and merge collinear ways into edge chains.
   - At each node, build an intersection polygon from the offset road edges (corner radii, width flares).
   - Generate one continuous ribbon per chain with proper miters and width tapers.
   - Run curbs as offset polylines with breaks at crossings and driveways.
   - Keep dash phase continuous along each chain, clip markings to the area outside intersections, and add crosswalks on every leg.
   - Fade road stubs at the bbox edge into terrain, or extend the data.
3. **Walkways and plazas unioned.**
   - Merge all pedestrian polygons (`Geometry2D.merge_polygons` or Clipper) before triangulating, so there are no overlaps.
   - Put borders and edging only on the outer boundary of the union.
   - Subtract roads and buildings from the union.
4. **Buildings.**
   - Snap each building to the terrain at the minimum height under its footprint, with a plinth or skirt down to the max.
   - Add a merged low-poly whole-campus far-LOD mesh, always loaded, and cross-fade with streamed chunks.
   - Raise or remove `visibility_range_end` on the HVAC units, or add a fade.
5. **Accuracy.** Hand-author landmark meshes (PMU, Bell Tower, Hovde, Elliott, Ross-Ade, garages with open decks). Assign facade and roof materials per building from OSM `building:material`/`roof:shape` tags or a manual table. Give residential blocks yards and houses.
