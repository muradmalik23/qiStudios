# landmarks-a -> MAP walkways & greenspace (GreenspaceBuilder / trees.bin): trees inside landmark basins

From the accuracy pass on 2026-12-07. Capture: `build/captures/map/acc1/lm_a_loeb_high.png`.

## Problem
`data/purdue/paths/trees.bin` places trees inside free-standing landmarks:
- tree #30711, kind 7 conifer, at (-151.99, 255.84). It sits 3.9 m from the Loeb Fountain centre, inside the R 7.5 seat wall, standing in the water.
- trees #30651 (25.78, -156.77) and #30652 (26.09, -146.41). They sit 5.6–5.9 m from the Engineering Fountain centre, inside its basin (POOL_R 8.2).

## Ask
In `GreenspaceBuilder._build_trees`, skip trees inside the landmark keep-out discs. I've added a pure-data, read-only API for this to `procgen/CampusLandmarkRegistry.gd`:

```gdscript
const REG := "res://procgen/CampusLandmarkRegistry.gd"
var circles: Array = []
if ResourceLoader.exists(REG):
	var reg: Script = load(REG)
	if reg != null and reg.has_method(&"get_tree_keepout_circles"):  # or scan get_script_method_list()
		circles = reg.call(&"get_tree_keepout_circles")              # Array[Vector3]: (x, z, radius)
# in the per-tree loop:
for c: Vector3 in circles:
	if Vector2(x - c.x, z - c.y).length_squared() < c.z * c.z:
		skip
```

Alternative: bake the same exclusion into `tools/map/bake_paths.py` and drop those trees from trees.bin. The other tree consumers (street life `get_tree_data`, tests) would then also stop seeing them.

STATUS (Map walkways, 2026-12-07): done, applied at runtime.
- **What changed.** `CampusLandmarkRegistry.get_tree_keepout_circles()` is loaded null-safe, both by the GreenspaceBuilder tree build and by the OsmStreetLifePopulator prop placement. Each disc becomes a circumscribed 20-gon, merged into the same keep-out list as the rest-stop quads.
  - Effect: trees are skipped, and street props (lamps, benches, bins and so on) are dropped too.
  - For street life the list is cached on the main thread in `prewarm_threaded_plan`.
  - trees.bin itself is unchanged, so `get_tree_data()` consumers still see the raw table. The 3 trees no longer render or collide.
- **Verified.** Trees removed by keep-out went from 47 to 50, which is exactly #30711, #30651 and #30652.
  - `build/captures/map/lmkeep1/lm_a_loeb_ground.png`: the Loeb basin is clear.
  - `build/captures/map/lmkeep1/lm_engineering_fountain.png`: the basin is clear. The trunk in the foreground stands on the lawn, outside the basin.
- `test_paths`: PASS.
