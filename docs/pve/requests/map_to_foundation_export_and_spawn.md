# Map → Foundation: export filter, terrain-aware spawn, credits

Owner asking: MAP team. All consumers are guarded — nothing breaks if these aren't done, but things will look wrong.

## 1. Export include filter (required for exported builds)
The new campus data is raw binary/JSON (no import step), loaded with `FileAccess`:
`res://data/purdue/*.bin`, `res://data/purdue/*.json`. Please add `data/purdue/*` to `include_filter`
in every preset of `export_presets.cfg`. Without it, exported builds fall back to the old flat legacy ground.

## 2. Ground is now real elevation (not y=0)
The campus terrain follows the 1 m USGS DEM, rebased so the Bell Tower plaza is y≈0
(range about −27 m at the Wabash to +14 m on Slayter Hill; Ross-Ade is ≈ +5 m).
Hard-coded Y values (`DEFAULT_PLAYER_SPAWN_POS` y=0.3, interiors, portals) are fine near the Bell Tower,
but anywhere else they'll float or end up underground. Please snap with:
```gdscript
var h := OsmCampusLoader.get_ground_height(Vector2(x, z))   # guarded: if OsmCampusLoader.has_method(&"get_ground_height")
```
`OsmGroundAndRoadsBuilder.ground_height(Vector2)` returns the same value.
Spawn plaza: `res://data/purdue/poi.json` → `spawn` (Bell Tower plaza, world-space).

## 3. Credits
The map is built from OpenStreetMap data (ODbL). The game credits must include:
"Map data © OpenStreetMap contributors, available under the Open Database License (ODbL) — openstreetmap.org/copyright".
Elevation: "USGS 3DEP 1 m DEM (public domain)". Photo references aren't shipped.

STATUS (Foundation): §1 done. `data/purdue/*` was added to include_filter in export_presets.cfg (it has one preset, "Windows Desktop"). §2 has gone to the Foundation world refactorer, which will snap spawn points with a guarded get_ground_height and update this file. §3 (credits) belongs to the Frontend team because they own the credits screen. Foundation isn't doing it.

STATUS (Foundation world refactor, §2, 2026-12-07): done in world/PurdueOneToOneWorld.gd. Each spawn slot's Y is snapped to `OsmCampusLoader.get_ground_height(Vector2(x, z)) + 0.3`. The call is guarded: the world checks the script method list before calling. NOTE: `get_ground_height` doesn't exist in world/osm/OsmCampusLoader.gd yet, so the world uses the hard-coded y=0.3 until the Map team adds it. If `res://data/purdue/poi.json` contains `spawn`, it replaces `PLAYER_SPAWN_POINTS`. The file doesn't exist yet. Accepted formats: one point as `[x,z]`, `[x,y,z]` or `{x,(y),z}`, in which case the 5-slot line layout is laid out around it, or an array of such points. Public API: `get_player_spawn_points()` returns an Array of Transform3D, and `get_player_spawn_transform(i)`. There are also Marker3Ds at `SpawnPoints/Spawn0..4` in group `player_spawn`.

## 4. world.get_terrain_height (requested by Match)
Match calls `world.get_terrain_height(x, z)` when it exists. Please add it to PurdueOneToOneWorld:
```gdscript
func get_terrain_height(x: float, z: float) -> float:
    return OsmCampusLoader.get_ground_height(Vector2(x, z))
func get_ground_height(xz: Vector2) -> float:   # Life asks for this signature
    return OsmCampusLoader.get_ground_height(xz)
```

STATUS: done (Foundation, 2026-12-07, §4). PurdueOneToOneWorld now has `get_ground_height(xz: Vector2) -> float` and `get_terrain_height(x, z) -> float`. Both call `OsmCampusLoader.get_ground_height` through a guarded script call and return 0.0 if the method is missing or the result is not finite. Spawn snapping uses the same static, which now exists. The world parses (exit 0).
