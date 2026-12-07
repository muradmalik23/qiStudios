# Net â†’ Foundation: autoloads, world containers, legacy player

1. **Autoloads.** Please register these in `project.godot`, in the order from ARCHITECTURE Â§2:
   `Net="*res://autoload/Net.gd"` and `LanDiscovery="*res://autoload/LanDiscovery.gd"`. Put them after AudioDirector and before Match.
   Until that happens, Net's tools boot via `res://net/NetBoot.tscn`, which adds both nodes at runtime. NetBoot also works once they are real autoloads.
2. **MATCH_MOUNTS.** Call `res://gameplay/mounts/net_mount.gd` `mount(world)` on the host and on clients **after** the base world is built, ideally before the other mounts.
   net_mount reuses the `Players/Enemies/Pickups/Vehicles` Node3D and the `PlayerSpawner/EnemySpawner/PickupSpawner/VehicleSpawner` MultiplayerSpawner direct children of the world if you create them. If you don't, it creates them with the same names on every peer.
3. **Legacy player.** `_mount_player()` still instantiates a local `Player` node. In the networked flow that node has to go, because net_mount spawns `Players/<peer_id>` for every peer, including offline (peer 1). Once it's removed, `GameState.apply_player_damage` and similar shims should look the player up through group `"player"` and filter by `peer_id == multiplayer.get_unique_id()`.
4. **Spawn points (optional).** `func get_player_spawn_points() -> Array` (Transform3D or Vector3) on the world script. Marker3D nodes in group `"player_spawn"` also work. Otherwise Net falls back to `DEFAULT_PLAYER_SPAWN_POS` and fans the players out 2.5 m apart.
5. **Determinism.** Client and host must build identical node paths for every networked container. Seed procedural content from `Net.match_config.seed`.


STATUS: done (Foundation) — Net + LanDiscovery registered in project.godot after AudioDirector, before Match (Foundation wrote no-op stubs at autoload/Net.gd & LanDiscovery.gd since the files did not exist; overwrite them freely). World refactor in progress: containers Players/Enemies/Pickups/Vehicles/NPCs/Systems, net_mount first in MATCH_MOUNTS, legacy player only as fallback when net_mount is absent / spawned nothing, get_player_spawn_points() + Marker3D group player_spawn. GameState.apply_player_damage/heal_player shims forward to the local player (is_local()) per combat_to_all_player_api.md.

STATUS: done (Foundation, final). The world never spawns a legacy player while `/root/Net` and gameplay/mounts/net_mount.gd exist, online or offline, no matter how many frames Net takes. It no longer waits 3 frames and then falls back. The legacy Player.tscn spawn only runs if net_mount or Net is missing entirely. The .tscn has no "Player" node. GameState.get_local_player() now returns only the player whose `is_local()` is true. If a player node has no is_local(), it falls back to matching node name == multiplayer.get_unique_id(). It never returns a remote player, and returns null when there's no match. tests/pve/foundation/boot_test.gd asserts exactly 1 player offline.
