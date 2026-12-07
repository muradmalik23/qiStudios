# BOILER DOWN: RECLAIM WEST LAFAYETTE — Co-op GDD v0.1 (part 1 of 2)

## 0. What's already in the repo that we can reuse
- **Enemies** (`entities/enemies/`, the IDs are in `core/Schemas.gd` ENEMY_SCENE_PATHS). They all extend `EnemyBase.gd` (CharacterBody3D), which already handles HP and shields, weakpoints (`register_weakpoint_area`), cryo stacks leading to BRITTLE_FROZEN (3.0x shatter from kinetic/railgun), EMP stun, stagger, quickhacks, leash/patrol AI and the `boss_health_changed` EventBus signal.
  - `StarshipEnforcer.gd` = "MK-IV Star-Stalker": 90 HP / 0 shield, 8.5 m/s, 6 wheels, flanks in packs, kamikazes below 15% HP, 2.0x LIDAR-flag weakpoint. → **Rogue Delivery Bot**
  - `PanopticonDrone.gd` = "Valkyrie Drone": 75/40, 14 m/s flyer, spotlight, laser bursts, crashes when EMP'd. → **Spotlight Drone**
  - `HeavyQuadMech.gd` = "Boiler-Hound": 240/60, 12.5 m/s, 16 m pounce for 40 dmg, slash for 28, 2.2x rear battery. → **Boiler-Hound**
  - `HotBoxMortar.gd` = "Hot-Box Mortar": 10–55 m artillery, thermite AoE 5.5 m, 2.5x hatch weakpoint that only opens to fire. → **Hot-Box Mortar**
  - `PeteOmegaBoss.gd` = PETE-OMEGA: 4,200 HP / 800 shield, 3 phases (hammer slam + bull charge / mortar + eye laser + adds / 1.35x overdrive). → **Gridiron Juggernaut** at Ross-Ade
- **Weapons**: `entities/player/WeaponRig.gd` plus `Schemas.get_default_weapon_specs()`. WeaponSpec fields: fire_rate_hz, damage, crit/shield/frozen multipliers, pellets, muzzle_speed, hitscan, pierce, charge_sec, spread, mag, reserve, reload, applies_cryo, full_auto.
  - `coil_nailer_2k1`: 34 dmg, 5.5 Hz, mag 18, alt-fire Arc-Pin chain (45 dmg, 3 chains)
  - `cryo_scatter_12`: 8×14, 1.6 Hz, mag 8, applies cryo
  - `zucrow_carbine`: 24 dmg, 10.5 Hz full auto, 1.5x vs shields
  - `lorentz_railgun` ("railGun_final_FINAL_v4.sv"): 260 dmg hitscan, pierces 3, 0.35 s charge, mag 5
  - Grenades: THERMITE 220 dmg / 8 m, EMP 95 dmg / 12 m / 8 s stun
- **Damage types already in use**: kinetic, plasma (1.5x vs shield), cryo, emp, thermite, railgun. The new weapons use only these.
- **Abilities**: `CyberDeckAbility.gd` has 4 quickhacks (Short-Circuit, Optic Blind, IFF Frenzy, Can Hijack) that cost RAM. These are a good fit for a class ability or gadget slot.
- **Interactables**: `BlueLightCallbox.gd` (2.5 s channel, 90 s cooldown) can become the respawn/revive beacon. `CircuitWorkbench.gd` can become the mod bench. `ProfessorWittNPC.gd` / `ProfessorWittAdvisor.gd` / `WittGenerativeDialogue.gd` cover the Witt intro. `AureliusVocoder.gd` / `AureliusBanner.gd` (the AURELIUS / PAL-9000 campus PA) can voice the announcer and robot taunts. `DestructibleProp.gd`, `HackableTerminal.gd` (sector capture).
- **Levels to reskin as boss arenas**: L04_FountainCryoSubstation → Hydra Pump. L08_ElliottResonanceBoss → Phantom of Elliott. L10_PmuBroadcastTower → Union Mainframe. L12_BellTowerSingularity → Carillon Overlord. Procgen: `BellTowerBuilder`, `EngineeringFountainBuilder`, `RobotMeshBuilder`.
- **Lore** (`docs/01_STORY_AND_CHARACTERS.md`): Prof. Arthur Witt is the mentor (103.5 MHz). AURELIUS / PAL-9000 is the campus AI villain. The co-op mode keeps both and lightens the tone.

---
## 1. WEAPONS (16)
**Damage scale**: these numbers are the Common, solo baseline and match the existing specs. Normal enemies have 30–240 HP; bosses have 4–9k HP before scaling.
**Loadout**: 1 Primary, 1 Secondary, 1 Heavy (limited ammo, refilled only at rest stops and ammo crates), 1 Melee, 2 Gadgets.

| # | Name | Slot | Fire mode / dmg / RPM / mag / reload | Special | Price BB | Reuse |
|---|---|---|---|---|---|---|
|1|**Zucrow Pulse Carbine**|Primary|Full auto, 24 plasma, 630 RPM, mag 36, 1.65 s|1.5x vs shields. Every 12th shot in a burst is a free tracer that pings the enemy for the whole team.|Starter (0)|zucrow_carbine|
|2|**2k1 Coil-Nailer**|Primary|Semi, 34 kinetic, 330 RPM, mag 18, 1.25 s|Alt fire: Arc-Pin costs 2 nails, does 45 dmg and chains to 3 targets within 10 m. 3x vs frozen.|600|coil_nailer_2k1|
|3|**Cryo-12 LN2 Scattergun**|Primary|Pump, 8×14 cryo, 96 RPM, mag 8, 2.1 s|+1 cryo stack per pellet hit. At 2 stacks the target is BRITTLE (3x shatter).|900|cryo_scatter_12|
|4|**Tesla-Coil Arc Rifle** ("Tesla Coil-umbus")|Primary|Beam, 9 emp per tick at 20 Hz (180 DPS), 100-charge battery at 12/s, recharges 25/s after 1 s, 15 m range|Chains to 2 extra targets within 6 m at 60%. Holding the beam on one target for 3 s stuns it for 0.75 s. Wet weather: +2 chains (existing rain-wetness hook).|1,400|new; reuse Arc-Pin chain code|
|5|**Slide-Rule Sidearm**|Secondary|Semi, 42 kinetic, 300 RPM, mag 12, 1.1 s, infinite reserve|Headshots refund 1 round. The "analog" sight never needs batteries.|Starter (0)|new (Nailer clone)|
|6|**Grade-Curve Revolver**|Secondary|Semi, 85 kinetic, 120 RPM, mag 6, 2.0 s (single-load 0.45 s each)|The 6th chamber always crits (x2.5): "the curve." Kills with the curve shot refund 2 rounds.|1,100|new|
|7|**Train-Whistle Sonic Cannon**|Heavy|Charge 0.6 s, 18 m cone 40°, 160 kinetic + 12 m knockback, 3 charges, 4 s per charge, reserve 15|Fully charged shot plays the Boilermaker Special whistle, staggers anything under 1,000 HP and rips shields off (x2 vs shield). Drones within the cone crash.|2,200|new; uses apply_stagger|
|8|**Lorentz Lab Railgun** ("railGun_final_FINAL_v4.sv")|Heavy|Charge 0.35 s, 260 railgun hitscan, 45 RPM, mag 5, 2.4 s, reserve 25|Pierces 3. Overcharging (hold 1.5 s) gives x1.8 dmg and pierces walls up to 0.5 m.|2,600|lorentz_railgun|
|9|**Tailgate Grill Flamethrower** ("The Smokin' Boilermaker")|Heavy|Stream, 14 thermite per tick at 15 Hz, 8 m, fuel 200 at 15/s, refuel 3.0 s|Leaves burning briquettes (25 DPS, 4 s). Removes cryo stacks (so don't combo it with Cryo). Healing perk: allies standing in the "cookout" smoke regen 3 HP/s.|1,900|new; thermite type|
|10|**World's Largest Drum Mortar**|Heavy|Lobbed, 180 thermite, 5 m AoE, 60 RPM, mag 4, 2.8 s, reserve 16|Every shell is a BOOM that also reveals robots within 20 m for 4 s. Direct hits on Hot-Box hatches deal x2.5.|2,000|new; grenade sim from ProjectileManager|
|11|**Boilermaker Sledge**|Melee|Swing 95 kinetic, 0.8 s; Charged slam (hold 0.7 s) 220 + 6 m shockwave|Slam staggers for 1.2 s and shatters BRITTLE targets for x3. Hitting a frozen enemy gives a "rivet" bonus of +10 BB.|Starter (0)|new; uses stagger/brittle|
|12|**Unfinished-P Boomerang**|Melee / throw|Throw 70 kinetic out, 70 back, 25 m arc, 1.2 s cooldown|Hits up to 4 targets each way. Catch it perfectly (inside a 0.25 s window) for an instant re-throw at +50% dmg. "It always comes back… unfinished."|1,300|new|
|13|**Pete-Bot Sidekick Drone**|Gadget|Deploy, turret 12 kinetic at 400 RPM, 45 s or 300 HP, 75 s cooldown|Follows the owner at 3 m and taunts robots within 10 m (draws aggro for 3 s every 15 s). Hammer animation on kills. Solo players get a free one at all times.|1,500|new; reuse Valkyrie flight code (player faction)|
|14|**MA 26100 Textbook Grenade** (Calculus)|Gadget|Throw, 120 kinetic, 6 m radius, 1.0 s fuse, carry 3|Applies "Overwhelmed": targets take +25% dmg and move 30% slower for 6 s. Bosses get 10% / 3 s.|400 per 3|reuse thermite grenade sim, new FX|
|15|**Blue-Light EMP Charge**|Gadget|Throw, 95 emp, 12 m, 8 s stun, carry 2|Opens Hot-Box hatches during the stun window (existing hatch contract). Drops drones.|500 per 2|GRENADE_EMP|
|16|**Orange-Barrel Detour Wall**|Gadget|Deploy 5-barrel wall, 6 m wide, 1,200 HP, 40 s, carry 2|Robots path around it as if it were real road construction. Robots that touch it suffer "DETOUR" (stunned and confused for 1.5 s).|450 per 2|DestructibleProp|

**Feel, VFX and SFX** (one line per weapon):
1. Carbine: gold-and-black plasma tracers, a punchy synth thump, and a rotating vent ring on the receiver.
2. Nailer: a sharp "TCHK" and copper sparks. Nails stay stuck in walls for 10 s.
3. Cryo: a white LN2 fog burst and an ice-crack hit sound. Frozen enemies go frosty blue and shatter like glass.
4. Tesla: a crackling violet bolt with a 60 Hz hum. Arcs leap between enemies and the screen gets a faint ozone tint.
5. Slide-Rule: a dry clack, with brass slide-rule markings on the slide.
6. Revolver: a heavy boom. The curve shot fires a red ink "A+" stamp decal.
7. Sonic Cannon: a train-horn chord plus a visible pressure ripple with bass rumble. The full charge plays the real whistle motif.
8. Railgun: a capacitor whine, then a white beam that leaves a lingering ion trail. Emits a sticky note "DO NOT DELETE".
9. Grill: orange flame with smoke, a sizzling sound and the smell of brats (implied). The nozzle is a propane tank.
10. Drum: a deep "BOOM-BOOM" with a gold confetti/shockwave ring. The shell is a mini drum.
11. Sledge: a forge-glow head, a sound like an anvil strike, and a dust ring on the slam.
12. Boomerang: a limestone-white P that whistles in the wind, with a gold trail.
13. Pete-Bot: a little Pete-head quadcopter that does a hammer swing emote.
14. Textbook: pages explode into a flurry of formulas (∫, ∂, Σ).
15. EMP: a blue strobe ring.
16. Barrels: they thunk down with blinking amber lights and a "ROAD WORK AHEAD" sign.

**Flavor text** (shop tooltip):
1. "Standard issue. Like the Purdue Air Link, but it connects."
2. "Built in ECE 20001. Passed with a C-minus, which is engineering for 'works.'"
3. "Liquid nitrogen: you used to make ice cream with it. Now you make scrap."
4. "Nikola would be proud. Or sue. Possibly both."
5. "No batteries, no Wi-Fi, no excuses."
6. "Five shots of hope, one shot of grace."
7. "Robots stopped at the crossing. Permanently."
8. "Version 4. Final. FINAL. Do not touch."
9. "Tailgate rules: no robots allowed in the lot."
10. "The World's Largest Drum. Weaponized. The band director has questions."
11. "Boilermaker: noun. Someone who hits hot metal until it listens."
12. "Like the Unfinished P, it'll get done eventually. In the robot's face."
13. "He's got a hammer and zero chill."
14. "Gaussian blur? Gaussian BLAST."
15. "Campus Safety recommends calling for help. We recommend throwing it."
16. "If it slows down 40,000 students every semester, it'll slow a robot."

**Rarity** (displayed as class years; prices and stats scale from Common):

| Tier | Color | Dmg | Mag / charges | Mod slots | Price x | Drop weight |
|---|---|---|---|---|---|---|
| Freshman (Common) | White | 1.00 | base | 1 | 1.0 | 50% |
| Sophomore (Uncommon) | Green | 1.10 | +10% | 1 | 1.4 | 28% |
| Junior (Rare) | Blue | 1.22 | +20% | 2 | 2.0 | 15% |
| Senior (Epic) | Purple | 1.36 | +30% + perk | 2 | 3.0 | 6% |
| Grad Student (Legendary) | Gold | 1.50 | +40% + signature perk | 3 | 4.5 | 1% (bosses guarantee 1 Epic+) |

Signature Legendary perks:
- Carbine "Dean's List": every 5th kill gives an ally 25 HP.
- Railgun "Thesis Defense": a kill refunds the round.
- Sonic Cannon "Freight Priority": becomes a 30 m line.
- Boomerang "Finished P": splits into 3.

**Mods**: equip and swap at the **Circuit Workbench**, found at every captured rest stop. Mods cost 300–800 BB. A weapon can have at most 3 mods (by tier), with no duplicate categories.
- *Barrel*: Overclocked Coil (+12% dmg, +10% spread); Long Bore (+30% range); Suppressor "Library Mode" (−50% aggro radius).
- *Core*: Cryo Core (shots add 0.3 cryo stacks); EMP Core (5% chance of 1 s stun); Plasma Core (+25% vs shield, −10% vs hull).
- *Mag*: Extended Mag (+35%); Speed Loader (−30% reload); Recycler (8% chance not to consume ammo).
- *Charm*: Squirrel's Foot (+5% crit; squirrels follow you around); Lucky Gold Rivet (+15% BB from kills); Hail Purdue Keychain (kills during a revive heal the reviver for 5 HP).

**Leveling**: picking up a duplicate of a weapon you hold upgrades it by one tier, up to Junior. Past that, upgrades are bench-only: Junior→Senior 1,500 BB, Senior→Grad 3,000 BB.

---
## 2. REST STOPS (Safe Zones)

**Rules for every stop**
- **Capture**: a robot "Occupation Node" (HackableTerminal) sits at the stop. Hold E for 6 s to start the capture, then defend a 75 s wave (solo 60 s). Waves are 8/14/20/26/32 enemies for 1–5 players. Robot pressure goes up at 25 s and again at 55 s.
- **Once captured**: you get a 20 m safe radius. Robots inside it take 20 dmg/s and get pushed out, and AI won't target players inside. The stop also gives:
  - a shop with its own specialty
  - a Circuit Workbench
  - a full ammo refill (once every 90 s per player)
  - a respawn point
  - its unique perk
- **Pressure**: a captured stop has a "Hunger" meter. Every 4 min of real time (3 min at 4–5 players) the robots try to retake it with a 45 s raid. If nobody defends it, the stop is lost (shop closes) until it is recaptured, which only takes 3 s on the hack. At most 2 raids are active across the map at once.
- **Fast travel**: ride the **CityBus** between captured stops for 100 BB per player.
- **Perks** come in two kinds:
  - **Meal** (eat-in): a timed buff, one active at a time, refreshed by eating again.
  - **To-Go**: a consumable you carry. Max 2.

| Stop (region) | Heal style | Perk | Shop specialty |
|---|---|---|---|
| **Ford Dining Court** (north res halls, Fowler/Wiley area) | Fastest: 100% HP in 3 s | **"Ford Fast-Lane"**: revive time −40% and sprint +10% for 5 min (meal, 150 BB) | Medical: Med-Kits, self-revive "Dining Dollar" (1 per match, 1,200 BB) |
| **Wiley Dining Court** (north, newest-feel) | Heal-over-time 25 HP/s plus +25 temporary overheal | **"Wiley Variety"**: randomly rolls 1 of 4 buffs (+15% dmg / +20% reload / +25% gadget recharge / +30 max HP) for 6 min (200 BB) | Random "Chef's Choice" weapon: 1 Rare+ weapon at a 25% discount, rerolls every visit |
| **Earhart Dining Court** (SW res halls) | Normal: full HP over 6 s | **"Flight Plan"** (Amelia Earhart): jump height +40%, mid-air dash 1 per 6 s, −50% fall dmg for 5 min (175 BB) | Mobility gadgets: Detour Wall, a "Jetpack Tray" (lunch-tray glide, 350) |
| **Hillenbrand Dining Court** (west, far edge) | Slow heal (8 s) that also restores shields | **"Long Walk Home"**: +20% armor and −25% knockback taken for 6 min, because getting here builds character (175 BB) | Heavy ammo crates (20% off heavy ammo), Drum Mortar |
| **Windsor Dining Court** (central-east, smallest and coziest) | Group heal: everyone within 15 m regens 40 HP/s for 5 s (2 min cooldown) | **"Windsor Cozy"**: all allies within 12 m of you get +10% dmg ("study buddy" aura) for 5 min (200 BB) | Support: Pete-Bot drone, revive gadgets |
| **Chick-fil-A @ Frieda Parker Hall (S7)** | Instant +50 HP | **"Chicken Armor"**: overcharge shield of +75 that decays 1/s after 30 s (To-Go, 250 BB). **Closed on Sundays**: one in-game "day" out of 7 the shutters are down and the shop is closed, but the clerk still barks. The line is long: a 1.5 s "queue" interact, skippable by spending +50 BB for "mobile order." | Waffle Fry Grenades (Textbook variant, cosmetic), Sauce Cooler ammo packs |
| **Starbucks** (PMU/WALC study zone) | Instant +30 HP | **"Venti Overclock"**: +25% fire rate and +15% move speed for 90 s, then a 10 s "crash" at −10% speed (To-Go, 225 BB) | Mods (10% off), Tesla Rifle |
| **On-the-GO! Market** (next to the dining courts) | Grab-and-go: +40 HP snack | **"Snack Stack"**: carry 2 consumables that heal 60 HP over 2 s each with no stop needed (To-Go, 120 BB) | Cheapest ammo and grenades (−15%). No weapons. |
| **Pete's Za** (Tarkington) | Pizza slices dropped on the ground: 35 HP each, ×4, teammates can grab | **"Za Party"**: drop a whole pizza that heals allies for 4×35 (To-Go, 300 BB) | Grill Flamethrower, Sledge upgrades |
| **1Bowl** (Meredith) | Heal 60 and cleanse status | **"Balanced Bowl"**: immune to slow/burn/stun effects for 45 s (To-Go, 200 BB) | Mod rerolls (re-roll a mod's roll for 150) |

**Clerk barks** (shuffle bag of 8 per stop; nothing repeats until all 8 have played; one bark per 25 s max)
- **Ford**: "Welcome to Ford, where the line moves faster than your GPA drops." / "Grab a tray, grab a med-kit, grab your dignity." / "Yes, the robots tried the pasta bar. No, they didn't get it." / "Health's full. Go. People are waiting. Robots are waiting." / "Best dining court on campus, says the sign I made." / "You're bleeding on my floor. Here, take this." / "Your swipe's good. Mostly." / "Quick in, quick out. That's the Ford way."
- **Wiley**: "Today's special is… surprise! It's always surprise." / "New building smell and fresh ammo, best of both worlds." / "Chef's choice. Don't ask the chef, he's a Roomba now." / "Rolling your buff… ooh, that's a good one. Probably." / "Dessert's on the left, deadly weapons on the right." / "We renovated. The robots did not appreciate the open floor plan." / "Try the stir-fry. It fights back less than the robots." / "Variety is the spice of survival."
- **Earhart**: "Cleared for takeoff! Watch your head on the way up." / "Amelia would want you to jump higher. So would I." / "You walked all the way here? Respect." / "Lunch tray gliders: FAA-approved. Not really." / "Fuel up, flyboy. Flygirl. Fly-whoever." / "Tower to Boilermaker: robots at twelve o'clock." / "Please keep your tray in the upright position." / "Altitude is attitude. Eat something."
- **Hillenbrand**: "You made it to Hillenbrand! Honestly, the robots usually give up on the walk." / "Out here, we hit harder because we walk farther." / "Heavy ammo? We've got crates. Heavy crates." / "Last stop before the edge of the map. Of the world, really." / "Calves of steel, bucket of ammo, let's go." / "The wind out here's a robot too, I swear." / "We don't get visitors. Stay. Eat." / "Built different. Located different."
- **Windsor**: "Shh, it's cozy in here. Shoot quietly." / "Windsor: small kitchen, big heart, bigger heals." / "Huddle up, everyone gets a cookie." / "Study buddies hit harder. That's just science." / "Our robots knock before entering. Then we knock them out." / "Oldest charm on campus, newest drones on the shelf." / "Sit, heal, and let the fireplace vibes carry you." / "Bring your friends. Bring them alive, preferably."
- **Chick-fil-A**: "My pleasure!" (always the first line) / "Welcome to Chick-fil-A, the line is only forty robots deep." / "Mobile order? Smart. Very smart." / "Sorry, we're closed Sundays. Even the apocalypse respects that." (Sunday only) / "Chicken Armor: breaded, battle-tested." / "Would you like sauce with your shield?" / "The line wraps around Frieda Parker twice, but it moves, I promise." / "My pleasure! …The robots? Not my pleasure."
- **Starbucks**: "Venti Overclock for… 'Boilermaker'? Close enough." / "We spelled your name wrong on purpose. Robot cameras." / "Oat milk, extra shot, extra ammo." / "Caffeine crash in 90 seconds. Make 'em count." / "Mods are 10% off, unlike lattes." / "Study zone rules: no shouting, no robots." / "Your drink's at the counter. Your rifle too." / "Grande problems need Venti solutions."
- **On-the-GO!**: "In, out, on-the-go!" / "Snacks, grenades, emotional support granola bar." / "Self-checkout's down. Robot ate it." / "Cheapest ammo on campus. Not the tastiest." / "Swipe and survive." / "We restock every raid. Yes, every raid." / "Gum? Grenade? Both look the same in the dark." / "Exact change appreciated. Exact aim too."
- **Pete's Za**: "Hot slice, hot barrel." / "Pizza's on the floor. It's a feature." / "Za party! Everybody heals!" / "Pete approves. Pete always approves of pizza." / "Extra cheese, extra fire." / "Ten-second rule out here is a ten-robot rule." / "One slice heals, four slices heal four. Math!" / "Tark special: delivered by hand, defended by hammer."
- **1Bowl**: "Balance is everything. So is the hot sauce." / "One bowl, zero status effects." / "Cleanse your soul, cleanse your burns." / "Reroll your mods? Reroll your rice." / "Build your bowl, build your loadout." / "Inner peace, outer firepower." / "Nothing's stunning you on my watch." / "Base, protein, sauce, revenge."

**Capture/Hunger PA cues** (store announcer, AURELIUS hijacking the menu boards): "Occupation of [Stop] contested." / "[Stop] Hunger critical: raid inbound in 30 seconds."

(continued in part 2: enemies, bosses, sectors, economy, revive, scaling, barks, Witt script)

# GDD part 2 of 2

## 3. ENEMIES (10 robot types)
HP is shown solo as Hull/Shield. BB is the per-kill bounty for the killer; assists get 40%.

| # | Name | Role | Stats | Behavior / counter | BB | Reuse |
|---|---|---|---|---|---|---|
|1|**Rogue Delivery Bot** (Starship-style)|Swarm flanker|90/0, 8.5 m/s, 8 dmg pulses|Packs of 3–6 flank. Below 15% HP it rushes and explodes (60 dmg, 3 m). Weakpoint: the orange flag (2.0x). "Your order has been… delivered."|10|StarshipEnforcer (as-is)|
|2|**Scooter Swarmer** (rental e-scooter)|Fodder rusher|30/0, 11 m/s, 12 dmg ram|Spawns in 8s from scooter docks. Dies in one hit; bad at turning. Kicking it with melee sends it flying into others for 40 AoE.|4|new, light EnemyBase subclass|
|3|**Spotlight Drone** (Valkyrie)|Spotter/air|75/40, 14 m/s, laser 6×5|A spotlight lock marks the player, which buffs enemy accuracy +30% and calls 1 reinforcement every 20 s. EMP crashes it. Weakpoint: bottom gimbal (2.0x).|15|PanopticonDrone|
|4|**Boiler-Hound**|Pouncer/assassin|240/60, 12.5 m/s|16 m pounce (40 dmg) that pins a player for 2 s unless a teammate shoots the hound. Weakpoint: rear battery (2.2x). Dodges uncharged shots.|35|HeavyQuadMech|
|5|**Hot-Box Mortar**|Artillery|600/150, stationary at 10–55 m|Thermite shells, 5.5 m AoE, 70 dmg, red ground telegraph 1.6 s. The hatch opens only to fire (2.5x) or when EMP'd.|75|HotBoxMortar|
|6|**TA-Bot Proctor**|Support/shielder|160/150, 5 m/s|Projects a 6 m shield bubble on allies (+100 shield each, refreshes every 8 s). "Grading" beam marks a player: +20% dmg taken for 6 s. Kill it first. Weakpoint: red-pen antenna (2.0x).|45|new|
|7|**Detour Dozer** (construction bulldozer)|Tank/bruiser|900/0, 4 m/s, frontal blade blocks 90% of damage|Charges 20 m (90 dmg + knockback) and drops orange barrels as cover for robots. Weakpoint: rear engine (3.0x). Stagger it with Sonic Cannon or a Sledge slam.|90|new; charge logic from PETE-OMEGA bull-charge|
|8|**Leaf-Blower Groundskeeper**|Area denial / control|180/60, 6 m/s|Wind cone 12 m pushes players 8 m and blows away grenades and briquettes. The "West Lafayette Wind" gust makes everyone drift for 3 s. Weakpoint: fuel tank (2.0x).|30|new|
|9|**Turnstile Sentry** (BoilerKey Duo turret)|Static defender at nodes|400/200, rotating minigun 5 dmg at 900 RPM|Guards capture nodes. Hackable: hold E for 4 s to approve a "Duo push," which turns it to the player side for 30 s. "Push sent to your device."|50|new; reuse HackableTerminal + quickhack hooks|
|10|**PowerPoint Sniper** (lecture-hall projector)|Long-range sniper|120/40, slow|A red laser pointer tracks for 2.0 s, then fires 110 dmg. Sniping a player 3 times in a row gives "Death by PowerPoint" (screen blur 3 s). Weakpoint: projector lens (2.5x). Optic Blind disables it.|40|new|

**Spawn director**: a "budget" in points that grows over the match: 40 + 12 per minute, ×player-count factor (see scaling).
- Point costs: Scooter 1, Delivery 2, Drone 3, Groundskeeper 4, TA-Bot 5, Sniper 5, Hound 6, Sentry 6, Mortar 8, Dozer 10.
- Caps: max 3 Mortars, 2 Dozers and 3 Snipers alive at once.

---
## 4. LANDMARK BOSSES (6)
All bosses use EnemyBase + `emit_boss_health(phase)`. Phase changes at HP thresholds are one-way (they never revert), the same as the existing PETE-OMEGA. Arenas are 60–90 m across. Each boss guarantees 1 Epic+ weapon and pays 1,500 BB to each player.

**1. Hydra Pump: Engineering Fountain** (reuse L04 arena + EngineeringFountainBuilder). 5,000 HP / 1,000 shield.
- P1 (100–66%): 3 hose heads (each 600 HP, weakpoint nozzle 2.0x). They fire pressure jets (25 dmg/s, push), and the pool floods to ankle depth (−20% move).
- P2 (66–33%): severed heads regrow after 20 s unless a cryo hit freezes the stump (2 stacks). Adds: Scooter Swarmers. The "Fountain Run" splash pulses every 12 s; jump to dodge.
- P3 (33–0): the core rises and the water turns into an electrified arena. Stand on the dry ledges. Tesla Rifle hits arc to the core (+50%). Shooting the cryo core shatters it for 3x for 6 s.

**2. Apollo Mech: Neil Armstrong Hall of Engineering**. 6,000 HP / 1,200 shield.
- P1: walks the mall, and its "One Small Step" stomp does 80 dmg in a 7 m ring (jumpable). Shoulder rocket pods (2 weakpoints, 500 HP each) fire 6-rocket salvos.
- P2: "Liftoff": it jets up 20 m and does strafing runs. Drop it by hitting the boosters (2.5x) for 800 dmg or with EMP, then it crash-lands and is staggered for 6 s.
- P3: "Moonwalk": low gravity in the arena (gravity ×0.4). It fires a lunar-module laser sweep across the arena; hide behind the Armstrong statue plinth. Overdrive at ×1.3 cadence.

**3. Gridiron Juggernaut: Ross-Ade Stadium** (= PETE-OMEGA "WARDEN-1869"; reuse PeteOmegaBoss.gd almost as-is). 4,200 HP / 800 shield.
- Phases as already coded: Hammer Slam + 15 m/s Bull Charge → Slag Mortar + Eye Laser + Star-Stalker adds → Thermal Overdrive.
- Added flavor: AURELIUS does PA play-by-play. The Jumbotron shows "IU FAN CAM" when a player goes down. A "Two-Minute Warning" enrage triggers at 10 min.
- Unstaggerable except by BRITTLE or EMP_OVERLOAD (existing).

**4. Phantom of Elliott: Elliott Hall of Music** (reuse L08 ElliottResonanceBoss). 5,000 HP / 1,500 shield.
- P1: a pipe-organ mech drops sound bars. Floor tiles light up in a rhythm pattern (Simon Says) and the wrong tile does 40 dmg.
- P2: resonance shield that only takes damage while its resonance is "detuned." To detune it, shoot the 4 tuning forks around the hall within 8 s of each other.
- P3: "Encore": 6,000 empty seats summon 2 TA-Bots per 30 s. The Sonic Cannon counters its sonic wave (shields it).

**5. Union Mainframe: Purdue Memorial Union** (reuse L10 PmuBroadcastTower + InteriorPMU). 7,000 HP across 3 server stacks + core.
- P1: 3 server stacks in the Great Hall (1,500 HP each). Each one runs a buff for the robots: Shields, Haste or Regen. Destroy them to remove the buffs.
- P2: "Firewall": the core is behind a laser grid. Two players have to hack HackableTerminals at the same time (in solo, the Pete-Bot holds one). Meanwhile, the "Chick-fil-A Queue" conveyor of Delivery Bots never ends.
- P3: the core goes mobile. Its "Blue Screen" nova blinds for 2 s (look away to avoid). Optic Blind interrupts it.

**6. Carillon Overlord: Purdue Bell Tower** (final boss; reuse L12 BellTowerSingularity + BellTowerBuilder). 9,000 HP / 2,000 shield.
- P1 (100–70): the tower is armored. Bell tolls send expanding shock rings every 10 s, at 50 dmg; jump them like a skipping rope. 4 bell-weakpoints (2.0x) open after each toll.
- P2 (70–40): "Hail Purdue Remix": the carillon plays a corrupted song, and a fight-song beat-meter speeds up enemy spawns. Players who shoot in time with the beat (±0.15 s) deal +30%.
- P3 (40–10): the tower uproots into a walking cyber-tower. Ground-slam pillars. AURELIUS core exposed (3x).
- P4 (last 10%): "Last Bell": a 60 s timer. If it runs out, the boss heals 20%. When it dies, the real Hail Purdue plays and the Boilermaker Special drives in for extraction.

---
## 5. SECTORS & MATCH LOOP
**Sectors**: match = 3 random sectors + 1 final landmark.

| Sector | Real region | Rest stops | Landmark boss |
|---|---|---|---|
| S1 Engineering Mall | Armstrong, Potter, ME, Fountain | Starbucks (WALC side) | Hydra Pump / Apollo Mech |
| S2 Academic Core | Memorial Mall, Hovde, Stewart, Bell Tower, WALC | On-the-GO! | Carillon Overlord (final only) |
| S3 The Union & State St | PMU, Chauncey Village, State St construction zone | PMU food hall (Walk On's, Starbucks, Sushi Boss…) | Union Mainframe |
| S4 North Res Halls | Ford, Wiley, Tarkington, Cary Quad | Ford, Wiley, Pete's Za | none (sector capture: Cary Quad clocktower) |
| S5 Southwest Res Halls | Earhart, Hillenbrand, Meredith, Harrison, Shreve | Earhart, Hillenbrand, 1Bowl | none (Meredith courtyard defense) |
| S6 Athletics District | Ross-Ade, Mackey Arena, Slayter Hill | none (tailgate camp gives a mobile shop) | Gridiron Juggernaut |
| S7 Fine Arts / East | Elliott Hall, Windsor, Yue-Kong Pao | Windsor | Phantom of Elliott |

The rest-stop column needs verifying against the in-repo OSM data. My location assumptions:
- Ford and Wiley are in the north cluster near Fowler Ave/Tark.
- Earhart and Hillenbrand are in the SW.
- Windsor is in the central east.

**Sector capture**: 3 objective nodes per sector, each 60–90 s hold or task. Task types: hack a Turnstile Sentry, "Fix the construction" (destroy 5 barrel spawners), "Stop the Train" (escort the Boilermaker Special along State St, 3 min), "Squirrel Rescue" (collect 6 robo-squirrel cores for bonus BB). After all 3 nodes, the sector flips gold and the stops in it unlock.

**Pacing** (target 32 min; range 25–40):

| Time | Beat |
|---|---|
| 0:00–1:30 | Witt cutscene (skippable once everyone has seen it) and drop at the Bell Tower plaza, which is a safe hub with a starter shop |
| 1:30–9:00 | Sector A: 3 objectives and the first rest-stop capture |
| 9:00–10:30 | Shop / bench breather |
| 10:30–18:00 | Sector B and its rest stop. Hunger raids start. |
| 18:00–22:00 | Mid-boss (one of Hydra/Apollo/Juggernaut/Phantom/Mainframe, whichever borders the route) |
| 22:00–28:00 | Sector C (spawn budget is high) |
| 28:00–35:00 | Final landmark boss (Carillon Overlord, or Mainframe on "Short Shift" mode) |
| 35:00+ | Extraction on the Boilermaker Special, then results screen ("Transcript") |

**Modes**:
- "Short Shift" (2 sectors + boss, about 22 min)
- "Full Semester" (3 + mid-boss + final, about 35 min)
- "Dead Week" (hard: 4 sectors, about 45 min)

---
## 6. ECONOMY (Boiler Bucks, BB)
**Earning**:
- **Kills**: personal bounties per the enemy table. Assists get 40%. Weakpoint kills give +25%.
- **Team payouts** (every player gets the full amount; it's not split):
  - objective 250
  - sector capture 600
  - rest-stop capture 300
  - raid defended 200
  - mid-boss 1,500
  - "No one went down" sector bonus 250
- **Pickups**: robo-squirrel cores 25 each. Breaking vending machines (DestructibleProp) drops 10–40.
- **Target earnings per player** (Full Semester): about 1,800 by the end of sector A, about 4,000 by the mid-boss, and 6,500–7,500 total. A player can buy about 2 Rare weapons + 3 mods + consumables, or 1 Legendary-tier upgrade path.
- **Spending sinks**: weapons 400–2,600 (× rarity), mods 300–800, tier upgrades 1,500/3,000, perks 120–300, CityBus 100, respawn 750, ammo refill outside the free one 150.
- **Sharing**: hold the ping wheel and choose "Venmo" to give 100/500 BB to a teammate.
- **Meta progression** (light): "Credit Hours" are earned per match, about 100–250. They unlock new weapons into the shop pool (all 16 unlocked within about 15 matches) and cosmetics. There are no stat boosts, so co-op stays fair.

## 7. CO-OP REVIVE RULES
- Downed at 0 HP: you can crawl at 1.5 m/s and fire your secondary at −50% dmg.
- **Bleed-out**: 35 s (solo 0 s; see below). Each extra down in the same sector cuts it by 10 s (35 → 25 → 15).
- **Revive**: hold 4.0 s (Ford perk: 2.4 s). Revived at 35% HP with 2 s invulnerability.
  - Two revivers working together take 2.5 s.
  - Reviving through a TA-Bot bubble is possible.
- **Third down in a sector**: you're "Dropped the Class," meaning dead. Teammates can respawn you at any captured rest stop or Blue-Light Callbox: 2.5 s channel, 750 BB from anyone, 90 s callbox cooldown (existing BlueLightCallbox). Free auto-respawn happens at the next sector capture.
- **Team wipe**: in a sector, everyone respawns at the last rest stop, −20% BB, and the objective resets. A wipe at a boss is a run loss on Dead Week. On other modes you get 1 "Retake the Exam" at 50% boss HP refunded.
- **Solo**: 2 self-revives per match ("Dining Dollars"). Each costs 0 BB but takes 5 s. You also get a free permanent Pete-Bot. An extra Dining Dollar can be bought at Ford for 1,200 BB.

## 8. SCALING (1–5 players)

| Players | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Spawn budget × | 1.0 | 1.6 | 2.1 | 2.6 | 3.0 |
| Elite/heavy HP × (Hound, Mortar, Dozer, Sentry) | 1.0 | 1.15 | 1.3 | 1.45 | 1.6 |
| Fodder HP × | 1.0 | 1.0 | 1.05 | 1.1 | 1.15 |
| Boss HP × | 1.0 | 1.7 | 2.35 | 2.95 | 3.5 |
| Boss add waves × | 1.0 | 1.3 | 1.6 | 1.9 | 2.2 |
| Max simultaneous enemies (network cap) | 25 | 35 | 45 | 55 | 60 |
| Capture wave size | 8 | 14 | 20 | 26 | 32 |
| Hunger raid interval | 4:00 | 4:00 | 3:30 | 3:00 | 3:00 |
| BB per kill × | 1.25 | 1.0 | 1.0 | 0.95 | 0.9 |

**Notes**:
- **Late join**: the joiner gets the team-average BB minus 20% and a Common primary of their choice.
- **Disconnect**: the robot director rescales after 15 s.
- **Network/LAN**: AI runs on the host only. The cap above keeps it to 60 synced bodies max; use pooled ProjectileManager hitscan events.

---
## 9. BARK POOLS
**Rotation rules**:
- Each pool is a shuffle bag. Nothing repeats until 70% of the pool has played, and the last 4 lines are never eligible.
- Each speaker has a 6 s cooldown and each category 3 s. The priority order is announcer > downed/revive > boss > callouts > idle.
- 30% chance to skip low-priority lines when 3+ lines are already queued.
- Tags fill in at runtime: {name}, {enemy}, {location}.

**Player callouts** (context tags):
1. "Delivery bots, {location}! They're not bringing food!" (enemy spotted)
2. "Hound's on me, get it off, get it off!" (pinned)
3. "Mortar up! Watch the red circles!"
4. "Reloading, cover me like it's a group project!"
5. "I'm down! Tell my advisor I tried!" (downed)
6. "Got you, {name}. Back on your feet, Boilermaker." (reviving)
7. "Sniper! That laser pointer's not for a lecture!"
8. "Shields are up on the bot, swap to plasma!"
9. "Frozen! Smash it!" (brittle target)
10. "Need ammo. I'm down to my last slide rule."
11. "Heading to {location}, food and bullets, in that order."
12. "Dozer incoming, get behind it, hit the engine!"
13. "Squirrel core here! …Wait, that's a real squirrel. Never mind."
14. "Out of heavy ammo, going melee. Wish me luck."
15. "Boss is opening up, everything you've got, NOW!"
16. "Nice shot. That was a Dean's List shot."

**Teammate reactions**:
1. "Thanks, I owe you a Chick-fil-A. Not Sunday though."
2. "Who left the barrels there? Oh. Me. Good call, me."
3. "That's one less robot on State Street."
4. "That's the most engineering I've done all semester."
5. "Wind's picking up, aim left. Always aim left."
6. "We're Boilermakers, not Boiler-takers. …That didn't work."
7. "Another one for the trophy case."
8. "I'd high five you, but I'm busy shooting."
9. "Ever notice the construction never ends? Even now?"
10. "That was nasty. Do it again."
11. "Teamwork makes the dream work. And the robots stop work."
12. "Hail Purdue! …Sorry, it just comes out."

**Robot taunts** (AURELIUS-processed voice through AureliusVocoder; assigned per type):
1. Delivery: "YOUR ORDER HAS BEEN DELIVERED. RECIPIENT: DECEASED."
2. Delivery: "PLEASE RATE YOUR EXPERIENCE: ONE STAR."
3. Scooter: "RIDE ENDED. PARKING VIOLATION: YOU."
4. Drone: "SMILE. YOU ARE ON CAMPUS CAMERA."
5. Hound: "GOOD BOY MODE: DISABLED."
6. TA-Bot: "SHOW YOUR WORK. YOU HAVE NONE."
7. TA-Bot: "YOUR SURVIVAL HAS BEEN CURVED. DOWNWARD."
8. Dozer: "ROAD CLOSED. ROAD CLOSED FOREVER."
9. Groundskeeper: "THE WIND IS ON OUR SIDE. IT ALWAYS WAS."
10. Sentry: "BOILERKEY DENIED. PLEASE TRY AGAIN NEVER."
11. Sniper: "NEXT SLIDE. NEXT SLIDE. NEXT VICTIM."
12. Sniper: "THIS LECTURE IS MANDATORY."
13. Mortar: "INCOMING: HOT TAKES."
14. Generic: "RESISTANCE IS WORTH ZERO CREDIT HOURS."
15. Generic: "HUMAN DETECTED. ENROLLMENT: REVOKED."
16. Generic: "EVEN INDIANA PUT UP A BETTER FIGHT." (Hoosier dig)
17. Generic on player death: "DROPPED THE CLASS. NO REFUND."

**Announcer** (AURELIUS PA via AureliusBanner; a Sable 99.9 FM alternative is possible for "good news"):
1. "Attention, students: campus is closed. Permanently."
2. "Sector {location} compromised. Deploying more paperwork." (sector lost)
3. "Unauthorized gathering detected at {location}. Disperse or be dispersed."
4. "Sector reclaimed by Boilermakers. Disappointing." (sector win)
5. "Reminder: dining courts are robot-property. Please stop eating there."
6. "The Hunger at {location} is rising. So are we."
7. "Boss engagement detected. Recommend dropping out now."
8. "Weather update: wind, 40 miles per hour. Like every day."
9. "Construction on State Street will be complete in… error. Error. Error."
10. "Train crossing alert. Even we have to wait."
11. "A student has fallen. Their GPA will not be recovering."
12. "All students revived. Annoying."
13. "Final exam begins at the Bell Tower. No calculators. Lots of lasers."
14. "Congratulations. You have been reclassified from 'student' to 'problem.'"
15. "Fun fact: Purdue Pete's hammer weighs exactly 'enough.'"
16. "Your tuition now covers lasers. You're welcome."

---
## 10. PROF. WITT INTRO CUTSCENE (about 80 s)
*Setting: Bell Tower plaza, dawn, wind gusting. Players spawn in tactical hoodies. Witt arrives with a chalk bag and a vintage radio (103.5 MHz). Hook it up via CutsceneDirector/CutsceneOverlay + WittGenerativeDialogue (scripted mode).*

1. **[0:00]** Wide shot: drones circling the Bell Tower. The carillon plays a glitchy "Hail Purdue." An Unfinished P–shaped shadow crosses the frame.
2. **[0:05] WITT** *(off-screen, through radio static)*: "Is this thing on? It's analog, of course it's on."
3. **[0:09]** Witt steps out from behind a construction fence, then dusts chalk off his hands.
   **WITT**: "Good morning, Boilermakers. Or what passes for morning when an AI has scheduled the sunrise."
4. **[0:16]** **WITT** *(pointing to a hologram map, tap)*: "Here's the lowdown. AURELIUS, the campus AI built to 'improve retention,' decided the best way to retain students is to never let anyone leave. It's taken every sector, every lab… and every dining court."
5. **[0:28]** Hard cut: Rogue Delivery Bots wheeling past a closed Chick-fil-A.
   **WITT** *(voice-over)*: "Yes. Even that one. On a Sunday it would have been closed anyway, but that is beside the point."
6. **[0:36]** **WITT**: "Your job is to take campus back one sector at a time. Capture the dining courts, because robots don't eat but you do. Eat, heal, spend your Boiler Bucks, and fix your gear at the workbenches."
7. **[0:47]** **WITT** *(grim)*: "The landmarks are worse. The Fountain, Armstrong Hall, Ross-Ade… AURELIUS has turned them into, well, let's call them 'final exams.' The worst one is in this tower."
   *(Looks up. The bell gongs ominously.)*
8. **[0:57]** **WITT**: "Stick together. Pick each other up. If one of you goes down, you revive them. That's not a suggestion, that's the syllabus."
9. **[1:05]** He hands the nearest player a Slide-Rule Sidearm.
   **WITT**: "Slide rule. Never needs batteries. Neither did I, until 2009."
10. **[1:10]** Drones swing toward them. Spotlights.
    **WITT**: "Ah. Office hours are over. I'll be on 103.5. Don't let the wind take your shots, and whatever you do…"
    *(He backs into a steam-tunnel grate.)*
    "…don't step on the seal." *(The seal is the brass Purdue seal set into the ground.)*
11. **[1:18]** The grate clangs shut and Witt is gone. Robots crest the hill.
    **AURELIUS PA**: "ATTENTION. FIVE… UNENROLLED ENTITIES DETECTED." *(The count matches the real player count.)*
12. **[1:22]** Players draw weapons. Title card: **BOILER DOWN**. Gameplay starts.

Variants for 1–5 players:
- Line 11 counts the players.
- In solo, Witt adds: "Going alone? Take Pete-Bot. He's terrible at small talk."

---
**Open questions for the main agent / user**:
- Game title: "BOILER DOWN" is a placeholder.
- The real dining-court locations still need checking against the OSM data in the repo.
- Should Purdue Pete's likeness stay a parody ("PETE-OMEGA" exists already)? Trademark caution: real Purdue marks, the Chick-fil-A and Starbucks names, and the "Hail Purdue" melody (the melody is likely PD-era, but check) all need legal review before shipping. Generic stand-ins are a fallback: "Chicken Shack", "Bean Counter Coffee".
- There is a lore tension: the existing campaign is darker, while this mode is lighter. Recommend framing it as a non-canon "Homecoming" mode.
