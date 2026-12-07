# POI.md — `data/purdue/poi.json` (Map team → Rest Stops / Enemies / Match / Life)

Baked by `python tools/map/bake_poi.py` from `data/purdue/campus_osm.json` (run `tools/map/bake_osm.py`
first) and `.tools/purdue_ref/dining_rest_stops.json`. Test: `tests/pve/map/test_poi.gd`.
Re-bake whenever campus_osm.json or the terrain changes (takes < 1 s).

## World frame (same as every other system)

| Axis | Formula | Notes |
|---|---|---|
| x | `(lon + 86.9140682) * 84740.0827` | +X = east |
| z | `-(lat - 40.4272802) * 111132.0` | +Z = south, −Z = north |
| y | `elevation_NAVD88 − 189.8946` | Bell Tower plaza ground ≈ 0 |

Origin = Purdue Bell Tower. Units are metres. Godot forward is −Z, so `yaw_deg = 0` faces north.
All `y` values in poi.json come from the same 2 m heightfield as
`TerrainData.height_at()`, so they match the runtime ground. The campus is **not flat**. It spans
roughly −7 m (Hawkins, the river slope) to +24 m (Hilltop, Slayter Hill). **Never assume y = 0.** For any
other point, sample it at runtime:

```gdscript
const OsmCampusLoader := preload("res://world/osm/OsmCampusLoader.gd")
var y: float = OsmCampusLoader.get_ground_height(Vector2(x, z))   # terrain Y (0.0 if terrain missing)
var by: float = OsmCampusLoader.get_building_base_y("PMU")        # a building's floor level (short_code or OSM id)
```

## Schema (top-level keys)

```jsonc
{
  "version": 1, "generator": "tools/map/bake_poi.py", "attribution": "...",
  "transform": {origin_lat, origin_lon, m_per_deg_lon, m_per_deg_lat, datum_navd88_m, x, z, y (formula strings), y_source},
  "bounds_m": {min_x, max_x, min_z, max_z},          // union of the sector polygons
  "spawn":       {"pos": [x,y,z], "yaw_deg": 0, "name": "Bell Tower plaza"},   // (0, 0, 10), on the ground, not inside a building
  "spawn_plaza": {"pos": [x,y,z], "yaw": 0, "yaw_deg": 0},                      // alias
  "sectors": [{
     "id": "S1".."S7", "name", "polygon": [[x,z],...], "polygon_xz": (same),
     "center": [x,y,z], "radius", "area_m2", "building_count",
     "residence_groups": [...], "dining_ids": [...], "landmark_ids": [...]
  }],
  "landmarks": [{"id","name","kind","pos":[x,y,z],"footprint_center":[x,y,z],"height","base_y"?,
                 "building_id"?,"building_name"?,"entrance"?,"approach"?,"entrance_facing"?,"sector"}],
  "dining": [{"id","name","type":"court|retail|offcampus","source_type","operator","building",
              "building_id"?,"building_osm_name"?,"pos":[x,y,z],"door_pos":[x,y,z],"door_source",
              "entrance"?,"stations":[...],"rest_stop_id"?,"zone"?,"sector"}],
  "residence_halls": [{"id","name","group","kind","building_id","center":[x,y,z],"pos"(alias),
                       "entrance":[x,y,z],"entrance_source","levels","height_m","style","area_m2","sector"}],
  "residence_groups": [{"group","count","center":[x,y,z],"hall_ids":[...],"sectors":[...]}],
  "pois": [{"id","kind","x","y","z","name"?}]   // flat list. Match reads {id,kind,x,z}
}
```

* `pos` of a dining outlet is the HFS/OSM coordinate, with y set to the floor of its building
  (`base_y`). It is usually **inside** the building. `door_pos` is the walk-up point **outside** on the
  ground: the nearest OSM entrance node pushed 1.5 m out, or the footprint edge nearest a path.
  PMU outlets all use the builder's west main door, `approach` (196.37, −1.24, 239.4), and the entrance
  (199.2, −1.09, 239.4) facing −X.
* `rest_stop_id` links to the ids already used in `gameplay/match/SectorDefs.gd` `REST_STOP_POINTS`:
  ford, wiley, earhart, hillenbrand, windsor, petes_za, onebowl, chickfila, on_the_go,
  starbucks_pmu, starbucks_walc. The `starbucks_walc` point is physically the MSEE Starbucks.
* Dining counts: 5 dining courts (Earhart, Ford, Hillenbrand, Wiley, Windsor), 34 campus retail
  outlets (HFS On-the-GO!, PMU food court, Panera/Qdoba at Meredith South, etc.) and 73 off-campus
  outlets (State St / Levee / Chauncey / Northwestern Ave).
* `residence_halls` has one entry per hall **building** (68 buildings in 21 groups, including all 34
  Hilltop Apartments buildings). Use `residence_groups` for one marker per hall. Full coverage
  proof: `docs/pve/map/DORM_AUDIT.md`.
* Landmarks: Bell Tower, Engineering Fountain, Loeb Fountain, John Purdue statue, De Bedout plaza,
  Unfinished P, Purdue Mall, Memorial Mall, Hovde, PMU, Ross-Ade, Mackey, Lambert, Football
  Performance Complex, Elliott, Armstrong Hall (entrance (−30.6, 2.15, −430.2), north doors) and
  the Armstrong statue, Lawson, Wetherill, Stewart, Krannert, Hicks, WALC, University Hall, CoRec,
  DLR, Wade Utility Plant and the airport terminal.

## Sectors (GDD §5, ids S1..S7)

The ids, names and centres are the same as Match's `gameplay/match/SectorDefs.gd`. Those polygons
tile the campus without overlap and follow real streets. Match applies `sectors[].polygon` from
this file as an override. Map made one change so that **every** residence hall falls in a sector:
**S5 now runs west to x = −1420 (3rd and West) and south to z = 460 (Aspire at Discovery Park)**.

| id | name | residence groups inside |
|---|---|---|
| S1 | Engineering Mall | – |
| S2 | Academic Core (hub) | Cooperatives (part) |
| S3 | The Union & State St | Hawkins Hall, Cooperatives (part) |
| S4 | North Res Halls | Cary Quad, Tarkington, Wiley, Owen, Frieda/Winifred Parker (Frieda) |
| S5 | Southwest Res Halls | Earhart, Hillenbrand, Meredith (+South), Shreve, Harrison, McCutcheon, First Street Towers, South Hall, 3rd and West, Aspire |
| S6 | Athletics District | Hilltop Apartments |
| S7 | West Quad | Windsor, Honors College, Fowler Memorial House, Winifred Parker |

> `SectorFallback.gd` (Life) still calls S7 "Fine Arts / East". Match's SectorDefs, which takes priority, and
> this file use **"West Quad"**.
> Only Fairway Cooperative, a private co-op house at (−1101, −525), lies outside every sector.

## Regenerate / verify

```
python tools/map/bake_osm.py      # campus_osm.json
python tools/map/bake_poi.py      # poi.json  (log: build/logs/map/bake_poi.log)
python tools/map/audit_dorms.py   # DORM_AUDIT.md
.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_poi.gd
```
