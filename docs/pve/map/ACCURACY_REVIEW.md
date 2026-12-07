# MAP Accuracy + Adversarial Review

**Reviewer:** accuracy/adversarial reviewer (MAP team). **Date:** 2026-12-07.

**Captures reviewed (newest):**
- `build/captures/map/rc1/` (full set, 04:24)
- `build/captures/map/rc1_night/`
- `build/captures/map/landmarks_b/` (04:26; newest for Hovde, PMU, Armstrong and Elliott)

**References compared:** `.tools/purdue_ref/images/*` and `.tools/purdue_ref/landmarks.md`.

**Coordinates:** world (x,z) metres, taken from `tools/map/views.json` view eyes/targets and the landmarks table. Pixel coordinates are for 1920x1080 captures.

**Unverified items:** no review capture was run. Items marked **(verify)** come from a single angle and need a dedicated close view before anyone acts on them.

> [!IMPORTANT]
> **Verdict:** this is not yet "AAA, no discontinuities." The audit's continuity problems (void edges, sector seams, missing far LOD) are mostly fixed. But one major junction is still broken, and the two most iconic landmarks still have obviously wrong art: the Engineering Fountain has no water, flat fins and floating mist blobs, and Hovde has a translucent portico.

---

## P0: must fix before anyone calls this done

### P0-1: Engineering Fountain mist renders as big floating cyan blobs
- **PNG:**
  - `rc1/lm_engineering_fountain.png`
  - `rc1/lm_a_eng_fountain_south.png`
  - `rc1/lm_a_eng_fountain_nne.png`
  - `rc1/24_topdown.png` (cyan dots around the plaza)
- **Location:** fountain (23,−152); the blobs spread roughly ±25 m around it at 3–10 m height.
- **What's wrong:** large, soft, translucent cyan/blue discs float at tree-canopy height all over the Purdue Mall plaza, far outside the fountain. They read as a particle or billboard bug, not spray.
- **Owner:** landmark builder (landmarks-a).
- **Fix:**
  - Limit the emitter radius to the basin (≤5 m).
  - Shorten particle lifetime and lower the initial velocity.
  - Use a small, fading, white, additive or soft-alpha spray quad, not large cyan discs.
  - Billboards should be ≤0.5 m, with distance fade enabled.

### P0-2: Engineering Fountain has no water and the wrong geometry
- **PNG:** `rc1/lm_engineering_fountain.png`, `rc1/lm_a_eng_fountain_nne.png`; reference `engineering_fountain_1`.
- **Location:** (23,−152).
- **What's wrong:**
  - Grass shows inside the ring under the fins. The real fountain stands in a shallow wading pool with a central jet.
  - The fins are flat, coplanar slabs with X-shaped cut-outs. The real fins form a 3D ring of tapering, inward-curving stainless/concrete fins, like a tulip or crown, around the jet.
- **Owner:** landmark builder (landmarks-a).
- **Fix:**
  - Add a circular basin (~12 m diameter) with a water surface ~0.3 m below the rim and a concrete lip.
  - Rebuild the fins: 8–10 swept, tapered meshes arranged radially and leaning inward.
  - Add a central water column.

### P0-3: Northwestern Ave / Stadium Ave junction is a broken asphalt blob
- **PNG:** `rc1/15_*.png`, `rc1/14_*.png`, `landmarks_b/lmb_armstrong_corner.png`.
- **Location:** centre (−5,−455).
- **What's wrong:**
  - An irregular asphalt pad about 60 m across, with no lane markings through it.
  - One crosswalk sits diagonally in the middle of the junction. A stray white stripe crosses it (lmb_armstrong_corner px ≈(740–765, 350–385)).
  - A second crosswalk runs diagonally across the pad.
  - A parking lot at the top centre is fused into the road with no curb.
  - This is exactly the audit's defect class: junction blobs, markings crossing junctions, missing curbs.
- **Owner:** roads.
- **Fix:**
  - Build the junction polygon from the leg widths (rounded-corner intersection), not from a union or convex hull of the nearby surfaces.
  - Place crosswalks only on the legs, perpendicular to the leg axis, set back from the junction edge.
  - Clip centrelines and edge lines at the junction boundary.
  - Separate parking aisles from the road with a curb and driveway apron.

### P0-4: Hovde Hall portico is translucent, with ghost planes and stray slivers
- **PNG:** `landmarks_b/lmb_hovde_front.png`, `landmarks_b/lmb_hovde_portico.png`; reference `hovde_hall_1`.
- **Location:** Hovde (−30,−107); entrance face around (−30,−120).
- **What's wrong:**
  - The portico is an overexposed, semi-transparent white mass, and the columns barely read.
  - Pale translucent rectangles float near the ground in front of the entrance (lmb_hovde_front px (440–760, 620–640) and (1040–1170, 560–580)).
  - Thin diagonal light slivers look like stray or degenerate triangles (lmb_hovde_portico px ≈(530, 520–600), (1130, 500–600) and (1000, 170)).
  - The red tile hip roof does not read from the ground.
  - The hedges, low walls and stone pedestals in front of the steps are missing.
- **Owner:** landmark builder (landmarks-b).
- **Fix:**
  - Make the portico material opaque (check transparency, alpha or emission settings, which are likely the cause of the "glow").
  - Delete the ghost planes and degenerate tris.
  - Model separate columns with an entablature and pediment.
  - Raise the roof pitch so the red tile shows above the cornice.

---

## P1: clearly visible quality or accuracy defects

### P1-1: Splat bleed puts grey concrete/asphalt bands on the grass
- **PNG:**
  - `rc1/04_*.png` (grass beside the brick walk)
  - `rc1/17_*.png` (dark strip between curb and sidewalk on Mitch Daniels around (−300…−900, 348))
  - `landmarks_b/08_ground_pmu_front.png` (foreground grass)
  - `landmarks_b/lm_elliott.png` (halo along the walk)
- **What's wrong:** 1–3 m dirty grey halos bleed past every paved edge. This is low-res splat sampling of paving classes.
- **Owner:** terrain (bake_splat) with walkways.
- **Fix:**
  - Do not paint paving classes into the splat under areas covered by vector meshes; let the meshes provide the paving.
  - Alternatively, raise the splat resolution near campus and use nearest/sharpened blending at class edges.

### P1-2: Far LOD swaps in at 60–100 m
- **PNG:** `rc1/17_*.png` (eye (−300,348) looking toward (−900,336)).
- **What's wrong:** buildings 60–100 m from the camera are flat boxes with painted window grids. The switch is very obvious at street level.
- **Owner:** lod.
- **Fix:**
  - Push the near/detail radius to ≥200–250 m along the camera's look direction.
  - Alternatively, give far-LOD boxes a real facade atlas plus a roof/cornice band.
  - Add a dither cross-fade at the switch.

### P1-3: Roof textures alias into black/white speckle
- **PNG:** `rc1/16_*.png` (eye (288,−58)), `rc1/14_*.png`, `rc1/22_*.png` (px (1230–1400, 520–650) and (560–680, 710–880)).
- **What's wrong:** high-frequency noise on distant roofs that shimmers in motion.
- **Owner:** buildings (materials), with lod.
- **Fix:**
  - Enable mipmaps plus anisotropic filtering on the roof textures (check import settings and the `texture_filter` on the material).
  - Lower the roof tiling frequency, or fade detail to a flat albedo with distance.

### P1-4: Landmark brick is pale salmon pink
- **PNG:**
  - `landmarks_b/lmb_hovde_front.png`
  - `landmarks_b/lmb_pmu_west.png`
  - `landmarks_b/lm_elliott.png`
  - `landmarks_b/lmb_armstrong_corner.png`
  - `rc1/15_*.png` (the Armstrong roof also looks pink, not copper)
- **What's wrong:** Purdue brick is deep red-brown. These landmarks are washed out and also clash with the generic buildings, which use a much redder brick.
- **Owner:** landmark builder (landmarks-b), with buildings for a shared brick material.
- **Fix:**
  - Use the shared campus brick material (or the same albedo/tint) on all landmark brick.
  - Check for over-bright albedo or missing sRGB conversion.
  - Armstrong's roof needs a copper or verdigris-brown material.

### P1-5: Lawns are over-treed (Purdue Mall, Memorial Mall, Loeb plaza)
- **PNG:** `rc1/05_*.png`, `rc1/24_topdown.png`, `rc1/lm_engineering_fountain.png`, `rc1/lm_loeb_fountain.png`.
- **Location:** Purdue Mall (≈(20,−100…−200)), Memorial Mall (≈(0…100, 100…250)), Loeb plaza (−150,252).
- **What's wrong:** dense, grid-like tree fill blocks the views of the fountain, Bell Tower and halls. The real malls are open lawns with trees along the edges and walks.
- **Owner:** walkways (greenspace/street-life tree scatter).
- **Fix:**
  - Exclude named plazas and malls from fill-scatter.
  - Place trees only along walk edges and lawn borders, using real OSM `natural=tree` points where available.
  - Keep a no-tree radius of ≥25 m around landmarks.

### P1-6: Hard boundary where data stops at the bbox
- **PNG:** `rc1/19_*.png` (Lafayette across the Wabash), `rc1/edge_north.png`, `rc1/20_*.png` (US-231 around (−600,2300)).
- **What's wrong:**
  - Beyond the data bbox (x −2621…1361, z −2191…2476), far-LOD buildings sit on bare uniform grass with no roads or trees.
  - The road grid ends along a straight line.
  - Roads fade into grey smudges.
  - Only one Wabash bridge is drawn.
  - Straight DEM creases (embankments with no road on them) read as seams (`rc1/edge_west.png`, `rc1/20`).
- **Owner:** osm-data / lod / roads / terrain.
- **Fix:**
  - Either cull buildings to the same bbox as roads, or extend the road and vegetation data to the building extent.
  - Add the remaining Wabash bridges (Harrison and Sagamore/US-52 at minimum, if within range).
  - Add farmland/tree-line splat variety outside town.

### P1-7: Bell Tower details (verify)
- **PNG:** `rc1/03_*.png` (ground view from (0,42)), `rc1/lm_bell_tower_close.png`, `rc1/21_*.png`; references `bell_tower_1` and `bell_tower_2`.
- **Location:** (0,−1).
- **What's wrong:**
  - **(verify)** In view 03, a brick plinth box about 4 m tall and ~2× the shaft width sits at the base, with a grey box and a dark door beside it. The real tower rises directly from the plaza.
  - **(verify)** A black ellipse sits on the ground near the base (lm_bell_tower_close px ≈(800,740); 21 px (490,365) and (680,290)). It may be a hole, an empty pool or a bad decal.
  - The roof reads blue slate; the real roof is dark, with white/limestone trim.
  - The clock faces are undersized.
  - The belfry openings show "N"-like shapes instead of open arches with visible bells.
- **Owner:** landmark builder (landmarks-a); buildings if the plinth is an OSM footprint that was not suppressed.
- **Fix:**
  - Suppress any OSM building or footprint overlapping the tower.
  - Remove or fix the black decal.
  - Enlarge the clocks to ~60% of the face width.
  - Model the belfry as open arches.

### P1-8: Ross-Ade bowl may be reversed (verify)
- **PNG:** `rc1/lm_ross_ade.png`; reference `ross_ade_1`.
- **Location:** (−372,−819).
- **What's wrong:** the model closes the bowl at the north end and puts the scoreboard on a separate grass plinth outside the stands at the south. The reference shows stands wrapping under the scoreboard end, and landmarks.md says the open end faces the FPC.
- **Owner:** landmark builder (landmarks-c).
- **Fix:**
  - Check the orientation against OSM `leisure=stadium` and the aerial; flip the horseshoe if needed.
  - Attach the scoreboard to the bowl end.

### P1-9: Elliott front view camera is inside geometry
- **PNG:** `landmarks_b/lmb_elliott_front.png` (eye (−59,−123)).
- **What's wrong:** the camera sits inside or under a building, likely Hovde's west wing or an overlapping footprint. The frame shows back-faces and a huge dark ceiling. Either the view is bad or two footprints overlap (interior/exterior misalignment).
- **Owner:** lod (view) and buildings (check for footprint overlap near (−59,−123)).
- **Fix:** move the view eye to around (−78,1.7,−30) looking south. Separately, check that no building mesh spans that point when it shouldn't.

### P1-10: University Hall and Beering are generic boxes
- **PNG:** `rc1/lm_loeb_fountain.png`, `rc1/lm_a_loeb_*.png`.
- **Location:** University Hall (−96,223).
- **What's wrong:**
  - University Hall (the oldest building, 1877, Second Empire) should have a mansard slate roof, dormers and a central tower. It renders as a generic brick box.
  - The Loeb plaza's hedges, low walls and bollards are replaced by a tree grid.
- **Owner:** landmark builder (landmarks-c, or whoever owns Loeb), with walkways.
- **Fix:** add University Hall as a hand-authored landmark with a mansard roof and tower, and clear the plaza tree fill.

### P1-11: PMU tower shape (and a possible floating scooter row)
- **PNG:** `landmarks_b/09_aerial_pmu.png`, `landmarks_b/08_ground_pmu_front.png`, `landmarks_b/lmb_pmu_west.png`; reference `pmu_1`.
- **Location:** (243,268).
- **What's wrong:**
  - The tower is chamfered/octagonal. The real tower is square, with crenellated battlements and limestone banding.
  - **(verify)** A scooter or bike row appears ~1.5 m above the ground in 08 (px (350–520, 485)), at about (215,300).
  - A Starbucks storefront covers the carved limestone entrance.
- **Owner:** landmarks-b (tower); street-life/props (scooter snapping, storefront placement).
- **Fix:**
  - Rebuild the tower with a square plan, battlements and limestone bands.
  - Snap props to the terrain height (raycast).
  - Exclude landmark facades from storefront dressing.

---

## P2: polish and accuracy

1. **Unfinished P** (80,177), `rc1/lm_a_unfinished_p.png`.
   - The P is clean, flat and extruded on stacked blocks. The real P emerges from a rough limestone block, with a half-carved figure.
   - The figure is a stick figure.
   - Owner: landmarks-a.
   - Fix: add a rough block base and a sculpted figure or low-poly bust.
2. **Two tree art styles mixed** (stylized blobs plus a realistic orange-leaf tree), and conifers have alpha holes.
   - PNG: `rc1/04`, `rc1/05`, `rc1_night/dorm_cary_quad_ground.png`.
   - Owner: walkways/vegetation.
   - Fix: use one style set, and alpha-to-coverage or alpha-scissor with a correct threshold.
3. **Salmon/pink border strips plus white outlines on every walkway.**
   - PNG: `rc1/04`, `landmarks_b/lm_elliott.png`.
   - Purdue walks are mostly concrete, with brick only on the main malls.
   - Owner: walkways.
   - Fix: drop the outline, and use concrete-coloured curbs with brick only where OSM says `surface=paving_stones/bricks`.
4. **Asphalt crack decals are several metres long (wrong scale).**
   - PNG: `landmarks_b/lmb_armstrong_corner.png`, `rc1/17`, `rc1/lm_loeb_fountain.png`.
   - Owner: roads.
   - Fix: scale down 4–8×.
5. **Mitch Daniels Blvd west** reads as a plain 2-lane street with no centreline.
   - PNG: `rc1/17`, location (−300…−900, 348).
   - The real road is a 4-lane divided boulevard with bike lanes.
   - Owner: roads.
   - Fix: use OSM `lanes` and `divider` tags, and add a median.
6. **Roof creases on complex footprints.** A big grey roof east of the mall at about (150,−150) has diagonal crease shading.
   - PNG: `rc1/05`.
   - Owner: buildings.
   - Fix: flat-roof triangulation should use a single normal; check the straight-skeleton or hip fallback.
7. **HUD baked into captures** (`landmarks_b/09_aerial_pmu.png`, `rc1_night/01_*.png`).
   - Owner: lod/tools (capture_tour).
   - Fix: hide the HUD CanvasLayer while capturing.
8. **Night.**
   - Readable at ground level: lamps and windows work (`rc1_night/03`, `rc1_night/10`).
   - The aerial overview (`rc1_night/01`) is nearly black except for windows. Add a faint moonlight/ambient floor and road lamp pools visible from altitude.
   - The `dorm_cary_quad_ground` view is blocked by a conifer right at the eye. Move the view, and add a tree exclusion around the view eye.
9. **Armstrong** (−100,−404): the silhouette is good (folded roof, glass atrium), but the red soffit is weak. The Neil Armstrong statue was not verified.
10. **Mackey and WALC** are acceptable. Mackey's dome and brick wrap match. The WALC curved glass curtain wall was not checked from the east.

---

## Fixed since MAP_AUDIT (verified in rc1)
- **Terrain:** continuous to the horizon. No void edge in `rc1/01`, `edge_north` or `edge_west`.
- **Sector seams:** none visible in `rc1/18` or `rc1/25`.
- **Far LOD:** covers the whole campus in the overview (`rc1/01`), with no pop-holes.
- **State/Grant (`rc1/11`) and Mitch Daniels/University (`rc1/13`) junctions:** mostly clean, with crosswalks on the legs.
- **Grant St garage:** has a proper deck (`rc1/22`).
- **Night:** lamps glow and windows are lit (`rc1_night/03`, `rc1_night/10`).
