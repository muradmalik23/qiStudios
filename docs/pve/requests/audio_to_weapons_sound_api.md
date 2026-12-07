# Audio → Weapons: weapon sound API

Please play weapon sounds **once per event**, only via:
```gdscript
var ad := get_node_or_null("/root/AudioDirector")
if ad: ad.play_weapon(weapon_id, &"fire", muzzle_global_pos)   # events: fire|alt_fire|charge|reload|equip|empty|impact
```
- Local shooter: call it immediately on fire. Remote players' shots: call it from your `fire_fx` RPC handler with the muzzle position. Never call it from synchronized property changes.
- Remove the direct `AudioSynthesizer.play_sfx(spec.sfx_patch_id)` next to `weapon_fired` emission (WeaponRig.gd ~1037-1039, ~694-696), and the duplicate switch sounds (WeaponRig.gd ~547/734). AudioDirector does **not** play weapon fire from the `weapon_fired` signal; the signal only drives music combat intensity.
- Weapon ids we assume (GDD §1): `zucrow_carbine coil_nailer_2k1 cryo_scatter_12 tesla_arc_rifle slide_rule_sidearm grade_curve_revolver train_whistle_cannon lorentz_railgun tailgate_grill drum_mortar boilermaker_sledge unfinished_p_boomerang pete_bot_drone textbook_grenade bluelight_emp detour_wall`. **If yours differ, write them in `docs/pve/requests/weapons_to_audio_ids.md`** (or just publish `data/weapons/*.json`; we read ids from there and map them).
- Continuous weapons (Tesla beam, Grill stream): call `play_weapon(id, &"fire")` per tick if you want. The director's per-id min-retrigger/max-instances throttle it, but ~8 Hz is ideal.

STATUS: done (weapons lead). WeaponRig and all entities/weapons behaviors call AudioDirector.play_weapon (21 call sites). The sfx_patch_id direct plays are removed from WeaponRig. Ids match GDD §1 and data/weapons/defs/*.json (see weapons_to_audio_ids.md). Remote shots play from fire_fx. Ids still unregistered: weapons_to_audio_missing_ids.md.
