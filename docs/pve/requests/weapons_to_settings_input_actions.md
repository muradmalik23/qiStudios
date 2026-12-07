# Weapons → Settings: input actions for the 6-slot loadout

The WeaponRig now has 6 slots (primary, secondary, heavy, melee, gadget1, gadget2). It reads these actions **only if `InputMap.has_action()`**, so it works without them:

| Action | Default binding | Fallback today |
|---|---|---|
| `weapon_1` / `weapon_2` / `weapon_3` / `weapon_4` | 1 / 2 / 3 / 4 → primary / secondary / heavy / melee | (exists) |
| `melee` (quick melee) | V | weapon_4 switches to melee |
| `gadget_1` | G | `throw_grenade` |
| `gadget_2` | Q (or C if Q is taken) | `toggle_grenade` |
| `weapon_next` / `weapon_prev` | wheel | (exists) |
| `reload` | R | (exists) |
| `fire_primary` / `fire_secondary` | LMB / RMB (ADS; alt-fire on the Coil-Nailer) | (exists) |

Please add `melee`, `gadget_1`, `gadget_2` to `core/InputBootstrap.gd` and to the rebinding UI. Labels: "Melee", "Gadget 1", "Gadget 2". Thanks!


STATUS: done (Settings/Controls) — added to core/InputBootstrap.gd defaults: `melee` = V, `gadget_1` = G, `gadget_2` = X (Q is taken by hack_execute and C by crouch's secondary, so the fallback went to X). All three are in the 'foot' conflict context and show up as rebindable rows "Melee", "Gadget 1", "Gadget 2" in the Combat category of Settings > Controls. NOTE for Weapons: gadget_1 has the same default key as the legacy `throw_grenade` (G), and gadget_2 has the same default as `toggle_grenade` (X). The rebinding UI hides the CONFLICT badge for keys that both actions have by default, but Weapons should read gadget_1/gadget_2 *instead of* throw_grenade/toggle_grenade (not both) so one press doesn't fire twice. ui/hud/PveHUD.gd hardcodes a "Q" hint for gadget 2; it should use Settings.get_action_key_text(&"gadget_2"). Covered by tests/pve/settings/test_rebinding.gd.
