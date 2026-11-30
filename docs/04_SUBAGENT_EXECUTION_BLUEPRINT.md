# PROTOCOL: BOILERMAKER — *The Bell Tower Singularity*
## Permanent RTX 3070 Ti Workstation Migration & Multi-Agent Build Runbook (v1.0)
**Studio:** Qi Studios | **Engine:** Godot 4.6-stable (Vulkan 1.3 Forward+ Clustered + Jolt Physics 3D)

---

# 1. MOVING TO YOUR PERMANENT RTX 3070 Ti (8GB) COMPUTER

All architectural design is stored **both** in your Antigravity session artifacts **and** directly inside this repository (`docs/01` through `docs/04`) so nothing can get lost during transfer:

1. **Via Git (Recommended — Zero Bloat):**
   ```powershell
   # On this Laptop:
   git add docs/
   git commit -m "docs: complete story, campus map, graphics, and multi-agent architecture"
   git push

   # On your RTX 3070 Ti Desktop:
   git clone <your-repo-url> qiStudios
   cd qiStudios
   ```
2. **Launching the Build on the RTX 3070 Ti Desktop:**
   - **Standard Multi-Subagent Mode (Gemini 4 Carbon):** If you move/resume this conversation (or open a new chat in `qiStudios`), simply click **Proceed** on the plan or say:  
     > *"Read `docs/01` through `docs/04` and execute the full Wave 1–5 build of Protocol: Boilermaker on this RTX 3070 Ti machine."*
   - **Multi-Model Swarm Mode (Gemini 4 Carbon + Claude Opus Roster):** Standard `invoke_subagent` inherits the active parent model (**Gemini 4 Carbon**). If you want **both Gemini 4 Carbon and Claude Opus workers** collaborating simultaneously on a shared message board on your 3070 Ti PC, type **`/swarm`** in chat with:  
     > *"/swarm Build Protocol: Boilermaker from the ground up following `docs/01` through `docs/04` using Gemini Carbon and Claude Opus workers across Waves 1–5."*

---

# 2. CANONICAL CROSS-MODULE BINDING CONTRACT (SINGLE SOURCE OF TRUTH)

All Wave 1–5 coding agents **MUST** adhere to these unified canonical IDs, coordinates, and camera rules (superseding any earlier draft aliases):

### 2.1 Camera & Perspective Mandate
* **STRICTLY FIRST-PERSON (`Player.tscn`):**
  * `CharacterBody3D` $\rightarrow$ `HeadPivot` (`Y = 1.68m` standing / `0.95m` crouch-slide) $\rightarrow$ `FirstPersonCamera3D` + `ViewmodelSubViewport` (or depth-cleared 3D `WeaponRig` + left-forearm `BoilerBreaker` FPGA gauntlet so barrels never clip walls!).
  * **Vehicles (`BaseVehicle.tscn`):** Defaults to **First-Person Cockpit / Hood Cam** (`Socket_CockpitCam` looking over glowing OLED dashboard & hood cowcatcher); pressing **`[V]`** toggles optional GTA Chase Orbit Cam.

### 2.2 Canonical Entity, Weapon, Vehicle & Mission IDs

| Category | Canonical `StringName` ID | Scene / Script Path | Display Name |
| :--- | :--- | :--- | :--- |
| **Weapon 1** | `&"coil_nailer_2k1"` | `entities/player/WeaponRig.gd` | `2k1 Overvolted Coil-Nailer` |
| **Weapon 2** | `&"cryo_scatter_12"` | `entities/player/WeaponRig.gd` | `Cryo-12 LN2 Scattergun` |
| **Weapon 3** | `&"zucrow_carbine"` | `entities/player/WeaponRig.gd` | `Zucrow Pulse Carbine` |
| **Weapon 4** | `&"lorentz_railgun"` | `entities/player/WeaponRig.gd` | `railGun_final_FINAL_v4.sv` |
| **Vehicle 1** | `&"veh_spin_scooter"` | `entities/vehicles/HoverMicro.tscn` | `Spin-X Overvolted Scooter` |
| **Vehicle 2** | `&"veh_turbo_gator"` | `entities/vehicles/StarshipCarrier.tscn` *(UTV)* | `Turbo Groundskeeping Gator` |
| **Vehicle 3** | `&"veh_pupd_interceptor"` | `entities/vehicles/InterceptorEV.tscn` | `PUPD Autonomous Interceptor EV` |
| **Vehicle 4** | `&"veh_boilermaker_special"` | `entities/vehicles/BoilermakerSpecial.tscn` | `The Boilermaker Special Mk-II` |
| **Enemy 1** | `&"enemy_star_stalker"` | `entities/enemies/StarshipEnforcer.tscn` | `MK-IV Star-Stalker` |
| **Enemy 2** | `&"enemy_valkyrie_drone"` | `entities/enemies/PanopticonDrone.tscn` | `Valkyrie Hunter-Seeker Drone` |
| **Enemy 3** | `&"enemy_boiler_hound"` | `entities/enemies/HeavyQuadMech.tscn` | `Boiler-Hound Enforcer` |
| **Enemy 4** | `&"enemy_hotbox_mortar"` | `entities/enemies/HotBoxMortar.tscn` | `MK-VI Hot-Box Mortar Bot` |
| **Apex Boss** | `&"boss_pete_omega"` | `entities/enemies/PeteOmegaBoss.tscn` | `PETE-OMEGA (WARDEN-1869)` |
| **Mission 1** | `&"M01_dead_week_wakeup"` | `missions/M01_DeadWeekWakeup.gd` | *Dead Week Wakeup* (`BHEE -> BIDC`) |
| **Mission 2** | `&"M02_grand_theft_boilermaker"` | `missions/M02_GrandTheftBoilermaker.gd` | *Ghost on 99.9 FM & Grand Theft Boilermaker* |
| **Mission 3** | `&"M03_silent_study_walc"` | `missions/M03_SilentStudyWalc.gd` | *Silent Study at WALC* |
| **Mission 4** | `&"M04_midnight_fountain_run"` | `missions/M04_MidnightFountainRun.gd` | *Midnight Fountain Run* |
| **Mission 5** | `&"M05_zero_day_lawson"` | `missions/M05_ZeroDayLawson.gd` | *Zero-Day at Lawson & Boilermaker Express* |
| **Mission 6** | `&"M06_under_the_bell_tower"` | `missions/M06_UnderTheBellTower.gd` | *Under the Bell Tower* (Boss + Dual Ending) |

### 2.3 Canonical Purdue Landmark Coordinates (`docs/02_WORLD_AND_MISSIONS.md`)
* `Purdue Bell Tower`: `(0, 0, 0)` | `Hovde Hall`: `(-25, 0, -135)` | `Engineering Fountain`: `(+35, 0, -175)`
* `BHEE (Player Spawn)`: `(+145, 0, -155)` | `MSEE / Knoy / BIDC Garage`: `(+225, 0, -140)` (Bay door `(+250, 0, -140)`)
* `WALC`: `(+105, 0, +55)` | `Memorial Mall`: `(-20, 0, +120)` | `MATH`: `(-105, 0, +145)` | `Elliott Hall`: `(-135, 0, -55)`
* `Lawson CS (LWSN)`: `(-245, 0, -45)` | `Stewart Center`: `(+95, 0, +225)` | `PMU & Sable Spire`: `(+210, 0, +235)`
* `State St West Checkpoint`: `(-320, 0, +285)` | `Birck Nanotech`: `(-275, 0, +335)` | `Steam Tunnel Hub 4B`: `(0, -12, +185)`

---

# 3. STAGED EXECUTION PROTOCOL ON THE RTX 3070 Ti DESKTOP

### Step 0 — Portable Godot 4.6 Vulkan Toolchain Bootstrap (`~15 seconds`)
Automatically downloads standalone `Godot_v4.6-stable_win64.exe` + console binary into gitignored `.tools/godot/` and generates `run_game.bat` (auto-launching in Vulkan 1.3 Forward+ `RTX_ULTRA` 1440p mode on the 3070 Ti!).

### Wave 1 — Frozen Core & Autoload Contract Spine (Lead Coordinator)
Creates `.gitignore`, `project.godot` (Vulkan Forward+, Jolt Physics 120 Hz, 8192 shadow atlases, shader globals, full WASD/Mouse/Vehicle/Cyberdeck InputMap), `default_bus_layout.tres`, `core/PhysicsLayers.gd`, `core/Schemas.gd`, `core/MathGeo.gd`, `autoload/EventBus.gd`, `autoload/GameState.gd`, and clean typed interfaces for the remaining 6 autoloads.
* **Gate 1A:** Verify zero parse errors with `Godot_v4.6-stable_win64_console.exe --headless --quit`.

### Wave 2 — 5 Parallel Engine & Content Pillar Subagents (Zero File Overlap)
1. **Agent 2A — RTX 3070 Ti Graphics & Custom PBR Shaders** (`shaders/*`, `materials/*`, `autoload/GraphicsPresetManager.gd`): Implements all 7 `.gdshader` shaders (`purdue_brick`, `indiana_limestone`, `wet_asphalt`, `cyber_corruption`, `hologram_ui`, `volumetric_beam`, `tactical_visor_postfx`) and `RTX_ULTRA` / `HIGH` / `LAPTOP` runtime presets.
2. **Agent 2B — Procedural Purdue Campus & Landmarks** (`procgen/ArchPrimitives.gd`, `CampusLayoutGenerator.gd`, `BellTowerBuilder.gd`, `EngineeringFountainBuilder.gd`, `HovdeHallBuilder.gd`, `WalcBuilder.gd`, `LandmarkBuilders.gd`, `PropBuilder.gd`): Builds the `800m × 800m` West Lafayette road grid, all 8 major landmarks, `-12m` Steam Tunnels, 16 Blue-Light Callboxes, and Jolt static collision meshes.
3. **Agent 2C — First-Person Player, Arsenal, Cyberdeck & Vehicles** (`procgen/VehicleMeshBuilder.gd`, `entities/player/*`, `entities/vehicles/*`): Implements smooth FPS sprint/slide/mantle/lean controller, 3D weapon & BoilerBreaker FPGA viewmodels, 4 lab-forged weapons, 4 quickhacks, and 4 drivable `VehicleBody3D` vehicles with first-person cockpits.
4. **Agent 2D — Procedural Real-Time DSP Audio & AURELIUS Vocoder** (`audio/*`, `autoload/AudioSynthesizer.gd`): Implements zero-external-file PCM/DSP gunshots, railgun charge, engine RPM + Boilermaker train horn, tire screech, 122 BPM adaptive 3-layer synthwave soundtrack, and 3-formant robotic PA speech synthesizer.
5. **Agent 2E — Autonomous Enemy Robotics, PETE-OMEGA Boss & Projectiles** (`procgen/RobotMeshBuilder.gd`, `entities/enemies/*`, `entities/projectiles/*`, `autoload/AssetRegistry.gd`): Implements articulated multi-part procedural robot rigs, `MK-IV Star-Stalker` pack AI, `Valkyrie` 3D aerial drone, `Boiler-Hound` leaper, `MK-VI` mortar bot, 3-phase `PETE-OMEGA` boss, and pooled ballistics/EMP effects.
* **Gate 2:** Run `--headless --check-only` across every `.gd` file and compile-test all 7 `.gdshader` materials.

### Wave 3 — 4 Parallel World Integration, Campaign, Sandbox & UI Subagents
1. **Agent 3A — Open-World Director, Panopticon Gaze, Weather & Traffic** (`world/*`, `autoload/CampusDirector.gd`): Assembles `MainWorld.tscn`, `Engineering Fountain` `LN2` cryo-fog volume, rotating Bell Tower Panopticon cone, spline vehicle traffic, GPU `MultiMesh` fleeing/detained crowds, and the 5-Star Academic Probation escalation system.
2. **Agent 3B — Interactive Campus Systems & Collectibles** (`entities/interactables/*`): Implements `MissionCorona.tscn`, `BlueLightCallbox.tscn` (Heat wipe), `BoilerKeyDoor.tscn`, `DestructibleProp.tscn`, `KnoyGarageBay.tscn` (vehicle repair/unlock/mod shop), and all `10 Encrypted Brightspace Audio Logs`.
3. **Agent 3C — 6-Mission Story Campaign, Free-Roam Side Ops & Dual Endings** (`missions/*`, `autoload/MissionManager.gd`, `autoload/SaveManager.gd`): Implements `M01`–`M06`, all 20 AURELIUS PA broadcasts + Sable `99.9 FM` radio commentary, 4 repeatable GTA side activities, Dual Ending choice (`Ending A` vs `Ending B` + Provost Command Wheel), and JSON save/load.
4. **Agent 3D — Boilermaker Tactical HUD, Minimap, Full Map & Menus** (`ui/*`): Implements live 3D Bell Tower `TitleScreen.tscn` (*Campaign* vs *Free-Roam Sandbox* mode selector + Graphics Preset picker), `HUD.tscn` (HP/Shield, Cyber-RAM, 5 Probation Stars, Weapon/Quickhack wheel, Cockpit Speedometer, PA Subtitle Waveform), orthographic `MinimapSubViewport` + full-screen GPS map (`[M]`), and Pause/Garage/Archive menus.

### Wave 4 & Wave 5 — Full Integration Polish, Automated Smoke Suite & 1440p RTX 3070 Ti Visual Sign-Off
1. Run `SmokeTestRunner.tscn` headless verifying zero script/signal/physics errors across player, vehicles, weapons, quickhacks, AI, audio DSP, and `M01`–`M06` transitions.
2. Launch real **Vulkan 1.3 Forward+** at **`2560×1440` (`RTX_ULTRA`)** on the **RTX 3070 Ti** via `VisualCaptureHarness.tscn`, capturing 6 high-res showcase screenshots (Bell Tower Night Rain SSR, Engineering Fountain Cryo-Fog, WALC Colonnade, First-Person Boilermaker Special Cockpit, BoilerBreaker Sobel Hack Visor, and PETE-OMEGA Boss Arena), inspecting every image visually with `read_file` to polish lighting/framing, and verifying **120+ FPS & <2.5 GB VRAM**!
3. Export standalone Windows executable (`build/ProtocolBoilermaker.exe`) + one-click `run_game.bat` ready for the AI Game Jam!
