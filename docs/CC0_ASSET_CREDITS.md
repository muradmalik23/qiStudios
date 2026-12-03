# Unified CC0 & Open-License Asset Credits — *Protocol: Boilermaker — The Bell Tower Singularity*

This master attribution manifest consolidates all third-party **CC0 1.0 Universal (Public Domain Dedication)** photogrammetry textures, 360° sky HDRIs, MakeHuman/MPFB2 human asset packs, Poly Haven 3D photogrammetry street/foliage props, and **SIL Open Font License 1.1 (`OFL-1.1`)** bundled typography integrated during the **Option 1 Studio Remaster (`M_AAA_REMASTER`)** of *Protocol: Boilermaker — The Bell Tower Singularity*.

- **Zero Copyleft / Zero CC-BY Contamination in Shipped Game Assets:** Every external texture, HDRI, 3D model, and character pack promoted into `assets/` is verified **CC0 1.0 Universal** (`https://creativecommons.org/publicdomain/zero/1.0/`). All 6 bundled UI TrueType fonts are static **SIL OFL 1.1** binaries (`https://scripts.sil.org/OFL`).
- **Authoring Toolchain Separation:** Portable **Blender 4.2.23 LTS** and **MPFB2 (`v2.0.18`)** are licensed under `SPDX:GPL-3.0-or-later` strictly as out-of-tree authoring tools stored under gitignored `.tools/` (excluded from `build/ProtocolBoilermaker.exe`). Generated meshes, textures, and Cycles renders produced with them are unencumbered artwork governed by CC0 1.0 Universal.
- **Per-Track Forensic SHA-256 Manifests (Preserved Intact for Complete Traceability):**
  1. **Track 1 (`M_REMASTER_PBR_SKY`):** [`docs/CC0_ASSET_CREDITS_PBR_SKY.md`](CC0_ASSET_CREDITS_PBR_SKY.md) — SHA-256 `3164d81d09a039d3625ac9599e12d87831854d991ff8689d1f48a7ff0ab6b480`
  2. **Track 2 (`M_REMASTER_HUMANS`):** [`docs/CC0_ASSET_CREDITS_HUMANS.md`](CC0_ASSET_CREDITS_HUMANS.md) — SHA-256 `cd87222dffefc49202e4ee0e2474be9653e9e9acce579e48b982fe2545686649`
  3. **Track 3 (`M_REMASTER_FLAIR`):** [`docs/CC0_ASSET_CREDITS_FLAIR.md`](CC0_ASSET_CREDITS_FLAIR.md) — SHA-256 `874ca88462e18857dc56ccce58b7e1b0e9faac12bc3412672b93f852e5e5b094`
  4. **Track 4 (`M_REMASTER_UI`):** [`docs/CC0_ASSET_CREDITS_UI.md`](CC0_ASSET_CREDITS_UI.md) — SHA-256 `7d26a2632a0461ea4865c7dbf02e6d74f509287bbec00484ff515e654311ea07`

---

## Executive Inventory Summary

| Remaster Track | Scope | Shipped `res://` Assets | Upstream CC0 / OFL Sources | License | Detailed Manifest |
|---|---|---|---|---|---|
| **Track 1 — `M_REMASTER_PBR_SKY`** | 4K/2K Campus Masonry, Road/Turf Photogrammetry, Material Details & Rainy Blue-Hour Dusk Sky HDRI | `29` BC7/BC6H texture/HDRI files (`assets/textures/cc0_photogrammetry/*`, `assets/textures/sky/*`) + `33³` Blue-Hour LUT | `10` CC0 sources (`6` Poly Haven + `4` ambientCG) | CC0 1.0 Universal | `docs/CC0_ASSET_CREDITS_PBR_SKY.md` |
| **Track 2 — `M_REMASTER_HUMANS`** | Anatomically Sculpted MPFB2 Humans (`6` Heroes + `3` Open-World Pedestrians) & `6` Studio-Lit 3D Witt Portraits | `9` `.glb` models (`assets/models/npc_*.glb`) + `6` `1500×2000` Cycles 3D portraits (`assets/textures/advisor/witt_*.jpg`) | `MPFB v2.0.18` (`hm08` CC0 base) + `29` verified CC0 MakeHuman Community asset packs (`0` CC-BY packs) | CC0 1.0 Universal | `docs/CC0_ASSET_CREDITS_HUMANS.md` |
| **Track 3 — `M_REMASTER_FLAIR`** | Handcrafted Hero Flair (`4` Vehicles + Wheels, `5` FP Weapons/Cyberdeck, `PETE-OMEGA`) + Photogrammetry Street Props & Foliage | `38` `.glb` models (`assets/models/{veh_,coil_,cryo_,zucrow_,lorentz_,cyberdeck_,boss_,prop_}*.glb`, BasisU embedded, `0` loose sidecars) | `18` Poly Haven 3D models (`15` embedded, `3` cached backup) + `34` CC0 PBR sets (`29` embedded, `5` cached backup: `23` ambientCG + `11` Poly Haven) | CC0 1.0 Universal | `docs/CC0_ASSET_CREDITS_FLAIR.md` |
| **Track 4 — `M_REMASTER_UI`** | Anti-Slop *GTA VI* × *Control* Editorial Minimalism Typography & Monochrome UI Icons | `6` static `.ttf` fonts (`assets/fonts/*.ttf`) + `16` pure-white `#FFFFFF` RGBA UI icons (`assets/textures/ui/*.png`) | `3` studio font families (`Space Grotesk v22`, `Inter v4.1`, `IBM Plex Mono v2.5.0`) + `16` original project icons | SIL OFL 1.1 (fonts) / Project Owned CC0 (icons) | `docs/CC0_ASSET_CREDITS_UI.md` |

---

## 1. Track 1 — Campus Photogrammetry PBR & Rainy Blue-Hour Sky HDRIs (`M_REMASTER_PBR_SKY`)

All 29 files (9 OpenGL `+Y` PBR texture sets + 4K/2K `kloppenheim_07_puresky` HDRI) are compressed to GPU-native BC7 / BC6H via Godot `4.6.3-stable` `.import` sidecars (`~251.7 MB` RTX_ULTRA VRAM with mip chains; `2K` sky + `+1.25` LOD bias on `LAPTOP`). Complete per-file SHA-256 checksums and direct download URLs are recorded in [`docs/CC0_ASSET_CREDITS_PBR_SKY.md`](CC0_ASSET_CREDITS_PBR_SKY.md).

| Game Set / Slot | Provider | Upstream Asset ID | Author(s) | Resolution | License | Source URL |
|---|---|---|---|---|---|---|
| `purdue_brick` | Poly Haven | `red_brick` | Rob Tuytel | `4096×4096` | CC0 1.0 | https://polyhaven.com/a/red_brick |
| `indiana_limestone` | Poly Haven | `stone_tile_wall` | Charlotte Baglioni | `2048×2048` | CC0 1.0 | https://polyhaven.com/a/stone_tile_wall |
| `wet_asphalt` | ambientCG | `Asphalt026C` | Lennart Demes | `4096×4096` | CC0 1.0 | https://ambientcg.com/view?id=Asphalt026C |
| `campus_concrete_paver` | Poly Haven | `concrete_pavement_02` | Charlotte Baglioni | `2048×2048` | CC0 1.0 | https://polyhaven.com/a/concrete_pavement_02 |
| `campus_turf` | ambientCG | `Grass003` | Lennart Demes | `2048×2048` | CC0 1.0 | https://ambientcg.com/view?id=Grass003 |
| `brushed_metal` | ambientCG | `Metal009` | Lennart Demes | `2048×2048` | CC0 1.0 | https://ambientcg.com/view?id=Metal009 |
| `painted_steel` | ambientCG | `Metal046B` | Lennart Demes | `2048×2048` | CC0 1.0 | https://ambientcg.com/view?id=Metal046B |
| `weathered_timber` | Poly Haven | `wood_table_worn` | Dimitrios Savva, Rico Cilliers | `2048×2048` | CC0 1.0 | https://polyhaven.com/a/wood_table_worn |
| `worn_leather` | Poly Haven | `brown_leather` | Rob Tuytel | `2048×2048` | CC0 1.0 | https://polyhaven.com/a/brown_leather |
| `blue_hour_sky` | Poly Haven | `kloppenheim_07_puresky` | Greg Zaal, Jarod Guest | `4096×2048` & `2048×1024` | CC0 1.0 | https://polyhaven.com/a/kloppenheim_07_puresky |

- **Companion In-House LUT:** `assets/textures/luts/wet_night_filmic_lut_33.png` (`1089×33` lossless `33³` Rainy Blue-Hour Filmic LUT, SHA-256 `ab98b9e4741643910a5e1e95fb4d3bda75c99689ff01d949a380386bcdee6a5f`).

---

## 2. Track 2 — MPFB2 MakeHuman 3D Humans & 3D Witt Bust Portraits (`M_REMASTER_HUMANS`)

All 9 human `.glb` models (`npc_professor_witt`, `npc_elena_vance`, `npc_torque_kowski`, `npc_sable_dj`, `npc_bhee_ta`, `npc_walc_scout`, `npc_pedestrian_raincoat`, `npc_pedestrian_umbrella`, `npc_pedestrian_jacket_backpack`) and all 6 studio-lit `1500×2000` 3D Cycles bust portraits (`assets/textures/advisor/witt_*.jpg`) were authored in headless Blender `4.2.23 LTS` using **MPFB2 `v2.0.18`** (`hm08` CC0 base mesh & `game_engine` rig) and **29 strictly CC0 official MakeHuman Community asset packs** (`https://static.makehumancommunity.org/assets/assetpacks/`):

- **Verified CC0 MakeHuman Packs (29/29):** `arms01`, `bodyparts05`, `cheek01`, `clothes_materials01`, `ears01`, `eyebrows01`, `eyelashes01`, `faceunits01`, `glasses01`, `gloves01`, `hair01`, `haireditor`, `hands01`, `hats01`, `makehuman_system_assets`, `makehuman_system_poses`, `nose01`, `pants01`, `poses01`, `poses03`, `shirts01`, `shoes01` (with `culturalibre_heroine_boots_4` forensically excluded during unpack), `skins01`, `skins02`, `suits01`, `system_clothes_materials01`, `system_eye_materials01`, `system_hair_materials01`, `system_hair_materials02`.
- **Zero CC-BY Packs & Zero Real-Photo Cutouts:** All 29 CC-BY MakeHuman packs were excluded prior to download, and all 6 original real Professor Witt photographs were backed up strictly out-of-tree in gitignored `.tools/cc0_cache/witt_refs/`.
- Full per-pack download URLs, archive SHA-256 digests, and per-character CC0 component tables are preserved in [`docs/CC0_ASSET_CREDITS_HUMANS.md`](CC0_ASSET_CREDITS_HUMANS.md).

---

## 3. Track 3 — Hero Model Flair, CC0 Poly Haven Props & Botanical Foliage (`M_REMASTER_FLAIR`)

All 38 hero vehicle, weapon, boss, street-prop, and foliage `.glb` models embed BasisU VRAM-compressed glTF 2.0 ORM textures (`gltf/embedded_image_handling=2`, `0` loose image sidecars in `assets/models/`). Complete per-asset tables, authors, URLs, and target `.glb` mappings are preserved in [`docs/CC0_ASSET_CREDITS_FLAIR.md`](CC0_ASSET_CREDITS_FLAIR.md).

- **Embedded Poly Haven CC0 3D Photogrammetry Models (15 Embedded, 3 Cached Backup Not Embedded):**
  - *Embedded (15):* `modular_street_seating`, `metal_trash_can`, `concrete_road_barrier`, `fire_hydrant`, `utility_box_02`, `utility_box_01`, `water_manhole_cover`, `large_iron_gate`, `street_lamp_01`, `street_lamp_02`, `planter_box_02`, `shrub_02`, `fern_02`, `island_tree_02`, `rock_moss_set_01` (all `https://polyhaven.com/a/<id>`, CC0 1.0 Universal).
  - *Cached Backup Only (3, not embedded in any shipped `.glb`):* `wooden_picnic_table`, `Barrel_01`, `wooden_military_crate`.
- **Embedded CC0 PBR Material Sets (29 Embedded, 5 Cached Backup Not Embedded):**
  - *ambientCG Embedded (21):* `Metal048A`, `Metal048B`, `Metal046B`, `PaintedMetal016`, `Metal009`, `Metal038`, `Metal046A`, `Metal050B`, `Metal055A`, `Metal053B`, `Metal035`, `Rope002`, `Fabric004`, `CorrugatedSteel009`, `Foil002`, `Chainmail001`, `Leather026`, `Leather034C`, `Rubber004`, `Paint004`, `Paint005` (all `https://ambientcg.com/view?id=<id>`, CC0 1.0 Universal).
  - *Poly Haven Embedded (8):* `blue_metal_plate`, `metal_plate`, `metal_plate_02`, `rusty_metal_04`, `metal_grate_rusty`, `dashed_anti_skid_tiles`, `peeling_painted_wall`, `forest_ground_06` (all `https://polyhaven.com/a/<id>`, CC0 1.0 Universal).
  - *Cached Backup Only (5, not embedded in any shipped `.glb`):* `Metal028`, `Metal063`, `fabric_leather_02`, `bark_brown_01`, `jolcham_oak_bark_01`.

---

## 4. Track 4 — Bundled Static SIL OFL 1.1 Typography & UI Icons (`M_REMASTER_UI`)

All 6 bundled static TrueType fonts in `assets/fonts/` are licensed under the **SIL Open Font License, Version 1.1 (`OFL-1.1`)**, with required upstream copyright notices preserved below (and full per-file SHA-256 checksums, download URLs, OFL license hashes, and all 16 `#FFFFFF` monochrome UI silhouette icon hashes recorded in [`docs/CC0_ASSET_CREDITS_UI.md`](CC0_ASSET_CREDITS_UI.md)):

1. **Space Grotesk (`SpaceGrotesk-Bold.ttf`, `SpaceGrotesk-SemiBold.ttf`, Version 2.000 / Google Fonts v22 static):**
   - *Copyright:* `Copyright 2020 The Space Grotesk Project Authors (https://github.com/floriankarsten/space-grotesk)`
   - *License:* SIL Open Font License, Version 1.1 (OFL SHA-256 `564ce565c371c5e5bbf286006565a7c9aa55a9f56e7ca58d56e05d649dd61a72`)
2. **Inter (`Inter-Medium.ttf`, `Inter-Regular.ttf`, Version 4.001 / Release `v4.1`):**
   - *Copyright:* `Copyright (c) 2016 The Inter Project Authors (https://github.com/rsms/inter)`
   - *License:* SIL Open Font License, Version 1.1 (LICENSE SHA-256 `262481e844521b326f5ecd053e59b98c8b2da78c8ee1bdbb6e8174305e54935a`)
3. **IBM Plex Mono (`IBMPlexMono-Bold.ttf`, `IBMPlexMono-Regular.ttf`, Version 2.005 / `@ibm/plex-mono@2.5.0`):**
   - *Copyright:* `Copyright © 2017 IBM Corp. with Reserved Font Name "Plex"`
   - *License:* SIL Open Font License, Version 1.1 (LICENSE SHA-256 `7e6b2818edbd8f6a01ae80641cc8f16a51080d08fb4e532be3a0b6f74adb07da`)
4. **Monochrome UI Silhouette Icons (`assets/textures/ui/icon_*.png`, 16 Files):**
   - Original monochrome `#FFFFFF` RGBA project assets authored specifically for *Protocol: Boilermaker* (CC0 / Project Owned).
