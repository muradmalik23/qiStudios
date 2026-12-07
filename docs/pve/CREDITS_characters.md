# Character Art — Third-Party Credits & Licences

All assets used by the squad operator characters (`assets/models/characters/**`, `entities/characters/**`) are original or CC0-licensed. No attribution is legally required for CC0, but we credit the authors anyway.

| Asset | Author | Licence | Used for |
|---|---|---|---|
| Universal Animation Library (glTF repack: github.com/J-Ponzo/gltf-universal-animation-library) | Quaternius | CC0 1.0 | Skeleton (53-bone Rigify DEF), all locomotion/state clips, fallback mannequin. `assets/models/characters/ual/LICENSE` |
| MPFB2 / MakeHuman base mesh, game_engine rig weights, skins, hair, eyebrows, eyelashes, eyes | MakeHuman Community (Data Collection AB, Joel Palmius, Jonas Hauquier) | CC0 (assets) | Operator bodies v0–v4 |
| Skin materials toigo_* , Sweater_Fisherman, Gloves_Hand | Toigo / MRT (MakeHuman community) | CC0 | Variant skins, clothing, gloves |
| cargo_pants | Cortu (MakeHuman community) | CC0 | Trousers |
| male_boots | culturalibre (MakeHuman community) | CC0 | Boots |
| Fabric004 | ambientCG (Lennart Demes) | CC0 | Fabric weave normal, gear atlas fabric region |
| forest.exr HDRI (Blender bundled) | Blender Foundation | CC0 | Preview renders only (not shipped) |

The full per-variant manifest is generated at build time in `build/characters/credits.json`.

Tactical gear, helmets, insignia and procedural textures are original BOILER DOWN work. They use no Purdue trademarks: the "BD" insignia is original, and the colour palette is just inspired by black/gold.

> Licence gate: `hero-heroine_gloves_1` (AGPL3) was found in an early build manifest and is being removed. Shipped builds must contain CC0/CC-BY assets only; the build script enforces this.
