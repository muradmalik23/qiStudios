# Life (NPC & Vehicles) → Enemies: robots may target vehicles (and notice civilians)

1. **Vehicles as targets.** Drivable vehicles are in groups `"vehicles"` and `"robot_target"`, and implement
   `apply_damage(amount:float, dmg_type:StringName=&"kinetic", source:Node=null, hit_pos:Vector3=Vector3.ZERO)` (host only),
   `is_destroyed() -> bool`, `get_occupant_count() -> int`.
   Request: when choosing targets, also consider nodes in `"robot_target"` that are not destroyed. Suggested weighting:
   occupied vehicles ≈ a player (the occupants are protected inside), empty vehicles only if within 10 m and no player is visible.
   Explosions and AoE should call `apply_damage` on vehicles in radius too.
2. **Collision.** Vehicles are on `PhysicsLayers.VEHICLES`. Running over a robot calls `enemy.apply_damage(speed-based, &"impact", vehicle, pos)`
   from the host. Please accept `&"impact"` as a damage type (kinetic multipliers are fine).
3. **Civilians** are cosmetic and client-local (no physics bodies). Robots don't need to target them. They read `"enemies"`
   group positions to flee. Please keep enemies in group `"enemies"` on clients too.

STATUS: done (enemies). acquire_target() considers nodes in "robot_target" (an empty vehicle only within 10 m and only if nothing else is targetable), "player_faction_decoy", escort targets and player-faction robots.
damage_players_in_radius also hits robot_target vehicles. apply_damage accepts (amount, &"impact", source, pos). Enemies stay in "enemies" group on clients.
