# Rest Stops & Shop: team report (2026-12-07)

User ask: *"Add each dining hall location and chic fil a, etc. as like rest stops where you can refuel and buy new weapons."*

## What shipped

- **22 rest stops**, placed at real Purdue locations, are mounted in the live world. The host log shows `[RestStops] mounted 22 rest stops` via `MATCH_MOUNTS` in `world/PurdueOneToOneWorld.gd`. Data comes from `data/reststops/stops.json`, which `gameplay/reststops/dev/build_stops.py` generates from `stops_content.py`, the Purdue dining API and OSM (`.tools/purdue_ref/dining_rest_stops.json`, `data/purdue/campus_osm.json`).
  - **Dining courts (5):** Ford, Wiley, Earhart, Hillenbrand, Windsor. Real station names are used as jokes (Ford "BoilerQ", Hillenbrand "Firewall/Clickbait", Earhart "Aviator Snacks", ...).
  - **Food hall (1):** Atlas Family Marketplace @ PMU, a mega stop. Its marquee shows the true stall count (13).
  - **Retail/brands (16):**
    - Chick-fil-A @ **Frieda Parker Hall** (closed-Sundays gag, mobile-order line skip)
    - Starbucks at PMU, MSEE and Winifred Parker
    - On-the-GO! @ Lawson, Pete's Za @ Tarkington, 1bowl @ Meredith, Sushi Boss @ South Hall
    - Panera and Qdoba @ Meredith South, Au Bon Pain @ WALC
    - The Burrow **Pop-Up** @ Cary Quad, Famous Frank's @ Cary Knight Spot
    - Shen Ye @ Harrison Grill, Jersey Mike's @ Frieda Parker, Saxbys @ Armstrong
  - **Dropped as closed or unverifiable:** Scoops + Sweets (coordinator decision), Freshens, Third Street Market, Boiler Bistro, Java House.
- **Per-stop gameplay** (`gameplay/reststops/`):
  - **Capture:** reuses HackableTerminal (`OccupationNode.gd`). States go out on `EventBus.rest_stop_state_changed`.
  - **Safe zone:** 20 m, with robot repulsion and knockback (`SafeZone.gd`).
  - **Heal and refill:** per-stop heal styles (instant, slow shield, shareable slices, HoT/overheal, cleanse), with a per-player cooldown that syncs to the owner (`HealStation.gd`).
  - **Respawn point, clerk NPC:** clerks have 8 shuffled barks each, sent through `AudioDirector.bark` with subtitles (`ClerkNPC.gd`).
  - **Hunger meter and raids:** `HungerDirector.gd`. Match spawns the raid enemies from our signals and pays out.
  - **CityBus fast travel** between captured stops (`CityBus.gd`). The bus-stop shelter snaps to the nearest curb.
  - **Circuit Workbench mods.**
  - **BlueLightCallbox** is a 750 BB revive/respawn beacon. **KnoyGarageBay** is an armor and heavy-ammo bay.
- **Economy:** `ShopService.gd`, `PerkService.gd`, `ShopCatalog.gd`, `data/reststops/{items,perks,mods}.json`.
  - **Purchase flow:** the client calls `rpc_id(1)`. The host validates proximity (≤25 m), stock, the per-stop tier cap and Boiler Bucks (`Match.try_spend_bb`). It spends before granting through WeaponRig and refunds on failure.
  - **Perks:** 22 perks (meals and to-go items).
  - **Prices** are synced with Weapons' `catalog.gd` tiers.
  - **Skins:** `weapon_skins` meta is keyed by weapon id, per the Weapons request.
- **Storefronts:** procedural builders in `gameplay/reststops/storefronts/`: DiningCourtFront, BrandFront, HfsRetailFront, FoodHallFront, BusStopProp, MapIconBuilder and StorefrontKit. They include signage, awnings, a neon OPEN sign, menu boards, counters, tables, string lights and map icons. All art is original and evokes each brand without copying logos.
- **Placement:**
  - **Builder:** picks the real building entrance, hard-rejects candidates where the building's own footprint intrudes into the storefront zone, and uses the full campus OSM.
  - **Mount:** a deterministic `RestStopGeo.facade_push` safety net, plus curb snapping for bus stops.
- **Shop UI** (`ui/shop/ShopMenu.tscn`):
  - weapon cards with rarity colors, house-special badges, Chef's Choice, a stat compare against the equipped weapon, tier picker, flavor text and Boiler Bucks prices
  - tabs for perks and to-go (with USE), ammo and armor, CityBus, and mods at the Workbench
  - witty refusal copy
  - Chakra Petch font via `FeStyle.font()`

## Files (all owned)
`gameplay/reststops/*.gd` (RestStopSystem, RestStop, RestStopGeo, SafeZone, HealStation, ClerkNPC, OccupationNode, HungerDirector, CityBus, RestStopInteractable, ShopService, PerkService, ShopCatalog), `gameplay/reststops/storefronts/*.gd`, `gameplay/reststops/dev/{build_stops,stops_content,probe_buildings}.py`, `gameplay/reststops/CONTRACT.md`, `gameplay/mounts/reststop_mount.gd`, `ui/shop/{ShopMenu.gd,ShopMenu.tscn,ShopStyle.gd,ShopData.gd}`, `data/reststops/{stops,items,perks,mods}.json`, `entities/interactables/{BlueLightCallbox,KnoyGarageBay}.{gd,tscn}`, `tests/pve/reststops/*`.

## Verification (real runs, `--audio-driver Dummy`)
| Check | Result |
|---|---|
| `python gameplay/reststops/dev/build_stops.py --check` | `stops: 22 errors: 0` |
| test_purchase_flow (insufficient funds, success, host validation, refunds, tier cap, proximity) | 362 passed, 0 failed |
| test_perk_service | 90 / 0 |
| test_shop_ui_flow | 80 / 0 |
| test_capture_state, test_raid_hunger, test_heal_cooldowns, test_citybus_travel, test_mount_build, test_placement_safety | PASS (see the note on the exit crash below) |
| storefront_gallery `--stops=all` (headless) | `PASS: storefront gallery built 22 stops` |
| Real world, in-world capture of 22 stops (`tests/pve/reststops/capture_world_reststops.ps1`) | 0 failures. Logs: `build/logs/reststops/capture_world_*.log`, `world_placement_report.md` |
| LAN `tools/run_lan_test.ps1 -Players 2` | client PASS. The host crashed on exit (see Known gaps) |

Logs are in `build/logs/reststops/` (`final_run_all.txt`, `run_all_r4.txt`, `placement_safety.txt`).

## Screenshots (inspected)
- **Storefront gallery:** `build/logs/reststops/shots/storefront_<id>_{front,angle,front_night}.png` and `retail_*.png`.
- **In-world:** `shots/world_<id>_{front,aerial}.png` for all 22 stops, at 1920x1080. I inspected ford, chickfila_frieda_parker, pmu_food_hall, wiley and earhart after the fixes.
- **Shop UI, 1080p:** `shots/ui_{ford_weapons,ford_unaffordable,ford_supplies_declined,chickfila_weapons,chickfila_perks,chickfila_sunday,wiley_weapons,ford_workbench_mods,ford_citybus}.png`.

## Known gaps (honest)
1. **Exit crash (Audio):** `-1073741819` on process exit in some runs, for example after test_raid_hunger reports PASS and on the LAN host. The bisect traced it to MusicDirector, which has no `_exit_tree` cleanup of its AudioStreamGenerator decks. It is triggered when our stops call `set_music_state('rest_stop')`. Routed to Audio (`reststops_to_audio_exit_crash.md`).
2. **Perk stats with no consumers yet:** `fall_dmg`, `reload`, `fire_rate` and `gadget_recharge` are written to the player but not read by Combat or Weapons yet.
3. **Network paths tested with fakes only:** the live 2-peer shop and perk RPC paths are covered by fakes in unit tests. The real-world LAN run mounts the stops but does not script a purchase.
4. **World props in patios:** trees, lamps and terminals stand inside patios at several stops (hillenbrand, winifred, petes_za, chickfila). I asked the Map team to honor keep-outs (`reststops_to_world_patio_keepout.md`, helper `RestStopSystem.get_keepout_rects()`).
5. **Parked bus seen only in the numbers:** captures run in the OCCUPIED state, which hides the parked bus. Curb placement was checked numerically: 10 stops snap to the road; the other 12 fall back to a fixed spot 30–65 m from a road.
6. **Build cost:** each storefront takes about 250–560 ms to build under Vulkan. It happens once at load (headless is 8–20 ms warm).
7. **Cosmetic:** the queue is cosmetic, the respawn price isn't discounted, and very long weapon names are ellipsized on cards. The respawn kiosk used to stand in front of the menu board. It has been moved to the patio edge at local (±9.5, 0, 8), and the tests pass (`run_all_r5.txt`). The recapture showing the move is waiting on the shared capture lock.
8. **Debug flags:** `--no_reststops` (user arg in reststop_mount.gd, an early return) and the `RESTSTOPS_BISECT` env flags are inert unless set. They are kept for future bisects.
9. **Data choices:** The Burrow is really an event space, so it is presented as a pop-up stand. Scoops + Sweets was dropped.

## Polish round 2 (coordinator visual feedback, 2026-12-07)
- **Sign keep-out cone** (|x|<=6, 0<=z<=10 in front of the sign and menu board): none of our props stand in it anymore.
  - The capture terminal moved to the -X patio edge, the respawn kiosk to the +X edge.
  - Heal and workbench are pushed sideways to z>=7 so they clear the dining-court decor (the Ford smoker clip is fixed).
  - The Hillenbrand finish-line arch now spans the patio entrance at z=15.
- **Status label:** about 1/3 the old size, billboarded, shown only within 8 m of the local player, and anchored 0.6 m above the terminal. The large map-icon label shows only beyond 35 m.
- **New procedural props:**
  - capture terminal: angled screen with an emissive state colour, base ring and Purdue gold trim
  - respawn kiosk: cyan cross with a gold frame
  - Circuit Workbench: procedural "MODS" circuit screen
- **World props in sign cones** (Map team): RestStopSystem.get_keepout_rects() now also returns kind "sign". eststops_to_world_patio_keepout.md is updated.
- **Match objective labels** stack up at PMU: eststops_to_match_objective_labels.md.
- **Re-verification:**
  - Soak: 9 tests x5, 45/45 exit 0, 0 crashes, run twice (soak_polish5.txt, soak_polish6/). With Audio's fix in, the exit crash no longer reproduces.
  - Headless gallery: 22 stops.
  - Full 22-stop world recapture: 0 failures (capture_world_20261207_095654.log). One earlier attempt crashed at Vulkan init while 4 other Godot instances were running and saved nothing. The cause is unproven; it looks like GPU contention.
  - After my final tweaks I recaptured ford, wiley and hillenbrand (capture_world_20261207_101005.log).
  - Prop close-ups: shots/props_closeup_{terminal,kiosk,workbench}.png.
- **Inspected fronts:** chickfila, pmu_food_hall, ford, hillenbrand (me); wiley, windsor, earhart (core).
- **Remaining:**
  - The Chick-fil-A respawn kiosk overlaps patio chairs slightly.
  - World trees and lamps in patios wait on Map.
  - Status labels can't be seen in captures because there is no local player.
