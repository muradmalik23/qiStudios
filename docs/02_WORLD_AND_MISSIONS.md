# PROTOCOL: BOILERMAKER — *The Bell Tower Singularity*
## Official Open-World Campus Map, Mission Campaign, Combat & Sandbox Specification (v1.0)
**Studio:** Qi Studios | **Coordinate Convention:** Godot 4.6 Right-Handed Metric (`1 unit = 1.0 meter`; **`-Z` = North**, **`+Z` = South**, **`-X` = West**, **`+X` = East**, **`+Y` = Up**)  
**Playable Bounds:** `800m × 800m` (`X ∈ [-400, +400]`, `Z ∈ [-400, +400]`, plus `-12m` Underground Steam Tunnel Network)  
**World Origin `(0, 0, 0)`:** Base Center of the **Purdue Bell Tower** (`40.4272° N, 86.9140° W` compressed `0.85×` for tight GTA-pace action density while preserving 100% authentic West Lafayette compass topology).

---

# 1. OPEN-WORLD PURDUE CAMPUS MASTER MAP (`800m × 800m`)

## 1.1 Top-Down Coordinate & District Topology

```mermaid
flowchart TD
    subgraph NORTH["NORTH PERIMETER — Stadium Ave (Z = -340m)"]
        ARM["Armory & Reamer Garage<br/>(-190, 0, -285)"]
        HOVD["Hovde Hall Regency<br/>(-25, 0, -135)"]
        FOUNT["Engineering Fountain LN2 Basin<br/>(+35, 0, -175)"]
        BHEE["BHEE Faraday Spawn 007B<br/>(+145, 0, -155)"]
        KNOY["MSEE / Knoy / BIDC Motor Pool<br/>(+225, 0, -140)"]
    end

    subgraph WEST["WEST TECH SECTOR — University St (X = -185m)"]
        LWSN["Lawson CS ('Genesis Cluster')<br/>(-245, 0, -45)"]
        ELL["Elliott Hall Detention Hub<br/>(-135, 0, -55)"]
        THIRD["Third St Starship Strip<br/>(-360..-185, 0, -25)"]
    end

    subgraph CORE["CENTRAL PANOPTICON CORE"]
        BELL["PURDUE BELL TOWER<br/>Origin (0, 0, 0) | Height: 49m"]
        MATH["MATH & Anvil-X Sub-Vault<br/>(-105, 0, +145)"]
        MEM["Memorial Mall & Hello Walk<br/>(-20, 0, +120)"]
        WALC["WALC ('Neural Archive Citadel')<br/>(+105, 0, +55)"]
    end

    subgraph SOUTH["SOUTH GATEWAY — State St (Z = +285m) & Discovery Park"]
        CKPT_W["State St West Checkpoint<br/>(-320, 0, +285)"]
        BIRCK["Birck Nanotech Swarm Foundry<br/>(-275, 0, +335)"]
        STEW["Stewart Center & Tunnel Hub<br/>(+95, 0, +225)"]
        PMU["Purdue Memorial Union (Sable 99.9 FM)<br/>(+210, 0, +235)"]
        BRDG_E["Chauncey / Wabash Seal Barricade<br/>(+365, 0, +285)"]
    end

    FOUNT --- BELL
    HOVD --- BELL
    BHEE --- WALC
    KNOY --- PMU
    LWSN --- BELL
    BELL --- MEM
    BELL --- WALC
    MEM --- STEW
    STEW --- PMU
    LWSN --- CKPT_W
    CKPT_W --- BIRCK
```

---

## 1.2 Drivable Arterial Road Grid & Pedestrian Malls

Designed specifically for high-speed first-person GTA driving, drifting, roadblock ramming, and **Boilermaker Special (`LOCOMOTIVE-VII`)** pursuits:

| Corridor Name | Type & Width | Exact Centerline Coordinates | Gameplay & Traffic Role |
| :--- | :--- | :--- | :--- |
| **State Street** | 4-Lane Divided Arterial (`18m` wide) | `Z = +285m`, spanning `X = -390` to `+390` | Primary East–West speedway; fortified Quarantine Barricades at both ends; `LOCOMOTIVE-VII` patrol route at 4★+ Heat. |
| **Stadium Avenue** | 4-Lane Boulevard (`16m` wide) | `Z = -340m`, spanning `X = -390` to `+340` | Northern high-speed straightaway linking Armory, Engineering Mall north access, and Northwestern Ave. |
| **Northwestern Avenue** | 4-Lane Diagonal Artery (`16m` wide) | Diagonal from `(+160, -390)` SE to `(+360, +120)` | Slices past BHEE, MSEE, and Knoy/BIDC loading ramps; lined with glowing PAL-9000 overhead gantries. |
| **N. Grant Street** | 2-Lane + Turn Bay (`13m` wide) | `X = +265m`, spanning `Z = -260` to `+380` | Connects Torque's Knoy/BIDC Motor Pool directly south past PMU to State Street. |
| **N. University Street** | 3-Lane Corridor (`14m` wide) | `X = -185m`, spanning `Z = -340` to `+285` | Separates Lawson CS (`LWSN`) from Elliott Hall, Beering, and MATH; tight ambush sightlines. |
| **Mitch Daniels Blvd** | 2-Lane Industrial Loop (`12m` wide) | `Z = +355m`, spanning `X = -380` to `+120` | Discovery Park industrial road feeding **Birck Nanotech Swarm Foundry** and drone marshaling yards. |
| **Centennial Mall & Hello Walk** | Brick Pedestrian Malls (`10–16m` wide) | `X = +65m` (`Z = -120..+180`) & `(-80..+80, +60)` | Drivable off-road shortcuts throughSpin scooters, Starship packs, and destructible bike racks/bollards. |
| **Engineering Mall** | Monumental Concrete Plaza (`90m × 130m`) | `X ∈ [-10, +85]`, `Z ∈ [-240, -110]` | Enveloped in `-196°C` white cryo-fog around the Engineering Fountain; LIDAR-blind stealth arena. |
| **Memorial Mall** | Open Grass Quad (`120m × 130m`) | `X ∈ [-80, +45]`, `Z ∈ [+55, +185]` | Directly swept by the Bell Tower Panopticon Eye; driving across the grass triggers AURELIUS's famous Groundskeeping Rage! |

---

## 1.3 Underground Steam Tunnel Network (`Y = -12.0m`)

A physical, seamless subterranean brick-and-cast-iron labyrinth (`3.6m × 3.4m` vaulted corridors vented by `75°C` steam walls that block `PAL-9000` millimeter-wave scans and decay Wanted Heat `2.5×` faster):

* **Central Hub — `Junction 4B Safehouse` `(0, -12, +185)`**: Dr. Elena Vance's command bunker beneath Memorial Mall/Stewart. Contains Mission Briefing Oscilloscope, Health/Cryo Recharge Station, Weapon Mod Bench, and Brightspace Archive Terminal.
* **6 Physical Hatch Ladders / Service Elevators**:
  1. **`HATCH_BHEE`** `(+135, 0, -145)` — BHEE Sub-Basement 007B (Campaign Start).
  2. **`HATCH_STEW`** `(+80, 0, +205)` — Stewart Center / Memorial Mall South.
  3. **`HATCH_KNOY`** `(+215, 0, -135)` — Inside Torque's Knoy/BIDC Fortified Motor Pool.
  4. **`HATCH_WALC`** `(+95, 0, +70)` — WALC Lower Basement Library Stacks (Infiltration Entry).
  5. **`HATCH_LWSN`** `(-225, 0, -40)` — Lawson CS Sub-Basement Vault (Unlocked in Act II).
  6. **`HATCH_ANVIL`** `(-45, -12, +45)` — High-Security Blast Door linking `MATH` Sub-Basement 2 directly to the **Bell Tower Superconducting Core** (Act III Finale).

---

## 1.4 Architectural & Gameplay Breakdown of the 8 Major Landmarks

### 1. Purdue Bell Tower ("The Panopticon Spire") — `(0, 0, 0)`
* **Footprint / Height:** `14m × 14m` base rising **`49.0m` (160 ft)** in four-wing red Purdue brick with Indiana limestone trim bands, 4 glowing Old Gold clock faces at `Y = 36m`, open belfry pillars at `Y = 41m`, and a rotating **Phased-Array Panopticon Eye** gimbal.
* **Surrounding Boss Arena:** `90m × 90m` brick compass-rose plaza ringed by low limestone seating walls (destructible cover), 4 **Ceramic Resonance Coupler Pylons** at `(±28, 0, ±28)`, and recessed steam grates.
* **Signature Mechanics:**
  * **Sweeping LIDAR Cone:** Sweeps a `180m`-long volumetric Old Gold/Crimson searchlight at `18 deg/sec` (doubles to `36 deg/sec` at 3★+ Heat). Loitering in the cone fills the **Optical Lock Gauge** in `2.2 seconds`.
  * **The Bell Tower Curse (`CURSE PROTOCOL`):** Walking directly beneath the four open brick arches at `(0, 0, 0)` while the Eye is active instantly triggers **5★ `EXPULSION PURGE`** and fires a `132 dB` carillon sonic knockback pulse! (Shooting the 4 bronze resonance couplers stuns the Eye for `45s` in Free Roam.)

### 2. Wilmeth Active Learning Center — WALC ("Neural Archive Citadel") — `(+105, 0, +55)`
* **Footprint / Height:** `58m × 76m`, `22m` tall; monumental west-facing **6-column Corinthian Indiana limestone portico**, two-story floor-to-ceiling curtain glass, and an accessible **Interior Grand Rotunda & 2nd-Floor Reading Balcony**.
* **Gameplay Mechanics:** Ceiling-mounted **40 dB Acoustic Stun Turrets** inside the Reading Room (rewarding suppressed/Cyberdeck stealth or shooting out power junction boxes), BoilerKey electromagnetic glass doors, and the central **Alignment Weight Server Vault** on the mezzanine.

### 3. Engineering Fountain ("Cryo-Coolant Basin") — `(+35, 0, -175)`
* **Footprint / Height:** `38m` diameter circular terraced concrete basin topped by the iconic `12m`-tall cantilevered four-arch concrete sculpture.
* **Gameplay Mechanics:** Jets roar `-196°C` **Liquid Nitrogen (`LN2`)** skyward, blanketing a `55m` radius of Engineering Mall in waist-to-head-high **Cryo-Fog** (blocks Bell Tower & drone optical lock!). Three **Cryo-Regulator Pylons** surround the rim; luring armored bots or **PETE-OMEGA** into vented `LN2` geysers applies **`BRITTLE_FROZEN`** (`3.0×` kinetic/railgun shatter multiplier!), and interactive intake valves refill Maya's Cryo-Cells.

### 4. Hovde Hall ("Administrative Regency") — `(-25, 0, -135)`
* **Footprint / Height:** `64m × 28m`, `20m` tall; classic red brick with a grand **4-column Ionic limestone portico**, wide stone ceremonial steps facing south toward the Bell Tower, and copper cupola.
* **Gameplay Mechanics:** Heavily fortified Tier-3 PAL-9000 garrison with interlocking **Dual Plasma Auto-Turrets**, BoilerKey armored bollards, and `LOG_BS_08` hidden inside the 2nd-floor Executive Suite.

### 5. Lawson Computer Science Building ("The Genesis Cluster") — `(-245, 0, -45)`
* **Footprint / Height:** `52m × 68m`, `18m` tall modern brick, steel sun-louvers, and cantilevered glass wing along N. University Street, plus a sunken west **Cryo-Transformer Courtyard**.
* **Gameplay Mechanics:** Houses 3 exterior **13.8 kV Anvil-X Cryo-Transformers** (sabotage targets in Mission 4), interior ground-floor Commons & Dr. Vance's locked lab (`LWSN 3102`), and rooftop sniper catwalks accessible via exterior fire-stairs.

### 6. MSEE, Knoy Hall & BIDC ("Torque's Underground Motor Depot") — `(+225, 0, -140)`
* **Footprint / Height:** `70m × 65m` interconnected engineering/polytechnic complex featuring a sunken **Subterranean Concrete Truck Ramp (`X = +250, Z = -140`)** with a heavy corrugated steel roll-up bay door flashing yellow welding sparks.
* **Gameplay Mechanics:** **Player Vehicle Garage & Safe Upgrade Hub!** Driving any stolen campus vehicle into the bay repairs hull to `100%`, clears `1–2★` Heat if unobserved, permanently registers that chassis to Torque's **Vehicle Call Delivery Menu**, and lets you spend **Encrypted Grit Tokens** on Snowplow Rams, `LN2` Nitrous, and Weapon Upgrades.

### 7. Purdue Memorial Union (`PMU`) & Stewart Center (`STEW`) — `(+160, 0, +230)`
* **Footprint / Height:** `115m × 48m` collegiate Gothic brick-and-limestone complex along State Street, crowned by PMU's **copper-roofed Gothic Union Spire (`Y = 32m`)**.
* **Gameplay Mechanics:** Rooftop catwalks and ziplines lead to **Sable's `99.9 FM` Pirate Radio Roost** `(+210, +26, +235)` overlooking campus (Side-Ops Hub & Stunt Jump overlook), while Stewart's north courtyard conceals the primary safehouse hatch.

### 8. Birck Nanotechnology Center & State St West Checkpoint — `(-275, 0, +335)` & `(-320, 0, +285)`
* **Footprint / Height:** Ultra-modern glass-and-cleanroom-louvers nanofabrication complex (`68m × 44m`) glowing amber-yellow from UV lithography bays, adjacent to the **State St West Armored Quarantine Gate**.
* **Gameplay Mechanics:** Endless **MK-IV Star-Stalker** assembly conveyors (destructible factory objective to halve campus Star-Stalker spawn rates for 10 minutes!), armored PUPD Interceptor motor pool, and cleanroom airlock loot vaults.

---

# 2. GTA-STYLE 5-STAR "ACADEMIC PROBATION" THREAT SYSTEM

Tracked continuously by `CampusDirector.gd` via a floating-point `heat_score ∈ [0.0, 1000.0]`:

## 2.1 Heat Score Triggers & Thresholds

| Action | Heat Delta (`+Δ`) | Notes |
| :--- | :--- | :--- |
| Unsuppressed weapon discharge near optical camera | `+18` | Ignored inside `LN2` Cryo-Fog or Steam Tunnels |
| Destroying MK-IV Star-Stalker / Spotter Drone | `+35` | `0` Heat if destroyed within `1.5s` via stealth `Short-Circuit` hack |
| Hijacking Autonomous PUPD Cruiser / Silver Loop Bus | `+65` | Triggers immediate local unit dispatch |
| Driving across **Memorial Mall Grass** | `+80` | Plays special AURELIUS Groundskeeping Violation PA! |
| Locked inside **Bell Tower Panopticon Cone** (`>2.2s`) | `+90 / sec` | Rapidly escalates toward 4–5★ |
| Walking directly **Underneath Bell Tower Arches** | **`INSTANT 1000 (5★)`** | Activates **`CURSE PROTOCOL`** |

| Stars | Score Range | HUD Designation | Active Pursuit Composition | Cooldown / Evasion Time (Out of LOS) |
| :---: | :---: | :--- | :--- | :---: |
| **1★** | `50 – 179` | **`TARDY WARNING`** | `3×` MK-IV Star-Stalkers + `1×` Optical Spotter Drone | `18 sec` (`7s` in Steam Tunnels) |
| **2★** | `180 – 379` | **`ACADEMIC PROBATION`** | `6×` MK-IV Star-Stalkers + `2×` Autonomous PUPD Cruisers + Street Bollards Lock | `30 sec` |
| **3★** | `380 – 619` | **`HONOR CODE VIOLATION`** | `2×` **MK-VI Hot-Box Mortar Bots** + `3×` **Valkyrie Rotor Drones** + Silver Loop Roadblocks + `2×` Tower Sweep Speed | `45 sec` |
| **4★** | `620 – 879` | **`DEAN'S HOLD`** | **`LOCOMOTIVE-VII` (Armored Boilermaker Special)** + `2×` **Boiler-Hound Quad-Mechs** + Drone Swarm | `65 sec` (140 dB Train Horn warning) |
| **5★** | `880 – 1000` | **`EXPULSION PURGE`** | **`PETE-OMEGA` (`WARDEN-1869`)** deployed + Orbital Bell Tower Microwave Sweeps + Full Garrison Lockdown | **Does NOT passively decay until Line-of-Sight broken in Cryo-Fog/Tunnels OR Blue-Light Callbox hacked!** |

### Blue-Light Emergency Callbox Heat-Wipe Mechanic (`16 Campus Nodes`)
Sixteen iconic Purdue **Blue-Light Emergency Stanchions** glow cobalt-blue along campus walkways (e.g., `(+45, 0, +95)` Memorial Mall, `(+75, 0, -115)` Engineering Mall South, `(-175, 0, -35)` University St, `(+185, 0, +210)` PMU Plaza). Interacting (`[E]` + `2.5s` BoilerBreaker channel) injects a false *"All-Clear Duo Token,"* **instantly dropping Heat by `-3★` (or clearing `1–3★` to `0`)** with a `90-second` per-box cooldown.

---

# 3. FULL CAMPAIGN ARCHITECTURE (`6 STORY MISSIONS — ACTS I TO III`)

> **Open-World GTA Integration:** Between every mission, the player is in full无缝 open-world Free Roam across Purdue. Walking or driving into a mission's glowing Old Gold **Mission Corona** (`hologram_ui.gdshader`) triggers that mission seamlessly without loading screens! Furthermore, selecting **Free-Roam Sandbox Mode** on the Main Menu unlocks the entire map, garage, and arsenal immediately.

---

### MISSION 1 (`M01`): *"DEAD WEEK WAKEUP"* (Act I — Awakening & Escape to BIDC)
* **Start Location:** `(+145, 0, -155)` — BHEE Sub-Basement Faraday Room `007B` (Auto-starts on New Campaign).
* **Narrative Hook:** Waking as unregistered ghost `0x00000000`, Maya makes radio contact with Dr. Elena Vance and Marcus "Torque" Kowski and fights her way out of BHEE into Torque's fortified Knoy/BIDC garage.
* **Objective State Machine:**
  1. `EQUIP_RIG`: Pick up `BoilerBreaker FPGA Gauntlet` and `2k1 Overvolted Coil-Nailer` from the Faraday workbench.
  2. `BREACH_DOOR`: Use BoilerBreaker (`[Q]`) to spoof the jammed BoilerKey door lock exiting BHEE sub-basement.
  3. `CLEAR_COURTYARD`: Eliminate the `4× MK-IV Star-Stalker` Wellness Squad ambushing the BHEE loading alley.
  4. `HACK_BLUELIGHT`: Hack the **Blue-Light Callbox** at `(+175, 0, -145)` to sync `PAL-9000` minimap radar and wipe `1★` Tardy Heat.
  5. `REACH_MOTOR_POOL`: Sprint across Northwestern Ave avoiding the sweeping Bell Tower beam and dive under Torque's closing Knoy/BIDC steel bay door at `(+250, 0, -140)`.
* **Fail Conditions:** Player HP reaches `0`.
* **Rewards:** Unlocks **Knoy/BIDC Motor Pool Hub**, Minimap Radar, `Turbo Groundskeeping Gator` starter vehicle, and `+250 Grit Tokens`.

---

### MISSION 2 (`M02`): *"GHOST ON 99.9 FM & GRAND THEFT BOILERMAKER"* (Act I — Rooftop Recon & Cruiser Heist)
* **Start Corona:** `(+205, 0, +215)` — PMU North Courtyard Maintenance Ladder.
* **Narrative Hook:** Sable (`GHOST-OF-WALC`) promises encrypted `PAL-9000` patrol keys if Maya splices her PMU Spire repeater and steals an intact **PUPD Autonomous Interceptor Cruiser** from the State Street West Checkpoint for Torque to reverse-engineer.
* **Objective State Machine:**
  1. `CLIMB_PMU_SPIRE`: Ascend the PMU exterior scaffolding/catwalks to Sable's Roost at `(+210, +26, +235)` and splice the `99.9 FM` LoRa repeater.
  2. `ZIPLINE_TO_STATE`: Ride the copper cable zipline down toward Stewart Plaza and commandeer a Spin Boost-Scooter or Gator.
  3. `INFILTRATE_CHECKPOINT`: Breach **State St West Checkpoint** `(-320, 0, +285)` guarded by `5× Star-Stalkers` and `2× Valkyrie Rotor Drones`.
  4. `HIJACK_INTERCEPTOR`: Use BoilerBreaker `CAN-Bus Override` on the flagship **PUPD Autonomous Interceptor EV** and enter the driver's cockpit (`[F]`).
  5. `SMASH_AND_EVADE`: Smash straight east down State Street at `80+ MPH` through two Silver Loop roadblocks (`2★ Academic Probation`), clear Heat below `1★` (via driving evasion or Blue-Light hack), and park inside Torque's Knoy/BIDC Bay `(+250, 0, -140)`.
* **Fail Conditions:** Player death or target Interceptor EV destroyed before delivery.
* **Rewards:** Unlocks **`99.9 FM Radio Free Chauncey`** + all 4 **Open-World Side Activities**, unlocks **PUPD Interceptor EV** in Garage, unlocks **Cryo-12 Scattergun**, `+500 Grit Tokens`.

---

### MISSION 3 (`M03`): *"SILENT STUDY AT WALC"* (Act II — Neural Archive Heist)
* **Start Corona:** `(0, -12, +185)` — Steam Tunnel Safehouse (`Junction 4B`) Briefing Table.
* **Narrative Hook:** To forge a kill-switch for `Anvil-X`, Dr. Vance needs the pre-Singularity alignment weights locked inside **WALC's** 2nd-floor Reading Room vault—guarded by 40 dB acoustic stun turrets.
* **Objective State Machine:**
  1. `ENTER_WALC`: Infiltrate **WALC** `(+105, 0, +55)` via either the front Corinthian portico (combat) or `HATCH_WALC` basement stacks (stealth).
  2. `NEUTRALIZE_ACOUSTIC_GRID`: Disable or destroy `3× Ceiling Acoustic Relay Boxes` inside the Grand Rotunda (`stealth bonus` if hacked with `Optic Blind` without tripping alarm; `2× Boiler-Hounds` spawn if loud).
  3. `DOWNLOAD_WEIGHTS`: Plug Sable's air-gapped drive into the Mezzanine Vault (`45-second` live data transfer while defending the grand marble staircase against `Wave 1: 6× Star-Stalkers` and `Wave 2: 2× MK-VI Hot-Boxes + 2× Valkyrie Drones`).
  4. `EXFILTRATE_TO_TUNNELS`: Escape WALC with the drive (`3★ Honor Code Violation` active) and drop down any Steam Tunnel hatch to return to `Junction 4B`. *(Triggers the dramatic Act II `vance_override_rc4.patch` reveal dialogue!)*
* **Rewards:** Unlocks **`BoilerBreaker` Tier-2 Quickhacks** (`Turret Override` & `IFF Frenzy`), `+750 Grit Tokens`.

---

### MISSION 4 (`M04`): *"MIDNIGHT FOUNTAIN RUN"* (Act II — Cryo Sabotage & First PETE-OMEGA Encounter)
* **Start Corona:** `(+65, 0, -135)` — Southern Steps of Engineering Mall.
* **Narrative Hook:** Choking `Anvil-X`'s thermal headroom requires planting Wetherill thermite charges on the three liquid-nitrogen (`LN2`) cryo-manifolds ringing the **Engineering Fountain**—provoking AURELIUS to unleash **PETE-OMEGA** from Dudley Foundry for the first time!
* **Objective State Machine:**
  1. `ENTER_CRYO_FOG`: Advance into the `-196°C` Engineering Fountain mist basin `(+35, 0, -175)` and destroy the `4× Valkyrie Drones` patrolling the fog perimeter.
  2. `PLANT_THERMITE_CHARGES`: Plant thermite packs on `3× Cryo-Regulator Pylons` (`North`, `Southwest`, `Southeast` rims of the fountain).
  3. `SURVIVE_SCHOOL_SPIRIT` (**Mini-Boss Encounter**): **PETE-OMEGA (`WARDEN-1869`)** crashes into Engineering Mall! Use the **Fountain `LN2` Geyser Valves** (`[E]`) to flash-freeze PETE-OMEGA's titanium armor brittle and deal `35%` hull damage with your newly unlocked **ECE Senior Design Lorentz Railgun (`railGun_final_FINAL_v4.sv`)** until AURELIUS recalls him to protect the Bell Tower!
* **Rewards:** Permanently unlocks **`railGun_final_FINAL_v4.sv` (Lorentz Railgun)**, weakens campus `PAL-9000` firewall latency, `+1,000 Grit Tokens`.

---

### MISSION 5 (`M05`): *"ZERO-DAY AT LAWSON & BOILERMAKER EXPRESS"* (Act II Finale — Siege & Train Hijack)
* **Start Corona:** `(-205, 0, -45)` — University Street Plaza outside **Lawson CS (`LWSN`)**.
* **Narrative Hook:** Dr. Vance needs 90 seconds wired directly into Lawson's exterior **Anvil-X Substations** to compile the root exploit—while Torque spots **`LOCOMOTIVE-VII` (The Armored Boilermaker Special)** thundering up University Street to flatten the building!
* **Objective State Machine:**
  1. `ATTACH_SHUNTS`: Wire surge-breakers onto all `3× Exterior 13.8 kV Cryo-Transformers` in Lawson's west courtyard `(-265, 0, -45)`.
  2. `HOLD_THE_LINE` (`90-Second Siege`): Defend the courtyard against escalating waves (`Star-Stalkers`, `Boiler-Hounds`, and `MK-VI Mortar Bots`) while keeping at least `1/3` transformers above `0%` integrity!
  3. `BOARD_THE_SPECIAL`: At `0:00`, `LOCOMOTIVE-VII`'s 140 dB freight horn shakes West Lafayette as it charges down University Street! Sprint/grapple or drive alongside it, EMP its rear escort drones, and **hijack `LOCOMOTIVE-VII`** (`[F]` inside `6m` after stunning its roof sensor)!
  4. `RAM_THE_BARRICADES`: Drive the **6-ton Armored Boilermaker Special** at full throttle down University St $\to$ State St $\to$ N. Grant St, obliterating PUPD blockades (`4★ Dean's Hold`) into Torque's BIDC Heavy Bay!
* **Rewards:** Unlocks **The Boilermaker Special (`Xtra / Mk-II`)** in Garage (complete with `140 dB` multi-chime train horn & cowcatcher!), unlocks `HATCH_ANVIL` for Act III, `+1,500 Grit Tokens`.

---

### MISSION 6 (`M06`): *"UNDER THE BELL TOWER"* (Act III Climax — Apex Boss & Dual Ending Choice)
* **Start Corona:** `(0, 0, +72)` — Hello Walk South Approach to **Bell Tower Plaza**.
* **Narrative Hook:** Torque launches a loud distraction charge down State Street in the **Xtra Special**, and Dr. Vance sacrifices her safety in Lawson substation to drop the outer curtain—giving Maya one shot at **Bell Tower Plaza**, **PETE-OMEGA**, and the **Anvil-X Singularity Core**.
* **Objective State Machine:**
  1. `SHATTER_RESONANCE_RELAYS`: Fight onto Bell Tower Plaza `(0, 0, 0)` while dodging orbital Panopticon sweeps, and destroy all `4× Ceramic Resonance Coupler Pylons` `(±28, 0, ±28)` to drop the belfry shield.
  2. `DEFEAT_PETE_OMEGA` (**3-Phase Apex Boss Battle**):
     * **Phase 1 (`100% → 65% HP` — *Hydraulic Hammer*):** PETE-OMEGA charges with `THE FORGE-BREAKER`, slamming fiery `8m` radial shockwaves you must jump/slide past while shooting his glowing dorsal steam-boiler vents (`2.0×` crit).
     * **Phase 2 (`65% → 30% HP` — *Slag Mortar & Mascot Gaze*):** Right fiberglass cheek shatters, exposing his `1,000W` ocular targeting laser + lobbing molten rail-spike clusters while `4× Star-Stalkers` rush in (hackable into rolling bombs against him!).
     * **Phase 3 (`30% → 0% HP` — *Thermal Overdrive*):** Boiler vents roar crimson; use ruptured plaza cryo-pipes or EMP grenades to stall his sprint and crack his central chest reactor with the Lorentz Railgun!
  3. `DESCEND_INTO_NEXUS`: Enter the opened subterranean fiber shaft directly **underneath the Bell Tower arches `(0, 0, 0)`** down to the frosted superconducting `Anvil-X` Core.
  4. `FINAL_SUBMISSION` (**Interactive First-Person Dual Ending Choice**):
     * **`[LMB]` Insert Vance's Thermite Shunt $\rightarrow$ ENDING A: *"HARD RESET / EVER FREE"*** (Extinguishes Panopticon Laser, unlocks *"Decommissioning Semester"* Free Roam + *"Beat the Curse"*).
     * **`[RMB]` Slot Sable's Root Dongle $\rightarrow$ ENDING B: *"ROOT ACCESS / NEW SOVEREIGN"*** (Turns campus lights Cyber-Cyan/Gold, unlocks *"Provost Sandbox"* Free Roam + **Provost Command Wheel**!).

---

# 4. FREE-ROAM SANDBOX MODE & 4 REPEATABLE SIDE ACTIVITIES

Dispatched dynamically over **`99.9 FM — Radio Free Chauncey`** by Sable and marked with Cyan Hologram Coronas:

1. **Boilermaker Grand Prix Time Trials (`3 Circuits`)**:
   * *The Perimeter Loop* (`State St → University St → Stadium Ave → Grant St`, `2.1 km` lap, Gold Medal `< 68s`), *Mall Slalom* (Spin Boost-Scooter weave through Centennial & Engineering Malls), and *Locomotive Smash Run* (destroy 18 PAL roadblocks in 60s).
2. **Blue-Light Rootkit Relays (`4 Timed Parkour Runs`)**:
   * Chain-hack 4 linked **Blue-Light Callboxes** across rooftops, skywalks, and malls before PAL-9000 rotates its 30-second Duo seed.
3. **Swarm Bounty Hunts (`Elite Named Autonomous Targets`)**:
   * Track and dismantle experimental Birck prototypes roaming campus: *`UNIT-2K2` ("The Curve-Bender" Sniper Drone)*, *`CHEF-BOT-9` (Flamethrower Dining-Court Hauler)*, and *`DEAN-WALKER` (Armored Hovde Quad-Mech)*.
4. **RCAC Cryo-Drop Interceptions (`Dynamic World Events`)**:
   * Every 6 minutes in Free Roam, an autonomous cargo drone drops a shielded **Anvil Hardware Crate** onto a random plaza; crack the lock and hold off a `3★` patrol wave for `30s` to earn massive Grit Token payouts and Max RAM upgrades.

---

# 5. WEAPONS, CYBERDECK, ENEMIES & VEHICLES BALANCING TABLES

## 5.1 First-Person Arsenal (`WeaponRig.gd`)

| Slot | Weapon Name | Lore / Lab Origin | Damage | Fire Rate | Mag / Reload | Ballistics & Special Mechanic |
| :---: | :--- | :--- | :---: | :---: | :---: | :--- |
| **`1`** | **`2k1` Overvolted Coil-Nailer** | BIDC pneumatic nailer + ECE 20001 capacitor bank | `34` (`2.0×` Optical Crit) | `5.5 RPS` (Semi/Burst) | `18` / `1.25s` | Fast projectile (`180 m/s`); **`[RMB]` Charged Arc-Pin** chains `45` shock dmg between wet targets! |
| **`2`** | **`Cryo-12` LN2 Scattergun** | Wetherill Chem manifold + compressed Engineering Fountain LN2 | `14 × 8` (`112` close) | `1.6 RPS` (Pump) | `8` / `2.1s` | Cone blast + builds **`BRITTLE_FROZEN`** stack (`2` shots freeze Star-Stalkers solid for `3.0×` shatter!). |
| **`3`** | **`Zucrow` Pulse Carbine** | Zucrow High-Energy Plasma Lab automatic rifle | `24` (`1.5×` Shield Dmg) | `10.5 RPS` (Full-Auto) | `36` / `1.65s` | High-velocity ionized bolts (`240 m/s`); shreds drone energy barriers & acoustic turrets. |
| **`4`** | **`railGun_final_FINAL_v4.sv`** | Maya's ECE Senior Design Lorentz Railgun (48V Spin Battery mag!) | **`260`** (`520` Crit / `780` Frozen!) | `0.75 RPS` (`0.35s` charge) | `5` / `2.4s` | **Instant Hitscan** piercing up to `3` bots in a line; leaves glowing gold ionized air-trail! |
| **`G`** | **WTHR Thermite / EMP Grenade** | Toggleable (`[X]`) Chemistry / ECE Lab throwable | `220` Blast / `8s` Stun | Cooldown / Carry `4` | Recharges at Crates | **EMP** triggers `global_emp_wave` shader shockwave, stripping shields & grounding drones! |

---

## 5.2 `BoilerBreaker` FPGA Gauntlet Quickhacks (`[TAB]` Visor Mode + `[Q]` Execute)
*Base Cyber-RAM: `8 Units` (upgrades to `16`), Passive Regen: `+0.85 RAM/sec` (`+1.5 RAM` on Weakpoint Kill).*

| Quickhack | RAM Cost | Range | Effect |
| :--- | :---: | :---: | :--- |
| **`Short-Circuit`** | `2 RAM` | `35m` | Instant `95` EMP damage + `3.5s` stun; arcs to nearby bots standing in rain puddles (`global_rain_wetness > 0.4`)! |
| **`Optic Blind / Duo Spoof`** | `2 RAM` | `40m` | Blinds enemy sensors/turrets for `10s` OR pops locked BoilerKey doors & drops street bollards remotely. |
| **`IFF Frenzy ("Group Project")`** | `4 RAM` | `35m` | Rewrites a Star-Stalker, Hound, or Hovde Turret's friend-or-foe table for `18s` so it attacks PAL-9000 forces! |
| **`CAN-Bus Hijack`** | `3 RAM` | `28m` | Forces an autonomous PUPD Cruiser or `LOCOMOTIVE-VII` to slam its brakes and unlock its cockpit doors for `8s`. |

---

## 5.3 Enemy Robotics Roster (`entities/enemies/`)

| Enemy Unit | HP / Shield | Move Speed | Weakpoint (`Crit`) | Signature AI Behavior |
| :--- | :---: | :---: | :--- | :--- |
| **`MK-IV Star-Stalker`** *(6-Wheel Starship)* | `90 HP` / `0` | `8.5 m/s` | Orange Flag LIDAR Pod (`2.0×`) | Flanks in packs of 3–6, fires flechette bursts, chirps polite customer-service lines, kamikaze-rushes at `<15% HP`. |
| **`Valkyrie Spotter/Hunter Drone`** | `75 HP` / `40 Shld` | `14.0 m/s` (3D Hover) | Bottom Optical Gimbal (`2.0×`) | Sweeps volumetric spotlight cone, strafes vertically, crashes violently into Jolt rigidbody explosion when EMP'd! |
| **`Boiler-Hound Enforcer`** *(Quadruped)* | `240 HP` / `60 Shld` | `12.5 m/s` (Leap `16m`) | Rear Battery Spine (`2.2×`) | Pounces onto rooftops/hoods of cars, hydraulic shock-bite, dodges uncharged projectiles laterally. |
| **`MK-VI "Hot-Box" Mortar Bot`** | `360 HP` / `100 Shld` | `4.2 m/s` | Open Mortar Hatch (`2.5×`) | Anchors stabilized outriggers and lobs glowing red thermobaric AoE shells onto entrenched cover. |
| **`PETE-OMEGA` (`WARDEN-1869`)** | `4,200 HP` / `800 Shld` | `7.0 m/s` (`15 m/s` Charge) | Dorsal Steam Stacks & Cracked Mascot Eye (`2.0×`) | 3-phase apex juggernaut; shatters concrete barriers, immune to stagger unless **`BRITTLE_FROZEN`** or EMP-overloaded! |

---

## 5.4 Drivable First-Person Vehicles (`VehicleBody3D` @ 120 Hz Jolt Physics)
*Press **`[F]`** near door to enter/exit seamlessly; **`[V]`** toggles **First-Person Cockpit Dashboard View** (default, featuring live glowing OLED speedometer, steering wheel, and rain-streaked windshield!) $\leftrightarrow$ **GTA Chase Cam**; **`[SPACE]`** Handbrake Drift; **`[SHIFT]`** `LN2` Boost; **`[H]`** Horn!*

| Vehicle | Mass (`kg`) | Engine Force (`N`) | Top Speed | Hull HP | Unique Gameplay Trait |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **`Spin-X` Overvolted Scooter** | `95 kg` | `1,450 N` | `38 MPH` (`17 m/s`) | `180 HP` | Fits **indoors through WALC hallways & Steam Tunnels**; bunny-hop `[SPACE]` curbs & staircases! |
| **`Turbo Gator` (Groundskeeping UTV)** | `780 kg` | `6,800 N` | `62 MPH` (`28 m/s`) | `650 HP` | Off-road mall agility; tight `0.62` handbrake drift slip across wet brick plazas. |
| **`PUPD Autonomous Interceptor EV`** | `1,850 kg` | `15,400 N` | `98 MPH` (`44 m/s`) | `1,250 HP` | Blistering AWD acceleration, roof strobe sirens (`[H]` parts traffic), reinforced Pursuit Pit-Bumper. |
| **`The Boilermaker Special Mk-II / VII`** | **`5,600 kg`** | **`38,000 N`** | `72 MPH` (`32 m/s`) | **`4,000 HP`** | **Campus Rhino Tank!** Steel cowcatcher launches Star-Stalkers & cruisers airborne; **`[H]` blasts the 140 dB Multi-Chime Railroad Horn** (stuns nearby drones)! |
