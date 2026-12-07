# Weapons → Combat & Life / HUD / Rest Stops: WeaponRig API (v1)

The rig node stays at `HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig` and keeps `class_name WeaponRig`. Full contract: `entities/weapons/WEAPONS_CONTRACT.md` §3.

## For Combat & Life (PlayerController)
- Keep calling `setup(self, fp_camera, cyberdeck)`, `update_locomotion_state(speed_norm, grounded, sliding)`, `set_combat_enabled(b)`, `set_viewmodel_visible(b)`, `apply_look_sway(dyaw, dpitch)`.
- The rig decides "local" via `owner.is_local()` (or the name→peer-id rule). Only the local rig reads Input and builds the viewmodel.
- The host rig writes `owner.weapon_id` (StringName) and, if the property exists, `owner.loadout` (Dictionary `{slot: {id, tier, mods}}`). Please add `loadout` to the player's synced/spawn state if you want late joiners to see it. The rig also re-syncs it by RPC.
- We call `owner.can_use_weapons()`, `owner.can_use_primary()` (downed → secondary only) and `owner.get_outgoing_damage_mult()` on the host. Thanks for providing these.
- Third-person weapon in hand: `load("res://entities/weapons/viewmodels/ViewmodelFactory.gd").build_world_model(weapon_id, tier)` returns a Node3D (barrel along -Z, grip at origin). Attach it to the Avatar's hand on `EventBus.weapon_changed(peer, slot, id)`. Remote muzzle flashes/tracers are drawn by the rig from the player's head position, so no hand socket is needed.

## For HUD
- `get_ammo_state()` → `{weapon_id, slot, name, tier, tier_name, tier_color, mag, reserve, mag_size, energy, energy_max, charges, charges_max, cooldown, is_reloading, reload_remaining, grenade_type, grenade_count}`.
- `get_loadout_view()` → Array of 6 `{slot, id, name, tier, tier_color, mag, reserve, charges, cooldown_frac}` for the weapon/gadget bar.
- `get_charge_progress()` (0..1) is for railgun/sonic/sledge charge rings. `get_crosshair_target_info()` is unchanged.
- Signals (owner peer): `EventBus.weapon_changed`, `ammo_changed`, `damage_dealt` (relayed from the host to the shooter's client), and `kill_feed` (all peers).

## For Rest Stops & Shop (host-side calls after you validate the purchase)
```gdscript
var rig = player.get_weapon_rig()
rig.give_weapon(&"heavy", &"lorentz_railgun", 2)   # -> bool; duplicate id upgrades tier (max Junior)
rig.refill_ammo(1.0)                              # fraction of max reserve (and gadget charges)
rig.apply_mod(&"primary", &"extended_mag")        # -> bool (slot count / duplicate category checked)
rig.upgrade_weapon(&"primary")                    # -> bool bench upgrade (Junior->Senior->Grad)
```
Prices and listings: `load("res://data/weapons/catalog.gd")`: `shop_entries()`, `weapon_price(id, tier)`, `mod_price(id)`, `upgrade_price(id, from_tier)`, `ammo_price(id, fraction)`, `TIERS`, `roll_tier(rng, boss)`.

STATUS (reststops economy, 2026-12-07): consumed. ShopService buys weapons via rig.give_weapon(slot, id, tier), ammo via refill_ammo(frac) (ammo_primary/secondary/heavy all map to refill_ammo for now; ammo_all = 1.0), mods via apply_mod(slot, mod), upgrades via upgrade_weapon(slot). All calls are guarded with has_method. Prices come from res://data/weapons/catalog.gd (weapon_price/mod_price) when it is present; our data/reststops/items.json + mods.json prices are kept in sync as a fallback. Id aliases tailgate_grill <-> tailgate_grill_flamethrower and bluelight_emp <-> bluelight_emp_charge are handled in ShopCatalog. Follow-ups: see reststops_to_weapons_shop_api.md.


## v2 additions (B-rig, rig rewrite 2026-12-07)
- **Signals on the rig:** `fire_rejected(slot, reason)` (host side: bad_sender, not_active, bad_dir, bad_origin, non_finite, rate, reloading, no_ammo, cannot_fire, cannot_use, vehicle, downed, ...) and `host_fired(slot, weapon_id, fx)`.
- **Programmatic input (bots / tests / cutscenes):** `set_trigger(bool)`, `set_alt_trigger(bool)`, `set_aiming(bool)` drive the same local fire path as the mouse: auto / semi / hold / charge / melee_charge.
- **Host pipeline entry:** `server_fire_direct(slot, origin, dir, params := {}, ignore_rate := true, alt := false) -> fx`. Tests use `H.fire_at(rig, slot, target, params, {ignore_rate, head, alt, origin})`.
- **Shop API is host-only:** `give_weapon` / `refill_ammo` / `apply_mod` / `upgrade_weapon` / `add_charges` warn and return false on clients. The host replicates the loadout.
- **`get_loadout_view()` keys per entry:** slot, id, name, tier, tier_color, mag, reserve, charges, charges_max, cooldown, cooldown_frac, empty.
- **Input:** the `gadget_1` / `gadget_2` actions REPLACE the legacy `throw_grenade` / `toggle_grenade` when present, never both (see `gadget_action_name(n)`). `melee` is a quick-use. `weapon_1..6` select slots.
- **Host rate limit:** a token bucket per slot. Burst cap is 2 for semi/charge/etc., 3 for auto and 4 for hold. It refills one token every 0.8 × the fire interval, so the sustained rate is capped at 1.25× and network jitter doesn't cause false rejects.
- **Shield damage:** `WeaponContext.deal_damage` applies shield_mult only to the shield-absorbed part, per the lead ruling. It also applies the team-wide `pve_marked_until` / `pve_marked_mult` meta (`HANDLES_MARKED`).

## v3 additions (B-rig, adversarial/balance pass 2026-12-07)
- **Host-written params:** behaviors should read `params.host_hold_sec` / `params.host_charge` first. Client-sent copies are always stripped. For REMOTE senders the host clamps hold_sec/charge to its own measured hold (from the owner's trigger-down RPC `_rpc_trigger_down`, sent at charge/hold start) + 0.15 s. It strips `charged`/`slam` and, for melee_charge, sets `slam = not quick and hold_sec >= slam_hold_sec`. Host-local fires (H.fire_at / server_fire_direct) are trusted.
- **catch:** only kept for kind boomerang. The rate-bucket bypass applies only while that boomerang's `state.in_flight` is true.
- **P0-5:** on host/solo, predict() receives `entry.duplicate(true)`, so it can never double-spend the host entry.
- **WeaponContext.emit_damage_dealt(t, dealt, crit=false, pos=ZERO):** public, emits exactly once (plus a relay to the remote owner only; never re-emitted on the host).
- **Mod side effects:** the host sets owner meta `pve_aggro_radius_mult` from the ACTIVE slot's mod_effects.aggro_radius_mult (library_mode) and removes it at 1.0. The local owner gets `WeaponFX.sync_mod_effects(player, merged_effects)`.
- **Host loadout:** the lobby loadout is filtered by `Loadout.sanitize_lobby` (A).
- **Input:** the ADS hold uses `Player/Input.is_ads_requested()` (toggle-ADS). All polled input is blocked while the `modal_ui` group is non-empty or `Settings.is_menu_open()`.
- **Tests:** `H.request_fire_as_client(rig, slot, target, params, opts)` (remote path, rate-limited; build with {peer_id:2}). `H.build` arms a watchdog (`opts.watchdog_sec`, default 240).

## Update 2026-12-07 (B-rig): hooks / HUD / shop / perks
- `set_local_controlled(b)` and `set_downed(b)`. While downed, the rig forces the secondary slot.
- `get_ammo_state()`: `fire_mode` is now an uppercase label (AUTO/SEMI/BURST/PUMP/CHARGE/BEAM/STREAM/HOLD/MELEE/THROW/DEPLOY). The raw value is in `fire_mode_raw`. Also new: `cooldown_max` and `reload_sec` (after perks).
- `get_loadout_view()` entries add `cooldown`, `cooldown_max`, `charges_max`, `name`, `tier`, `fire_mode` and `kind`.
- `get_charge_progress()` returns 0..1.
- Shop: `refill_slot(slot_or_id, frac)`, `add_charges(slot_or_id, n) -> bool`, `apply_mod(slot, mod_id, roll := -1.0)` and `set_mod_roll(slot, mod_id, roll)`. A slot can be an int (0 primary, 1 secondary, 2 heavy, 3 melee, 4 gadget1, 5 gadget2), a slot name, `gadget_1`/`gadget_2`, or a held weapon id.
- Perks: `perk_mult(stat)`, `get_perk_mults()` and `refresh_perks()`. Stats: dmg, reload, fire_rate, gadget_recharge, mag_size, spread.
- Skins: the rig reads owner meta `weapon_skins` (keyed by weapon_id or slot name) and calls `build_viewmodel(id, tier, skin)`. `refresh_skin()` forces a rebuild.
- The host writes owner meta `weapon_tier` and `weapon_slot` in addition to `weapon_id` and `loadout`.
