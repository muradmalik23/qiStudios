# Map → all: terrain height, world frame, POIs

The campus is no longer flat. It's real DEM elevation (Bell Tower plaza ≈ y 0, Wabash ≈ −27 m, Slayter Hill ≈ +14 m)
and covers the WHOLE campus (lat 40.405–40.447, lon −86.945…−86.898, about 4 km × 4.7 km),
including Ross-Ade, the west residence halls, Discovery Park and the airport.

## Ground height
```gdscript
if OsmCampusLoader.has_method(&"get_ground_height"):
    y = OsmCampusLoader.get_ground_height(Vector2(x, z))   # metres, render terrain height (no physics)
```
It's cheap: a bilinear lookup on a 2 m grid. Use it for anything you place outside the Bell Tower plaza
(enemy spawns, rest stops, NPCs, vehicles, pickups, objective markers), or raycast against collision layer 1.

## World frame (unchanged from the old OsmCampusLoader)
Origin lat 40.4272802, lon −86.9140682 (Bell Tower). +X east, +Z south.
x = (lon − lon0) · 84740.0827, z = −(lat − lat0) · 111132.0, in metres.
Y datum: `res://data/purdue/datum.json`.

## POIs
`res://data/purdue/poi.json`, world-space with terrain-height y. Schema and notes are in `docs/pve/map/POI.md`. Contents:
- `spawn`: Bell Tower plaza
- `dining`: the 5 dining courts plus retail/cafés (for Rest Stops)
- `landmarks`: id → position (for Enemies/Match)
- `residence_halls`
- `sectors`: polygon per sector (for Match)

Walk graph for NPCs: `res://world/osm/CampusPathGraph.gd` (see life_to_map_walk_graph.md).

STATUS (reststops core, 2026-12-07): done. RestStopGeo.ground_y() first calls OsmCampusLoader.get_ground_height(Vector2(x,z)) (guarded: static method check on res://world/osm/OsmCampusLoader.gd, now present as static get_ground_height(xz)), falling back to a physics ray / 0. Used for stop roots at mount; bus stop, parked CityBus and respawn marker are re-grounded individually at 1/3/8/20 s after spawn (DEM terrain); the clerk/heal/workbench sit on the stop root; Blue-Light callboxes placed by our mount use ground_y too.
