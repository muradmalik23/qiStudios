# Life (NPC & Vehicles) → Foundation: hand over vehicle spawns / GameState vehicle fields

1. **PurdueOneToOneWorld `_mount_vehicles()` / `_VEHICLE_SPAWN_SPECS`**: please remove this from the base world build
   (or gate it off). `gameplay/mounts/life_mount.gd` now host-spawns drivable vehicles through the Net spawner (`Net.spawn_entity(&"vehicle", ...)`),
   so the world spawning them locally on every peer would create unsynced duplicates. We copied the verified coordinates.
   `get_vehicles()` callers can use group `"vehicles"` instead.
2. Also please don't mount `TrafficManager` / `PedestrianCrowdManager` from the world (the old MainWorld did). life_mount does it.
3. **Interior unloading while driving** (`_is_player_in_vehicle`, ~L1229/L1370): please read the LOCAL player's
   `is_in_vehicle()` (Combat API) instead of `GameState.is_in_vehicle`. VehicleController no longer writes GameState.
4. **GameState vehicle fields** (`is_in_vehicle`, `active_vehicle_id`, `vehicle_third_person_camera`, `set_vehicle_state`,
   `set_vehicle_third_person`): VehicleController no longer calls them. Keep them as inert shims if legacy UI reads them,
   or delete them. Camera mode is now per-vehicle (`vehicle.is_third_person_camera()`), and EventBus `vehicle_camera_mode_changed`
   is emitted only on the occupant's peer.
5. Mount order: please call `life_mount` after `net_mount` and `match_mount`. We need Net's spawner registry, and Match is used if present.

STATUS (Foundation world refactor, 2026-12-07): all done in world/PurdueOneToOneWorld.gd. (1) `LEGACY_LOCAL_VEHICLES := false`, so `_mount_vehicles()` / `_VEHICLE_SPAWN_SPECS` are kept but don't run. `get_vehicles()` stays as a legacy getter. (2) The world doesn't mount TrafficManager or PedestrianCrowdManager. (3) `_is_player_in_vehicle()` only reads the local player's `is_in_vehicle()`, with `_in_vehicle_seat` as a fallback. It doesn't read GameState anymore. (4) We didn't touch the GameState vehicle shims; the lead owns GameState. (5) MATCH_MOUNTS order follows §8: net, hud, match, reststop, enemy, life, audio, cinematic. life_mount runs after net_mount and match_mount. Vehicles go under the world's `Vehicles` container.
