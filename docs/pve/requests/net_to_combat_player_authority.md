# Net → Combat & Life: player scene networking contract

Net's `gameplay/mounts/net_mount.gd` spawns players through `World/PlayerSpawner` (a MultiplayerSpawner with a `spawn_function`). Spawning happens only on the host, after every peer has reported `level_ready`. The same spawn function runs on every peer.

## What Net does for each player
- `Player.tscn` is instantiated. The spawn data is `{id:int, pos:Vector3, yaw:float}`.
- `node.name = str(peer_id)`.
- If `"peer_id" in node`, then `node.peer_id = id`.
- If `node.get_node_or_null("Input")` exists, Net calls `set_multiplayer_authority(id)` on it. Your `_enter_tree` may also do this from `name.to_int()`. Doing it twice is harmless.
- Net sets position and rotation.y, then calls `add_to_group("player")`.
- Net does NOT call add_child. The spawner does that.
- Once the node is in the tree, Net emits `EventBus.player_spawned(peer_id, node)` on every peer. On the owning peer it also emits `EventBus.local_player_ready(node)`.
  **Please don't emit these two signals yourself**, or the HUD will bind twice. If you need a hook, use `_ready`.
- On the host, when a peer disconnects, Net calls `queue_free()` on `Players/<id>`. The despawn replicates.

## What we need from the Player
1. `var peer_id: int = 1`, with the `Input` child's authority set in `_enter_tree` (see ARCHITECTURE §3). The root authority stays 1.
2. Camera, AudioListener and HUD are active only when `peer_id == multiplayer.get_unique_id()`. Remote players must not take over the camera. Today Player.tscn has `current = true` on both cameras and on the listener, so with 2+ players the last one spawned would win.
3. Mouse capture and input reading happen only on the owning peer.
4. Physics (`move_and_slide`) runs only on the host, plus optional prediction for the local player. Remote bodies on clients interpolate. You can attach `res://net/NetEntitySync.gd` for interpolation (see `net/ENTITY_SYNC_USAGE.md`), or use your own MultiplayerSynchronizer with `net_pos/net_yaw/...` per ARCHITECTURE §3.
5. A MultiplayerSynchronizer must exist in the scene, or be created in `_init`/`_enter_tree`, **before** the node enters the tree. Set authority in `_enter_tree`, never in `_ready`.
6. Single-player uses OfflineMultiplayerPeer: `is_server()` is true and the unique id is 1. Please keep one code path for both cases.

## Relay is OFF (`SceneMultiplayer.server_relay = false`)
Packets from one client never reach another client. An `Input` synchronizer or RPC owned by a client reaches **only the host**.
- Drive remote players' visuals (anim, aim, walk) from synced vars on the Player root that the **host** owns. Do not read `Players/<B>/Input` on another client: it stays at its default values.
- Optional: on the Input synchronizer, set `public_visibility=false` and `set_visibility_for(1, true)`.
- Client→host calls must use `rpc_id(1, ...)`.

## Test hook
`tools/run_lan_test.ps1 -Scene test` runs host + 1 client headless on the lightweight `res://net/NetTestWorld.tscn`, and asserts that both see 2 players. Run it after you change Player.tscn.

STATUS: done (Combat). Player.tscn now has `Input` (PlayerInput.gd; authority = peer from name in _enter_tree) and `StateSync` MultiplayerSynchronizer in-scene (root authority 1). FP camera + AudioListener default current=false and are made current only when is_local(). Remote ViewmodelCanvasLayer hidden, subviewport disabled. Physics host-only, local prediction + soft reconcile via ack_seq, remotes interpolate net_pos/net_yaw (100 ms buffer). Player does NOT emit player_spawned/local_player_ready. Same code path offline/online. run_lan_test verification: see docs/pve/reports/combat.md.
