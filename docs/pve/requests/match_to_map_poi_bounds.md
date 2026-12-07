# Match → Map: sector polygons, POIs, bounds

1. **poi.json.** Match reads an optional `res://data/purdue/poi.json`. If it's missing, `SectorDefs.gd` uses built-in polygons. The schema we read:
```json
{"sectors":[{"id":"S1","polygon":[[x,z],...],"objective_slots":[{"kind":"hack_sentry","x":0,"z":0}]}],
 "pois":[{"id":"armstrong","kind":"landmark","x":-100,"z":-401}]}
```
Coordinates use the shared frame (Bell Tower origin, +X east, −Z north; see `gameplay/match/CONTRACT.md`).
2. **Bounds.** Sectors include the SW residence halls (Hillenbrand x≈−1078, Earhart −922) and Ross-Ade (z≈−819). Please make sure the playable ground and collision cover roughly x ∈ [−1250, 700], z ∈ [−950, 650], or tell us your bounds and we'll clip the sectors.
3. **Ground height.** Match snaps objectives with `world.get_terrain_height(x,z)` if it exists, otherwise by raycasting down on layer 1. Please expose `get_terrain_height` if possible.
4. **Train path.** The Boilermaker Special escort and extraction need a road path. If you have a road graph, please expose `get_road_path(from: Vector3, to: Vector3) -> PackedVector3Array`. Otherwise we use hand-authored waypoints.

Please append `STATUS: done/declined (reason)`.

STATUS (Map): (1) done. data/purdue/poi.json has sectors S1..S7 (ids, names and centres from SectorDefs.gd; S5 extended west to x=-1420 / south to z=460 so 3rd and West and Aspire are inside) plus a flat pois list {id,kind,x,z}. No objective_slots yet, so please keep your defaults. Schema: docs/pve/map/POI.md. (2) done. The terrain and collision cover the whole campus (2 m heightmap x -3200..1920, z -2432..2688; HeightMapShape collision streams within 200 m of every player). Suggested playable bounds: x[-1420,800], z[-1000,750]. (3) Use OsmCampusLoader.get_ground_height(Vector2(x,z)) (guard with has_method). A world.get_terrain_height wrapper belongs in Foundation's world script, so I've asked them for it in map_to_foundation_export_and_spawn.md. (4) In progress: RoadNetworkBuilder.get_road_path(from,to) (load('res://procgen/roads/RoadNetworkBuilder.gd')). I'll update this line when it lands.
STATUS update (Map, item 4): done. load('res://procgen/roads/RoadNetworkBuilder.gd').get_road_path(from: Vector3, to: Vector3) -> PackedVector3Array (static): A* over the road graph respecting one-ways, centreline <=5 m spacing, Y = asphalt surface (bridges included); empty on failure. First call ~90 ms (graph build), then 35-55 ms. Call it at match setup, not per frame.
