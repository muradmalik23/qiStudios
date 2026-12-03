# CC0 Asset Attribution & Verification Manifest — Track 1 (`M_REMASTER_PBR_SKY`)

All **29 promoted photogrammetry PBR textures and 360° sky HDRIs** in Track 1 (`M_REMASTER_PBR_SKY`) of *Protocol: Boilermaker — The Bell Tower Singularity* are genuine, live-downloaded **CC0 1.0 Universal (Public Domain Dedication)** assets sourced from official **Poly Haven** (`api.polyhaven.com` / `dl.polyhaven.org`) and **ambientCG** (`ambientcg.com`) repositories.

- **Normal Map Convention:** 100% OpenGL `+Y` (`nor_gl` / `NormalGL`); zero DirectX (`NormalDX`) maps promoted.
- **Channel Packing:** All `*_arm.png` textures use standard RGB linear channel packing (`R = Ambient Occlusion`, `G = Roughness`, `B = Metallic`).
- **Integrity Verification:** 29 / 29 promoted files verified 100% byte-for-byte SHA-256 identical against Stage 0 verification manifests (`manifest_masonry_ground.json` and `manifest_sky_details.json`).
- **Godot 4.6.3 Forward+ Compression:** Pre-configured `.import` sidecars (UTF-8 no-BOM, LF-only, zero stale `.godot/imported/` paths) enforce GPU VRAM block compression (**BC7 BPTC** for albedo/ARM, **BC5/BC7 BPTC** `normal_map=1` for OpenGL normals, **BC6H** `hdr_compression=1` for linear `.hdr` skies) with full mipmap chains (`mipmaps/generate=true`, `detect_3d/compress_to=0`), empirically verified via isolated Godot `4.6.3-stable` `--headless --import` probe.

---

## 1. VRAM & Disk Budget Summary

| Asset Group | Sets / Files | Promoted Disk Size | Projected GPU VRAM (w/ 1.333× Mip Chain) | Runtime Preset Usage |
|---|---|---|---|---|
| Masonry & Ground Photogrammetry (`purdue_brick` 4K, `wet_asphalt` 4K, `indiana_limestone` 2K, `campus_concrete_paver` 2K, `campus_turf` 2K) | 5 sets (15 maps) | 210.61 MB | **176.00 MB** (`2×64 MB + 3×16 MB`) | All presets (`LAPTOP` applies `tex_lod_bias=+1.25`) |
| Architectural & Hero Detail Photogrammetry (`brushed_metal`, `painted_steel`, `weathered_timber`, `worn_leather` — all 2K) | 4 sets (12 maps) | 64.58 MB | **64.00 MB** (`4×16 MB`) | All presets |
| Rainy Blue-Hour Overcast Dusk 360° Sky HDRIs (`west_lafayette_blue_hour_dusk_4k.hdr` + `2k.hdr`) | 1 HDRI (2 variants) | 23.23 MB (`18.46` + `4.77` MB) | **10.67 MB** (4K BC6H) or **2.67 MB** (2K BC6H) + `~1.50 MB` sky radiance cubemap | 4K on `RTX_ULTRA`/`HIGH`; 2K on `LAPTOP`/fallback |
| **Total Promoted CC0 Assets** | **10 sources (29 files)** | **298.42 MB** | **252.17 MB** (`RTX_ULTRA` w/ 4K sky + radiance) / **244.17 MB** (w/ 2K sky) | Comfortably inside `< 2,800 MB` E2E lock & `<= 4,096 MB` soft remaster target |

---

## 2. Source Asset Provenance & Attribution (All 10 Upstream CC0 Assets)

| Game Set / Slot | Role | Provider | Upstream Asset ID & Name | Author(s) | License | Resolution | Source Page | Projected VRAM (w/ Mips) |
|---|---|---|---|---|---|---|---|---|
| `purdue_brick` | Weathered Red Purdue Collegiate Brick (4K Hero) | Poly Haven | `red_brick` (Red Brick) | Rob Tuytel | CC0 1.0 Universal | `4096×4096` | [https://polyhaven.com/a/red_brick](https://polyhaven.com/a/red_brick) | 64.00 MB |
| `indiana_limestone` | Warm-Grey Indiana Limestone Ashlar (2K Architectural) | Poly Haven | `stone_tile_wall` (Stone Tile Wall) | Charlotte Baglioni | CC0 1.0 Universal | `2048×2048` | [https://polyhaven.com/a/stone_tile_wall](https://polyhaven.com/a/stone_tile_wall) | 16.00 MB |
| `wet_asphalt` | Cracked Urban Road Asphalt (4K Hero) | ambientCG | `Asphalt026C` (Asphalt 026 C) | Lennart Demes (ambientCG) | CC0 1.0 Universal | `4096×4096` | [https://ambientcg.com/view?id=Asphalt026C](https://ambientcg.com/view?id=Asphalt026C) | 64.00 MB |
| `campus_concrete_paver` | Weathered Campus Concrete Sidewalk / Plaza Pavers (2K) | Poly Haven | `concrete_pavement_02` (Concrete Pavement 02) | Charlotte Baglioni | CC0 1.0 Universal | `2048×2048` | [https://polyhaven.com/a/concrete_pavement_02](https://polyhaven.com/a/concrete_pavement_02) | 16.00 MB |
| `campus_turf` | Natural Wet Midwest Campus Turf / Grass (2K) | ambientCG | `Grass003` (Grass 003) | Lennart Demes (ambientCG) | CC0 1.0 Universal | `2048×2048` | [https://ambientcg.com/view?id=Grass003](https://ambientcg.com/view?id=Grass003) | 16.00 MB |
| `brushed_metal` | Brushed Architectural Stainless/Bronze Steel Detail (2K) | ambientCG | `Metal009` (Metal 009 (Brushed Steel)) | Lennart Demes (ambientCG) | CC0 1.0 Universal | `2048×2048` | [https://ambientcg.com/view?id=Metal009](https://ambientcg.com/view?id=Metal009) | 16.00 MB |
| `painted_steel` | Weathered Dark Slate Coated Structural Steel (2K) | ambientCG | `Metal046B` (Metal 046 B (Weathered Dark Slate Coated Steel)) | Lennart Demes (ambientCG) | CC0 1.0 Universal | `2048×2048` | [https://ambientcg.com/view?id=Metal046B](https://ambientcg.com/view?id=Metal046B) | 16.00 MB |
| `weathered_timber` | Weathered Architectural Timber & Bench Wood (2K) | Poly Haven | `wood_table_worn` (Wood Table Worn) | Dimitrios Savva, Rico Cilliers | CC0 1.0 Universal | `2048×2048` | [https://polyhaven.com/a/wood_table_worn](https://polyhaven.com/a/wood_table_worn) | 16.00 MB |
| `worn_leather` | Worn Tactile Cockpit & Interior Grain Leather (2K) | Poly Haven | `brown_leather` (Brown Leather) | Rob Tuytel | CC0 1.0 Universal | `2048×2048` | [https://polyhaven.com/a/brown_leather](https://polyhaven.com/a/brown_leather) | 16.00 MB |
| `blue_hour_sky` | Rainy Blue-Hour Overcast Dusk 360° Pure Sky HDRI (4K `RTX_ULTRA`/`HIGH` + 2K `LAPTOP`) | Poly Haven | `kloppenheim_07_puresky` (Kloppenheim 07 (Pure Sky)) | Greg Zaal, Jarod Guest | CC0 1.0 Universal | `4096×2048` & `2048×1024` | [https://polyhaven.com/a/kloppenheim_07_puresky](https://polyhaven.com/a/kloppenheim_07_puresky) | 10.67 MB (4K) / 2.67 MB (2K) |

---

## 3. Complete Promoted File Manifest, `.import` Format & SHA-256 Checksums (29 / 29 Files)

> **Godot 4.6.3 Normal Compression Note:** All `*_normal_gl.png.import` files specify `compress/mode=2`, `compress/high_quality=true`, `compress/normal_map=1`, `process/normal_map_invert_y=false`, `mipmaps/generate=true`, `detect_3d/compress_to=0`. In Godot `4.6.3-stable` Forward+, `normal_map=1` + `high_quality=true` selects `FORMAT_BPTC_RGBA` (`s3tc_bptc`, `1 byte/px` — identical VRAM footprint to `FORMAT_RGTC_RG` BC5 while preserving uncompressed-order `RGB` normal channels with zero RG/GA swizzle distortion for both `StandardMaterial3D` `NORMAL_MAP` and custom world-space triplanar shaders).

| Set / Slot | Map / Variant | Target Repo Path (`res://`) | Resolution & Format | Disk Size | Godot 4.6.3 `.import` Compression | Projected VRAM | Full 64-Char SHA-256 Checksum |
|---|---|---|---|---|---|---|---|
| `purdue_brick` | `albedo` | `res://assets/textures/cc0_photogrammetry/purdue_brick/purdue_brick_albedo.jpg` | JPG `4096×4096` 8-bit RGB | 13,380,210 B (12.76 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 21.33 MB | `85b7a5eadd14766126069a6ee0033873cbe96a4a09246e8d21226613028b739c` |
| `purdue_brick` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/purdue_brick/purdue_brick_normal_gl.png` | PNG `4096×4096` 8-bit RGB | 33,677,890 B (32.12 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 21.33 MB | `e1f93a2f4fbb9b497b98400dd869d741b2399b97bcd313325b4dde4143c981eb` |
| `purdue_brick` | `arm` | `res://assets/textures/cc0_photogrammetry/purdue_brick/purdue_brick_arm.png` | PNG `4096×4096` 8-bit RGB | 15,014,921 B (14.32 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 21.33 MB | `5f56c364ef25c2c9151f833391d8d6a788910a266f6ca39766265dbf52c81b44` |
| `indiana_limestone` | `albedo` | `res://assets/textures/cc0_photogrammetry/indiana_limestone/indiana_limestone_albedo.png` | PNG `2048×2048` 8-bit RGB | 6,092,967 B (5.81 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `4517eef9e6623cf5dfdd35b7de72d957c196d8cf5fb2ffea093660ccc79d1904` |
| `indiana_limestone` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/indiana_limestone/indiana_limestone_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 5,616,999 B (5.36 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `5289a92a801f8b0f2503790673b99e4bf98a9e5e5e435a9040b62fc585ec9d91` |
| `indiana_limestone` | `arm` | `res://assets/textures/cc0_photogrammetry/indiana_limestone/indiana_limestone_arm.png` | PNG `2048×2048` 8-bit RGB | 2,556,397 B (2.44 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `0912d9a08e4f0a3a1a20c75be5d9b70a5c3abc4d8ff3a50156f058e8224c1753` |
| `wet_asphalt` | `albedo` | `res://assets/textures/cc0_photogrammetry/wet_asphalt/wet_asphalt_albedo.png` | PNG `4096×4096` 8-bit RGB | 26,204,874 B (24.99 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 21.33 MB | `5d232b82fb71894ec5ef5d80e686dd554d6a212e4ed8c4268e68c86d648518d6` |
| `wet_asphalt` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/wet_asphalt/wet_asphalt_normal_gl.png` | PNG `4096×4096` 8-bit RGB | 42,650,678 B (40.67 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 21.33 MB | `ca07e44d6c722b926e32c9128032331bdd326c3348386fd07f6c5284f6407908` |
| `wet_asphalt` | `arm` | `res://assets/textures/cc0_photogrammetry/wet_asphalt/wet_asphalt_arm.png` | PNG `4096×4096` 8-bit RGB | 24,885,910 B (23.73 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 21.33 MB | `47871c713715197e119449c07fb0e70311dcbb84cec42351225620a7af2d4263` |
| `campus_concrete_paver` | `albedo` | `res://assets/textures/cc0_photogrammetry/campus_concrete_paver/campus_concrete_paver_albedo.png` | PNG `2048×2048` 8-bit RGB | 8,727,448 B (8.32 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `9926eb372d8a55c106d337002d3034cad3372c32aaede25239c94c6b5557f908` |
| `campus_concrete_paver` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/campus_concrete_paver/campus_concrete_paver_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 10,162,477 B (9.69 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `ca731788fa8cb293b0b237fc917e94abfda9c57866336a3b4d4ad7ab8dc145f6` |
| `campus_concrete_paver` | `arm` | `res://assets/textures/cc0_photogrammetry/campus_concrete_paver/campus_concrete_paver_arm.png` | PNG `2048×2048` 8-bit RGB | 5,934,922 B (5.66 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `e9a0f4ee07aef00eba40d42ec558624a08fb7ad6193dead8b8ce40ea9d5b7586` |
| `campus_turf` | `albedo` | `res://assets/textures/cc0_photogrammetry/campus_turf/campus_turf_albedo.png` | PNG `2048×2048` 8-bit RGB | 7,357,622 B (7.02 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `66dd45988413b30ba2b18690e5ae5be939d4cb4e87321837b68d487b68ea58af` |
| `campus_turf` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/campus_turf/campus_turf_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 10,419,710 B (9.94 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `7146342668eec66f8be5709b88e45d06fb0e57d79e527bda680852ec814b4811` |
| `campus_turf` | `arm` | `res://assets/textures/cc0_photogrammetry/campus_turf/campus_turf_arm.png` | PNG `2048×2048` 8-bit RGB | 8,158,962 B (7.78 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `2d412e97e83f76c3c8bd59459b63c01689632f272c396ddf4c315759ecff4956` |
| `brushed_metal` | `albedo` | `res://assets/textures/cc0_photogrammetry/brushed_metal/brushed_metal_albedo.png` | PNG `2048×2048` 8-bit RGB | 2,548,245 B (2.43 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `3e6caf3ace15deb69870d5fb16238b4b06adccf9f2937e1f7783d5d305c47268` |
| `brushed_metal` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/brushed_metal/brushed_metal_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 4,106,541 B (3.92 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `943ecb3485cba90630d27decf81fe272cb89a18ef230303ba43a47dd57f83585` |
| `brushed_metal` | `arm` | `res://assets/textures/cc0_photogrammetry/brushed_metal/brushed_metal_arm.png` | PNG `2048×2048` 8-bit RGB | 2,160,241 B (2.06 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `6ce15aac06d7f965ce05dc1fdfe029695472567c016d831d58c91fee4e06e9be` |
| `painted_steel` | `albedo` | `res://assets/textures/cc0_photogrammetry/painted_steel/painted_steel_albedo.png` | PNG `2048×2048` 8-bit RGB | 5,208,434 B (4.97 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `f2bbbb4d2c3107b2d233ea068d54b639b581b5c1c7cd8e1bda2e2e5922b8f77b` |
| `painted_steel` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/painted_steel/painted_steel_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 6,271,657 B (5.98 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `041e0cfb7c4d15a776f328c995b2b1a6456e78d7f5fc8a6006ce6e6fd8171320` |
| `painted_steel` | `arm` | `res://assets/textures/cc0_photogrammetry/painted_steel/painted_steel_arm.png` | PNG `2048×2048` 8-bit RGB | 5,686,168 B (5.42 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `298d6c3509ea44550ab4432006315839ffc4628089dfeefbf15772c26f0410a3` |
| `weathered_timber` | `albedo` | `res://assets/textures/cc0_photogrammetry/weathered_timber/weathered_timber_albedo.png` | PNG `2048×2048` 8-bit RGB | 6,061,845 B (5.78 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `afb9818aa83b4cd0aecd76a60a94adcc62559f1614da4b8e557a769dff47802c` |
| `weathered_timber` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/weathered_timber/weathered_timber_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 6,878,419 B (6.56 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `b36da549680d58376c5668c1ff4f84fe96435317121d5f94300cf88ed68963a4` |
| `weathered_timber` | `arm` | `res://assets/textures/cc0_photogrammetry/weathered_timber/weathered_timber_arm.png` | PNG `2048×2048` 8-bit RGB | 6,165,106 B (5.88 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `a7b3be240dcd9603a07acb54f0a5c7921a3b57cb7dbab529812fe679ffc97c5d` |
| `worn_leather` | `albedo` | `res://assets/textures/cc0_photogrammetry/worn_leather/worn_leather_albedo.png` | PNG `2048×2048` 8-bit RGB | 7,546,919 B (7.20 MB) | BC7 BPTC (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `cb8a439c64218125edcd75992c0d1f324618e008a22748b3afbb3d6453206446` |
| `worn_leather` | `normal_gl` | `res://assets/textures/cc0_photogrammetry/worn_leather/worn_leather_normal_gl.png` | PNG `2048×2048` 8-bit RGB | 7,686,176 B (7.33 MB) | BC5/BC7 Normal (`mode=2`, `high_quality=true`, `normal_map=1`, OpenGL `+Y`, mips) | 5.33 MB | `d9c351423950dfb1a0793c93a6f0cf2184afcb70ea162841ac49078ae9ec248b` |
| `worn_leather` | `arm` | `res://assets/textures/cc0_photogrammetry/worn_leather/worn_leather_arm.png` | PNG `2048×2048` 8-bit RGB | 7,395,115 B (7.05 MB) | BC7 BPTC Linear ARM (`mode=2`, `high_quality=true`, `normal_map=0`, mips) | 5.33 MB | `3143998dc2d0f4b1828abd948e492ddbb501c5b85fc99bff36e4bea7868abaff` |
| `blue_hour_sky` | 4K HDRI (`RTX_ULTRA`/`HIGH`) | `res://assets/textures/sky/west_lafayette_blue_hour_dusk_4k.hdr` | Radiance HDR `4096×2048` RGBE | 19,356,904 B (18.46 MB) | BC6H HDR (`mode=2`, `hdr_compression=1`, `hdr_as_srgb=false`, `hdr_clamp_exposure=false`, mips) | 10.67 MB | `98a94dc8c290a89de0147642750beb9dae4c791ee33c1689bebbf58126e97f22` |
| `blue_hour_sky` | 2K HDRI (`LAPTOP`/fallback) | `res://assets/textures/sky/west_lafayette_blue_hour_dusk_2k.hdr` | Radiance HDR `2048×1024` RGBE | 5,003,360 B (4.77 MB) | BC6H HDR (`mode=2`, `hdr_compression=1`, `hdr_as_srgb=false`, `hdr_clamp_exposure=false`, mips) | 2.67 MB | `e06e7f63d48dbe86a5f5a7f987920fa87fd1bfc9de017ce74ce91617b33161c1` |

---

## 4. Direct Upstream Download URLs

- **`purdue_brick` — Poly Haven `red_brick` (Red Brick)** — Source: https://polyhaven.com/a/red_brick
  - `albedo`: https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/red_brick/red_brick_diff_4k.jpg
  - `normal_gl`: https://dl.polyhaven.org/file/ph-assets/Textures/png/4k/red_brick/red_brick_nor_gl_4k.png
  - `arm`: https://dl.polyhaven.org/file/ph-assets/Textures/png/4k/red_brick/red_brick_arm_4k.png
- **`indiana_limestone` — Poly Haven `stone_tile_wall` (Stone Tile Wall)** — Source: https://polyhaven.com/a/stone_tile_wall
  - `albedo`: https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/stone_tile_wall/stone_tile_wall_diff_2k.png
  - `normal_gl`: https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/stone_tile_wall/stone_tile_wall_nor_gl_2k.png
  - `arm`: https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/stone_tile_wall/stone_tile_wall_arm_2k.png
- **`wet_asphalt` — ambientCG `Asphalt026C` (Asphalt 026 C)** — Source: https://ambientcg.com/view?id=Asphalt026C
  - `zip_4k_png`: https://ambientcg.com/get?file=Asphalt026C_4K-PNG.zip
- **`campus_concrete_paver` — Poly Haven `concrete_pavement_02` (Concrete Pavement 02)** — Source: https://polyhaven.com/a/concrete_pavement_02
  - `albedo`: https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/concrete_pavement_02/concrete_pavement_02_diff_2k.png
  - `normal_gl`: https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/concrete_pavement_02/concrete_pavement_02_nor_gl_2k.png
  - `arm`: https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/concrete_pavement_02/concrete_pavement_02_arm_2k.png
- **`campus_turf` — ambientCG `Grass003` (Grass 003)** — Source: https://ambientcg.com/view?id=Grass003
  - `zip_2k_png`: https://ambientcg.com/get?file=Grass003_2K-PNG.zip
- **`brushed_metal` — ambientCG `Metal009` (Metal 009 (Brushed Steel))** — Source: https://ambientcg.com/view?id=Metal009
  - `https://ambientcg.com/get?file=Metal009_2K-PNG.zip`
- **`painted_steel` — ambientCG `Metal046B` (Metal 046 B (Weathered Dark Slate Coated Steel))** — Source: https://ambientcg.com/view?id=Metal046B
  - `https://ambientcg.com/get?file=Metal046B_2K-PNG.zip`
- **`weathered_timber` — Poly Haven `wood_table_worn` (Wood Table Worn)** — Source: https://polyhaven.com/a/wood_table_worn
  - `https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/wood_table_worn/wood_table_worn_diff_2k.png`
  - `https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/wood_table_worn/wood_table_worn_nor_gl_2k.png`
  - `https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/wood_table_worn/wood_table_worn_arm_2k.png`
- **`worn_leather` — Poly Haven `brown_leather` (Brown Leather)** — Source: https://polyhaven.com/a/brown_leather
  - `https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/brown_leather/brown_leather_albedo_2k.png`
  - `https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/brown_leather/brown_leather_nor_gl_2k.png`
  - `https://dl.polyhaven.org/file/ph-assets/Textures/png/2k/brown_leather/brown_leather_arm_2k.png`
- **`blue_hour_sky` — Poly Haven `kloppenheim_07_puresky` (Kloppenheim 07 (Pure Sky))** — Source: https://polyhaven.com/a/kloppenheim_07_puresky
  - `4k_hdr`: https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/kloppenheim_07_puresky_4k.hdr
  - `2k_hdr`: https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/kloppenheim_07_puresky_2k.hdr

---

## 5. In-House Deterministic Companion Asset (Non-Third-Party)

| Target Repo Path (`res://`) | Resolution & Format | Disk Size | Godot 4.6.3 `.import` Lock | Verification Summary | SHA-256 Checksum |
|---|---|---|---|---|---|
| `res://assets/textures/luts/wet_night_filmic_lut_33.png` | PNG `1089×33` 8-bit RGB (`33³` horizontal strip) | 15,794 B (15.42 KiB) | Lossless `compress/mode=0`, `mipmaps/generate=false` (preserved untouched) | Generated deterministically for Rainy Blue-Hour / Overcast Dusk grading; strictly monotonic across all `35,937` lattice points (`min_diffs=(0, 6, 0)`), neutral anchors: black `[7, 10, 17]`, mid `[132, 132, 131]`, white `[255, 253, 247]` | `ab98b9e4741643910a5e1e95fb4d3bda75c99689ff01d949a380386bcdee6a5f` |

---

## 6. License & Public Domain Dedication References

- **CC0 1.0 Universal (CC0 1.0) Public Domain Dedication:** https://creativecommons.org/publicdomain/zero/1.0/
- **Poly Haven License Policy (100% CC0):** https://polyhaven.com/license
- **ambientCG License Policy (100% CC0):** https://docs.ambientcg.com/license/
