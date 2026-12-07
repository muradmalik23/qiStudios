# NET team internal spec (binding for Net sub-workers)

Contract source: `docs/pve/ARCHITECTURE.md` §1–3, §8, §9. Research sketches: `docs/pve/NET_HUD_AUDIO_RESEARCH.md` §1–2.
Godot 4.6.3, GDScript, **no `class_name`**, tabs for indentation, typed GDScript, every file must parse.
Never reference the globals `Net`/`LanDiscovery`/`EventBus` by identifier from net/ or mount code — use
`get_node_or_null("/root/Net")` etc. (the autoloads may not be registered in `project.godot` yet; Foundation owns it).
Inside `autoload/Net.gd` itself refer to LanDiscovery/EventBus via `get_node_or_null("/root/...")` too.

## Files & owners (sub-workers)
| File | Worker |
|---|---|
| `autoload/Net.gd`, `gameplay/mounts/net_mount.gd`, `net/NetSpawnRegistry.gd` (optional helper) | net-core |
| `autoload/LanDiscovery.gd`, `tests/pve/net/test_discovery.gd` | discovery |
| `net/NetEntitySync.gd`, `tests/pve/net/test_entity_sync.gd` | entity-sync |
| `net/NetBoot.gd` + `net/NetBoot.tscn`, `net/NetTestWorld.gd/.tscn`, `tools/run_lan_test.ps1`, `run_lan_host.bat`, `run_lan_join.bat`, `run_lan_firewall_allow.bat`, `tests/pve/net/test_offline.gd`, `tests/pve/net/run_all.ps1` | harness |

## Constants
`PORT := 24565`, `DISCOVERY_PORT := 24566`, `MAX_PLAYERS := 5` (`MAX_CLIENTS := 4`), `PROTOCOL_VERSION := 1`,
`GAME_ID := "BOILERDOWN"`, `MATCH_SCENE := "res://world/PurdueOneToOneWorld.tscn"`,
`LOBBY_SCENE := "res://ui/frontend/Lobby.tscn"`, `FRONTEND_SCENE := "res://ui/frontend/FrontEnd.tscn"`,
`LEGACY_TITLE_SCENE := "res://ui/TitleScreen.tscn"` (fallback when FrontEnd.tscn missing).

## Net autoload public API (`/root/Net`, extends Node)
```gdscript
signal player_list_changed
signal connection_succeeded                     # client: registered & got player list
signal connection_failed(reason: String)        # client: could not connect / rejected / handshake timeout
signal session_ended(reason: String)            # any: we left / host lost / kicked
signal peer_joined(peer_id: int, player_name: String)
signal peer_left(peer_id: int, player_name: String)
signal match_loading(scene_path: String, mode: String)
signal all_peers_level_ready(peer_ids: Array)   # host only: every (remaining) peer reported level_ready → spawn now
signal toast(text: String, kind: StringName)    # kind: &"info" | &"warn" | &"error"

var players: Dictionary = {}      # peer_id:int -> {name:String, ready:bool, color:int, loadout:Dictionary}
var cli: Dictionary = {}          # parsed user args (after `--`), keys without leading "--"; flag-only -> true
var in_match: bool = false
var match_config: Dictionary = {} # {mode:String, seed:int, skip_intro:bool, scene:String}
var last_error: String = ""

func host(player_name: String) -> Error           # ENet server on PORT, players[1]; starts LanDiscovery beacon
func join(ip: String, player_name: String) -> Error  # ENet client; on connected -> _rpc_register.rpc_id(1, name, PROTOCOL_VERSION)
func start_offline(player_name: String = "") -> void  # OfflineMultiplayerPeer, players = {1: {...}}
func leave(reason: String = "") -> void            # close peer, OfflineMultiplayerPeer, clear players, stop beacon, emit session_ended
func start_match(mode: String = "short", force: bool = false) -> Error  # host (or offline): rpc load_match on all
func return_to_lobby() -> void                     # host: rpc to all -> change to LOBBY_SCENE (or frontend), reset ready flags
func set_ready(ready: bool) -> void                # any peer -> host validates -> sync
func set_loadout(loadout: Dictionary) -> void      # any peer -> host sanitizes -> sync
func set_player_name(n: String) -> void
func can_start() -> bool                           # host: every non-host player ready (and >=1 player)
func report_level_ready() -> void                  # called by net_mount on every peer after the match world is mounted
func is_host() -> bool                             # multiplayer.is_server() (true offline)
func is_online() -> bool                           # peer is ENetMultiplayerPeer and connected
func local_peer_id() -> int                        # multiplayer.get_unique_id()
func get_player_name(peer_id: int) -> String
func get_local_ips() -> Array[String]              # IPv4 non-loopback, for showing host IP in lobby
func pop_pending_toast() -> Dictionary             # {text, kind} or {} — toast that survived a scene change (frontend shows it)
func get_cli(key: String, default: Variant = null) -> Variant
```
Rules:
- Same code online/offline. Never set `multiplayer.multiplayer_peer = null`; use `OfflineMultiplayerPeer.new()`.
- Connect `multiplayer.*` signals ONCE in `_ready` (SceneMultiplayer is persistent for the root) and branch on state; do not double-connect.
- Names: strip, max 16 chars, non-empty fallback "Player", dedupe "Bob (2)". Colors: host assigns lowest free index 0..4.
- Register RPC carries `PROTOCOL_VERSION`. Host rejects (full / in_match / version mismatch) by sending `_rpc_rejected.rpc_id(id, reason)` then disconnecting that peer ~0.25 s later. Client shows reason via `connection_failed`.
- Timeouts: client connect attempt 8 s (own timer) → `connection_failed("Host not responding at IP")`. Connected but no player list within 6 s → fail. ENet peer timeouts: `set_timeout(0, 5000, 20000)` (generous because world build blocks the main thread for seconds). Level-ready wait: 60 s, then host kicks peers that never reported (toast) and proceeds.
- `start_match`: host only (or offline). Sets `in_match`, tells LanDiscovery beacon state `in_game` (refuse joins), picks seed (`cli.seed` or random), RPC `_rpc_load_match(scene, mode, seed, skip_intro)` reliable `call_local`. Each peer: sets `match_config`, emits `match_loading`, clears level-ready bookkeeping, changes scene (threaded `ResourceLoader.load_threaded_request` + poll, then `change_scene_to_packed`; fallback `change_scene_to_file`). Scene override: `cli.match_scene` (for tests) else `MATCH_SCENE`.
- Level ready: `report_level_ready()` → host records local id directly, clients `_rpc_level_ready.rpc_id(1)`. When `ready_set ⊇ players.keys()` → host emits `all_peers_level_ready(ids)` exactly once per match. Peer leaving during wait → re-check.
- Disconnects: host on `peer_disconnected`: erase from players, sync, toast "<name> left the squad", `peer_left`. Client on `server_disconnected`: `leave("Host disconnected")`, set pending toast, change scene to FRONTEND_SCENE (fallback LEGACY_TITLE_SCENE). Host's net_mount frees the player node (despawn replicates).
- Toast: emit `toast` signal AND store as pending (overwritten by newer), `print("NET_TOAST ", kind, " ", text)`.

### CLI flags (parsed in `_ready` from `OS.get_cmdline_user_args()`)
`--host` `--join=IP` (bare `--join` = 127.0.0.1) `--name=NAME` `--autostart` `--expect=N` (default 1) `--skip_intro` `--quit_after=SEC`
`--mode=short|full|dead` `--seed=N` `--capture_dir=PATH` `--offline` (start_offline + start_match immediately) `--match_scene=res://...` (test override).
- `--host` → `host(name)`; `--join` → `join(ip,name)`. If `LOBBY_SCENE` exists and we are not autostarting, change to it after success (deferred).
- `--autostart` on host: when `players.size() >= expect` → `start_match(mode, true)` (check on every player_list_changed; 1 s settle delay).
- `--quit_after=SEC`: timer from process start; on fire print summary then `get_tree().quit(code)`; code 0 if (no `--expect` given) or (in_match and local player node spawned and spawned player count >= expect), else 3.

### Structured log lines (harness greps these; print exactly, one line each)
```
NET_STATE hosting port=24565            NET_STATE joining ip=...        NET_STATE offline
NET_STATE connected id=<id>             NET_STATE registered id=<id> players=<n>
NET_PLAYERS n=<n> ids=<comma ids>       (on every player_list_changed)
NET_MATCH_LOADING scene=<path> mode=<m> seed=<s>
NET_LEVEL_READY id=<id>                 (each peer when it reports)
NET_ALL_READY ids=<ids>                 (host)
NET_SPAWNED peer=<id> local=<true|false> count=<players under Players node>   (net_mount, every peer, each spawn)
NET_MATCH_READY local=<id> players=<n>  (net_mount, every peer, once the local player node exists AND count == Net.players.size())
NET_TOAST <kind> <text>
NET_SUMMARY {"id":..,"host":..,"in_match":..,"players":n,"spawned":n,"local_spawned":bool,"exit":code}
```

## net_mount.gd (`extends RefCounted`, `static func mount(world: Node3D) -> void`)
Runs on host and clients after the base world is built (Foundation calls it from `MATCH_MOUNTS`).
1. Ensure containers exist as direct children of `world`, created with identical names on every peer if missing:
   `Players`, `Enemies`, `Pickups`, `Vehicles` (Node3D), and spawners `PlayerSpawner`, `EnemySpawner`, `PickupSpawner`, `VehicleSpawner`
   (MultiplayerSpawner, `spawn_path` = `../Players` etc.). If Foundation already built them, reuse them (find by name, also check under `world/Systems`?—only direct children of world and `world.get_node_or_null(name)`).
2. Set `spawn_function`s:
   - PlayerSpawner: data `{id:int, pos:Vector3, yaw:float}` → instantiate `res://entities/player/Player.tscn`, `name = str(id)`, set `peer_id` if property exists, set child `Input` authority to id if that node exists, position/rotation, `add_to_group("player")`. Do NOT add_child (spawner does).
   - Enemy/Pickup/Vehicle spawners: data `{t:StringName/String, p:Vector3, id:int, ...}` → resolve via spawn registry (below) → instantiate, `name = "%s_%d" % [t, id]`, position = p, `set_meta("net_spawn_data", data)`; if the instance has method `apply_spawn_data(data)` call it before returning.
3. Spawn registry (generic, lets other teams plug in without editing Net files). Exposed on `/root/Net`:
   `register_spawnable(kind: StringName, type_id: StringName, scene_or_factory: Variant)` (String scene path or Callable(data)->Node; kinds: &"enemy", &"pickup", &"vehicle"),
   `spawn_entity(kind: StringName, data: Dictionary) -> Node` (host only; assigns `data.id` if missing from a counter; returns the node or null),
   `despawn_entity(node: Node)` (host: queue_free). Registry must be filled on ALL peers (mounts run on all peers). Scene paths registered are also `add_spawnable_scene`d on the spawner.
4. Spawn points: `world.get_player_spawn_points()` if method exists (Array of Transform3D or Vector3), else nodes in group `"player_spawn"` (Node3D), else world script constant `DEFAULT_PLAYER_SPAWN_POS` (via `get_script().get_script_constant_map()`) else `Vector3(0, 0.3, 42)`. With one base point, lay players out on a 2.5 m-spaced line/ring (slot = sorted index of peer id) facing the same yaw.
5. Host flow: connect `Net.all_peers_level_ready` → spawn one player per id in `Net.players` (sorted), skipping ones already present. Connect `multiplayer.peer_disconnected` → free `Players/<id>`. Then call `Net.report_level_ready()` deferred (both host and client call it at the end of mount). Offline/no-Net fallback: if `/root/Net` missing or not `in_match` (world loaded directly), treat as single player: ensure players {1}, spawn player 1 immediately (host).
6. Every peer: connect each spawner's `spawned` signal (clients) and handle host-side additions to emit `EventBus.player_spawned(peer_id, node)` (guard `has_signal`) and, when `peer_id == multiplayer.get_unique_id()`, `EventBus.local_player_ready(node)`; print `NET_SPAWNED`/`NET_MATCH_READY`. Emit after the node is inside the tree (deferred).
7. Legacy: if the world already has a node literally named `Player` created by the old `_mount_player` (Foundation removes it), leave it alone but print a single warning `NET_WARN legacy Player node present`.

## NetEntitySync.gd (`extends Node`, component)
`static func attach(target: Node3D, extra_props: Array = [], interval: float = 0.05, interp_delay_ms: int = 100) -> Node`:
creates a child named `NetEntitySync` on `target` (call BEFORE target enters the tree — e.g. in a spawn_function or the entity's `_init`/scene) that:
- owns `net_pos: Vector3`, `net_yaw: float` and builds a `MultiplayerSynchronizer` child `Sync` (root_path = target) replicating `NetEntitySync:net_pos`, `NetEntitySync:net_yaw` (ALWAYS, spawn=true) and each extra prop (`":hp"` style relative to target, ON_CHANGE, spawn=true), `replication_interval = interval`, `delta_interval = interval`.
- on server: copies target.global_position / global_rotation.y into net_* every physics tick.
- on clients (non-authority): pushes samples into an interpolation buffer on change and drives target transform ~interp_delay_ms behind (lerp/lerp_angle, snap if > 8 m error, extrapolate ≤ 150 ms). `drive_transform := true` toggle.
- inner class `Interp` (RefCounted) usable standalone: `push(t_ms:int, pos:Vector3, yaw:float)`, `sample(render_t_ms:int) -> Dictionary {pos, yaw, ok}`.
- `static func make_synchronizer(root: Node, props: Array, interval := 0.05) -> MultiplayerSynchronizer` generic config helper (props entries `"path:prop"` or `{path, mode:"always"|"on_change"|"never", spawn:bool}`).

## Tests (`tests/pve/net/`, SceneTree scripts, exit 0 pass / 1 fail, `PASS:`/`FAIL:` lines)
Run: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/net/<test>.gd`
Logs → `build/logs/net/`.
