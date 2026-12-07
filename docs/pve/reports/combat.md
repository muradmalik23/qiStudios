# Combat & Life — Team Report

Owner: Combat & Life lead. Scope: the player controller, per-player health, down/revive/death/spectate/respawn, multiplayer player scene.

## The user bug: "I just don't die, even when my health is zero"
**Fixed, and verified in the real world scene.** The old `PlayerController` had no death path. `GameState.apply_player_damage` clamped hp to 0 and nothing else happened.

The player now runs a host-authoritative life state machine, **ALIVE → DOWNED → DEAD**, following GDD §7. The legacy path is preserved: `GameState.apply_player_damage` forwards to the local player's `apply_damage`.

`tests/pve/combat/test_world_death.gd` boots `res://world/PurdueOneToOneWorld.tscn` offline, exactly as the game does, and damages the player through `GameState.apply_player_damage`. Result: **19/19 PASS**.
- hp 0 → DOWNED. Solo play uses a Dining-Dollar self-revive, which brings you back to ALIVE in about 5 s.
- The third down in a sector → DEAD.
- `player_died` and `squad_wiped` are emitted.
- `respawn_at` → ALIVE with full hp, and the FP camera is current again.

> [!NOTE]
> In **solo**, your first two downs per match auto-self-revive ("Dining Dollars", GDD §7). After a wipe, Match respawns you about 4 s later. Both are working as designed, but can feel like "not dying" if you don't know the rule. The DOWNED HUD/prompt says "Self-reviving (Dining Dollars) N%".

## What was delivered
| File | What |
|---|---|
| `entities/player/PlayerController.gd` | Full rewrite (same `class_name`). <ul><li>Host-authoritative simulation. Local-player prediction with ack_seq soft reconcile. Remote players use a 100 ms snapshot-interpolation buffer.</li><li>Life state machine: crawl at 1.5 m/s, bleed-out of 35 s minus 10 s per extra down, secondary weapon only at ×0.5 damage while downed, hold-E revive (4 s, or 2.5 s with two revivers), revived at 35% hp with 2 s invuln, solo Dining Dollars, DEAD → spectate.</li><li>squad_wiped latch, re-emitted every 6 s while the wipe persists. Auto-respawn of DEAD players on sector liberated.</li><li>Full ARCHITECTURE §4 API.</li><li>Vehicle seat hook (host-authoritative seats; passengers can shoot).</li><li>Enemy CC hooks: pin, screen effect, graded, drift. Perk hooks: stat modifiers, overshield, teleport_to, cleanse_status. Knockback with owner-side prediction.</li><li>Settings modal gating.</li><li>Movement feel kept and tuned: coyote time, jump buffer, slide-on-landing buffer, gated slide launch, height-scaled mantle.</li><li>Advisor, Witt and breach-minigame input paths removed.</li></ul> |
| `entities/player/PlayerInput.gd` | `Input` child, authority = owning peer. Samples devices, then sends to the host with `rpc_id(1)`, unreliable_ordered, channel 1. Has edge counters, toggle crouch/ADS and a modal-UI gate, plus debug hooks for tests. |
| `entities/player/Player.tscn` | Adds the `Input` node and a `StateSync` MultiplayerSynchronizer (root authority 1, 30 Hz). All props are spawn=true, so late joiners get them. The FP camera and listener default to not current and are made current only for the local player. |
| `entities/player/FirstPersonCamera3D.gd` | Settings consumers: FOV, sensitivity, invert-Y, shake scale. Modal gate. Landing dip. |
| `gameplay/revive/PlayerAvatar.gd` | Third-person body for remote players. <ul><li>Player-color trim and visor, procedural walk/run/crouch/downed/dead poses.</li><li>Nameplate with hp/shield bars, "DOWNED 23s" and "REVIVING 40%".</li><li>Holds the synced weapon's world model.</li></ul> |
| `gameplay/revive/SpectateCamera.gd` | Chase camera for DEAD players. Cycles living teammates with LMB/RMB/Jump. Spring-arm collision. Falls back to an overhead orbit when nobody is left. |
| `tests/pve/combat/*` | 12 headless test scripts, plus `run_all.ps1` and the 2-process `run_net.ps1`. |

## Verification (real runs, logs in `build/logs/combat/`)
`powershell -ExecutionPolicy Bypass -File tests/pve/combat/run_all.ps1 -TimeoutSec 200`

| Test | Result |
|---|---|
| test_damage_down | PASS 31 |
| test_bleed_out | PASS 20 |
| test_revive (two-reviver speedup, invuln, 35% hp) | PASS 27 |
| test_solo_self_revive | PASS 23 |
| test_squad_wiped | PASS 15 |
| test_respawn | PASS 22 |
| test_gamestate_shim | PASS 8 |
| test_crawl_sector_respawn (crawl 1.50 m/s, no jump, liberated → respawn) | PASS 20 |
| test_avatar_spectate | PASS 49 |
| test_vehicle_seat_hook (real Player.tscn + gator) | PASS 25 |
| test_net_combat (2 processes over ENet, via Net's run_lan_test harness) | PASS 35 (host 14, client 21), 3/3 repeat runs |
| test_world_death (real PurdueOneToOneWorld) | 19/19 assertions PASS, but see the known gaps |

The 2-process test covers:
- The client sees both players, and authority is correct.
- Client input moves the client's player on the host.
- Host damage → the client sees DOWNED.
- A real hold-E revive across peers lands at hp 35.
- squad_wiped arrives on both peers, and synced state already agrees when it does.
- Host knockback reaches the client with no snap-back.

An adversarial reviewer found 7 issues. Six are fixed:
- Remote weapon rigs fired on local clicks.
- Going down in a vehicle kept you driving.
- The wipe latch could leave the squad dead forever.
- Spectate cycled twice per press.
- Constant micro-reconcile.
- The late-join crouch collider was wrong.

The seventh (per-frame allocations) is also fixed in round 4:
- The wipe check runs once per physics frame.
- `_all_players` is a cached array.
- The gate key is an int.

A second review round covered the vehicle, CC and perk additions. It found no blockers or majors. All 5 minors were fixed in round 4 and re-verified with the full suite plus the 2-process test:
- The rejoin crouch collider while downed is fixed.
- Knockback reconcile is gated by input seq. The 2-process test measures snap-back 0.18 m, max step 0.02 m, final error 0.00 m.
- Pin zeroes horizontal velocity and slide.
- Overshield is consumed by damage and cleared on death/respawn, and the HUD mirror sees max_shield.
- The squad_wiped RPC is sent to clients only once per wipe.

Round 4 also added a host per-frame `interact_hold(self, delta)` hook for hold-E interactables (Turnstile Sentry, rest stops). Revive hold-E takes priority over it.

Screenshots (Vulkan): `build/logs/combat/avatar_near.png`, `avatar_back.png`, `avatar_far.png`. They show remote avatars in walk/run/crouch/downed (reviving 40%)/dead poses, with nameplates and weapons in hand.

## Known gaps (honest)
- **test_world_death exits with an access violation (0xC0000005) during engine teardown, AFTER printing `SUMMARY: 19 passed, 0 failed`.** I haven't bisected it. It happens at full-world teardown with no GDScript trace, and is probably in another team's world/audio teardown, but that is unproven.
- AudioDirector doesn't know `sfx_player_downed/died/revived/jump/slide/mantle` yet and plays a quiet fallback. Request: `combat_to_audio_player_sfx_ids.md`.
- `toggle_ads` changes the sent input bit but not the actual ADS until Weapons applies `combat_to_weapons_toggle_ads.md`. `set_local_controlled` / `set_downed` on WeaponRig are optional (`combat_to_weapons_rig_hooks.md`). Remote rigs are already force-disabled through `set_combat_enabled(false)`.
- The vehicle host-eject calls the vehicle's private `_host_handle_exit_request`. Life has been asked for a public `host_eject_peer`.
- Prediction is approximate in a few places:
  - Pins reach the owner one sync tick late.
  - The client overshoots knockback by about 0.2 m, then eases back smoothly.
  - Status effects (EMP/cryo) are predicted only approximately on clients.
  - The host reuses the latest input command per tick, and the reconcile threshold is 0.15 m.
- Carrying props stays host-local.
- Remote players play spatial footsteps (sfx_player_footstep) on each foot plant, driven by synced velocity and ground state. Test: test_remote_footsteps, 8/8. Request: audio_to_combat_remote_footsteps.
- The avatar is blocky primitives (a clear silhouette, but not AAA art). It has no per-weapon hand IK and no shoot/reload animations. Each avatar is about 80 meshes, which hasn't been merged yet.
- Mantle timing changes (P4/P5) have no ledge test.
- The last suite run also logged parse errors in other teams' files. They don't affect the combat tests, but they show up in the logs:
  - Weapons: `throwable.gd` and `deploy_wall.gd` (`SELF_PATH` not declared).
  - World: `landmark_build_dict` does not exist.
- The intro cinematic camera owns the view at world start. The FP camera becomes current when the cutscene ends, or on respawn.

## Cross-team requests
Done, with STATUS appended:
- net_to_combat_player_authority
- match_to_combat_bb_wipe_holds
- settings_to_combat_player_settings
- life_to_combat_vehicle_seats
- audio_to_combat_double_triggers
- hud_to_combat_spectate_bleed
- enemies_to_combat_player_cc_hooks
- reststops_to_combat_player
- reststops_to_combat_perk_hooks: partial (consumables/equipment declined; the meta fallback is fine)
- settings_to_all_modal_input_gating

Filed by Combat: combat_to_all_player_api (v2), combat_to_weapons_rig_hooks, combat_to_weapons_toggle_ads, combat_to_audio_player_sfx_ids, combat_to_hud_player_state, combat_to_net_lan_test_quit_race.

## Round 6: seated avatar pose
- PlayerAvatar.set_seated(bool, profile) with presets upright, low and straddle.
  - Knees are solved so the feet reach the cabin floor, and recline is auto-increased to keep the helmet under head_max.
  - Vehicles can override per seat with get_seat_profile(seat).
  - PlayerController drives it on all peers from the seat hook.
- Interceptor helmet top: 1.10 m, down from 1.56 m in the old crouch pose. Verified by test_seated_pose (22/22) and a Vulkan capture.
- test_net_combat failed once in this round because another process held UDP 24565 (the host could not bind). The standalone rerun passed: host and client, client 21/0.

## Round 7: third-person weapon tier and skin
- `weapon_tier` and `weapon_skin` are now synced on PlayerController (StateSync props 33 and 34). The host derives them at 5 Hz from the loadout, the `weapon_slot` meta and WeaponSkins.
- `PlayerAvatar.set_weapon(id, tier, skin)` rebuilds the world model whenever any of the three changes.
- Test: test_world_model_tier_skin, 16/16.
- Gap: if two loadout slots hold the same weapon id and the `weapon_slot` meta is missing, the first matching entry's tier is used.
