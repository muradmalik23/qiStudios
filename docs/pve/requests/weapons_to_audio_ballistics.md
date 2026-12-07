# Weapons (C-ballistics) → Audio: ProjectileManager sound ids

From: Weapons worker C (ballistics). Status: open.

`entities/projectiles/ProjectileManager.gd` no longer uses AudioSynthesizer. It now calls `AudioDirector.play_sfx(id, pos, {volume_db})` and tries the ids for each event in order until one plays.

| Event | Ids tried (in order) | Status |
|---|---|---|
| Legacy rail fire (enemy `fire_hitscan_rail`) | `wpn_rail_fire` | in weapons_to_audio_sfx.md |
| EMP detonation | `wpn_emp_burst` | in weapons_to_audio_sfx.md |
| Generic explosion (enemy grenades, thermite, AoE projectiles) | **`wpn_explosion`** (NEW), then `wpn_textbook_boom` | please add `wpn_explosion`: a mid-size "WHUMP" with a debris tail, 0.8 s, 3D, priority 1 |
| Weakpoint hit | `wpn_hit_crit` | in weapons_to_audio_sfx.md |
| Body hit (player projectile) | `wpn_hit_body` | in weapons_to_audio_sfx.md |
| World hit (player projectile hits a wall) | **`wpn_hit_world`** (NEW) | please add: a tiny dull "tk" ricochet tick, 0.06 s, 3D, priority 3, heavily throttled (PM already limits it to one per 40 ms) |

Until the new ids exist they are silent, or use the fallback listed above. Nothing breaks.

## Weapon behaviour ids still missing from the AudioDirector registry

Seen in the Vulkan capture run (`build/logs/weapons/C-ballistics/capture.log.err`) as `AudioDirector: unknown sound id ... (using quiet fallback)`. The behaviours pick them up via `sfx` overrides in the weapon defs, or use the defaults below.

| Id | Weapon / moment | Ask |
|---|---|---|
| `wpn_carbine_ping` | Zucrow Carbine: the free 12th-shot tracer reveals ("pings") a target | a bright sonar "ping!", 0.25 s, 3D, priority 2 |
| `wpn_revolver_stamp` | Grade Curve Revolver: Curve Shot lands (red "A+" stamp) | a rubber-stamp "THUNK" layered with the gun report, 0.3 s, 3D, priority 1 |
| `wpn_nailer_chain` | Coil Nailer 2k1: Arc-Pin chain lightning jumps | crackling zap per jump, 0.2 s, 3D, priority 2, throttled |
| `wpn_cryo_shatter` | Cryo Scatter-12: BRITTLE target shatters (Ice Cream Social nova) | glassy ice shatter with a tinkle tail, 0.6 s, 3D, priority 1 |
| `wpn_rail_overcharge` | Lorentz Railgun: overcharged release | a rising whine snapping into a bass crack, 0.5 s, 3D, priority 1 |
| `wpn_rail_sticky` | Lorentz Railgun: "DO NOT DELETE" sticky note slaps on at the beam end | a paper "fwip-slap", 0.15 s, 3D, priority 3, played at -4 dB |

STATUS (audio, 2026-12-07): done. Every id tried is now registered in audio/director/SoundRegistry.gd. New seeded patches: wpn_hit_world, wpn_explosion, wpn_carbine_ping, wpn_nailer_chain, wpn_cryo_shatter, wpn_rail_overcharge, wpn_rail_sticky and wpn_revolver_stamp. Mapped to existing patches: wpn_hit_body (enemy_hit_hull), wpn_hit_crit (weakpoint_crit), wpn_emp_burst, wpn_rail_fire and wpn_textbook_boom. The quiet fallback no longer triggers for these.
