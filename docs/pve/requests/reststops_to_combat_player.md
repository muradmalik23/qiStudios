# Rest Stops → Combat (Player): what rest stops call on the player

From: Rest Stops core. All calls are guarded (`has_method` / `in`), host-side unless noted.

Used now (from combat_to_all_player_api.md): `heal(amount, overheal)`, `add_shield(amount)`, `respawn_at(xform)`, `add_boiler_bucks(delta)` (only without Match), `is_alive()` / `is_dead()` / `life_state`, `is_local()`, `get_weapon_rig()` → `refill_all_ammo()` (else `refill_ammo(1.0)`), `max_shield`, `hp` / `max_hp`.

Interaction: our interactables (Occupation Node, heal kiosk, clerk, workbench, bus stop, respawn pad, Blue-Light callbox, Knoy bay) are in group `interactable`, have an Area3D on PhysicsLayers.INTERACT_HACK, and implement `interact(actor)` + `get_interaction_prompt()`. We ALSO support `interact_hold(actor, delta)` if you switch to hold-to-interact (hack advances by delta; channel cancels 350 ms after holds stop). Single `interact()` starts a 6 s channel that cancels if the actor moves > 3 m away.

Asks:
1. `teleport_to(xform: Transform3D)` (host + owning client safe) for CityBus fast travel — we currently set global_transform/velocity/net_pos and RPC the owner, which may fight your client-authoritative movement.
2. `cleanse_status()` (clear burn/slow/etc.) — OneBowl/Scoops cleanse heal calls it if present.
3. Optional: `get_life_state()` already handled; nothing else required.

Please append `STATUS: done/declined (reason)`.

STATUS: done (combat r3: teleport_to(xform) host-authoritative without state change (shared _host_teleport with respawn_at; owner via _rpc_owner_teleport; exits vehicle first), cleanse_status()/clear_status_effects() clears emp/cryo/graded/drift/pin + pve_* metas; stat mods + overshield as in reststops_to_combat_perk_hooks.md.)
