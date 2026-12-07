# Weapons â†’ Audio: weapon SFX id list (v1, A-data)

Every id below is referenced by `data/weapons/defs/<id>.json` (`sfx` block) or used generically by the rig/behaviors.
Calls: standard events go through `AudioDirector.play_weapon(weapon_id, event, pos)` (events `fire|alt_fire|charge|reload|equip|empty|impact`).
Map them with the def's `sfx` block: `fireâ†’sfx.fire`, `alt_fireâ†’sfx.fire_alt`, `chargeâ†’sfx.charge`, `reloadâ†’sfx.reload`, `equipâ†’sfx.equip`, `emptyâ†’sfx.dry`, `impactâ†’sfx.impact`. You can read the defs directly: `preload("res://data/weapons/weapon_db.gd").get_def(id)["sfx"]`.
Special one-offs use `AudioDirector.play_sfx(id, pos, opts)` with the ids marked **special**.

Legend: **Local** = shooter-only 2D (non-positional) on the owner's machine; **3D** = positional for everyone (the shooter hears it as near-2D). Priority: 1 = never steal, 3 = background. Length in seconds. Loops are started/stopped by the behavior and need a clean loop point and a 60â€“120 ms release tail.

Brand anchors: Purdue old gold (#CFB991) + black; the Boilermaker Special (train whistle / steam / bell); forge, anvil and rivets; the World's Largest Drum; Purdue engineering lab gear (capacitors, coils, LN2). Original synthesis only.

## Generic (any weapon)
| id | what it sounds like | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_dry_fire` | Dry trigger click with a tiny "tk-tk" of an empty spring; slightly comic. | 0.15 | Local | 2 | no |
| `wpn_reload_generic` | Mag out (slide-scrape) + mag in (solid clack) + charging handle. 3 baked lengths: 1.1/1.6/2.4 s. | 1.1â€“2.4 | 3D (quiet) | 3 | no |
| `wpn_equip_generic` | Cloth rustle + metal lift + latch tick. | 0.35 | Local | 3 | no |
| `wpn_hit_body` | Hit-marker tick: crisp metallic "tink" on robot plating (confirms damage). | 0.08 | Local | 1 | no |
| `wpn_hit_crit` | Brighter double "ting-TING" with a small gold shimmer, for weakpoint/crit hits. | 0.15 | Local | 1 | no |
| `wpn_hit_shield` | Glassy energy-shield ripple "fwmm" (shield absorbed the hit). | 0.12 | Local | 1 | no |
| `wpn_kill_confirm` | Short steam-whistle "toot" (Boilermaker Special, one note) + low thud. Throttle 6/s. | 0.3 | Local | 1 | no |
| `wpn_gadget_throw` | Over-arm whoosh + cloth snap (textbook / EMP throw). | 0.3 | 3D | 2 | no |
| `wpn_gadget_denied` | Two-tone "bonk-bonk" (no gadget charges / on cooldown). | 0.2 | Local | 2 | no |

## 1. Zucrow Pulse Carbine (`zucrow_carbine`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_carbine_fire` | Punchy synth thump with a short plasma "pew" transient (630 RPM: tight, no long tail, 4â€“6 variants). | 0.12 | 3D | 1 | no |
| `wpn_carbine_tail` | **special** Air-cooled vent-ring spin-down "whirr" when you release after a burst. | 0.5 | 3D | 3 | no |
| `wpn_carbine_ping` | **special** Every 12th tracer: rising radar "bip-BEEP" heard by the whole team. | 0.25 | Local (each teammate) | 2 | no |
| `wpn_carbine_reload` | Plasma cell eject (hiss) + new cell slam + vent ring spins up. | 1.65 | 3D | 3 | no |
| `wpn_carbine_equip` | Vent ring spin-up chirp. | 0.35 | Local | 3 | no |
| `wpn_carbine_impact` | Small plasma splash sizzle. | 0.1 | 3D | 3 | no |

## 2. 2k1 Coil-Nailer (`coil_nailer_2k1`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_nailer_fire` | Sharp "TCHK" of a coil gun: magnetic snap + nail whip. | 0.12 | 3D | 1 | no |
| `wpn_nailer_arcpin` | Alt fire: coil charge zip + heavy "TCHK-ZZAP" with an electric crackle. | 0.4 | 3D | 1 | no |
| `wpn_nailer_chain` | **special** Each chain jump: short electric "tsk" arc (pitch rises per jump). | 0.12 | 3D | 2 | no |
| `wpn_nailer_reload` | Nail strip slides in with a ratchet + capacitor whine up. | 1.25 | 3D | 3 | no |
| `wpn_nailer_equip` | Capacitor charge-up blip. | 0.3 | Local | 3 | no |
| `wpn_nailer_impact` | Nail "thunk" into metal/wood with copper spark crackle. | 0.15 | 3D | 3 | no |

## 3. Cryo-12 LN2 Scattergun (`cryo_scatter_12`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_cryo_fire` | White-noise LN2 blast "FSSHHT" with a low boom underneath. | 0.4 | 3D | 1 | no |
| `wpn_cryo_pump` | **special** Chunky pump action plus a frosty hiss vent. Plays after every shot. | 0.35 | 3D | 2 | no |
| `wpn_cryo_reload` | Shell-by-shell insertions (8 clicks) with frost crackle. | 2.1 | 3D | 3 | no |
| `wpn_cryo_equip` | Cold valve hiss. | 0.3 | Local | 3 | no |
| `wpn_cryo_impact` | Ice-crack "krrsh" on hit. | 0.15 | 3D | 2 | no |
| `wpn_cryo_shatter` | **special** BRITTLE shatter: glass-smash cascade + tinkling shards. | 0.6 | 3D | 1 | no |

## 4. Tesla-Coil Arc Rifle (`tesla_arc_rifle`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_tesla_loop` | **special** Beam loop: 60 Hz mains hum + crackling arc noise; loop-able. Start on press, stop on release. | 1.0 (loop) | 3D | 1 | **loop** |
| `wpn_tesla_zap` | Per-"fire" event (~8 Hz max): a short arc snap layered over the loop. | 0.08 | 3D | 3 | no |
| `wpn_tesla_stun` | **special** 3 s hold stun: big "ZZZAK" discharge + sparkle. | 0.5 | 3D | 1 | no |
| `wpn_tesla_recharge` | Battery recharge rising whine (plays when recharge starts after 1 s delay). | 1.2 | Local | 3 | no |
| `wpn_tesla_empty` | Battery depleted: descending power-down "bwoooop" + fizzle. | 0.4 | Local | 2 | no |
| `wpn_tesla_equip` | Tesla coil spark-up "tzzk". | 0.35 | Local | 3 | no |
| `wpn_tesla_impact` | Arc impact crackle (on chained targets too, throttled). | 0.1 | 3D | 3 | no |

## 5. Slide-Rule Sidearm (`slide_rule_sidearm`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_sliderule_fire` | Dry, woody-metallic clack "TOK" (analog, no electronics). | 0.1 | 3D | 1 | no |
| `wpn_sliderule_refund` | **special** Headshot refund: soft slide-rule "shhk" (cursor sliding) + tiny bell. | 0.2 | Local | 2 | no |
| `wpn_sliderule_reload` | Brass mag swap, slide rack. | 1.1 | 3D | 3 | no |
| `wpn_sliderule_equip` | Slide-rule cursor click. | 0.25 | Local | 3 | no |
| `wpn_sliderule_impact` | Small kinetic ping. | 0.08 | 3D | 3 | no |

## 6. Grade-Curve Revolver (`grade_curve_revolver`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_revolver_fire` | Heavy boom with a long-ish wooden-room tail. | 0.6 | 3D | 1 | no |
| `wpn_revolver_curve` | **special** 6th-chamber curve shot: the boom + a rising "ding!" (like a perfect score) layered on top. | 0.7 | 3D | 1 | no |
| `wpn_revolver_stamp` | **special** Red-ink "A+" stamp decal: rubber stamp "ka-CHUNK". | 0.2 | 3D | 2 | no |
| `wpn_revolver_load_round` | Single round push-in click (plays per round; single-load 0.45 s each). | 0.2 | 3D | 3 | no |
| `wpn_revolver_spin` | **special** Cylinder close + spin ratchet (end of reload / equip flourish). | 0.4 | 3D | 3 | no |
| `wpn_revolver_equip` | Hammer cock "click-clack". | 0.3 | Local | 3 | no |
| `wpn_revolver_impact` | Heavy kinetic thud on metal. | 0.12 | 3D | 3 | no |

## 7. Train-Whistle Sonic Cannon (`train_whistle_cannon`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_sonic_charge` | Bellows inhale + rising pressure tone, 0.6 s (charge_sec); cut off when released. | 0.6 | 3D | 1 | no |
| `wpn_sonic_fire` | Train-horn chord blast + bass rumble + pressure "WHUMP". | 0.9 | 3D | 1 | no |
| `wpn_sonic_whistle_full` | **special** Fully charged: the Boilermaker Special whistle motif (original 3-note steam-whistle call) over the blast. Must be heard map-wide-ish (large max distance). | 1.6 | 3D | 1 | no |
| `wpn_sonic_drone_crash` | **special** Drones caught in the cone: rotor sputter + crash clatter. | 0.7 | 3D | 2 | no |
| `wpn_sonic_charge_regen` | One charge regenerated: steam valve "pssht" + small bell "ding". | 0.3 | Local | 3 | no |
| `wpn_sonic_empty` | No charges: wheezing whistle "fweeeâ€¦". | 0.4 | Local | 2 | no |
| `wpn_sonic_equip` | Steam hiss + bell clank. | 0.4 | Local | 3 | no |
| `wpn_sonic_impact` | Low thump on targets hit by the wave. | 0.2 | 3D | 3 | no |

## 8. Lorentz Lab Railgun (`lorentz_railgun`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_rail_charge` | Capacitor whine rising over 0.35 s (charge_sec), holds a high shimmer while held. | 0.35 (+hold) | 3D | 1 | no |
| `wpn_rail_overcharge` | **special** At 1.5 s held: whine tops out into an unstable warble (overcharge ready). | 0.5 | 3D | 1 | no |
| `wpn_rail_fire` | Huge white crack "KSSHHHHAAK" + ionized sizzle tail. | 1.0 | 3D | 1 | no |
| `wpn_rail_sticky` | **special** Sticky note "DO NOT DELETE" pops out: tiny paper flick. | 0.15 | Local | 3 | no |
| `wpn_rail_reload` | Slug sled in, capacitor bank clunk, cooling fan spin. | 2.4 | 3D | 3 | no |
| `wpn_rail_equip` | Boot-up beep sequence (like an FPGA programming). | 0.5 | Local | 3 | no |
| `wpn_rail_impact` | Sharp metal punch-through. | 0.15 | 3D | 2 | no |

## 9. Tailgate Grill Flamethrower (`tailgate_grill`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_grill_loop` | **special** Flame-jet roar + propane hiss + sizzle; loop-able. Start on press, stop on release. | 1.0 (loop) | 3D | 1 | **loop** |
| `wpn_grill_ignite` | Piezo click-click-WHOOMF ignition (used as `charge` at start of stream). | 0.4 | 3D | 2 | no |
| `wpn_grill_whoosh` | Per-"fire" event (~8 Hz max): flame puff layered over the loop. | 0.1 | 3D | 3 | no |
| `wpn_grill_briquette` | **special** Briquette drops and pops: charcoal clatter + crackle. | 0.3 | 3D | 3 | no |
| `wpn_grill_refuel` | Propane tank swap: valve unscrew, clank, screw, hiss. | 3.0 | 3D | 3 | no |
| `wpn_grill_sputter` | Out of fuel: sputtering pops. | 0.5 | Local | 2 | no |
| `wpn_grill_equip` | Grill lid creak + spatula clink. | 0.4 | Local | 3 | no |
| `wpn_grill_sizzle` | Target sizzle (brats implied). | 0.2 | 3D | 3 | no |

## 10. World's Largest Drum Mortar (`drum_mortar`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_drum_launch` | Deep tom "DOOM" + tube thoomp. | 0.5 | 3D | 1 | no |
| `wpn_drum_whistle` | **special** Shell flight: falling drumroll-whistle (Doppler-friendly). | 1.5 | 3D | 3 | no |
| `wpn_drum_boom` | Impact: huge "BOOM-BOOM" (two hits, 120 ms apart) + confetti crackle. Large max distance. | 1.2 | 3D | 1 | no |
| `wpn_drum_reload` | Mini drum-shell loading clunk Ã—4 with a cymbal tick at the end. | 2.8 | 3D | 3 | no |
| `wpn_drum_equip` | Drumstick click-click (count-in). | 0.4 | Local | 3 | no |

## 11. Boilermaker Sledge (`boilermaker_sledge`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_sledge_swing` | Heavy whoosh. | 0.3 | 3D | 2 | no |
| `wpn_sledge_charge` | Forge-bellows build-up + glowing-metal hum (0.7 s). | 0.7 | 3D | 2 | no |
| `wpn_sledge_slam` | Ground slam: anvil strike + rock crack + dust whoomph. | 0.9 | 3D | 1 | no |
| `wpn_sledge_anvil` | Hit on a robot: anvil "KLANG". | 0.3 | 3D | 1 | no |
| `wpn_sledge_rivet` | **special** Rivet bonus (+10 BB) on frozen hit: rivet gun "brrt-ting" + coin chime. | 0.4 | Local | 2 | no |
| `wpn_sledge_equip` | Hammer rest on shoulder, heavy thud. | 0.4 | Local | 3 | no |

## 12. Unfinished-P Boomerang (`unfinished_p_boomerang`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_boomerang_throw` | Throw whoosh with spin start. | 0.3 | 3D | 2 | no |
| `wpn_boomerang_whistle` | **special** Whistling-in-the-wind spin loop while in flight. | 1.0 (loop) | 3D | 2 | **loop** |
| `wpn_boomerang_hit` | Limestone "CHOK" on robots. | 0.15 | 3D | 2 | no |
| `wpn_boomerang_catch` | Leather-glove catch slap. | 0.2 | Local | 2 | no |
| `wpn_boomerang_catch_perfect` | **special** Perfect catch: slap + bright gold "shing!" chime. | 0.35 | Local | 1 | no |
| `wpn_boomerang_equip` | Stone tap. | 0.25 | Local | 3 | no |

## 13. Pete-Bot Sidekick Drone (`pete_bot_drone`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_petebot_deploy` | Quadcopter spin-up + cheerful 2-note "beep-boop" (Pete says hi). | 0.8 | 3D | 1 | no |
| `wpn_petebot_turret` | Small rapid "pip" shots (400 RPM, throttled 8 Hz). | 0.08 | 3D | 3 | no |
| `wpn_petebot_taunt` | **special** Megaphone-style "HEY! OVER HERE!" robot-chirp (no words needed). | 0.8 | 3D | 2 | no |
| `wpn_petebot_hammer` | **special** Kill emote: tiny hammer swing + "tink" + happy chirp. | 0.5 | 3D | 2 | no |
| `wpn_petebot_destroyed` | Sad descending beep + crash. | 0.8 | 3D | 2 | no |
| `wpn_petebot_ready` | Cooldown done: "boop!" ready chime. | 0.3 | Local | 2 | no |

## 14. MA 26100 Textbook Grenade (`textbook_grenade`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_textbook_bounce` | **special** Heavy book thud on bounce. | 0.15 | 3D | 3 | no |
| `wpn_textbook_boom` | Explosion "WHUMP". | 0.8 | 3D | 1 | no |
| `wpn_textbook_pages` | **special** Page flurry: hundreds of pages ripping and fluttering (âˆ«âˆ‚Î£). Layer with boom. | 1.2 | 3D | 2 | no |

## 15. Blue-Light EMP Charge (`bluelight_emp`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_emp_beep` | **special** Arming beep x2 during the fuse (callbox chirp). | 0.6 | 3D | 2 | no |
| `wpn_emp_burst` | EMP pop: electric "THOOM" + electronics dying. | 0.8 | 3D | 1 | no |
| `wpn_emp_strobe` | **special** Blue strobe ring "whoop-whoop" pulse (once per strobe, ~3 pulses). | 0.4 | 3D | 2 | no |

## 16. Orange-Barrel Detour Wall (`detour_wall`)
| id | description | len | Local/3D | prio | loop |
|---|---|---|---|---|---|
| `wpn_detour_thunk` | Barrels thunk down: hollow plastic "THUNK Ã—5" in a quick ripple. | 0.7 | 3D | 1 | no |
| `wpn_detour_blink` | **special** Amber light tick (very quiet, ~1 Hz while the wall is up). | 0.05 | 3D | 3 | no |
| `wpn_detour_hit` | Plastic barrel hit "bonk". | 0.15 | 3D | 3 | no |
| `wpn_detour_stun` | **special** Robot DETOURED: confused robot "bweep?" + traffic-cone wobble. | 0.5 | 3D | 2 | no |
| `wpn_detour_collapse` | Barrels tumble over. | 0.8 | 3D | 2 | no |

## Notes for Audio
- Weapons call `play_weapon` once per event; the shooter plays it immediately (prediction), other peers from `fire_fx`. Continuous weapons (Tesla, Grill) start/stop the loop ids via `play_sfx` (please return a handle or accept `opts.loop_key` + a `stop_sfx(loop_key)`; tell us your API in `audio_to_weapons_sound_api.md`). Until then we only send per-tick `fire` at ~8 Hz.
- Ids are stable; if Audio wants to rename, publish the mapping and we'll update the defs (data only).

STATUS (audio, 2026-12-07): done. All ~110 wpn_* ids in this file are registered in audio/director/SoundRegistry.gd (the probe reports 0 missing). 70 new seeded patches in audio/SFXPatches.gd (4-6 variants each; test_sfx_variants passes), including the wpn_carbine/nailer/cryo/tesla/revolver/sonic/rail/grill/drum/sledge/boomerang/petebot/textbook/emp/detour extras. Generic ids are mapped to existing patches: wpn_reload_generic, wpn_equip_generic, wpn_dry_fire, wpn_hit_*, and per-weapon fire/reload/equip/impact names. There is no native looping: wpn_tesla_loop and wpn_grill_loop are 1-1.5 s sustains, so retrigger them while held and stop with AudioDirector.stop_sfx(id).
