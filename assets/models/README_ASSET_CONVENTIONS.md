# Hybrid Procedural + Drop-In `.glb` Asset Conventions

**Project:** *Protocol: Boilermaker — The Bell Tower Singularity*  
**Engine Target:** Godot `4.6.3-stable` (Vulkan 1.3 Forward+ Clustered, Jolt Physics 3D at 120 Hz)  
**Authoritative References:** `docs/03_TECH_STACK_AND_ENGINE_ARCHITECTURE.md` §1.4 & §2.3, `docs/04_SUBAGENT_EXECUTION_BLUEPRINT.md` §2, `autoload/AssetRegistry.gd`, `core/Schemas.gd`, `core/PhysicsLayers.gd`.

---

## 1. Hybrid Override Resolution & Security Rules

*Protocol: Boilermaker* runs out-of-the-box with zero external 3D asset blockers by constructing architectural landmarks, vehicles, enemies, weapons, and props procedurally (`SurfaceTool` / `ArrayMesh` builders in `res://procgen/`) while allowing instant drop-in artist upgrades via binary glTF 2.0 (`.glb`) files placed in `res://assets/models/`.

### 1.1 Runtime Resolution (`autoload/AssetRegistry.gd`)
Every spawnable landmark, vehicle, robot, weapon, or prop requests its visual hierarchy through:

```gdscript
var visual: Node3D = AssetRegistry.instantiate_visual(asset_id, fallback_builder)
```

1. **Canonical Drop-In Path:** `AssetRegistry.resolve_glb_path(asset_id)` resolves flat canonical IDs directly under `MODELS_ROOT_DIR = "res://assets/models"`:
   ```text
   res://assets/models/<asset_id>.glb
   ```
   Examples:
   - `res://assets/models/landmark_bell_tower.glb`
   - `res://assets/models/veh_boilermaker_special.glb`
   - `res://assets/models/boss_pete_omega.glb`
   - `res://assets/models/lorentz_railgun.glb`
2. **Flat Primary Path & Whitelisted Category Subfolders:** `AssetRegistry` checks flat `res://assets/models/<asset_id>.glb` first, and if absent, also checks the 6 whitelisted category subdirectories (`enemies/`, `vehicles/`, `landmarks/`, `characters/`, `props/`, `weapons/`) as `res://assets/models/<subdir>/<asset_id>.glb`. Placing drop-in overrides at the flat canonical path `res://assets/models/<asset_id>.glb` guarantees top-priority resolution across all spawners without changing gameplay code.
3. **Procedural Fallback & `ArrayMesh` Caching:** If no matching `.glb` exists, `AssetRegistry` invokes `fallback_builder`, caches built `ArrayMesh` resources by `asset_id` (and `<asset_id>::<mesh_node_name>` for articulated multi-part rigs), and returns an independent `Node3D` hierarchy preserving every `Socket_*` `Marker3D` child.
4. **Strict `asset_id` & Path Sanitization:** `AssetRegistry.is_valid_asset_id()` / `resolve_glb_path()` strictly allows ASCII `[A-Za-z0-9_-]` identifiers up to 128 characters and rejects:
   - Empty or whitespace-only `asset_id` strings;
   - Path separators (`/`, `\`) or parent-directory traversal (`..`);
   - Paths escaping `res://assets/models/`;
   - Any non-`.glb` file extension (`.tscn`, `.gd`, `.tres`, etc.).

---

## 2. Canonical `asset_id` Catalog

### 2.1 Campus Landmarks (8 Major + 6 Secondary & Underground Structures)

| Canonical `asset_id` | Drop-In `.glb` Path | World Position `(X, Y, Z)` | Target Envelope & Architectural Notes |
|---|---|---|---|
| `landmark_bell_tower` | `res://assets/models/landmark_bell_tower.glb` | `(0, 0, 0)` | `14×14m` base, **`49.0m`** tall (`Y=36m` clocks, `Y=41m` belfry, `Y=48–52m` Panopticon Eye), `90×90m` boss plaza |
| `landmark_walc` | `res://assets/models/landmark_walc.glb` | `(+105, 0, +55)` | `58×76m`, `22m` tall, 6-column Corinthian portico + accessible Interior Rotunda & 2F Mezzanine |
| `landmark_engineering_fountain` | `res://assets/models/landmark_engineering_fountain.glb` | `(+35, 0, -175)` | `38m` diameter terraced basin + `12m` cantilevered 4-arch sculpture (`55m` cryo-fog zone) |
| `landmark_hovde_hall` | `res://assets/models/landmark_hovde_hall.glb` | `(-25, 0, -135)` | `64×28m`, `20m` tall, 4-column Ionic portico + roof cupola |
| `landmark_lawson_cs` | `res://assets/models/landmark_lawson_cs.glb` | `(-245, 0, -45)` | `52×68m`, `18m` tall + West Transformer Courtyard at `(-265, 0, -45)` |
| `landmark_msee_knoy_bidc` | `res://assets/models/landmark_msee_knoy_bidc.glb` | `(+225, 0, -140)` | `70×65m` engineering complex + sunken Garage Ramp Door at `(+250, 0, -140)` |
| `landmark_pmu_stewart` | `res://assets/models/landmark_pmu_stewart.glb` | `(+160, 0, +230)` (`STEW +95,+225`; `PMU +210,+235`) | `115×48m` Collegiate Gothic complex, Union Spire `Y=32m`, Sable Roost `(+210, +26, +235)` *(sub-overrides: `landmark_pmu`, `landmark_stewart_center`)* |
| `landmark_birck_nanotech` | `res://assets/models/landmark_birck_nanotech.glb` | `(-275, 0, +335)` | `68×44m` cleanroom-louver nanofab complex |
| `landmark_state_st_checkpoint` | `res://assets/models/landmark_state_st_checkpoint.glb` | `(-320, 0, +285)` | Armored 4-lane State Street West quarantine checkpoint gate |
| `landmark_bhee` | `res://assets/models/landmark_bhee.glb` | `(+145, 0, -155)` | Secondary — BHEE Faraday Room `007B` campaign spawn wing |
| `landmark_math` | `res://assets/models/landmark_math.glb` | `(-105, 0, +145)` | Secondary — MATH Building & `Anvil-X` sub-basement vault |
| `landmark_elliott_hall` | `res://assets/models/landmark_elliott_hall.glb` | `(-135, 0, -55)` | Secondary — Elliott Hall of Music detention hub |
| `landmark_armory` | `res://assets/models/landmark_armory.glb` | `(-190, 0, -285)` | Secondary — Purdue Armory & Reamer Garage |
| `landmark_chauncey_barricade` | `res://assets/models/landmark_chauncey_barricade.glb` | `(+365, 0, +285)` | Secondary — East State Street / Wabash River containment barricade |
| `landmark_junction_4b` | `res://assets/models/landmark_junction_4b.glb` | `(0, -12, +185)` | Underground — Vaulted `3.6m × 3.4m` Steam Tunnel Safehouse hub |

### 2.2 Drivable Vehicles (4 Canonical Vehicles)

All 4 vehicles default to First-Person Cockpit camera (`Socket_CockpitCam`) and toggle Third-Person GTA Chase camera (`Socket_ChasePivot`) via `[V]`.

| Canonical `asset_id` | Drop-In `.glb` Path | Scene Path | Physics & Envelope Constraints |
|---|---|---|---|
| `veh_spin_scooter` | `res://assets/models/veh_spin_scooter.glb` | `res://entities/vehicles/HoverMicro.tscn` | `95 kg`, `wheel_radius = 0.18m`, `indoor_capable = true`; **MUST fit `<= 0.9m` width × `<= 1.4m` height** to clear WALC doorways & `-12m` Steam Tunnels |
| `veh_turbo_gator` | `res://assets/models/veh_turbo_gator.glb` | `res://entities/vehicles/StarshipCarrier.tscn` | `780 kg`, `wheel_radius = 0.34m`, Groundskeeping UTV with cargo bed |
| `veh_pupd_interceptor` | `res://assets/models/veh_pupd_interceptor.glb` | `res://entities/vehicles/InterceptorEV.tscn` | `1,850 kg`, `wheel_radius = 0.38m`, AWD EV cruiser with roof strobe lightbar |
| `veh_boilermaker_special` | `res://assets/models/veh_boilermaker_special.glb` | `res://entities/vehicles/BoilermakerSpecial.tscn` | `5,600 kg`, `wheel_radius = 0.56m`, armored locomotive cowcatcher + 140 dB 4-chime horn |

### 2.3 Autonomous Enemies & 3-Phase Apex Boss

| Canonical `asset_id` | Drop-In `.glb` Path | Scene Path | Scale & Weakpoint Notes |
|---|---|---|---|
| `enemy_star_stalker` | `res://assets/models/enemy_star_stalker.glb` | `res://entities/enemies/StarshipEnforcer.tscn` | 6-wheel delivery-chassis rover; Orange Flag LIDAR Pod weakpoint (`2.0×`) |
| `enemy_valkyrie_drone` | `res://assets/models/enemy_valkyrie_drone.glb` | `res://entities/enemies/PanopticonDrone.tscn` | Quad-rotor aerial hunter-seeker; Bottom Optical Gimbal weakpoint (`2.0×`) |
| `enemy_boiler_hound` | `res://assets/models/enemy_boiler_hound.glb` | `res://entities/enemies/HeavyQuadMech.tscn` | Articulated quadruped enforcer; Rear Battery Spine weakpoint (`2.2×`) |
| `enemy_hotbox_mortar` | `res://assets/models/enemy_hotbox_mortar.glb` | `res://entities/enemies/HotBoxMortar.tscn` | Heavy mobile mortar chassis; Hinged Dorsal Mortar Hatch weakpoint (`2.5×`) |
| `boss_pete_omega` | `res://assets/models/boss_pete_omega.glb` | `res://entities/enemies/PeteOmegaBoss.tscn` | **`4.1m` tall** (`[4.00..4.25m]`, base at `Y = 0.0`); Dorsal Steam Stacks (`2.0×`) + Cracked Right Eye (`2.0×`) + `2.5m` Forge-Breaker hammer |

### 2.4 Lab-Forged FP Weapons, Throwables, Cyberdeck & Key Props

| Canonical `asset_id` | Drop-In `.glb` Path | Role / Category |
|---|---|---|
| `coil_nailer_2k1` | `res://assets/models/coil_nailer_2k1.glb` | Slot 1 — BIDC overvolted pneumatic coil-nailer (LMB nails / RMB Arc-Pin) |
| `cryo_scatter_12` | `res://assets/models/cryo_scatter_12.glb` | Slot 2 — WTHR compressed LN2 scattergun (`BRITTLE_FROZEN`) |
| `zucrow_carbine` | `res://assets/models/zucrow_carbine.glb` | Slot 3 — Zucrow full-auto plasma pulse carbine (`1.5×` shield damage) |
| `lorentz_railgun` | `res://assets/models/lorentz_railgun.glb` | Slot 4 — `railGun_final_FINAL_v4.sv` twin-rail 48V piercing hitscan rifle |
| `grenade_thermite` | `res://assets/models/grenade_thermite.glb` | Throwable (`[G]`/`[X]`) — WTHR thermite breaching charge |
| `grenade_emp` | `res://assets/models/grenade_emp.glb` | Throwable (`[G]`/`[X]`) — ECE EMP pulse grenade |
| `cyberdeck_boilerbreaker` | `res://assets/models/cyberdeck_boilerbreaker.glb` | Left-forearm `BoilerBreaker` FPGA quickhack gauntlet viewmodel |
| `prop_bluelight_callbox` | `res://assets/models/prop_bluelight_callbox.glb` | 16 Purdue cobalt-blue Emergency Callboxes (`-3★` Heat wipe) |
| `prop_resonance_coupler` | `res://assets/models/prop_resonance_coupler.glb` | 4 Bell Tower ceramic resonance couplers at `(±28, 0, ±28)` |
| `prop_cryo_pylon` | `res://assets/models/prop_cryo_pylon.glb` | Engineering Fountain Cryo-Regulator Pylon (`M04`) |
| `prop_cryo_valve` | `res://assets/models/prop_cryo_valve.glb` | Interactive LN2 Geyser Valve (`[E]` flash-freeze) |
| `prop_steam_hatch` | `res://assets/models/prop_steam_hatch.glb` | 6 Steam Tunnel access hatches (`HATCH_BHEE`..`HATCH_ANVIL`) |
| `prop_boilerkey_door` | `res://assets/models/prop_boilerkey_door.glb` | Hackable / breachable BoilerKey security door |
| `prop_hackable_terminal` | `res://assets/models/prop_hackable_terminal.glb` | Interactive campus / RCAC terminal |
| `prop_audio_log_tablet` | `res://assets/models/prop_audio_log_tablet.glb` | Brightspace collectible audio log (`LOG_BS_01`–`LOG_BS_10`) |
| `prop_mission_corona` | `res://assets/models/prop_mission_corona.glb` | Old Gold volumetric mission trigger marker |
| `prop_streetlamp_gold` | `res://assets/models/prop_streetlamp_gold.glb` | Campus Old Gold LED streetlamp & PA klaxon pole |
| `prop_bike_rack` | `res://assets/models/prop_bike_rack.glb` | Destructible campus sidewalk bike rack |
| `prop_roadblock_barrier` | `res://assets/models/prop_roadblock_barrier.glb` | PUPD / State Street barricade prop |

---

## 3. Standardized `Socket_*` Attachment Conventions

> **CRITICAL Godot 4.6 Node Type Requirement (`autoload/AssetRegistry.gd`):**  
> `AssetRegistry.get_socket(visual_root, socket_name)` searches the instantiated subtree recursively and **strictly requires the node to be a `Marker3D`** (`if found is Marker3D`). Every `Socket_*` node MUST have finite position, rotation, and scale (`is_finite() == true`). Because Blender `.glb` Empties import into Godot as plain `Node3D` by default, artists MUST either convert `Socket_*` children to `Marker3D` via a Godot `.glb` Advanced Import post-script (`EditorScenePostImport`) or save an inherited scene replacing those `Node3D` empties with `Marker3D` nodes carrying identical local transforms.

| Asset Category | Exact Socket Name (`Marker3D`) | Requirement | Orientation, Purpose & Bounds |
|---|---|---|---|
| **Vehicles** | `Socket_CockpitCam` | **MANDATORY** | Default FP Cockpit eye camera facing `-Z` over hood/OLED dash; finite local offset within `x, y, z ∈ [-10.0, +10.0]m` |
| **Vehicles** | `Socket_ChasePivot` | **MANDATORY** | 3P GTA Chase orbit spring-arm pivot toggled by `[V]` |
| **Vehicles** | `Socket_HeadlightL`, `Socket_HeadlightR` | **MANDATORY** | Front left/right `SpotLight3D` & lens emitter mounts aimed along `-Z` |
| **Vehicles** | `Socket_Exhaust` | Recommended | Rear exhaust / `LN2` Nitrous plume VFX anchor facing `+Z` |
| **Vehicles** | `Socket_Driver` | Optional | Seated driver reference transform inside cabin |
| **Vehicles** | `Socket_Wheel_FL`, `Socket_Wheel_FR`, `Socket_Wheel_RL`, `Socket_Wheel_RR` | Recommended | `VehicleWheel3D` hub center transforms (FL/FR steer, RL/RR drive) |
| **Vehicles** | `Socket_RoofBeacon` | Vehicle-specific | `veh_pupd_interceptor` strobe lightbar; `veh_boilermaker_special` roof sensor & 140 dB 4-chime horn mount |
| **Enemies** | `Socket_Weakpoint` | **MANDATORY** | Primary crit `Area3D` anchor; optional metadata `weakpoint_radius: float`, `weakpoint_multiplier: float` (`2.0`/`2.2`/`2.5`), `weakpoint_id: StringName` |
| **Enemies** | `Socket_Muzzle` | **MANDATORY** | Primary flechette / beam / mortar projectile spawn facing `-Z` |
| **Enemies** | `Socket_Eye` | **MANDATORY** | Optical sensor / LOS raycast origin / spotlight mount facing `-Z` |
| **Enemies** | `Socket_Exhaust` | Archetype (`enemy_hotbox_mortar`) | Dorsal thermal vent / mortar backblast plume anchor |
| **Boss (`boss_pete_omega`)** | `Socket_Weakpoint_Stacks` | **MANDATORY** | Pressurized dorsal steam stacks (`2.0×` crit hitbox) |
| **Boss (`boss_pete_omega`)** | `Socket_Weakpoint_Eye` | **MANDATORY** | Cracked right mascot eye `1,000W` targeting laser (`2.0×` crit hitbox) |
| **Boss (`boss_pete_omega`)** | `Socket_Weakpoint` | **MANDATORY** | Generic weakpoint alias collocated at dorsal steam stacks |
| **Boss (`boss_pete_omega`)** | `Socket_Hammer` | **MANDATORY** | `Forge-Breaker` 2.5m sledgehammer slam / thermobaric slag origin |
| **Boss (`boss_pete_omega`)** | `Socket_Eye`, `Socket_Muzzle`, `Socket_Exhaust` | **MANDATORY** | Optical targeting origin, slag-mortar launch origin, dorsal steam vent |
| **FP Weapons & Cyberdeck** | `Socket_Muzzle` | **MANDATORY** | Barrel tip for projectile/hitscan origin, muzzle flash, and Lorentz rail trail (`-Z` forward) |
| **FP Weapons & Cyberdeck** | `Socket_Grip`, `Socket_Optic`, `Socket_Mag` | Recommended | Right-hand grip anchor, ADS optic alignment, reload / 48V battery swap anchor |
| **Landmarks** | `Socket_PanopticonEye` | **MANDATORY on `landmark_bell_tower`** | Panopticon Eye gimbal & volumetric searchlight origin; **local `Y ∈ [47.0, 54.0]m`** (nominal `48.0–52.0m`, matching `global_panopticon_origin = Vector3(0, 52, 0)`), **XZ radial offset `<= 2.5m`** |
| **Landmarks** | `Socket_RoofBeacon` | Landmark-specific | PMU Spire `99.9 FM` repeater (`Y = 32m`), Hovde cupola beacon |
| **Landmarks** | `Socket_Interact`, `Socket_Turret_*`, `Socket_CryoGeyser`, `Socket_GarageBay`, `Socket_Hatch` | Optional | Modular interactable, turret, LN2 geyser, Knoy garage bay, and steam tunnel hatch mounting anchors |

---

## 4. Universal 4-Channel Vertex Color Encoding (`COLOR_0` / `Mesh.ARRAY_COLOR`)

All procedural `SurfaceTool` meshes and drop-in `.glb` overrides share the exact 4-channel linear RGBA vertex color layout consumed by our custom PBR `.gdshader` library:

| Channel | Range | Semantic Purpose | Custom `.gdshader` Consumption |
|---|---|---|---|
| **`R` (`COLOR.r`)** | `[0.0, 1.0]` | **Baked Geometric Ambient Occlusion / Cavity** (`0.0` = deep crevice/arch reveal, `1.0` = fully exposed face) | `purdue_brick.gdshader`: `AO = mix(0.35, 1.0, COLOR.r) * (1.0 - mortar * 0.28)`<br>`indiana_limestone.gdshader`: `AO = mix(0.4, 1.0, COLOR.r)` + `(1.0 - COLOR.r) * 0.65` crevice grime |
| **`G` (`COLOR.g`)** | `[0.0, 1.0]` | **Soot / Weathering / Rain-Drip / Ground-Splash Mask** (`0.0` = clean upper masonry, `1.0` = heavy ground splash, moss, or exhaust soot) | `purdue_brick.gdshader`: `(splash + COLOR.g * 0.65) * soot_intensity`<br>`indiana_limestone.gdshader`: `COLOR.g * 0.55` weathering grime |
| **`B` (`COLOR.b`)** | `[0.0, 1.0]` | **PAL-9000 Cyber-Corruption Susceptibility Mask** (`0.0` = inert masonry/metal, `1.0` = active corrupted conduit vein) | `cyber_corruption.gdshader`: `mask = corruption_level * max(COLOR.b, 0.35)` driving vertex normal pulse displacement and emissive glitch seams |
| **`A` (`COLOR.a`)** | `[0.0, 1.0]` | **Material Sub-ID** (`0.0` = primary brick/chassis, `0.5` = Indiana limestone/secondary trim, `1.0` = emissive window/trim accent) | Multi-surface procedural shader routing and accent metadata |

### Mandatory Vertex Color & Material Integrity Rules
1. **Finite Normalized Bounds:** Every vertex color component `r, g, b, a` MUST be finite (`!NaN`, `!INF`) and strictly within `[0.0, 1.0]`.
2. **Linear `COLOR_0` Export:** Export `COLOR_0` in **linear color space** (disable sRGB vertex color conversion in Blender/glTF exporter so AO and corruption ramps are not gamma-warped).
3. **`StandardMaterial3D` Isolation:** On vehicle, robot, and weapon `StandardMaterial3D` surfaces, keep **`vertex_color_use_as_albedo = false`** so the `R/G/B/A` data masks are never multiplied directly into painted metallic PBR albedo.

---

## 5. Godot 4.6 Scale, glTF 2.0 Export, VRAM & Jolt Physics Rules

### 5.1 Coordinate System, Origin & Winding
- **Metric Scale:** Right-handed Godot 4.6 metric coordinates — **`1.0 unit = 1.0 meter`**.
- **Axes:** **`-Z` Forward / North**, **`+Z` Back / South**, **`+Y` Up**, **`+X` Right / East**, **`-X` Left / West**.
- **Pivot Origin:** Grounded landmarks, vehicles, enemies, and props pivot at base center **`Y = 0.0`**, facing **`-Z`**.
- **Winding & Normals:** Godot 4 front faces use **clockwise (CW)** winding for `cull_back`. All vertex positions and normals MUST be finite, with unit-length non-zero normals.

### 5.2 glTF 2.0 Export Checklist & VRAM Budget
- Export binary **`.glb` (glTF 2.0)** with `+Y Up`, transforms applied (`Scale = (1, 1, 1)`), linear RGBA `COLOR_0`, and `Socket_*` markers preserved.
- Prefer assigning `MaterialLibrary` world-space triplanar `.gdshader` materials (`purdue_brick`, `indiana_limestone`, `wet_asphalt`, `cyber_corruption`) to architectural landmarks so zero UV seam stretching occurs across bevels, arches, and columns.
- When bundling optional `.glb` textures, cap resolution at `<= 2048×2048` and enable Godot VRAM compression (**`BC7`** for Albedo/ORM/Emissive, **`BC5`** for Normal maps). Total optional override textures + UI atlases share a **`320 MB`** budget within the `1,982 MB` `RTX_ULTRA` 1440p target (`< 2,800 MB` hard cap on RTX 3070 Ti 8 GB).

### 5.3 Jolt Physics 3D (120 Hz) Collision Ownership (`core/PhysicsLayers.gd`)
Gameplay scenes own authoritative Jolt 120 Hz physics shapes and bitmasks:

| Layer # | Constant (`PhysicsLayers`) | Layer Bit | Default Mask | Ownership Rule for `.glb` Overrides |
|---|---|---|---|---|
| 1 | `WORLD_STATIC` | `0x01` | `0x00` | Static landmark `.glb`s may include simplified `-colonly` meshes assigned exclusively to Layer 1 (`WORLD_STATIC`); otherwise campus builders provide static Jolt colliders. |
| 2 | `PLAYER_BODY` | `0x02` | `0x1D` | Owned strictly by `entities/player/Player.tscn` (`CharacterBody3D`). |
| 3 | `VEHICLES` | `0x04` | `0x1F` | Owned strictly by `entities/vehicles/*.tscn` (`VehicleBody3D` + `VehicleWheel3D`). Vehicle `.glb` overrides MUST be visual-only (`MeshInstance3D` + `Socket_*` `Marker3D`s) — NEVER embed `RigidBody3D` or overwrite hull shapes. |
| 4 | `ENEMIES_NPCS` | `0x08` | `0x1F` | Owned strictly by `entities/enemies/*.tscn` (`CharacterBody3D` + weakpoint `Area3D`s mounted on `Socket_Weakpoint*`). Enemy `.glb` overrides MUST be visual-only. |
| 5 | `DYNAMIC_PROPS` | `0x10` | `0x1F` | Destructible street props (`RigidBody3D`). |
| 6 | `PROJ_PLAYER` | `0x20` | `0x9D` | Player projectiles / hitscan queries. |
| 7 | `PROJ_ENEMY` | `0x40` | `0x17` | Enemy projectiles / mortar shells. |
| 8 | `INTERACT_HACK` | `0x80` | `0x06` | Callboxes, doors, terminals, LN2 valves, weakpoints (`Area3D`). |
