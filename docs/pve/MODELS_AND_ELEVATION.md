There is no usable present-day 3D model of the whole Purdue campus. I downloaded the free 1 m USGS elevation data for your full bbox, but no building models: every source that has them requires a login, so the user has to fetch those by hand. Write-up: C:\Users\Murad\Documents\Projects\qiStudios\.tools\purdue_ref\models\MODELS.md. No game code was touched, no commits, and nothing in the other agent's folders was changed.

**Downloaded: elevation (.tools\purdue_ref\elevation\)**
- USGS_1M_16_x50y448_IN_Indiana_Statewide_LiDAR_2017_B17.tif: 1 m bare-earth DEM from the 2017 Indiana statewide LiDAR, 315 MB, public domain (US Government). It is in UTM 16N (EPSG:26916) with heights in NAVD88 meters. This one tile covers your expanded bbox (lat 40.405–40.447, lon −86.945 to −86.898).
- campus_dem_1m.npy: the tile cropped to that bbox. float32, 4666 rows × 3992 cols, north row first.
- campus_dem_1m_16bit.png: normalized 16-bit heightmap. Meters = 151.78 + v/65535 × 72.26 (range 151.78–224.04 m).
- campus_dem_1m.json: georeference. Upper-left corner is UTM 504664, 4477377; 1 m pixels.
- crop_dem.py: re-runs the crop. To read the GeoTIFF I installed tifffile and imagecodecs into the user's Python with pip.
- lidar_laz_2017_urls.txt: URLs for 12 public-domain 2017 LiDAR point-cloud tiles (~660 MB, not downloaded). These could give real building heights.

**What exists (all needs login, so user must download manually)**
- **3D Warehouse** (General Model License: may ship inside a commercial game as part of a larger work, but the raw model files can't be redistributed on their own):
  - About 120 georeferenced buildings from Google's 2007 "Model Your Campus" contest, by the Purdue Envision Center team ("Purdue Envision" / "Model Your Campus"). They are textured and low-poly, and glb downloads are offered.
  - They cover the academic core: Hovde, the Union, Stewart Center, Krannert, the computer science, math, physics and electrical engineering buildings, the Engineering Fountain, Mackey Arena, Ross-Ade Stadium, Lambert Fieldhouse and others.
  - They are about 2007, not present-day. No WALC and none of the newer buildings.
  - Also there: Hilltop Apartments 1–27 (David Z.), Wiley Hall, Neil Armstrong Hall, an airport control tower and hangar, Ross-Ade (Tyler W.), and a 2025 Krannert model.
  - Full list with lat/lon and URLs (166 models in the bbox): .tools\purdue_ref\models\3dwarehouse_campus_models.csv
- **Sketchfab** (CC-BY, credit required): only landmark props:
  - Bell Tower ×3 (21–35k faces) and a Bell Tower blockout (878 faces).
  - WALC + Bell Tower, a student model and the only WALC model found anywhere.
  - Engineering Fountain (480 faces), Loeb Fountain, Lion Fountain scan, Class of 1903 Lion, lamp post, Purdue Pete (trademark risk).
  - Memorial Union and the baseball stadium models are view-only.
- **Printables:** a Bell Tower STL, but it's CC-BY-NC (non-commercial only).
- **Not found:** CGTrader, TurboSquid, Free3D, Thingiverse and GitHub had nothing relevant. Google 3D Tiles / Google Earth were deliberately not used (their terms forbid extraction).
- **Residence halls:** no models exist anywhere except Wiley and Hilltop. That includes Cary, Earhart, Harrison, Hillenbrand, Hawkins, McCutcheon, Meredith, Owen, Shreve, Tarkington, Windsor, Honors College, First Street Towers and Third Street Suites.

**Blender:** not installed. You can skip conversion by choosing glb when downloading from 3D Warehouse.

**Recommendation:** build every building, dorms included, from OSM footprints extruded to heights taken from the 2017 LiDAR, and use the DEM for terrain. That gives buildings up to about 2017. Add a few CC-BY Sketchfab landmarks the user downloads by hand (Bell Tower, fountains, lamp post) and credit their authors. Keep Purdue logos out of a commercial build; the model licenses don't cover trademarks.
