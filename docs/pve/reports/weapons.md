# Weapons Team Report: BOILER DOWN (PvE LAN)

Lead: Weapons (conversation ebfc7ca2). Final verification run: see "Verification" below. All numbers come from real headless runs and every screenshot listed was opened and inspected.

## What ships

### Data (all 16 GDD §1 weapons)
- `data/weapons/defs/*.json`: 16 weapon defs, each with stats, rarity tiers Freshman→Grad (`tier 0..4`), 32 signature perks (Senior/Grad) with witty descriptions, flavor text, FX/SFX ids.
- `data/weapons/mods.json`: 12 mods. `data/weapons/starters.json` holds the lobby allowlist.
- `data/weapons/weapon_db.gd`: tier scaling. Gadget hp/life/cooldown/carry are never tier-scaled; perk params stay exact.
- `data/weapons/catalog.gd`: shop prices (tier price_mult `[1, 1.4, 2, 2.6, 3.4]`, bench upgrade `max(1000, 0.6×base)` / `max(2000, 1.2×base)`).
- `entities/weapons/Loadout.gd`: 6-slot loadout (primary/secondary/heavy/melee/gadget1/gadget2). Includes `sanitize_lobby()` / `sanitize_lobby_dict()` for the host and `_clamp_entry` on every net sync.

### Rig and netcode: `entities/player/WeaponRig.gd`, `entities/weapons/WeaponContext.gd`
- Per-player loadout, slot switching (1-4, V melee, G/X gadgets), rarity scaling, mods, ADS (honours Settings toggle_ads via `PlayerInput.is_ads_requested`), recoil, viewmodel bob/sway. Input is gated while any `modal_ui` or the Settings menu is open.
- Host-authoritative fire flow: the client predicts local FX and sends `request_fire`. The host validates sender, slot, origin (≤3 m), direction, finite args, rate bucket, reload, can_fire and ammo, then runs the server-side hit and broadcasts `fire_fx`. Charge/hold is **timed on the host** (`_rpc_trigger_down`); the client's hold/charge/slam values are clamped or stripped. `catch` rate exemption applies only to an in-flight boomerang.
- Exactly one `EventBus.damage_dealt` per hit and one `kill_feed` per kill (asserted).
- Combat hooks: `set_local_controlled`, `set_downed` (forces secondary), host checks `can_use_weapons`/`can_use_primary`, and `get_outgoing_damage_mult` (downed ×0.5).
- Shop API (Rest Stops): `give_weapon(slot,id,tier)`, `refill_ammo(fraction)`, `refill_slot(slot,fraction)`, `add_charges(slot_or_id,n)`, `apply_mod(slot,mod_id,roll)`, `set_mod_roll`. Perk multipliers come from PerkService/meta (dmg, reload, fire_rate, gadget_recharge, mag_size, spread).
- HUD API: `get_ammo_state()` (incl. name, tier, fire_mode, reload), `get_loadout_view()` (cooldown, charges_max), `get_charge_progress()`.
- Full API: `docs/pve/requests/weapons_to_all_weaponrig_api.md`.

### Weapon mechanics (`entities/weapons/behaviors/*`, `entities/weapons/world/*`, `entities/projectiles/*`)
| # | Weapon | Mechanic |
|---|---|---|
| 1 | Zucrow Pulse Carbine | hitscan auto. Every 12th shot is a gold tracer "ping" that reveals the target |
| 2 | Coil Nailer 2K1 | projectile nails. Alt-fire arc pin chains "SERIES CIRCUIT" to 3 targets |
| 3 | Cryo Scatter-12 | pellets build fractional cryo stacks → freeze/brittle; "ICE CREAM SOCIAL" nova |
| 4 | Tesla Arc Rifle | continuous beam with chain lightning, battery drain, bonus when wet |
| 5 | Slide-Rule Sidearm | precision semi-auto pistol |
| 6 | Grade-Curve Revolver | single-load. Curve shot "A+" stamp ×2.5 (no double crit), with an ammo refund |
| 7 | Train-Whistle Sonic Cannon | charged cone blast with knockback/stagger and a whistle. Freight-band Grad perk |
| 8 | Lorentz Railgun | charge/overcharge pierce ("git push --force x3"), lingering ion trail, sticky note |
| 9 | Tailgate Grill | flamethrower stream, burning briquettes, cookout smoke heals allies |
| 10 | Drum Mortar | lobbed shell, explosion + reveal, echo blast |
| 11 | Boilermaker Sledge | melee with a host-timed charged ground slam; brittle ×3 |
| 12 | Unfinished-P Boomerang | banana-arc throw, catch window (perfect catch rewards), Grad split into 3 |
| 13 | Pete-Bot Drone | player-faction turret with taunt; solo players get a free bot that respawns 5 s after it dies |
| 14 | Textbook Grenade | "OVERWHELMED" debuff (×1.25 damage taken, 30% slow, 6 s), formula-page burst |
| 15 | Bluelight EMP | stun (bosses ×0.25), opens HotBox hatches |
| 16 | Orange-Barrel Detour Wall | deployable wall (1200 HP) that forces DETOUR on enemies |
| — | CyberDeck quickhacks | host validates unlock, target group (never players), range and LOS; RAM reserved first; damage credited |

### Visuals
- Procedural first-person viewmodels for all 16 weapons (`entities/weapons/viewmodels/vm_*.gd`, `ViewmodelKit.gd`, `ViewmodelFactory.gd`, `WorldModels.gd`). Features: rarity glow (Grad gold `#e0a800`), gloves with a short forearm, animation state (charge, heat, in-flight, cooldown, chamber), world models with gloves stripped, skins (`WeaponSkins.gd`, `waffle_fry`).
- VFX: `entities/weapons/WeaponFX.gd`, `FxNode.gd`, shaders. Covers muzzle flashes, tracers, impact rings, beams, cones, flame, frost nova, text pops, decals, and the squirrel followers for the Squirrel's Foot mod.
- Audio: every event goes through `AudioDirector.play_weapon`/`play_sfx`, exactly once per event (asserted in test_rig_hooks D; double triggers removed in the rig, CyberDeck and ProjectileManager).

## Verification

Command: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/<test>.gd`
Logs: `build/logs/weapons/lead/final/` (`_summary.txt`).

All **39/39** test files exit 0. Totals: **5219 checks passed, 0 failed**, 0 SCRIPT ERROR / Parse Error, 0 'Triangulation failed' (final run 13:35Z, after the last code change).

```text
test_c_integration ec=0 scriptErr=0 tri=0 SUMMARY: 21 passed, 0 failed
test_c_rig ec=0 scriptErr=0 tri=0 SUMMARY: 25 passed, 0 failed
test_data_cyberdeck ec=0 scriptErr=0 tri=0 PASS: test_data_cyberdeck (56 checks)
test_data_defs ec=0 scriptErr=0 tri=0 PASS: test_data_defs (1458 checks)
test_data_scaling ec=0 scriptErr=0 tri=0 PASS: test_data_scaling (714 checks)
test_fx_api ec=0 scriptErr=0 tri=0 RESULT: 40 passed, 0 failed
test_f_review ec=0 scriptErr=0 tri=0 SUMMARY: 44 passed, 0 failed
test_f_rig_smoke ec=0 scriptErr=0 tri=0 SUMMARY: 11 passed, 0 failed
test_loadout_basic ec=0 scriptErr=0 tri=0 PASS: test_loadout_basic (60 checks)
test_loadout_perks_rolls ec=0 scriptErr=0 tri=0 PASS: test_loadout_perks_rolls (39 checks)
test_loadout_sanitize ec=0 scriptErr=0 tri=0 PASS: test_loadout_sanitize (278 checks)
test_net_two_peers ec=0 scriptErr=0 tri=0 SUMMARY: 29 passed, 0 failed
test_pm_regression ec=0 scriptErr=0 tri=0 SUMMARY: 23 passed, 0 failed
test_rig_abuse ec=0 scriptErr=0 tri=0 SUMMARY: 40 passed, 0 failed
test_rig_balance ec=0 scriptErr=0 tri=0 SUMMARY: 18 passed, 0 failed
test_rig_fire ec=0 scriptErr=0 tri=0 SUMMARY: 48 passed, 0 failed
test_rig_harness ec=0 scriptErr=0 tri=0 SUMMARY: 37 passed, 0 failed
test_rig_hooks ec=0 scriptErr=0 tri=0 SUMMARY: 70 passed, 0 failed
test_rig_loadout ec=0 scriptErr=0 tri=0 SUMMARY: 68 passed, 0 failed
test_rig_player_smoke ec=0 scriptErr=0 tri=0 SUMMARY: 10 passed, 0 failed
test_vm_build ec=0 scriptErr=0 tri=0 PASS: test_vm_build (887 checks)
test_vm_gadgets ec=0 scriptErr=0 tri=0 PASS: test_vm_gadgets (421 checks)
test_w01_carbine ec=0 scriptErr=0 tri=0 SUMMARY: 38 passed, 0 failed
test_w02_nailer ec=0 scriptErr=0 tri=0 SUMMARY: 46 passed, 0 failed
test_w03_cryo ec=0 scriptErr=0 tri=0 SUMMARY: 36 passed, 0 failed
test_w04_tesla ec=0 scriptErr=0 tri=0 SUMMARY: 58 passed, 0 failed
test_w05_sliderule ec=0 scriptErr=0 tri=0 SUMMARY: 23 passed, 0 failed
test_w06_revolver ec=0 scriptErr=0 tri=0 SUMMARY: 32 passed, 0 failed
test_w07_sonic ec=0 scriptErr=0 tri=0 SUMMARY: 82 passed, 0 failed
test_w08_railgun ec=0 scriptErr=0 tri=0 SUMMARY: 44 passed, 0 failed
test_w09_grill ec=0 scriptErr=0 tri=0 SUMMARY: 58 passed, 0 failed
test_w10_drum ec=0 scriptErr=0 tri=0 SUMMARY: 58 passed, 0 failed
test_w11_sledge ec=0 scriptErr=0 tri=0 SUMMARY: 80 passed, 0 failed
test_w12_boomerang ec=0 scriptErr=0 tri=0 SUMMARY: 82 passed, 0 failed
test_w13_petebot ec=0 scriptErr=0 tri=0 SUMMARY: 50 passed, 0 failed
test_w13_teardown ec=0 scriptErr=0 tri=0 SUMMARY: 10 passed, 0 failed
test_w14_textbook ec=0 scriptErr=0 tri=0 SUMMARY: 42 passed, 0 failed
test_w15_emp ec=0 scriptErr=0 tri=0 SUMMARY: 38 passed, 0 failed
test_w16_detour ec=0 scriptErr=0 tri=0 SUMMARY: 45 passed, 0 failed
```

Highlights:
- **Real enemies:** test_c_integration, test_c_rig, w04/07/09/10/11/12, test_f_review E and test_rig_balance hit the real `StarshipEnforcer.tscn` (and HeavyQuadMech/HotBoxMortar) with exact damage asserts.
- **Real network:** test_net_two_peers uses real ENet on 127.0.0.1 with 2 SubViewport worlds. It covers spoofed senders, client fire → host damage once → relay, and a client-thrown textbook replicated to the other peer.
- **Abuse:** test_rig_abuse covers catch spam, forged hold/slam, NaN/INF args, bad origin and an evil lobby loadout. test_loadout_sanitize has 278 checks.
- **Balance:** `docs/pve/reports/weapons_balance.md` lists TTK for 16 weapons × 3 tiers against every enemy and boss. All P0/P1 weapon-side changes are applied.
- **Adversarial review:** `docs/pve/reports/weapons_adversarial_review.md`. All 5 P0s are fixed and tested, and every weapon-side P1/P2 is fixed.

### Screenshots (opened and inspected)
- Real match, viewmodel arm fix: `build/captures/hud/armfix2/realmatch_{zucrow_carbine,grade_curve_revolver,lorentz_railgun,boilermaker_sledge,bluelight_emp,textbook_grenade}.png`.
- Viewmodels: `build/captures/weapons/H1/v4`, `H1/v5`, `H2/`, `H3/` (polish/, cooldown/, inflight/, armfix/).
- VFX: `build/captures/weapons/G/` (incl. squirrel_1/2), `D/` (tesla chain, sonic, flame), `E/` (boomerang_out/back/close/split, mortar_boom), `F/` (textbook_formula_burst_b, detour wall, drone), `C-ballistics/` (carbine ping, revolver A+, nailer chain, cryo nova, railgun pierce, ion trail).
- Real-match capture of any weapon: `build/logs/weapons/H3/realmatch_vm.ps1 -Ids "<id,...>" -OutDir <dir>`.

## Known gaps (honest)
1. **Enemies requests still open:** `weapons_to_enemies_brittle_overwhelmed.md` (balance P0: brittle shatter has no cooldown, so cryo + kinetic gets ×3 on loop, bosses included), `weapons_to_enemies_aggro_mult.md` (Library Mode), `weapons_to_enemies_gadgets.md`, `weapons_to_enemies_status_api.md` (apply_slow/taunt/status/clear_cryo hooks; we use fallbacks).
2. **Net request open:** `weapons_to_net_loadout_sanitize.md`. The rig sanitizes on the host, but Net still stores and replicates the raw lobby dict, which the HUD and scoreboard read.
3. **Audio:** 14 ids are unregistered (`weapons_to_audio_missing_ids.md`) and play near-silent. `impact` isn't a registry id; PM falls back to `wpn_hit_world`. Nothing has been verified by ear.
4. **Third-person models** show tier 0 and no skin until Combat applies `weapons_to_combat_world_model_tier_skin.md`. Rest Stops keys skins by slot (`weapons_to_reststops_skin_keys.md`); the rig accepts both.
5. **Network coverage:** only the textbook is tested as a world entity across 2 peers. The drone, wall and boomerang replicas, and the CyberDeck RPC path, are not tested over real ENet; their host-side validation functions are tested directly. No 2-process LAN play session was run by Weapons.
6. **Mods:** roll magnitude is a �20% band (roll_spread; rivet is flat). The mag_size perk survives refill and sync (test_loadout_perks_rolls, test_rig_hooks). Squirrel followers are local-only cosmetics. The waffle_fry skin is verified both in test_vm_build and in inspected captures (build/captures/weapons/H1/skins2/textbook_grenade_waffle_fry_t0_hip.png, plus the default-skin textbook_grenade_t0_hip.png). The textbook bookmark ribbon is shortened so it no longer reads as a rod piercing the book.
7. **Visual test scenes:** most VFX captures are synthetic scenes with capsule stand-ins. Only the six weapons above are captured in a real match, and ADS wasn't captured in a real match. The rig's local flash uses WeaponFX.
8. **Test dummy vs EnemyBase:** the harness dummy doesn't model the cryo cap/decay or Overwhelmed. EnemyBase-specific asserts run against the real Enforcer instead.
9. **Unlocks:** host hack-unlock checks read the host's GameState (party-wide unlock state).
10. **Other teams' files:** they intermittently fail to parse during their edits, which can fail whole-project runs. Not Weapons code.
11. **GDD questions:** these behaviours aren't specified in the GDD. The textbook slows bosses 10%, bosses get half the detour stun, and the sledge slam falls off to 40% at its edge.

## Real 2-process LAN verification (2026-12-07)
Command: `powershell -ExecutionPolicy Bypass -File tools\run_lan_test.ps1 -Port 0 -Timeout 220 -ExtraArgs "--weapons_lan_probe"` (real PurdueOneToOneWorld, headless). Probe: tests/pve/weapons/lan_probe.gd. The --weapons_lan_probe user arg enables it, so it does nothing in normal play.
Final run lan_20261207_100300: host 27/0, client 13/0, harness PASS. All four client-side actions replicate:
- Pete-Bot drone: host spawns it, the client sees a replica, and the drone engages; damage and destruction mirror on the client.
- Orange-Barrel wall: same checks pass.
- Boomerang: host-validated hit, and a PERFECT catch from the remote client validated on the host.
- CyberDeck quickhack: executes on the host, the EMP damages the sentry, and the client gets the fx.
Bugs found and fixed:
- Boomerang catch: impossible for remote clients (WeaponRig had no state push when the boomerang turned back; fixed with _state_sync_tick).
- Freed taunt target: the meta kept a reference to a freed taunter (fixed by WeaponContext clearing it on exit; Enemies guard requested in weapons_to_enemies_taunt_freed_guard.md).
- CyberDeck host gate: the host rejected every remote hack, because PlayerController enables hacking only for the local player. CyberDeckAbility now validates the owner server-side (alive, not downed, can_use_weapons, not in a vehicle); covered by test_rig_deck_gate (11/0).
After these fixes: full suite of 40 files, 0 failures, 0 script errors. Logs: build/logs/weapons/lan/, build/logs/weapons/B-rig/suite/.
