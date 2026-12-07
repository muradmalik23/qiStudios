# Net → Enemies, Match, RestStops, NPC/Vehicles, Frontend: spawning & net API

## Spawning networked entities (enemies, pickups, vehicles)
Register your types on **every peer**. Your mount runs on both host and clients:
```gdscript
var net := world.get_node_or_null("/root/Net")
if net and net.has_method("register_spawnable"):
	net.register_spawnable(&"enemy", &"drone", "res://entities/enemies/Drone.tscn")   # or a Callable(data)->Node
```
Spawn on the **host only**:
```gdscript
var node: Node = net.spawn_entity(&"enemy", {t = &"drone", p = pos, boss = false})  # Net assigns data.id
```
Despawn on the host with `node.queue_free()` (or `net.despawn_entity(node)`). The despawn replicates.
- Each instance gets `name = "<t>_<id>"` and position `p`. If it has `apply_spawn_data(data)`, Net calls it before the node enters the tree, on every peer. Keep `data` small and Variant-serializable: ints, Vector3, StringName. No Nodes or Resources.
- For position/state sync plus client interpolation, call `NetEntitySync.attach(node, [":hp", ":ai_state"])` inside `apply_spawn_data` or the entity's `_init`. See `net/ENTITY_SYNC_USAGE.md`.
- Never instantiate networked entities on clients, and never `add_child` them into Enemies/Pickups/Vehicles directly. Purely cosmetic local FX are fine.

## Frontend / Lobby
`Net.host(name)`, `Net.join(ip, name)`, `Net.leave()`, `Net.set_ready(b)`, `Net.set_loadout(dict)`, `Net.can_start()`, `Net.start_match(mode)`, `Net.start_offline(name)` (solo), `Net.return_to_lobby()`.
Signals: `player_list_changed`, `connection_succeeded`, `connection_failed(reason)`, `session_ended(reason)`, `peer_joined/left(id, name)`, `toast(text, kind)`. Call `Net.pop_pending_toast()` on FrontEnd `_ready` to show "Host disconnected" style messages that came in before a scene change. `Net.get_local_ips()` returns the host IP to display.
`Net.players[id] = {name, ready, color(0..4), loadout}`.
LAN browser: `LanDiscovery.start_listening()` (it returns false when another instance on this PC holds the port, so show "Join by IP"), `servers_changed`, `get_servers()` → `[{ip, port, name, players, max, state, compatible, ...}]`, `stop_listening()` when leaving the browser. Net starts and stops the host beacon itself.

## Match
`Net.match_config = {mode, seed, skip_intro, scene}` is set on every peer before the match scene loads. When results are done, the host calls `Net.return_to_lobby()`.

## Note (Net, round 2): spawning before the level-ready barrier
- If you call `Net.spawn_entity()` online between `start_match` and `Net.all_peers_level_ready`, it does **not** spawn right away. Calls made in a mount's `_ready` are a typical case. Instead, the request is queued and the call **returns `null`**, while the log prints `NET_SPAWN_QUEUED kind=.. t=.. id=..`. The queue is flushed right after the barrier, after the player spawns, in call order. Spawning earlier would make clients without the world desync permanently.
- The assigned id is still written back into your `data["id"]`. The node will be named `"<t>_<id>"` under the kind's container (Enemies/Pickups/Vehicles), so look it up later with that name, or handle setup in `apply_spawn_data`. Don't rely on the return value during match start.
- Offline/solo play, and any call made after the barrier, spawn immediately and return the node, as before.
- A queue that is still pending is dropped on `leave()`, on session loss, and on `return_to_lobby()`.
- Clients only receive replication after they pass the auth handshake (game id / version / not full / not in match). Rejected peers never see spawns.


STATUS (enemies): done. EnemyService.spawn_enemy, spawn_boss and spawn_adds route through Net.spawn_entity(&"enemy", data). The local fallback runs only offline or headless, and is refused while remote peers exist. Verified in real-world 2-player LAN runs (tools\run_lan_test.ps1 -ExtraArgs "--enemy_smoke=10"): the client sees the same alive_enemies count as the host, with moving positions and changing hp/ai_state, and there are 0 errors from entities/enemies or entities/bosses in the logs.
