# MAP team plan & internal contract (BOILER DOWN)

Lead: MAP lead. This file is the binding contract between MAP sub-workers. Read `docs/pve/TEAM_BRIEF_COMMON.md`,
`docs/pve/ARCHITECTURE.md` (§0 rules, §9 ownership), `docs/pve/MAP_AUDIT.md` first.

Goal: **present-day Purdue, the WHOLE campus incl. every residence hall**, one continuous ground, no discontinuities,
AAA look, 60 fps / ≤ ~4 GB VRAM at High on an RTX 3070 Ti.

## 1. World frame (binding — never change)
* Origin = Bell Tower (lat 40.4272802, lon −86.9140682). `x = (lon−LON0)·84740.0827`, `z = −(lat−LAT0)·111132.0`
  (+X east, +Z south, 1 unit = 1 m). Same as the old `world/osm/purdue_osm_1to1.json`, so every existing hand-placed
  coordinate (spawn (0,0.3,42), landmarks.md x/z) stays valid.
* **Y = NAVD88 elevation − 189.8946 m** (datum = median ground 5–9 m around the Bell Tower; `data/purdue/datum.json`).
  Bell Tower plaza ≈ 0, spawn (0,42) ≈ −0.12, Ross-Ade ≈ +4.9, PMU ≈ −1.4, Wabash bank ≈ −27.
  Slayter: the Slayter Center (−716.5, −513.2) sits at the foot of the hill at ≈ +3 m; Slayter Hill rises NW of it to
  ≈ +19–20 m (max near (−860, −700)). (The old "Slayter ≈ +14" figure was the point (−360, −1000), not Slayter.)
* Python: `tools/map/geo.py` (`latlon_to_world`, `world_to_latlon`, `Dem().sample_world_y(x,z)`, `bbox_world_rect()`).
  Bbox world rect: x −2621.2 … 1361.6, z −2191.5 … 2476.0. The full DEM tile (10×10 km, UTM 499994–510006 E,
  4469994–4480006 N) is cached as `.tools/purdue_ref/elevation/_full_tile_f32.npy`.
* Runtime: **`res://procgen/terrain/TerrainData.gd`** (static, no class_name) is the ONE height source:
  ```
  static func ensure_loaded() -> bool
  static func height_at(x: float, z: float) -> float        # bilinear on the 2 m grid; far grid outside; clamped
  static func normal_at(x: float, z: float) -> Vector3
  static func min_max_under_polygon(poly_xz: PackedVector2Array) -> Vector2   # (min,max), samples verts + interior grid
  static func get_bounds() -> Rect2                          # 2 m grid rect in world XZ
  ```
  `OsmCampusLoader.get_ground_height(xz: Vector2) -> float` delegates to it (public API for other teams).

## 2. Baked data (`res://data/purdue/`, committed; regenerate with `tools/map/*.py`)
Raw little-endian binaries (`.bin`) are read with `FileAccess.get_buffer().to_float32_array()` / raw bytes — no import
step needed. (Export filter must include `data/purdue/*.bin,*.json` → request to Foundation.)
| File | Owner | Content |
|---|---|---|
| `datum.json` | lead | datum |
| `terrain_meta.json`, `terrain_h2m.bin`, `terrain_far.bin` | terrain | float32 heights in world Y. 2 m grid over bbox (+margin); coarse far grid over the whole 10 km tile |
| `ground_splat.bin` (+meta in terrain_meta.json) | terrain | RGBA8 material weights (grass / asphalt / paving / dirt-wood-bed), 1–2 m/px, for terrain shader + far-distance look of roads, lots, plazas |
| `campus_osm.json` | osm-data | Same schema as `purdue_osm_1to1.json` (origin, bounds_m, summary_counts, buildings, roads, walkways, plazas_and_lawns) **extended**: buildings get `ground_min_y, ground_max_y, base_y, style, is_residence_hall, residence_group, roof_shape, levels, height_m, height_source, tags_min{}`; roads get `layer,bridge,tunnel,service,sidewalk`; walkways get `kind` (footway/path/steps/cycleway/sidewalk/crossing); new top-level `areas` [{id,class,name,polygon_xz,holes_xz}] (grass, park, garden, pitch, wood, water, parking, golf, cemetery, aeroway…), `trees` [[x,z],…], `water_lines`. ALL 3,520 buildings in bbox. Repo hand-set heights win for the ~456 old ids. |
| `roads/*.bin|json` | roads | baked road-graph geometry (see §4) |
| `paths/*.bin|json` | walkways | baked pedestrian union geometry |
| `poi.json` | osm-data | world positions for dining/retail (RestStops), landmarks (Enemies/Match), sector polygons (Match), spawn plaza |

## 3. Runtime composition
`PurdueOneToOneWorld` (Foundation, do not edit) calls:
1. `OsmCampusLoader.ensure_loaded()` → loads `campus_osm.json` (osm-data worker).
2. `OsmGroundAndRoadsBuilder.build_campus_ground_and_roads()` → **lead** rewrites this into a thin composer that returns
   `CampusGround` (Node3D) with children, each built by a script with `static func build(parent: Node3D) -> Node3D`:
   * `CampusApronStaticBody` (StaticBody3D, name is load-bearing: world uses it for interior collision exceptions) —
     terrain collision shapes are added under it by the terrain streamer.
   * `Terrain` — `procgen/terrain/TerrainStreamer.gd` (terrain)
   * `RoadNetwork` — `procgen/roads/RoadNetworkBuilder.gd` (roads)
   * `PedestrianSurfaces` — `procgen/roads/PedestrianSurfaceBuilder.gd` (walkways)
   * `Greenspace` — `procgen/terrain/GreenspaceBuilder.gd` (walkways worker: trees, hedges, water, pitches, lots)
   * `FarLod` — `procgen/CampusFarLodBuilder.gd` (lod)
   Existing statics kept on OsmGroundAndRoadsBuilder: `clear_cache()`, `ENGINEERING_FOUNTAIN_POS`, `is_in_cryo_fog()`,
   `get_drivable_road_splines(min_len)`, `get_road_splines()` (delegate to RoadNetworkBuilder).
3. `ChunkStreamer3D` streams 160 m chunks of buildings (`OsmBuildingExtruder.build_chunk_buildings`) + street life
   (`OsmStreetLifePopulator`). The terrain streamer is independent (own chunking, tracks active Camera3D for visuals and
   all `"player"` group members for collision).

## 4. Layering / z-fighting rule
Ground = terrain mesh (grass default, splat-painted). Everything flat on top is a **draped mesh**: vertices densified
to ≤ 2 m spacing, Y = `TerrainData.height_at` + layer lift, and a shader depth bias toward the camera:
| layer | lift m | render_priority |
|---|---|---|
| terrain | 0 | 0 |
| parking / pitch / plaza paving | 0.03 | 1 |
| walkways (unioned) | 0.04 | 2 |
| road surface (union incl. junctions) | 0.05 | 3 |
| markings / crosswalks | 0.06 | 4 |
Curbs are real 0.15 m geometry along offset edges. Use `shaders/draped_surface.gdshader` (roads worker writes it,
everyone may use it): vertex shader pushes clip-space z by `depth_bias * layer` so no z-fight at distance.
No sub-centimetre tie-break offsets anywhere.

## 5. Buildings
* Base: walls from `ground_min_y − 0.4` (plinth/foundation skirt in limestone/concrete) ; floor/eave reference
  `base_y = ground_min_y + clamp(ground_max_y − ground_min_y, 0, 0.6)`; roof top = `base_y + height_m`.
* Style variety by `style` (red brick + limestone trim academic, collegiate gothic, modern glass, dorm towers/quads,
  houses/apartments, garages with open decks, athletic, industrial/hangar, church, greenhouse); roof by `roof_shape`.
* Landmarks: `procgen/CampusLandmarkRegistry.gd` (buildings worker owns) maps OSM id → builder script path. A registered
  builder REPLACES the extrusion. Builder contract:
  `static func build(bldg: Dictionary) -> Node3D` — returns a node whose children are already in WORLD coordinates
  (node at origin), uses `TerrainData.height_at` for Y, includes its own StaticBody3D collision, ≤ ~60k tris, no lights
  beyond 2 OmniLights. Non-footprint landmarks (fountains, statues, Unfinished P) go in `EXTRAS` = [{id, builder, pos}],
  placed by the chunk containing `pos`. Landmark workers send the buildings worker their entries; until then add them
  in a `PENDING_` comment block.

## 6. Owners (disjoint files — never write outside your set)
| Worker | Files |
|---|---|
| lead | `docs/pve/map/**`, `docs/pve/reports/map.md`, `procgen/OsmGroundAndRoadsBuilder.gd`, `tools/map/geo.py`, `data/purdue/datum.json` |
| terrain | `tools/map/bake_terrain.py`, `tools/map/bake_splat.py`, `procgen/terrain/TerrainData.gd`, `procgen/terrain/TerrainStreamer.gd`, `shaders/terrain_*.gdshader`, `data/purdue/terrain_*`, `data/purdue/ground_splat*`, `tests/pve/map/test_terrain*.gd` |
| osm-data | `tools/map/bake_osm.py`, `tools/map/bake_poi.py`, `tools/map/audit_dorms.py`, `world/osm/**`, `world/streaming/InteriorStreamer3D.gd`, `data/purdue/campus_osm.json`, `data/purdue/poi.json`, `tests/pve/map/test_osm*.gd`, `test_poi*.gd` |
| roads | `tools/map/bake_roads.py`, `procgen/roads/RoadNetworkBuilder.gd`, `procgen/roads/Road*.gd`, `shaders/draped_surface.gdshader`, `shaders/road_*.gdshader`, `data/purdue/roads/**`, `tests/pve/map/test_roads*.gd` |
| walkways | `tools/map/bake_paths.py`, `procgen/roads/PedestrianSurfaceBuilder.gd`, `procgen/terrain/GreenspaceBuilder.gd`, `procgen/OsmStreetLifePopulator.gd`, `shaders/paving_*.gdshader`, `shaders/foliage_*.gdshader`, `data/purdue/paths/**`, `tests/pve/map/test_paths*.gd` |
| buildings | `procgen/OsmBuildingExtruder.gd`, `procgen/CampusLandmarkRegistry.gd`, `materials/**`, `shaders/building_*.gdshader`, `shaders/purdue_brick.gdshader`, `shaders/indiana_limestone.gdshader`, `tests/pve/map/test_buildings*.gd` |
| lod | `procgen/CampusFarLodBuilder.gd`, `world/streaming/ChunkStreamer3D.gd`, `tools/map/capture_tour.gd`, `tools/map/capture.ps1`, `tools/map/views.json`, `tools/map/perf_probe.gd`, `tests/pve/map/test_lod*.gd` |
| landmarks-a | `procgen/BellTowerBuilder.gd`, `procgen/EngineeringFountainBuilder.gd`, `procgen/LoebFountainBuilder.gd`, `procgen/UnfinishedPBuilder.gd`, `procgen/JohnPurdueStatueBuilder.gd` |
| landmarks-b | `procgen/HovdeHallBuilder.gd`, `procgen/PmuBuilder.gd`, `procgen/ElliottHallBuilder.gd`, `procgen/ArmstrongHallBuilder.gd` |
| landmarks-c | `procgen/RossAdeBuilder.gd`, `procgen/MackeyArenaBuilder.gd`, `procgen/WalcBuilder.gd` |
Shared read-only: `procgen/ArchPrimitives.gd` (anyone may *read/preload*; edits go through the buildings worker).
Old `procgen/LandmarkBuilders.gd`, `CampusLayoutGenerator.gd`, `CampusInfillBuilder.gd` are legacy — do not extend.

## 7. Verification (everyone)
* Parse check every script you touch: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . --check-only -s res://<file>`.
* Headless tests in `tests/pve/map/` (SceneTree scripts, `PASS:`/`FAIL:`, exit 0/1).
* Visual: `powershell -File tools/map/capture.ps1 -Views <comma list|all|core|dorms> -Tag <name>` (lod worker delivers;
  takes `.tools\capture.lock` atomically, releases in finally) → PNGs in `build/captures/map/<tag>/`. Open and inspect
  every image you produce; compare with `.tools\purdue_ref\images\*.jpg`.
* Logs → `build/logs/map/`. No commits. No new `class_name`. Honest reports.
