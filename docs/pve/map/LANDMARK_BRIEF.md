# Landmark builder brief (landmarks-a / -b / -c)

Contract (PLAN.md §5): each builder script (no class_name) exposes
`static func build(bldg: Dictionary) -> Node3D` returning a root Node3D at the world origin whose children are in
WORLD coordinates (Bell Tower frame, +X east, +Z south). `bldg` is the building dict from campus_osm.json
(footprint_xz, holes_xz, center_xz, height_m, base_y, ground_min_y, ground_max_y, name, id…) or, for EXTRAS
(non-footprint landmarks), `{id, name, pos: Vector3}`. Use `res://procgen/terrain/TerrainData.gd` `height_at(x,z)` for
ground Y (guard: if missing, use bldg.base_y or 0). Footprints are real OSM — fit the model to the footprint, don't
invent a different size/orientation. Include StaticBody3D collision (boxes/convex/trimesh as appropriate; players and
robots fight around these), keep ≤ ~60k tris (bosses fight here — readable silhouettes matter), ≤ 2 OmniLights, no
imported textures needing an import step (procedural shaders / vertex colours; you may reuse shaders/purdue_brick.gdshader
& indiana_limestone.gdshader read-only, or write `shaders/landmark_<name>.gdshader`). `procgen/ArchPrimitives.gd` is
available to preload (read-only). Existing old builders (BellTowerBuilder.gd, HovdeHallBuilder.gd,
EngineeringFountainBuilder.gd, WalcBuilder.gd, and `procgen/LandmarkBuilders.gd` build_pmu_stewart/build_elliott — the
latter is legacy, read for ideas only) were made for an older layout with hard-coded positions; rework them to this
contract (keep any old public static methods compiling if other files call them — grep first).

Accuracy: compare against `.tools\purdue_ref\images\*` (open the JPGs with read_file) and the visual descriptions +
present-day notes in `.tools\purdue_ref\landmarks.md`. Proportions, materials, colours, number of bays/columns, roof form.

Verification: a standalone preview script under `tests/pve/map/landmark_preview_<name>.gd` that builds your landmark on
the terrain (TerrainData) with a sun + sky and captures 2–4 Vulkan views (hold `.tools\capture.lock`), PLUS — once the
lod worker's `tools/map/capture.ps1` exists and the lead says the registry is wired — the in-world views. Put PNGs in
`build/captures/map/landmarks/`. Open each PNG and compare side by side with the reference photo; iterate until it
reads as the real building from the photo's angle. Report the OSM ids you matched (so the lead can register them in
`procgen/CampusLandmarkRegistry.gd`), tri counts, and honest gaps.
