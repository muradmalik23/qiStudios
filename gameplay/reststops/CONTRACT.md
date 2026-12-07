# REST STOPS & SHOP — internal team contract (v1)

Lead: reststops team lead. Read `docs/pve/ARCHITECTURE.md`, `docs/pve/TEAM_BRIEF_COMMON.md`, `docs/pve/GDD.md` §2/§6/§7 first.
Team-owned paths (ARCHITECTURE §9): `gameplay/reststops/**`, `ui/shop/**`, `entities/interactables/BlueLightCallbox.gd(.tscn)`,
`entities/interactables/KnoyGarageBay.gd(.tscn)`, `data/reststops/**`, `gameplay/mounts/reststop_mount.gd`, `tests/pve/reststops/`.
**Never** edit anything else. Need something from another team → write `docs/pve/requests/reststops_to_<team>_<topic>.md` and use a guarded fallback.

Rules recap: no new `class_name` (use `const X := preload("res://...")`); every file parses at all times; Godot CLI always
`--audio-driver Dummy`; `--headless` for logic; import/capture locks (`.tools\import.lock`, `.tools\capture.lock`, create atomically
with `New-Item -ItemType File`, delete in finally); logs → `build/logs/reststops/`; no commits; sounds only via `AudioDirector`
(guard: `get_node_or_null("/root/AudioDirector")`, if missing skip silently); all gameplay mutations host-only
(`multiplayer.is_server()`), clients send `rpc_id(1, "request_*")`.

## 1. World coordinates
`world/osm/purdue_osm_1to1.json` origin = Bell Tower lat 40.4272802, lon −86.9140682; 1 unit = 1 m; +X east, −Z north.
```
x = (lon - (-86.9140682)) * 84740.0827
z = -(lat - 40.4272802) * 111132.0
```
`RestStopGeo.gd` (core owns) implements `latlon_to_world(lat, lon) -> Vector2(x, z)` and `ground_y(world, xz) -> float`
(tries `world.get_terrain_height(xz)` / `/root/Terrain`-style APIs if present, then a physics ray down on layer 1 from y=400, else 0.0).
Map team may extend the playable bounds beyond the current OSM bbox (Hillenbrand x≈−1078 is outside the old −992 bound) — place anyway.

## 2. Scene layout (created by `gameplay/mounts/reststop_mount.gd` on host AND clients, deterministic names)
```
World/Systems/RestStops            (RestStopSystem.gd — Node3D; RPC hub; owns registry, Hunger, CityBus, Shop service)
  ├─ ShopService                   (ShopService.gd — Node; host-authoritative purchases; RPC endpoints)
  ├─ PerkService                   (PerkService.gd — Node; meal/to-go perk state per peer; applies to player)
  ├─ HungerDirector                (HungerDirector.gd — Node; hunger meters, raid scheduling, max 2 raids)
  ├─ CityBus                       (CityBus.gd — Node; fast travel)
  └─ Stops/<stop_id>               (RestStop.gd — Node3D at entrance, basis: local +Z = outward from building)
       ├─ Storefront               (built by a storefront builder; pure visuals + static collision)
       ├─ OccupationNode           (capture terminal; HackableTerminal.tscn instance if loadable, else fallback interactable)
       ├─ SafeZone                 (Area3D r=20 m)
       ├─ HealStation              (interactable)
       ├─ Clerk                    (ClerkNPC.gd — procedural NPC + barks + "Shop" interactable)
       ├─ Workbench                (mods tab of the shop; interactable)
       ├─ BusStop                  (CityBus sign/interactable)
       ├─ Respawn                  (Marker3D, group "respawn_point", meta stop_id)
       └─ MapIcon                  (Label3D billboard above roof + group "map_marker")
```
Node paths must be identical on all peers so RPCs resolve. Stops are created in `stops.json` order; names = `stop_id`.

## 3. Data files (`data/reststops/`)
- `stops.json` — `{ "version":1, "stops":[ {id, display_name, short_name, kind: dining_court|brand|hfs_retail|food_hall|cafe,
  sector, lat, lon, building, entrance_xz:[x,z] (optional override), facing_deg (optional), heal:{style, ...}, perk_id,
  shop:{specialty, discount:{category:pct}, stock:[item_ids], weapons:[weapon_ids]}, closed_sundays:bool, queue_sec,
  mobile_order_bb, signage:{title, subtitle, colors:{primary, secondary, accent, neon}, awning:"stripes|solid|none",
  style:<builder style key>}, menu_board:[lines], barks:[8 strings], source} ] }`
- `items.json` — shop catalog: weapons (by weapon id, base price from GDD §1), ammo refills, armor/shield refill, gadgets,
  consumables (Med-Kit, Dining Dollar), services (respawn 750, CityBus 100, ammo refill 150). Each `{id, name, category,
  price, slot?, weapon_id?, tier?, flavor, icon_color, effect:{...}}`.
- `perks.json` — perk definitions `{id, name, kind: meal|to_go, price, duration_sec, effects:{stat: value}, flavor}`.
- `mods.json` — GDD §1 Mods (barrel/core/mag/charm), prices 300–800, + upgrades Junior→Senior 1500, Senior→Grad 3000, reroll 150.

## 4. Key APIs (implemented by the named owner; everybody else calls them guarded with has_method)
### RestStopSystem.gd (core)
```
static func find(tree_or_node) -> Node                    # returns World/Systems/RestStops or null
func get_stop(stop_id:StringName) -> Node
func get_stops() -> Array                                  # RestStop nodes
func get_stop_data(stop_id) -> Dictionary                  # stops.json entry
func get_open_stops() -> Array                             # state == open
func nearest_open_stop(pos:Vector3) -> Node
func get_respawn_transform(pos_hint:Vector3) -> Transform3D   # nearest captured stop respawn (Match uses on wipe)
func get_player_node(peer_id:int) -> Node                  # World/Players/<peer_id> or group "player" w/ peer_id
func local_peer_id() -> int
signal stop_state_changed(stop_id:StringName, state:StringName)   # mirrored to EventBus.rest_stop_state_changed if present
signal raid_started(stop_id:StringName, pos:Vector3, budget:int)   # Match/WaveDirector hook
signal raid_ended(stop_id:StringName, defended:bool)
signal capture_wave_requested(stop_id:StringName, pos:Vector3, duration:float, budget:int)   # Match/WaveDirector hook
```
### RestStop.gd (core)
States: `&"occupied"` (robots hold it; shop closed) → `&"capturing"` (hold-E 6 s on OccupationNode, then 75 s defend; solo 60 s)
→ `&"open"` → (`&"raided"` during a Hunger raid; shop stays usable but heal disabled) → `&"occupied"` if raid lost
(recapture hack 3 s); `&"closed"` = Chick-fil-A on Sunday (capturable, shop closed, clerk barks the Sunday line).
Synced via `RestStopSystem` RPC `_sync_stop_state(stop_id, state, progress)` (reliable, call_remote from host) +
full snapshot to late joiners (`request_snapshot`).
```
var stop_id:StringName; var data:Dictionary; var state:StringName; var capture_progress:float; var hunger:float (0..1)
func is_open() -> bool                     # state in [open, raided]
func is_shop_available() -> bool           # open/raided and not closed
func get_respawn_transform() -> Transform3D
func is_point_safe(pos:Vector3) -> bool    # within 20 m and state open/raided
func host_set_state(state:StringName)      # host only
```
Safe zone: robots (group `"enemy"` or `"enemies"`) inside 20 m of an open stop take 20 dmg/s (`apply_damage(20*dt, &"emp", self)`)
and get pushed out (velocity/position nudge); players inside get meta `in_safe_zone=true` + group `"in_safe_zone"`
(Enemies team asked to skip targeting them).
### Heal station (core) — style per stops.json `heal.style`: `instant` (amount), `fast` (full over sec), `hot` (hp/s + overheal),
`slow_shield` (full hp+shield over sec), `group` (radius regen), `slices` (pizza pickups), `cleanse`. Per-player cooldown
(default 20 s heal, 90 s free ammo refill, GDD). Calls `player.heal(amount, overheal)` / `player.add_shield(x)` guarded;
fallback: set `hp` directly clamped to `max_hp`.
Cooldown sync: after every `host_use` the host sends the user `_rpc_cooldowns(heal_left, ammo_left)` (seconds left, not
clock times) and, for `group`/`slices`, `_rpc_station_cd(left)` to everyone; the join snapshot carries active slices +
station cooldown. On clients `heal_cooldown_left(peer)` / `ammo_cooldown_left(peer)` answer locally for
`peer == multiplayer.get_unique_id()` (0 for other peers).
### Interaction gate + mobile order (core)
`RestStop.host_handle_interact(kind, peer)` is reachable from any peer (`RestStopSystem.request_interact`), so every kind
except `capture` (Occupation Node range-checks itself) requires an existing, alive player within 6 m of the part
(heal kiosk / respawn kiosk) or, for `mobile_order`/other kinds, within 25 m of the safe center or 6 m of the clerk.
Refusals: `{ok:false, reason:"too_far"|"dead"|"invalid"}`.
`RestStop.host_mobile_order(peer)` is the single mobile-order path (alive + distance gated, charges `mobile_order_bb`).
**The clerk queue (`queue_sec`) is client-side cosmetic**: the server does not enforce waiting in line before opening the
shop UI, and ShopService purchases are not gated on it. Paying for a mobile order only skips the local queue.
### Respawn
`RestStopSystem.has_respawn_point()`; `get_respawn_transform(pos_hint)` falls back to `data/purdue/poi.json` `spawn`
(Bell Tower plaza, grounded) when nothing is captured. Economy routes respawn purchases through
`RestStopSystem.host_respawn_teammate(payer:int, target:int, stop_id, charge:=true) -> {ok, text, reason[, target]}`
(payer must exist, be alive and within 25 m; 750 BB when charge).
### Blue-Light callboxes
Always placed by the mount under `RestStops/Callboxes/RS_Callbox_<NN>` (NN = index in the mount's building list,
`callbox_id` `RS_CALLBOX_<NN>`), independent of any callboxes the world spawns, so node paths match on every peer.
### ShopService.gd (economy) — the ONLY place BB is spent
```
# client side
func request_purchase(stop_id:StringName, item_id:StringName, opts:={}) -> void     # rpc_id(1, "_rpc_purchase", ...)
signal purchase_result(peer_id:int, item_id:StringName, ok:bool, reason:String, new_balance:int)
# host side
func host_try_purchase(peer_id:int, stop_id:StringName, item_id:StringName, opts:={}) -> Dictionary  # {ok, reason, price, balance}
func get_price(stop_id, item_id, peer_id:=0) -> int        # includes stop discounts / rarity multiplier
func get_balance(peer_id) -> int
func host_spend(peer_id, amount, reason) -> bool           # Match.try_spend if exists else player.boiler_bucks
func host_grant(peer_id, amount, reason)
```
Validation order: stop exists & shop available → player exists & alive → item stocked at that stop (or global service)
→ price computed server-side → balance ≥ price → apply effect → deduct → result rpc to that peer.
Reasons (user-facing, witty, short): `"insufficient_funds"`, `"closed"`, `"not_stocked"`, `"dead"`, `"cooldown"`, `"slot_full"`.
Weapon grant: `player.get_node("WeaponRig").give_weapon(weapon_id, tier)` guarded (also tries `player.give_weapon`), fallback
writes `player.loadout[slot] = {id, tier, mods:[]}`.
### PerkService.gd (economy)
`host_apply_perk(peer_id, perk_id)`, `get_active_meal(peer_id)`, `get_to_go(peer_id) -> Array`, `host_use_to_go(peer_id, idx)`,
`get_stat_mult(peer_id, stat:StringName) -> float` (stats: dmg, reload, fire_rate, move_speed, sprint, jump, revive_time, armor,
knockback, gadget_recharge, max_hp_add, fall_dmg). Applies to the player via `player.set_stat_modifier(source, stat, value,
duration)` if present, else sets `player.set_meta("perk_mods", dict)`. Requests to Combat/Weapons teams to read those.
### HungerDirector.gd (core)
Per open stop: hunger fills over 240 s (210 s @3p, 180 s @4–5p). At 30 s left → announcer cue. At full → raid 45 s,
emits `raid_started` (Match spawns budget) — fallback: if no Match/WaveDirector listener, simulates raid pressure
(no spawns; outcome "defended" if any alive player within 20 m at end, else lost). Max 2 concurrent raids.
### CityBus.gd (core) — `request_travel(from_stop, to_stop)`; host checks both open, charges 100 BB via ShopService, calls
`player.respawn_at(xform)` or sets global_position (+ teleport fallback) at destination BusStop.
### ShopMenu (ui) — `ui/shop/ShopMenu.tscn` root `Control` (script ShopMenu.gd), opened by `ShopMenu.open_for(stop_node, tab)`
static helper which instances under a CanvasLayer (layer 60) on the local client; frees mouse, closes on Esc/E; does not pause.
Tabs: WEAPONS, PERKS & TO-GO, AMMO & ARMOR, MODS (only when opened from Workbench), CITYBUS. Reads data from
ShopService/catalog; sends purchases via `ShopService.request_purchase`; reacts to `purchase_result`.

## 5. Storefront builders
`gameplay/reststops/storefronts/StorefrontKit.gd` (lead) — shared primitive helpers (static).
Builders: `static func build(parent:Node3D, stop:Dictionary) -> Dictionary` returning anchors (local Transform3D):
`{clerk, counter, heal, workbench, terminal, bus, respawn, icon_height, shop_menu_board}`. Local frame: origin = entrance on ground,
building facade on plane z=0, building interior is −Z, street/patio is +Z. Keep everything within x∈[−10,10], z∈[−0.2,14],
height ≤ 9 m unless it's a roof sign. Facade dressing (sign/awning) at z∈[0,0.6]. Readability first: the place must be
recognizable from 40 m: brand colors, big title sign, neon OPEN, menu board, counter + clerk, tables/umbrellas.
Original art only — evoke brands with colors/typography, no copied logos.
- `DiningCourtFront.gd` — styles: ford, wiley, earhart, hillenbrand, windsor
- `BrandFront.gd` — chickfila, starbucks, panera, qdoba, aubonpain, walkons, jerseymikes …
- `HfsRetailFront.gd` — on_the_go, petes_za, onebowl, sushi_boss, burrow, famous_franks, scoops
- `FoodHallFront.gd` — PMU Atlas Family Marketplace mega stop (multiple stalls) + `BusStopProp` + `MapIconBuilder`
`StorefrontRegistry.gd` (lead) maps `signage.style` → builder script.

## 6. Sub-worker file ownership
| Worker | Files |
|---|---|
| lead | `CONTRACT.md`, `storefronts/StorefrontKit.gd`, `storefronts/StorefrontRegistry.gd`, `docs/pve/reports/reststops.md`, requests |
| core | `RestStopSystem.gd`, `RestStop.gd`, `RestStopGeo.gd`, `SafeZone.gd`, `HealStation.gd`, `ClerkNPC.gd`, `OccupationNode.gd`, `HungerDirector.gd`, `CityBus.gd`, `RestStopInteractable.gd`, `gameplay/mounts/reststop_mount.gd`, `entities/interactables/BlueLightCallbox.*`, `entities/interactables/KnoyGarageBay.*`, `tests/pve/reststops/test_capture_*.gd`, `test_heal_*.gd`, `test_raid_*.gd`, `test_mount_*.gd` |
| economy | `ShopService.gd`, `PerkService.gd`, `ShopCatalog.gd`, `data/reststops/items.json`, `perks.json`, `mods.json`, `tests/pve/reststops/test_purchase_*.gd`, `test_perk_*.gd` |
| data/writer | `data/reststops/stops.json`, `tools`-less: may write helper scripts under `gameplay/reststops/dev/` |
| art-courts | `storefronts/DiningCourtFront.gd` |
| art-brands | `storefronts/BrandFront.gd` |
| art-retail | `storefronts/HfsRetailFront.gd`, `storefronts/FoodHallFront.gd`, `storefronts/BusStopProp.gd`, `storefronts/MapIconBuilder.gd` |
| ui | `ui/shop/**`, `tests/pve/reststops/test_shop_ui_*.gd` |
Shared test harness (scene for screenshots): `tests/pve/reststops/storefront_gallery.gd` (lead).
