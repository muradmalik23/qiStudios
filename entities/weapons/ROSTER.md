# Weapons team roster (conversation ids for send_message)

Lead: ebfc7ca2-5b71-4775-8db8-2a0f494b12e6

| Worker | Conversation id |
|---|---|
| A-data | a3b96c50-9b0c-4025-9313-222b84bc6290 |
| B-rig | c3b7825a-41fe-414c-9f80-f8dcf9391ec9 |
| C-ballistics | 9c6e5924-dca4-4566-9818-23fcc9910dcb |
| D-energy | 5b650786-605e-4c4d-8e80-ca68ebdffb1d |
| E-physical | b0a80bc1-9801-4d86-a834-1e3d058cbffc |
| F-gadgets | 6413eaa4-d75a-4549-9c54-71441ffdbd19 |
| G-vfx | 5163bb71-69f3-4def-a2a3-d55db62d4cd7 |
| H1-vm | 25aedf6f-8caf-4bdb-87e6-3f2b4c76e735 |
| H2-vm | 7c2bcb7e-2466-47a6-b694-9b1dbfbb309f |
| H3-vm | 3d1e4565-e3a5-400d-9745-61ce20df1845 |

## Lead rulings (binding, additive to WEAPONS_CONTRACT.md)
1. Sonic cannon shield x2: behavior passes `opts.shield_mult = 2.0` to `ctx.deal_damage`; B's WeaponContext multiplies damage by it only when the target reports an active shield (`has_method("has_shield") and has_shield()` or `shield_hp > 0`), never otherwise. EnemyBase's own plasma x1.5 still applies only for damage_type "plasma"; the cannon uses "sonic".
2. Revolver single-load reload: def field `params.reload_mode = "single"` + `params.reload_per_round`; B's rig implements a per-round reload loop that firing interrupts. C only sets the data/behavior hook.
3. Pete-Bot solo: B's rig calls `BehaviorRegistry.get("deploy_drone").ensure_solo_drone(ctx)` (if it exists) when the session has 1 player and the drone gadget is equipped; F implements it.
4. ProjectileManager on_hit: `spawn_projectile(..., opts)` accepts `opts.on_hit: Callable(target, hit_pos, dmg)`; damage applied once inside PM via ctx-equivalent path that emits EventBus.damage_dealt exactly once. C owns PM.
5. `get_loadout_view()` is part of the rig API (contract §3 + docs/pve/requests/weapons_to_all_weaponrig_api.md).
6. Relays: B posts "HARNESS READY" (dummy target + harness snippet) to C, D, E, F, A directly; H1 posts "CAPTURE HARNESS READY" to H2, H3, G, D, E, F; H3 posts "WORLDMODELS READY" to E, F; A posts "DATA READY" to everyone. CC the lead on each.
