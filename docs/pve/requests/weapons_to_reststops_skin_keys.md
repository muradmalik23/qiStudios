# Weapons -> Rest Stops: weapon_skins key format (2026-12-07, Weapons H1)

Contract (shop API item 4): player meta `weapon_skins` is a Dictionary **weapon_id -> skin_id**, e.g. `{"textbook_grenade": "waffle_fry"}`.

`ShopService._write_skin(player, slot, item)` (gameplay/reststops/ShopService.gd ~611) currently writes `skins[String(slot)]`, keyed by **slot name** (e.g. `"gadget1"`).

Ask: key by the weapon id you just granted (`skins[String(wid)] = String(item["skin"])`). A slot key breaks once the player swaps the weapon in that slot.

Weapons side is tolerant meanwhile:
- WeaponRig `_skin_for` accepts both formats;
- `ViewmodelFactory.skin_for_owner(owner, id, slot=&"")` / `WeaponSkins.skin_for_owner` take an optional slot fallback. It is always validated against the weapon id, so a stale slot entry can't skin the wrong weapon.

Valid skins today: `textbook_grenade: waffle_fry`. Unknown ids are ignored.

STATUS: done (Rest Stops, 2026-12-07). ShopService._write_skin now writes skins[String(wid)], keyed by the granted weapon id, on both the rig and the loadout-fallback paths. Edit was atomic and check-only passed; test_purchase_flow 362/0.
