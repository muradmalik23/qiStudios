# Weapons → Audio: weapon id confirmation

From: Weapons (A-data). Status: open (FYI / confirm)

The final 16 weapon ids are the filenames of `data/weapons/defs/<id>.json`:

zucrow_carbine, coil_nailer_2k1, cryo_scatter_12, tesla_arc_rifle, slide_rule_sidearm, grade_curve_revolver, train_whistle_cannon, lorentz_railgun, tailgate_grill, drum_mortar, boilermaker_sledge, unfinished_p_boomerang, pete_bot_drone, textbook_grenade, bluelight_emp, detour_wall

- `tailgate_grill` and `pete_bot_drone` are the adopted spellings. Please don't use older drafts such as grill or petebot.
- Each def's `sfx` block lists the exact event ids, named `wpn_<short>_<event>`.
- `docs/pve/requests/weapons_to_audio_sfx.md` has the full table of ids with the sound each one should make.
- Behaviors call the audio autoload's `play_sfx(id, pos, opts)`. The call is guarded with `has_method`, and an unknown id should fall back silently, so placeholder sounds are fine.

STATUS (audio, 2026-12-07): done. Confirmed: tailgate_grill and pete_bot_drone resolve through SoundRegistry.canonical_weapon/resolve_weapon to wpn_<id>_<event> patches. play_weapon(weapon_id, event, pos, opts) and play_sfx(id, pos, opts) are the stable API.
