# Weapons adversarial review (2026-12-07)

Scope: WeaponRig.gd, entities/weapons/**, CyberDeckAbility.gd, data/weapons/**, tests/pve/weapons/**. Review only; no source files were edited.

Line numbers come from the tree at about 04:00. WeaponRig.gd was being edited during the review, so lines can drift by about ±25.

Logs:
- `build/logs/weapons/review/`: one `<test>.log` per test plus `_summary.txt`.
- Probes: `probe_rig.gd/.log`, `probe_predict.gd/.log`, `probe_loadout.gd/.log`. Each one reproduces an item below.

## Test run status

All 33 `test_*.gd` files ran. The first run had three failures:
- `test_c_rig`: 6× "damage_dealt exactly once (got 2)"
- `test_w13_petebot`: parse error at :134 (the file was being edited)
- `test_f_rig_smoke`: detour wall missing

All three were fixed during the review. Re-runs at 03:56 show c_rig 25/0, f_rig_smoke 11/0 and petebot 49/0. The double damage_dealt emit on host/solo was fixed in `relay_damage_dealt` (WeaponRig.gd:1172-1173), and test_c_rig now guards it.

No test printed PASS or exited 0 while also logging SCRIPT ERROR or ERROR.

## P0

### P0-1: `params.catch` bypasses the host rate limit for every weapon
- **Where:** WeaponRig.gd:800 `if not ignore_rate and not bool(params.get("catch", false))`. The client side does the same at :632.
- **Repro:** probe_rig: 12 instant carbine shots give ok=3 without the flag and ok=12 with `{"catch":true}`.
- **Fix:** the host should only honor `catch` when the weapon's kind is `boomerang` and its state is in_flight/returning. Better: delete the param check and have `boomerang.can_fire`/`server_fire` decide. Strip `catch` in `_sanitize_params` for every other kind.

### P0-2: Charge, slam and overcharge values come from the client
- **Where:**
  - `_sanitize_params` (WeaponRig.gd:872-886) only clamps `charge` to 0..1 and `hold_sec` to 0..30.
  - rail.gd:32-44 trusts `hold_sec`.
  - melee.gd:52-60 trusts `slam`, `charged` and `charge`.
  - cone.gd:204 defaults a missing `charge` to **1.0**.
- **Repro (probe_rig):**
  - Railgun with `hold_sec=30` and no real hold gives `overcharge=true`.
  - Sonic with no charge param fires `full=true`.
  - Sledge tap with `slam=true` gives `mode=slam` (220 dmg / 6 m / stagger) on every swing.
- **Fix:**
  - The host records charge start from a `request_charge_begin(slot)` RPC (or from the previous shot) and computes `hold = now - start`. Clamp the client value with `min(client_hold, host_measured + RTT slack ~0.15 s)`.
  - Drop `slam` and `charged` from remote params.
  - Default cone `charge` to 0.

### P0-3: Clients choose their whole loadout (any weapon, Grad tier, infinite reserve, negative cooldowns)
- **Where:**
  - Net.gd:952-956 `_host_set_loadout` sanitizes types only. WeaponRig.gd:159-170 `_init_loadout` then passes the data to `Loadout.from_dict` → `from_net`.
  - Loadout.gd:233 accepts tier up to MAX_TIER. L243 copies `cooldown` raw, and L245-247 copy `mag/reserve/energy/charges` raw with no clamp.
- **Repro:** probe_loadout: `heavy=lorentz_railgun tier=4 mag=99999/7 reserve=1e9/35 cooldown=-100`, Grad perks active, pete `charges=50 cooldown=-999`, tesla `energy=1e6`.
- **Fix:**
  - Add a `Loadout.from_lobby(d)` for the host. It keeps only `{id}` per slot, checks ids against starters.json and lobby rules, forces tier 0 and no mods, and always calls `_fill_entry(s, true)`.
  - `from_net` must also call `_clamp_entry` and clamp cooldown to `[0, params.cooldown]`.

### P0-4: Quickhack RPC lets a client hit teammates and use locked hacks
- **Where:**
  - CyberDeckAbility.gd:661-686: the host checks sender, spec existence, range and RAM only. There is no `_is_quickhack_unlocked` call (that check is client-side only, at :378/:540), no target group check and no LOS.
  - The fallback at :971-977 calls `target.apply_emp(3.5, 95, owner)` on anything.
  - PlayerController.gd:3012-3024 `apply_emp` → `apply_damage` (:1784-1830) has no friendly-source filter.
- **Effect:** a modified client can Short-Circuit allies (95 dmg + 3.5 s EMP) through walls.
- **Fix:**
  - On the host: require `_is_quickhack_unlocked(hack_id)`, a target in group enemies/hackable/vehicles and not in `player`, and an LOS ray.
  - The fallback should refuse players.

### P0-5: Host/solo `predict()` and `server_fire()` mutate the same `entry` (double spend, rejected throws)
- **Root cause:** `_local_fire` (WeaponRig.gd ~644-666) calls `predict(self, stats, entry, …)` and then `_host_fire` on the same `loadout.get_entry(slot)` dict when `_is_server()`.
- **Repro (probe_predict, host rig):**
  - **Sonic** charges go 3 → 1 per shot: cone.gd:369-371 predict decrements, and :207 decrements again. The last charge is eaten by predict, and the host then rejects the shot.
  - **Boomerang**: every fresh throw is rejected with `cannot_fire`. boomerang.gd:302-308 predict writes `c_throw_ms`, and `can_fire` at :133-143 then sees el≈0 < 0.85·t_out.
  - **Tesla**: energy drops by 1.2 per tick instead of 0.6, so the battery drains at 2× the GDD rate (beam.gd:389 predict `_drain`, :251 server drain).
- **Impact:** this hits **every solo player and the host**.
- **Fix:** on the server, skip `predict`'s state mutations (pass a `entry.duplicate(true)` to predict when `_is_server()`), or keep prediction scratch out of `entry`.

## P1

1. **Overwhelmed applied twice when the source is null.**
   - WeaponContext.gd:513-516 applies it when `source == null`, and EnemyBase.gd:526 applies it whenever the source is not a player. A null source happens when the owner is freed, e.g. after a disconnect (L508-509).
   - Fix: drop `or source == null`.
2. **Quickhack damage bypasses WeaponContext.**
   - CyberDeckAbility.gd:968/976 skip damage_dealt, kill_feed and kill credit.
   - Fix: route through `ctx.deal_damage`, or emit on the host.
3. **Quickhack applies before RAM is consumed.**
   - CyberDeckAbility.gd:615-622 applies `_apply_quickhack_to_target` first and then calls `_consume_ram`, which can fail.
   - Fix: reserve RAM first and refund on reject.
4. **Solo free Pete-Bot is offline 30 s of every 75 s.**
   - deploy_drone.gd:160/168 use `next = now + cooldown(75)` with a 45 s life. GDD/lead ruling: a "free permanent" drone.
   - Fix: respawn ~5 s after death or expiry.
5. **Mods declared but not implemented:**
   - `library_mode`: `aggro_radius_mult` is only declared, at WeaponContext.gd:21. Nothing reads it.
   - `squirrels_foot`: `squirrel_followers` has no code. Its crit part works.
   - `hail_purdue_keychain` (WeaponContext.gd:622-624) heals the killer only while that killer `is_reviving()`. mods.json says it heals the reviver.
   - Fix: implement these or remove them from mods.json and the shop.
6. **Test harness gaps:**
   - All per-weapon "rig path" tests go through `server_fire_direct` (_harness.gd:394-395, ignore_rate=true), so `request_fire`, the sender check, the rate bucket and `bad_args` are never exercised.
   - test_net_two_peers only covers the spoofed sender (:225-227).
   - No test anywhere covers `bad_args`/`non_finite`, catch, forged charge, or the lobby loadout.
   - Fix: add a `via_rpc` mode to `fire_at`, plus net tests for rate, ammo, origin, dir, NaN, bad types, `catch` and `hold_sec`.
   - The harness also has no watchdog: a runtime error in `_run` hangs the test instead of failing it. Add `create_timer(N).timeout → FAIL + quit(1)`.
7. **Skips counted as PASS:**
   - `H.ok(true, …skipped)` at test_rig_fire.gd:97, :200, :217 and test_w10_drum.gd:218.
   - test_w15_emp.gd:133-137 prints INFO/KNOWN GAP with no assert.
   - test_data_cyberdeck.gd:153-157 skips the mirror checks and still quits 0.
8. **Dummy target diverges from EnemyBase, but asserts are labelled "EnemyBase":**
   - Weakpoint trust: _dummy_target.gd:164/178.
   - Cryo cap 5 vs 6 and no decay: :228 vs EnemyBase:32/1754.
   - No Overwhelmed or authority handling.
   - Affected asserts: w10:154, w11:141/150, w02:101, w05:70, w03:117.
   - Real-enemy tests mostly assert `hp1 < hp0`, or `not is_instance_valid(en) or …` (w10:214, w12:338). w11:198 skips brittle when the swing kills.
   - Fix: raise the real enemy's HP and assert exact damage.
9. **No real-enemy integration test** in w13_petebot, w13_teardown, w14_textbook or w16_detour (contract §9).

## P2

- **Revolver curve shot can also roll a random crit.**
  - hitscan.gd:157-162 sets `opts.crit` but not `no_crit`, so crit_mult stacks on curve_crit 2.5.
  - Fix: set `no_crit`.
- **Pellets: body and weakpoint groups give 2× damage_dealt per enemy per shot** (pellets.gd:84). Damage totals are correct.
- **Knockback applied twice to CharacterBody3D without `apply_knockback`.**
  - WeaponContext.gd:687-689 already adds velocity, and cone.gd:252-257 adds it again.
  - Fix: call the fallback only if apply_status returns false.
- **MortarShell's grad echo can be lost if the tree pauses.**
  - MortarShell.gd:374 vs :379 use timers with mismatched `process_always`, so the shell can be freed before the echo fires.
- **Perk key mismatch:** the `war_of_the_currents` perk param is `chains_bonus`, but beam.gd:295 reads `bonus_chains`. It only works today via the `chains:4` override.
- **Per-frame allocations:**
  - BoomerangProjectile.gd:338-365 `_overlap`: new query, arrays and a full enemies-group scan on every sub-step.
  - MortarShell.gd:241-246: `_exclude.duplicate()` and up to 6 new ray queries per frame.
  - `_params()` duplicates the params dict on every tick (beam.gd:24-39, cone.gd:176, stream.gd:25-40).
  - beam `rain_wetness()` calls `RenderingServer.global_shader_parameter_get` on every server tick, which stalls on the render thread (beam.gd:93-96).
  - _base.gd:22-29 `fx_call` walks `get_script_method_list()` on every call.
  - WeaponContext.gd:109-126 rebuilds excludes for every raycast, and :336 allocates a new SphereShape3D per call.
  - WeaponContext.log grows without bound on long-lived ctx (drone).
  - ThrownGadget._fx_textbook (:491-541) builds about 22 meshes and 12 Label3Ds plus new materials per detonation.
- **Leaks:** `reset_state()` in deploy_drone.gd:198, deploy_wall.gd:136 and throwable.gd:174 is never called, so the static registries survive across matches.
- **Audio:**
  - The Pete-Bot turret plays an sfx on every shot (6.7 Hz per drone; PeteBotDrone.gd:706). The contract limit is ≤8 Hz total.
  - The DetourWall deploy sfx plays twice (DetourWall.gd:118 and deploy_wall.gd:93/99).
  - These sound ids are missing from the AudioDirector registry (warnings in the logs): `wpn_carbine_ping`, `wpn_carbine_tail`, `wpn_rail_sticky`, `wpn_boomerang_catch`, `wpn_boomerang_hit`, `wpn_drum_boom`, `wpn_hit_body`, `wpn_sledge_slam`.
- **CyberDeckAbility.gd:**
  - Line 1 declares `class_name`; check whether that predates the contract's no-new-class_name rule.
  - Line 677 uses `_owner_player.is_inside_tree()` without `is_instance_valid`.
- **Design questions** (not in the GDD):
  - Textbook slows bosses 10% (ThrownGadget.gd:241/244).
  - EnemyBase.gd:957 halves the detour stun on bosses.
  - The sledge slam falls off to 40% at the edge (melee.gd:63-72).

## Checked and OK
- **Sync RPCs:** all world/sync RPCs require sender 1/0. request_reload, request_switch and sync check the owner.
- **Host fire validation:** `_host_fire` checks sender, block reasons, active/quick slot, finite values, dir length, origin ≤3 m, the rate bucket (except for `catch`), reload, can_fire and ammo, then spends ammo on the host.
- **No damage outside the host:** no replica, `play_fx`, `predict` or `replicate` path deals damage or spawns authoritative entities.
- **Multipliers not doubled:** EnemyBase applies the weakpoint, brittle ×3 and plasma multipliers once. The mortar hatch is not doubled.
- **Kill feed:** it goes through either the rig broadcast or the bus, never both.
- **Data:**
  - All 32 senior/grad perks are implemented.
  - Rarity, catalog, price and per-weapon GDD numbers match.
  - EMP opens the HotBoxMortar hatch (ThrownGadget.gd:203-206).
