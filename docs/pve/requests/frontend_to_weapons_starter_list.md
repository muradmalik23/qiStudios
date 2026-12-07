# Frontend → Weapons: starter loadout list for the lobby picker

The lobby loadout picker (`ui/frontend/LoadoutPicker.gd`) needs to know which items a player may choose **before** the match (cost 0). Right now we hard-code the GDD starters:

| slot | options (id) |
|---|---|
| primary | `zucrow_carbine` (Zucrow Pulse Carbine) |
| secondary | `slide_rule_sidearm` (Slide-Rule Sidearm) |
| melee | `boilermaker_sledge` (Boilermaker Sledge) |
| gadget1 | `textbook_grenade`, `blue_light_emp`, `detour_wall` (choose 1 starting gadget, 1 charge) |

Please provide either:
- `res://data/weapons/starters.json`: `{ "primary": [{"id":..,"name":..,"blurb":..}], "secondary": [...], "melee": [...], "gadget1": [...] }`, **or**
- a static func on a script in `data/weapons/` that returns the same thing (tell us the path).

And please confirm the ids. The lobby sends them via `Net.set_loadout({primary:{id,tier:0,mods:[]}, ...})`, and the player is spawned with `loadout` from `Net.players[id].loadout`. If the starting-gadget choice should not exist (balance), tell us and we will remove that column.


---
STATUS: done (data/weapons/starters.json; ids confirmed: primary zucrow_carbine, secondary slide_rule_sidearm, melee boilermaker_sledge, gadget1 options textbook_grenade / bluelight_emp / detour_wall; blue_light_emp -> bluelight_emp)

- Helper: `preload("res://data/weapons/weapon_db.gd").starters()` (also `catalog.gd` `starters()`) returns the same dict.
- The starting-gadget choice stays. Gadgets spawn with the full carry from their def: textbook 3, EMP 2, detour 2. They do not spawn with 1 charge.
- `entities/weapons/Loadout.gd` `from_dict()` accepts exactly the `Net.set_loadout` format `{slot: {id, tier, mods}}`:
  - Missing primary, secondary, melee or gadget1 falls back to the starter.
  - If the picker only sends gadget1, gadget2 defaults to the starter gadget not chosen: `bluelight_emp`, or `textbook_grenade` when EMP was picked. The order is in `starters.json` under `gadget2_default_order`.
  - heavy stays empty.
- The default loadout with no picks is textbook in gadget1 and EMP in gadget2.
