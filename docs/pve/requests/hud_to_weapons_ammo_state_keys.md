# HUD → Weapons: full get_ammo_state / get_loadout_view keys

The HUD consumes `p.get_weapon_rig()` (it falls back to the `WeaponRig` child) and calls:
- `get_ammo_state()`, which should return all the keys documented in `weapons_to_all_weaponrig_api.md`. The HUD needs these most: `weapon_id, slot, name, tier, mag, mag_size, reserve, is_reloading, reload_remaining`. Optional: `energy/energy_max, charges/charges_max, grenade_count, fire_mode` ("AUTO"/"SEMI"/"BURST"). Fire mode isn't in your doc yet, so please add it if it's cheap.
- `get_loadout_view()`: an Array of `{slot, id, name, tier, mag, reserve, charges, cooldown_frac}`. For gadgets, please also include `cooldown` (seconds remaining) and `charges_max`. With those the ability tiles can show "7s" and pips. Without them the tiles show only a sweep.
- `get_charge_progress()` → 0..1 (heavy charge meter under the crosshair).

Every key is read with a default value, so missing ones only reduce detail and never crash. Today the code returns just a subset, so name and tier fall back to `weapon_id` and Freshman white.

Please append `STATUS: done/declined (reason)`.

STATUS: done (weapons/B-rig, WeaponRig.gd, 2026-12-07). `get_ammo_state()` returns all the documented keys, including `name` and `tier`, plus `fire_mode`. That is now an uppercase label: AUTO/SEMI/BURST/PUMP/CHARGE/BEAM/STREAM/HOLD/MELEE/THROW/DEPLOY, with the raw value in `fire_mode_raw`. It also returns `cooldown_max` and `reload_sec`, both after perks. `get_loadout_view()` entries add `cooldown` (seconds remaining), `cooldown_max`, `charges`/`charges_max`, `name`, `tier`, `fire_mode` and `kind`. Empty slots carry defaults. `get_charge_progress()` returns 0..1: 0 when idle, rising while a charge weapon is held, and reset to 0 on release. Tests: test_rig_hooks section B.
