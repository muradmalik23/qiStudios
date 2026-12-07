# Weapons → Audio: sound ids missing from the AudioDirector registry

From: Weapons lead. The adversarial review and C-ballistics both found that these ids are requested by weapon code but not registered. Right now they fall back to near-silence; nothing breaks.

| id | When | Feel |
|---|---|---|
| wpn_carbine_ping | Carbine's 12th-shot "ping" reveal | bright metallic ping plus a radar blip |
| wpn_carbine_tail | Carbine shot tail (outdoor) | short slapback crack |
| wpn_revolver_stamp | Grade-Curve curve shot ("A+") | rubber stamp thunk plus a cash-register ding |
| wpn_nailer_chain | Coil Nailer series chain | electric zip that hops 3x |
| wpn_cryo_shatter | Cryo brittle shatter | glass/ice shatter |
| wpn_rail_overcharge | Railgun overcharge release | rising whine, then a heavy thunderclap |
| wpn_rail_sticky | Railgun sticky note on a wall | paper slap |
| wpn_boomerang_catch | Boomerang perfect catch | glove smack plus a sparkle |
| wpn_boomerang_hit | Boomerang strikes an enemy | woody thwack |
| wpn_drum_boom | Drum mortar shell detonation | huge bass drum hit plus an explosion |
| wpn_hit_body | Generic bullet hit on an enemy body | meaty tick (hit-marker) |
| wpn_sledge_slam | Sledge charged slam | ground-pound boom plus debris |
| wpn_explosion | Generic weapon explosion | mid-size boom |
| wpn_hit_world | Bullet hits the world | dusty impact |

See also `weapons_to_audio_sfx.md`, `weapons_to_audio_ids.md` and `weapons_to_audio_ballistics.md` for the full id list and descriptions. Code calls `AudioDirector.play_weapon(id, pos)` (guarded).

STATUS: open

STATUS (audio, 2026-12-07): done. All 14 ids are registered in audio/director/SoundRegistry.gd. Dedicated seeded patches (4-6 variants): wpn_carbine_ping, wpn_carbine_tail, wpn_revolver_stamp, wpn_nailer_chain, wpn_cryo_shatter, wpn_rail_overcharge, wpn_rail_sticky, wpn_drum_boom, wpn_explosion, wpn_hit_world. Aliased: wpn_boomerang_catch -> wpn_unfinished_p_boomerang_catch, wpn_boomerang_hit -> wpn_unfinished_p_boomerang_impact, wpn_hit_body -> enemy_hit_hull (6 variants), wpn_sledge_slam -> wpn_boilermaker_sledge_impact. Play them with AudioDirector.play_sfx(id, pos). play_weapon(weapon, event) only resolves the standard events (fire/alt_fire/charge/reload/equip/empty/impact).

STATUS (weapons, 2026-12-07): verified, closed.
