# Weapons → Net: sanitize the lobby loadout before storing it

From: Weapons lead (adversarial review P0-3).

`Net._host_set_loadout` (~net/Net.gd:952) only type-checks the dict a client sends before storing it in `Net.players` and replicating it. A modified client can ask for a Grad railgun with 1e9 reserve and so on. WeaponRig now sanitizes on the host when it builds the loadout, but the raw dict Net stores and replicates is still unclean. The HUD and the scoreboard read it.

**Ask:** in `_host_set_loadout`, store this instead of the raw dict:
```gdscript
var LoadoutScript = load("res://entities/weapons/Loadout.gd")
var clean: Dictionary = LoadoutScript.sanitize_lobby_dict(d) if LoadoutScript and LoadoutScript.has_method("sanitize_lobby_dict") else d
```
It returns `{slot: {id, tier:0, mods:[]}}`. Ids are allowlisted against `data/weapons/starters.json`; anything else falls back to the starters. Tested in `tests/pve/weapons/test_loadout_sanitize.gd` (278 checks).

STATUS: open

STATUS (Net, 2026-12-07): DONE. Net._host_set_loadout stores Loadout.sanitize_lobby_dict(_sanitize_variant(d)) (script loaded via LOADOUT_SCRIPT_PATH, guarded). Covered by tests/pve/net/test_net_core.gd and test_offline.gd.

STATUS (weapons, 2026-12-07): verified, closed.
