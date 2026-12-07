The map audit is finished: 26 Vulkan screenshots plus a full report. There are no chunk-seam height steps or floating/sunken buildings. The ground is one flat build at Y=0 and buildings sit on it, and shots 18 and 25 show no visible seam. The real breaks come from road and walkway geometry, buildings vanishing with distance, and the map edge.

Report: C:\Users\Murad\.t3\userdata\providers\antigravity\ac0a3dfd6dddb20962cecff6ee5fe65e19d3923be20e52c5ab52ff877f7e4c32\antigravity-acp\brain\050d644c-2636-4b1a-9ec9-dfd72e2bd955\scratch\map_audit\map_audit.md
Screenshots (01–26 PNG) are in the same folder. I looked at most of them; the report has findings per screenshot, a defect catalog with file:line references, and a rebuild plan.

How it's built: the ground, roads, walkways, curbs and markings are built once for the whole campus (PurdueOneToOneWorld.gd:741-747 → OsmGroundAndRoadsBuilder). Only buildings and street props stream in 160 m chunks (ChunkStreamer3D.gd:709-743).

6 worst defects and root causes (OGRB = OsmGroundAndRoadsBuilder.gd):
1. **Broken road intersections** (shots 11, 13, 15): width bulges and notches where ways join, stair-step width changes along Mitch Daniels Blvd, T-junctions with no fill, and overlapping ribbons in mismatched asphalt tones at Northwestern/Stadium. Causes:
   - Each OSM way is its own ribbon.
   - Junctions are found only when vertices land in the same 2 m cell (OGRB:1059-1071, 1104-1150), which misses T-junctions.
   - Junction pads are circles (OGRB:1265-1294) and every way end gets a round cap (OGRB:1312-1338).
   - Way ends use a perpendicular instead of a miter, and miters are clamped (OGRB:3310-3337).
   - Ways of different widths join with no taper.
2. **Buildings vanish beyond about 410 m** (01, 02, 05, 17). Chunks are evicted whole at radii of 260/360/410 m (ChunkStreamer3D.gd:23-25) and there is no far-LOD or impostor layer. Rooftop HVAC units also pop out at 260 m (OsmBuildingExtruder.gd:240).
3. **Concrete everywhere, then a hard edge into void** (01, 18, 19, 20, 22). The default surface is a beige "concrete apron" wherever OSM has no grass (OGRB:515-533, 3063-3093). It is a fixed 1500×1550 m slab (OGRB:14-22, 212-223) with no terrain skirt. Roads clipped at the data boundary end as stubs. Floating skyline cards sit at the horizon.
4. **Walkways overlap and white border lines cut across joins and plazas** (03, 04, 07, 21). Each walkway segment is a separate ribbon, never merged (OGRB:861-981), and the 0.2 m limestone border strips are added per segment (OGRB:934-979).
5. **Curbs, dashes and crosswalks break up** (11, 15, 16).
   - Curbs are built per segment with no miter (OGRB:1379-1479) and run straight across crossings.
   - Dash spacing restarts at every way (OGRB:1576-1794).
   - Only 2 crosswalks are added per junction (OGRB:1768).
   - Lane markings aren't clipped at junctions, so dashes run through intersections.
6. **Flat ground, layers stacked by tiny Y offsets, generic buildings** (06, 08, 24).
   - There is no elevation data, so Slayter Hill and the slope toward the Wabash are missing.
   - Surface layers are separated by micro Y offsets (OGRB:31-48, 717, 889, 1307), which risks z-fighting and causes tone patches where same-height polygons overlap.
   - Every building uses one facade kit and slate roof. The PMU and garages are generic boxes. Footprints are accurate, though, and recent data like DSAI Hall and Mitch Daniels Blvd is present.

Recommended rebuild:
- **Terrain:** one continuous heightmap from a LiDAR elevation model (USGS 3DEP), with grass as the default surface, road and path features painted or projected onto it, and a skirt and distant terrain instead of a void edge.
- **Roads:** build them as a graph. Snap nodes and split segments at T-junctions, then make proper intersection polygons from the offset road edges. Generate one continuous ribbon per chain of ways with tapers. Curbs follow the offset edges with breaks at crossings, dash spacing stays continuous, markings are clipped at junctions, and every leg gets a crosswalk.
- **Walkways:** merge all walkway and plaza polygons into one (Geometry2D.merge_polygons or Clipper) before triangulating, and put borders only on the outer edge.
- **Buildings:** snap them to the terrain, add an always-loaded merged low-poly campus mesh for distance, and hand-author the landmarks.

Cleanup: tests/audit_capture/ (the capture script) is deleted and git status is clean. No commits and no game-code changes.
