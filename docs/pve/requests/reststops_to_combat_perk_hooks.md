# Rest Stops (economy) -> Combat/Player/Weapons: perk + consumable hooks

All hooks are optional. PerkService/ShopService fall back to the behavior listed in brackets.

## Perk modifier contract (binding, rev 2: adversarial-review fix #8/#9)
PerkService is host-authoritative. It recomputes each peer's active modifiers at 5 Hz. Whenever they change, and on every resync, it pushes a summary to the OWNING peer with `rpc_id(peer, "_rpc_perk_summary", summary)`. The same application step runs on BOTH the host's and the owner's copy of that player node (`Players/<peer_id>`, group "player"):

- **meta `perk_mods`**: `Dictionary[String stat -> float]`, set on host AND owner and kept current. A stat that is no longer active is removed, not set to 1.0.
- **meta `perk_immunity`**: `Array` of StringName (Balanced Bowl: `&"slow"`, `&"burn"`), on host AND owner.
- **`set_stat_modifier(&"perk", stat, value, 0.0)`**: if the player has this method, it is called on host AND owner for each active stat. When a stat goes away, it is called once with its neutral value (1.0, or 0.0 for `_add` stats).
- **`add_overshield(amount, hold_sec, decay_per_sec)`**: called on the host when the perk is granted. On the owner it is called once per grant id when the summary arrives, so a resync does not apply it again. **The host is authoritative; treat the owner call as prediction/visuals only.** Chicken Armor: 75, 30 s hold, then 1/s decay. [Fallback without add_overshield: PerkService raises the HOST's shield/max_shield and decays it itself. Nothing changes on the owner.]
- The summary dict also carries `overshields: [{id, amount, hold_sec, decay_per_sec, left, hold_left}]` for HUD use, plus `PerkService.get_stat_mult(peer, stat)` on the host.

### Stat names (exactly these keys)
| stat | meaning | read where |
|---|---|---|
| move_speed, sprint, jump | mult, >1 = better | **OWNER-side** (movement is owner-simulated); the host may also read them for validation |
| air_dash_add | additive count of mid-air dashes (Earhart, cooldown in perks.json special) | owner-side movement |
| armor | mult on armor, >1 = better | host (damage authority) |
| revive_time, knockback, fall_dmg | mult on time/damage TAKEN, <1 = better | host |
| max_hp_add | additive max HP | host |
| dmg, reload, fire_rate | mult, >1 = better (reload = reload SPEED) | Weapons/WeaponRig: host for damage; owner for fire/reload timing |
| gadget_recharge | mult, >1 = faster | Weapons (gadgets) |

> [!IMPORTANT]
> Perks have no gameplay effect unless Combat and Weapons consume these. PerkService only publishes the values: set_stat_modifier, the metas, and add_overshield.

## Other hooks
- `add_consumable(id, n)` / `get_consumable_count(id)` / `use_consumable(id)`. [Fallback: player meta `consumables` Dictionary. med_kit and pizza_slice are stored there.]
- `give_equipment(id)`. [Fallback: player meta `equipment`, used for jetpack_tray.]
- `cleanse_status()` or `clear_status_effects()`. [Fallback: remove the metas pve_slow_until, pve_burn_until, pve_stun_until and pve_overwhelmed_until.]

## New ShopService reject reasons (for UI)
- `too_far`: the buyer is more than 25 m from the stop's safe center.
- `use_citybus`: citybus_fare is not sold through the shop. Use CityBus.host_travel.
- `mobile_order` is no longer a ShopService item. RestStop.host_mobile_order(peer) is the only path.

STATUS: partial (combat r3: set_stat_modifier(source, stat, value, duration) / clear_stat_modifiers / get_stat_mult implemented: move_speed, sprint, jump (sprint/jump replicated via synced net_move_mods for prediction), max_hp_add, revive_time, knockback, heal_mult, armor, dmg (via get_outgoing_damage_mult). fall_dmg/reload/fire_rate/gadget_recharge are only exposed via get_stat_mult(stat) for other systems to read. add_overshield(amount, hold, decay)/get_overshield(). DECLINED: consumables/equipment - meta fallback is fine.)
