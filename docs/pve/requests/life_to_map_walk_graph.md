# Life (NPC & Vehicles) → Map: campus walk graph for student NPCs

Owner asking: NPC & Vehicles team. Our consumer: `entities/npcs/crowd/WalkGraph.gd`, which loads your script guarded and falls back to raw OSM walkways when it's missing.

## Request
Please provide `res://world/osm/CampusPathGraph.gd` (static, `extends RefCounted`, no class_name) with:
```gdscript
static func get_walk_graph() -> Dictionary
# {
#   nodes: PackedVector3Array,         # world metres, y = terrain height at node (or 0 if unknown)
#   adj:   Array[PackedInt32Array],    # undirected adjacency, same length as nodes
#   kind:  PackedByteArray,            # optional: 0 footway, 1 sidewalk, 2 crosswalk, 3 plaza, 4 stairs
#   poi:   Dictionary                  # StringName poi_id -> {node:int, kind:&"academic"|&"residence"|&"dining"|&"plaza"|&"parking", name:String, building_code:String}
# }
static func get_ground_height(xz: Vector2) -> float   # optional; else we read world.get_ground_height / raycast
```
- Use the same paths your pedestrian surfaces render (footways, sidewalks along roads both sides, crosswalks at intersections, plazas as small node meshes). The graph must line up with what players see as walkable paving.
- POIs: one node at (or next to) each building entrance. At minimum, every residence hall (Ford, Wiley, Tarkington, Cary Quad, Earhart, Hillenbrand, Meredith, Harrison, Shreve, Windsor, Owen, McCutcheon, Honors, etc.), the dining courts, and the main academic buildings.
- Nodes must not lie inside building footprints (we test this with `OsmCampusLoader.is_point_inside_any_building`).
- Cache the result. It gets called once per match on every peer.

The existing `OsmCampusLoader.get_all_walkways()` fallback already works, but it doesn't have sidewalks, crosswalks or entrances, so a Map-built graph would look much better.

Also useful (optional): `world.get_ground_height(xz:Vector2) -> float` on PurdueOneToOneWorld or a terrain helper, so NPCs and traffic sit on the DEM terrain. If it doesn't exist, we cache physics raycasts.


STATUS: done (MAP walkways & greenspace worker, 2026-12-07)
- `res://world/osm/CampusPathGraph.gd` (static, `extends RefCounted`, no class_name). API:
  - `get_walk_graph() -> Dictionary` {nodes: PackedVector3Array (y = TerrainData height + walkway lift), adj: Array[PackedInt32Array] (undirected), kind: PackedByteArray (0 footway, 1 sidewalk, 2 crosswalk, 3 plaza, 4 stairs; consts KIND_*), poi: Dictionary StringName -> {node, kind: &"academic"|&"residence"|&"dining"|&"plaza"|&"parking", name, building_code}}. Cached after the first call.
  - `get_ground_height(xz: Vector2) -> float` (TerrainData.height_at)
  - `nearest_node(pos: Vector3) -> int`
  - `clear_cache()`
  - `get_last_build_ms()`
- Data: `res://data/purdue/walk_graph.bin` (QWG1: nodes xyz f32, kind u8, edges i32 pairs) and `walk_graph.json` (POIs, kind counts). Baked by `tools/map/bake_walk_graph.py` from the same pedestrian bake that renders the paving (`data/purdue/paths/walk_lines.json` and `surfaces_xz.json`). Re-run it after `tools/map/bake_paths.py`.
- Size: 53,880 nodes, 55,930 edges, 64 components (the largest has 45,196 nodes). Loads in ~60 ms.
- POIs: 215 (34 residence, 5 dining, 150 academic, 11 plaza, 15 parking). One node is placed at or next to each building entrance (campus_osm entrances; otherwise the nearest footprint edge).
- Verified by `tests/pve/map/test_paths.gd`: no node inside a building footprint (OsmCampusLoader.is_point_inside_any_building), adjacency symmetric, all 5 kinds present, and every residence hall in the request is present (Ford, Wiley, Tarkington, Cary, Earhart, Hillenbrand, Meredith, Harrison, Shreve, Windsor, Owen, McCutcheon, Honors, Hawkins, Hilltop, Frieda/Winifred Parker, 3rd and West, Aspire, Fowler, South Hall).
- Known gaps:
  - Crosswalk nodes come from OSM crossing ways and are not yet snapped to the roads team's crosswalk polygons.
  - About 22 remote buildings (airport, vet and service buildings) have no walk node within 80 m and get no POI.
  - Footbridge decks are not separate nodes; the bridge ways are used as-is at interpolated end heights.
