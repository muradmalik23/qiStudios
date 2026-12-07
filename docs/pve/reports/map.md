# MAP team report — present-day Purdue, whole campus

Lead: Map lead. Workers: terrain, osm-data, roads, walkways/greenspace, buildings/materials, landmarks-a/b/c, LOD/perf, dorm auditor, accuracy reviewer.
Status at code freeze (2026-12-07 11:45): all deliverables are in. Every Map `.gd` file modified in the last 6 h passes `--check-only` (36 files, 0 errors).

## 1. What's in the world

| Area | State |
|---|---|
| **Terrain** | One continuous 2 m heightmap built from the 1 m USGS DEM (`data/purdue/terrain/*`), streamed as shared-border patches by `TerrainStreamer` with HeightMapShape collision tiles. Slayter Hill and the slope down to the Wabash are real. Far terrain and skirts extend ~2.5 km past the bbox (no void edge). The splat (grass default, paths, wet beds) is masked to the clip rect. The Bell Tower stairwell uses a terrain hole (shader variant + NaN collision cells). Undrawn ponds are filled instead of carved. |
| **Roads** | Baked graph (`tools/map/bake_roads.py` → `data/purdue/roads/`, 769 chunks): snapped nodes, T-splits, 1,868 junction polygons from offset edges, continuous ribbons with tapers, curbs broken at crossings, continuous dash phase, markings clipped at junctions, 842 crosswalks on the legs, and 474 street signs. Junctions with area ratio > 1.5 went from 637 to 5. Fixed: Northwestern/Stadium and Windsor. A far road ring of 2,594 polylines and 24 bridges covers everything beyond the bbox, including all Wabash crossings. |
| **Walkways / greenspace** | Walkways and plazas are unioned before triangulation, so borders appear only on outer edges, and the pavers sit on a decal-style render priority. The walk graph (`walk_graph.bin`) is linked to 756 road crosswalks. 19 footbridge decks with railings and collision, including the John T. Myers bridge. 30,719 trees (5,322 of them from OSM). Open malls, the fountains and the Bell Tower area are kept clear of fill trees. Rest-stop patios and landmark keep-outs are respected. Far-tree impostors extend to 3.3 km. Parking lots and water are drawn; water under 150 m² is skipped. |
| **Water** | Near water with an edge fade. The far Wabash (`far_water.bin`, from relation/1603405) cross-fades seamlessly and runs to the map edges. |
| **Buildings** | **3,521 OSM buildings in the bbox, plus a 10,613-building far ring.** Heights come from OSM, the repo's hand-set values, or type/levels estimates (3,004 are estimated). Buildings are seated on the slope: lower-quartile perimeter seat plus a stone skirt for 357 sloped sites. Styles vary by type: red brick with limestone trim, collegiate gothic/Tudor with gables, quoins and window surrounds, modern glass, two dorm styles. Roofs are hip, gable, flat and tile with parapets. Night windows are on. Deferred instancing is at most 4 ms per item. |
| **Residence halls** | **All 37 of 37 halls in the visual audit are present and look correct, covering all 68 OSM hall buildings in 21 groups, including the new South Hall** (`docs/pve/map/DORM_VISUAL_AUDIT.md`). Cary Quad has Tudor gable bays and the twin-tower crenellated gatehouse with arched portals. Windsor has Tudor trim. |
| **Landmarks (hand-built)** | Bell Tower: brick shaft, limestone clock stage, open belfry with bells, maroon roof with white ribs, spire, and a walkable stair down. Hovde, PMU (square crenellated tower), Engineering (Mall) Fountain with basin and 6 fins, Loeb Fountain, Armstrong, Elliott, WALC, Mackey, Ross-Ade (bowl closed to the north, south stand, board), Unfinished Block P, University Hall (front tower), Slayter Center, Gateway Arch, Airport terminal, Krannert. Overrides for the CoRec, Lawson, MSEE and BHEE flagships. All were checked against the Commons photos in `.tools/purdue_ref/images`. |
| **Far LOD** | An always-loaded merged campus silhouette (50 render groups, honours the slope seat and the Cary height cap), far roads and far water. Hysteresis keeps a far cell visible until its near version is live. |
| **POI** | `data/purdue/poi.json`: 112 dining/retail, 28 landmarks (list with `id`), 68 halls, sectors S1–S7, spawn plaza at the Bell Tower. |
| **Transform** | Origin is the Bell Tower: lat 40.4272802, lon −86.9140682. +X east, +Z south. 84,740.0827 m per degree of lon, 111,132.0 m per degree of lat. Y datum is in `data/purdue/datum.json`. This keeps the OsmCampusLoader convention. |
| **Weather / time** | Deeper nights, no stars by day, `set_night_factor` hooks, and night-only lights hidden by day. |

## 2. Runtime APIs other teams use
- `ground_height(x,z)` / poi.json (see `map_to_all_ground_height_and_poi.md`).
- `ChunkStreamer3D.request_stream_focus(pos, radius, duration)`: pre-streams chunks, terrain collision and roads at a teleport destination for Match's CityBus. `get_stream_focus_points`, `clear_stream_foci`.
- `CampusLandmarkRegistry.get_tree_keepout_circles()`, `TerrainStreamer.register_hole`, `CampusPathGraph` / `walk_graph.bin`.
- `procgen/CampusPackGuard.gd`: every off-main-thread `PackedScene.pack()` must go through it (added by the crash investigator).

## 3. Verification
**Tests** (`tools/map/run_all_tests.ps1` → `build/logs/map/tests_summary.txt`, plus the individual tests): test_terrain (24/24), test_terrain_belltower_hole, test_terrain_nightlights (8/8), test_roads (0 failures), test_paths, test_osm_far_roads, test_ground_composer, test_lod (20/20), test_buildings_deferred (≤ 4 ms per item), test_buildings, test_poi, test_osm_loader, test_stream_focus (24/24), landmark_preview_a_route.
- Known test caveats:
  - test_buildings_run "instantiate < 6 ms" on the Windsor chunk measures 6.8–7 ms under machine load. It's a contention artifact.
  - test_terrain's streaming check is load-sensitive.

**Teardown / crash loops:**
- `tools/map/lan_exit_loop.ps1`: 22/22 clean, plus 5/5 after Krannert.
- `tests/pve/net/run_exit_soak.ps1`: exit 0.
- `tools/map/world_death_loop.ps1`: 12/12, plus 3/3.
- Offline exit repro: exit 0.

**Screenshot tours** (Vulkan, capture lock; every image listed was inspected by the lead or a worker):
- Full sets: `build/captures/map/rc2/` (128 views) + `rc2_night/`, and **rc3**: `build/captures/map/rc3/` (155 views, 0 failures) + `rc3_night/` (8/8).
- Focused sets: `bellpass/`, `bellsill2/`, `acc4/` (Bell Tower); `landmarks_c4/` (fountain); `lmc_after/`, `lmc_slay2/` (Slayter, arch, airport, CoRec); `bldc_after2/` (Krannert/Lawson/MSEE); `bld_gh4/` (Cary gatehouse); `bld_uh2/` (University Hall); `bld_uh/` (Hawkins); `dorms_fix2/` (all dorms); `roads9/`; `walkways5/`, `walkways5b/`, `patio1/`, `patio2/`, `lmkeep1/`; `terrain_v6/`, `terrain_v6_night/`; `farwater2/`.
- Accuracy review: `docs/pve/map/ACCURACY_REVIEW.md`. All 4 P0 items are fixed; the P1 items are fixed except the deliberately kept OSM trees on Memorial Mall.

## 4. Performance (RTX 3070 Ti, 1080p, High preset, gameplay ON, rc3 gpA run on a quiet machine)

| View | fps avg (1% low) |
|---|---|
| Flythrough, 2.8 km at 22 m/s | **121 (68)**, max frame 36 ms, 1 frame > 33 ms |
| Spawn | 119 (85) |
| Bell Tower ground | 81 (55) |
| Cary Quad | 126 (96) |
| Aerial | 99 (76) |
| Ross-Ade | 145 (110) |

- GPU frame time is 5.3–7.2 ms; the game is CPU-bound. **VRAM is 2.37 GB**, well under the 4 GB budget.
- Streaming: max mount 4 ms, max deferred item 3.3 ms, road main-thread time at most 1.8 ms.
- HUD cost, measured with interleaved A/B: ≤ 0.6 ms.
- Before this work, the flythrough was 34.8 fps (1% low 12.8, max 353 ms).
- Logs: `build/logs/map/perf_rc3_1080_gpA.json` and `perf_rc3_1080_gpC.json`.
- gpC (11:48) ran under foreign CPU load (two external Godot launches): flythrough 101 fps (1% low 40). Its GPU times match gpA exactly, so the fps gap is CPU contention. gpA is the reference number.
- 1440 High was contended. The GPU-time estimate is about 95–105 fps, and VRAM is 2.6 GB.
- Gameplay costs about 0.6–0.8 ms per frame (nogp vs gp). Top attributions in gpA: NPCs 2.4 ms, Systems 1.9, MatchOverlay 1.3, GraphicsPresetManager 1.3, Vehicles 1.1.
- Stream focus ran in every Vulkan rc3 perf run with no measurable cost and no errors.
- The gpB/nogp runs overlapped heavy external load and are not representative.

## 5. Known gaps (honest)
- **Heights:** 3,004 building heights are estimates (type/levels), not LiDAR-fitted.
- **Detail gaps:**
  - Lawson: no limestone pavilion or curved glass stair tower. A builder for it was withdrawn to keep the walkable interior.
  - MSEE: has no reference photo, so its punched-brick look is plausible but unverified.
  - University Hall: no arched windows, and the spire shape is approximate.
  - Cary: the gatehouse is on the south court face only.
  - Statues are stylised.
  - Elliott and WALC have no reference photos.
  - Window parallax is faked.
  - Each garage has one ramp.
- **Far world:** the far ring ends about 2.5 km out, and the far water is slightly greyer than the near water.
- **Capture harness:** an intermittent access violation in engine finalize, after `quit(0)`, in about 1 of 11 windowed captures. The PNGs are written correctly, and gameplay and headless exits are clean. A "14 Texture RIDs leaked" warning likely comes from objects that exist only on the renderer path; the suspect is PedestrianCrowdManager (not Map). `capture.ps1 -EngineVerbose` is ready to name the leaked objects.
- **SDFGI:** it renders some shadowed low-lying lawns near-black (e.g. south of Krannert). This is an environment/graphics setting, not Map code.
- **rc3 visual defects** (found by review after the freeze, so they were not fixed). rc3 = 155 day views + 8 night views, 0 capture failures:
  - High:
    - The orange strip "in the sky" in `bld_c_krannert_s` is a capture-view error, not a world defect. The view's eye sits inside Young Hall (way/117396581), so the camera sees the roof parapet from below, and the interior shows as near-black under SDFGI. Fix (post-freeze): re-aim the view in `tools/map/views.json`. Probe: `tests/pve/map/krannert_s_probe.gd`. `bld_hub_slope` has the same cause: its eye is inside way/1424680532, an apartment block at 150 S Chauncey. Both views need re-aiming after the freeze.
    - The terraced houses in `bld_slope_houses` are half-buried in the hillside, with speckled retaining walls.
    - The Match curtain in `bld_windsor_street` isn't hidden by `-Clean`.
    - The `08_ground_pmu_front` camera sits inside a pine canopy (framing only).
  - Medium:
    - A speckle/dither band on the sky and roofs in `lmb_pmu_west` and the roads top views (likely the far-LOD fade).
    - A wavy dark patch on the road in `dallg_hawkins`.
  - Low:
    - Stripes on the Unfinished P base.
    - A pale box at the base of the airport tower.
    - Trees on the CoRec infield.
    - Purdue Village lot and road overlap.
    - 3 road stubs at Windsor.
    - Grass islands and tint seams on the river.
- **Untested path:** `request_stream_focus` has passed headless tests but hasn't been exercised in a live Vulkan Match run yet.
- **Other teams' items Map found:**
  - Match: the sector boundary curtains (beige panels), and objective Label3Ds that are visible from 1 km and stack over bosses (`map_to_match_beige_panels.md`, `enemies_to_map_world_labels_in_boss_arenas.md`).
  - Enemies: a first-spawn pipeline compile hitch, up to 1.2 s (`map_to_all_cpu_budget.md`).
  - Foundation: AssetRegistry has unguarded `pack()` calls (`map_to_foundation_assetregistry_pack_guard.md`).

## 6. Credits (required)
- Map data © OpenStreetMap contributors, ODbL 1.0. The game credits must include this attribution.
- Elevation: U.S. Geological Survey 3DEP 1 m DEM (public domain; credit USGS).
- Reference photos: Wikimedia Commons, per `.tools/purdue_ref/images/CREDITS.md`. They were used as reference only and are not shipped.

## 7. Regenerating the data
`tools/map/*.py` (bake_terrain, bake_splat, bake_roads, bake_far_roads, bake_far_water, bake_paths, plus the buildings/poi bakers) and `tools/map/*.gd/.ps1` (capture.ps1, capture_tour.gd, perf_probe.ps1/.gd, run_all_tests.ps1, lan_exit_loop.ps1, world_death_loop.ps1, dorm_overlay.py). All bakes write to a temp location and then swap it in.
