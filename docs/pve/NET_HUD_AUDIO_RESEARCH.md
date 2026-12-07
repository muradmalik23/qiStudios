# Design memo: LAN co-op (Godot 4.6), HUD/lobby layout, audio variety

Project context I checked: Godot 4.6, Forward+, main scene `res://ui/TitleScreen.tscn`, viewport 2560x1440 using canvas_items stretch with expand aspect, ChakraPetch font is already imported. Existing autoloads: EventBus, GameState, AudioSynthesizer, MissionManager, SaveManager and others. There is no networking autoload yet. I suggest adding `autoload/Net.gd` (named `Net`) and `autoload/LanDiscovery.gd`.

## 1. Networking

### 1.1 ENet setup (autoload `Net`)
```gdscript
extends Node
const PORT := 24565            # game (UDP/ENet)
const DISCOVERY_PORT := 24566  # beacon (UDP broadcast)
const MAX_CLIENTS := 4         # host + 4 = 5 players
signal player_list_changed
var players := {}  # peer_id -> {name, ready, color}

func host(player_name: String) -> Error:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_server(PORT, MAX_CLIENTS)
    if err != OK: return err          # ERR_CANT_CREATE = port in use
    multiplayer.multiplayer_peer = peer
    players[1] = {name = player_name, ready = false}
    _hook()
    return OK

func join(ip: String, player_name: String) -> Error:
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_client(ip, PORT)
    if err != OK: return err
    multiplayer.multiplayer_peer = peer
    _pending_name = player_name
    _hook()
    return OK

func _hook():
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    multiplayer.connected_to_server.connect(func(): _register.rpc_id(1, _pending_name))
    multiplayer.connection_failed.connect(_reset)
    multiplayer.server_disconnected.connect(_on_server_lost)

@rpc("any_peer", "reliable")
func _register(pname: String):               # runs on the server
    var id := multiplayer.get_remote_sender_id()
    if players.size() >= 5 or _in_game: 
        multiplayer.multiplayer_peer.disconnect_peer(id); return
    players[id] = {name = pname.left(16), ready = false}
    _sync_players.rpc(players)               # broadcast the authoritative list

@rpc("authority", "call_local", "reliable")
func _sync_players(p: Dictionary):
    players = p; player_list_changed.emit()

func _on_peer_disconnected(id):
    if multiplayer.is_server():
        players.erase(id); _sync_players.rpc(players)
        # also queue_free their player node; the spawner replicates the despawn

func _on_server_lost():
    _reset(); get_tree().change_scene_to_file("res://ui/TitleScreen.tscn")

func _reset():
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()  # use this, not null
    players.clear()
```
Notes:
- `create_server(port, max_clients, max_channels=0, in_bw=0, out_bw=0)` binds to all interfaces. You can call `peer.set_bind_ip()` before it if needed.
- In single player the default `OfflineMultiplayerPeer` makes `is_server()` return true and peer id 1. So write gameplay code so it always runs "as server", and the same code works offline and online.
- Hook signals once, or disconnect them in `_reset`, to avoid double connections if the player hosts again.

### 1.2 LAN discovery (PacketPeerUDP)
**Host beacon** (runs only while in the lobby, sends 2 times per second):
```gdscript
var _beacon := PacketPeerUDP.new()
func start_beacon():
    _beacon.set_broadcast_enabled(true)          # must be set BEFORE sending to a broadcast address
    _beacon.bind(0)                              # ephemeral local port; required on some platforms
    _beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)
    $BeaconTimer.timeout.connect(_send_beacon); $BeaconTimer.start(0.5)
func _send_beacon():
    var info := {g="QIBM", v=1, name=host_name, n=Net.players.size(), max=5, port=Net.PORT, state="lobby"}
    _beacon.put_packet(JSON.stringify(info).to_utf8_buffer())
    # Windows multi-NIC: 255.255.255.255 often leaves through ONE adapter only (e.g. a Hyper-V/VPN one).
    # Also send to each subnet broadcast:
    for iface in IP.get_local_interfaces():
        for a in iface.addresses:
            if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
                _beacon.set_dest_address(_bcast_of(a), DISCOVERY_PORT)  # assume /24: x.y.z.255
                _beacon.put_packet(...)
```
**Client listener:**
```gdscript
var _listen := PacketPeerUDP.new()
var found := {}  # ip -> {info, last_seen}
func start_listen() -> bool:
    return _listen.bind(DISCOVERY_PORT, "*") == OK   # "*" = all interfaces (IPv4+IPv6)
func _process(_d):
    while _listen.get_available_packet_count() > 0:
        var pkt := _listen.get_packet()
        var ip := _listen.get_packet_ip()            # call right after get_packet()
        var info = JSON.parse_string(pkt.get_string_from_utf8())
        if info is Dictionary and info.get("g") == "QIBM":
            found[ip] = {info = info, t = Time.get_ticks_msec()}
    # prune entries older than 3 s and emit servers_changed
func stop_listen(): _listen.close()
```
Pitfalls:
- Validate the packet with the magic key `g` and version `v`. Use `get_packet_ip()` as the join address; don't trust an IP inside the payload.
- **Windows Firewall:** the first run of godot.exe or the exported exe shows an "allow on networks" prompt. If the user picks only "Public", or the network is set to Public, inbound broadcasts are silently dropped. The host can still connect out, but clients never see the beacon.
  - Fallbacks: a manual "Join by IP" field, and the host's IP shown in the lobby.
  - Optional script for docs: `netsh advfirewall firewall add rule name="QI" dir=in action=allow protocol=UDP localport=24565-24566`.
- **Port conflicts on one machine:** only one process can bind DISCOVERY_PORT. A second instance's `bind` returns ERR_UNAVAILABLE. Handle that gracefully (no listener; show "join by IP"). For same-machine tests, auto-join `127.0.0.1` directly.
- Never bind the beacon socket to DISCOVERY_PORT, because the host would then block its own listener.
- Stop the beacon on match start, or broadcast `state="in_game"` and refuse joins.

### 1.3 Scene and tree layout (node paths must match on every peer)
```
Game (Node3D)               # loaded by ALL peers via the RPC scene change (below)
 ├─ Players (Node3D)        # MultiplayerSpawner.spawn_path -> here
 ├─ Enemies (Node3D)
 ├─ Projectiles (Node3D)
 ├─ PlayerSpawner (MultiplayerSpawner)
 └─ EnemySpawner (MultiplayerSpawner)
```
**MultiplayerSpawner rules:**
- It only replicates nodes added as direct children of `spawn_path` whose scene is in its **Auto Spawn List** (`add_spawnable_scene("res://entities/player/Player.tscn")`), or nodes created through `spawn_function`.
- Only the spawner's authority (the server) may add those children. Clients must not instantiate them locally, or you get duplicates and "node not found" errors.
- Use `add_child(node, true)` (force_readable_name). That way the names match across peers. Better still, name players with their peer id: `node.name = str(id)`.
- A custom spawn path that carries data:
```gdscript
func _ready():
    $PlayerSpawner.spawn_function = _spawn_player
    if multiplayer.is_server():
        for id in Net.players: $PlayerSpawner.spawn(id)
        multiplayer.peer_disconnected.connect(func(id): 
            var n = $Players.get_node_or_null(str(id)); if n: n.queue_free())
func _spawn_player(id: int) -> Node:   # runs on server AND every client
    var p := preload("res://entities/player/Player.tscn").instantiate()
    p.name = str(id)
    p.peer_id = id                      # setter/var, used in _enter_tree for authority
    p.position = _spawn_points[Net.players.keys().find(id)]
    return p                            # do NOT add_child; the spawner does
```
  - `spawn(data)` data must be Variant-serializable; keep it small.
  - Late joiners automatically receive all spawned nodes. Because joining is refused mid-game, this mostly matters for the lobby.

**Authority model (recommended: server-authoritative state, client-owned input):**
```
Player (CharacterBody3D)        authority = 1 (server)  -> position, health, ammo
 ├─ StateSync (MultiplayerSynchronizer)   authority 1; root_path ".."
 │     replicates: position, rotation:y, velocity, health, shield, anim_state
 ├─ Input (Node, PlayerInput.gd)          authority = owning peer id
 │    └─ InputSync (MultiplayerSynchronizer) replicates: move_dir, aim_yaw, aim_pitch, jump_seq, fire_held
```
```gdscript
# Player.gd
var peer_id := 1:
    set(v): peer_id = v; $Input.set_multiplayer_authority(v)
func _enter_tree():
    # Set authority in _enter_tree (or in spawn_function before return), NEVER later in _ready,
    # otherwise the synchronizer's first packets are rejected ("unauthorized") on clients.
    $Input.set_multiplayer_authority(str(name).to_int())
func _ready():
    $Camera3D.current = $Input.is_multiplayer_authority()
    set_physics_process(true)
func _physics_process(dt):
    if multiplayer.is_server():
        _simulate(dt, $Input.move_dir, $Input.aim_yaw)    # authoritative move
    elif not $Input.is_multiplayer_authority():
        _interpolate(dt)                                  # remote players
    else:
        _predict(dt)   # optional: local prediction + soft reconcile toward server pos
```
- **Replication config:** each property has `spawn` (sent with the spawn packet) and a mode.
  - `REPLICATION_MODE_ALWAYS` sends every `replication_interval`. Use it for position/rotation (unreliable).
  - `ON_CHANGE` ("watch") is reliable-ish and good for health, ammo and state enums.
  - `NEVER` only sends at spawn.
  - Set `replication_interval`/`delta_interval` to about 0.033–0.05 (20–30 Hz) to save bandwidth.
- `MultiplayerSynchronizer.visibility_update_mode` and `public_visibility` default to all peers, which is fine for 5 players.
- Synced property paths are relative to `root_path`. Renaming a node or property silently breaks sync, so keep the tscn and script in step.
- An alternative to InputSync is an unreliable RPC carrying an input struct each physics tick (more explicit):
```gdscript
# PlayerInput.gd (on owning client)
func _physics_process(_d):
    if not is_multiplayer_authority(): return
    var cmd := [Engine.get_physics_frames(), Input.get_vector("left","right","fwd","back"), yaw, pitch, buttons_bitmask]
    if multiplayer.is_server(): _apply(cmd) else: send_input.rpc_id(1, cmd)
@rpc("any_peer", "unreliable_ordered", "call_remote", 1)   # channel 1 keeps it off the reliable lane
func send_input(cmd: Array):
    if multiplayer.get_remote_sender_id() != get_multiplayer_authority(): return  # anti-spoof
    _apply(cmd)
```
**@rpc cheat sheet:** `@rpc(mode, sync, transfer_mode, channel)`
- `"authority"` (default): only the node's authority may call it. Use for server→clients events (hit FX, game-over).
- `"any_peer"`: clients→server requests. Always check `get_remote_sender_id()`.
- `"call_local"`: also runs on the caller. Good for the host who is also a player. `"call_remote"` is the default.
- `"reliable"`: state changes, chat, ready, kills. `"unreliable"`/`"unreliable_ordered"`: continuous input, transforms, cosmetic FX.
- Both caller and callee must have the *same* RPC signatures at the *same* node path (the checksum includes the RPC config). Mismatches show errors like "RPC ... not found".

**Interpolation of remote players** (clients render about 100 ms in the past):
```gdscript
var _buf: Array = []   # [time_ms, pos, yaw]
func _on_state_synced():   # connect StateSync.synchronized
    _buf.push_back([Time.get_ticks_msec(), net_pos, net_yaw]); if _buf.size() > 20: _buf.pop_front()
func _interpolate(_dt):
    var rt := Time.get_ticks_msec() - 100
    while _buf.size() > 2 and _buf[1][0] <= rt: _buf.pop_front()
    if _buf.size() >= 2:
        var a = _buf[0]; var b = _buf[1]
        var t := clampf(float(rt - a[0]) / max(1, b[0] - a[0]), 0, 1)
        global_position = a[1].lerp(b[1], t); rotation.y = lerp_angle(a[2], b[2], t)
```
To make this work, sync into `net_pos`/`net_yaw` vars instead of the real `position`. Setters on the server copy from the real transform. The simple fallback is `global_position = global_position.lerp(net_pos, 1 - exp(-15*dt))`.

**Server-side hitscan validation:**
```gdscript
# client: show local tracer/muzzle FX immediately (cosmetic), then request
@rpc("any_peer", "reliable") 
func request_fire(origin: Vector3, dir: Vector3, shot_seq: int):
    var id := multiplayer.get_remote_sender_id()
    var p := get_player(id); if p == null or p.dead: return
    if not p.weapon.can_fire_server(): return                   # rate limit + ammo on server
    if origin.distance_to(p.get_eye_pos()) > 1.5: origin = p.get_eye_pos()   # clamp spoofed origin
    dir = dir.normalized()
    if dir.angle_to(p.get_aim_forward()) > deg_to_rad(10): return            # aim sanity
    var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * p.weapon.range, MASK_WORLD|MASK_HURT)
    q.exclude = [p.get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(q)
    if hit and hit.collider.has_method("apply_damage"):
        hit.collider.apply_damage(p.weapon.damage, id)          # server mutates HP, which syncs ON_CHANGE
    fire_fx.rpc(id, origin, hit.get("position", origin + dir * 100.0))
@rpc("authority", "call_local", "unreliable") 
func fire_fx(shooter, from, to): if shooter != multiplayer.get_unique_id(): _spawn_tracer(from, to)
```
For PvE co-op, lag compensation (rewinding enemy positions) is optional. Enemies are server-simulated and clients see them about 100 ms late, so be a little generous with enemy hitbox size, or rewind using a 1 s history ring buffer of enemy transforms.

**Disconnects:**
- Server: on `peer_disconnected`, free the player node (despawn is replicated), update the list, and optionally drop their loot or revive state.
- Client: on `server_disconnected`, reset the peer, go back to the title screen and show a toast.
- To leave voluntarily, call `multiplayer.multiplayer_peer.close()`.
- ENet's default timeout is about 30 s+. Tighten it with `peer.get_peer(id).set_timeout(0, 3000, 8000)` (on the server per peer, on the client via `peer.get_peer(1)`).

**Scene change for all peers:**
```gdscript
@rpc("authority", "call_local", "reliable")
func load_level(path: String):
    get_tree().change_scene_to_file(path)    # deferred; same path on every peer
# server: after all clients confirm, spawn players
@rpc("any_peer", "call_local", "reliable") 
func level_ready():
    if not multiplayer.is_server(): return
    _ready_peers[multiplayer.get_remote_sender_id()] = true
    if _ready_peers.size() == Net.players.size(): get_tree().current_scene.spawn_all_players()
```
Spawn only after every peer reports ready. Otherwise spawn packets arrive before the client's `Game/Players` exists and fail with "Spawn path not found". The more robust option is to keep a persistent `World` node with a `MultiplayerSpawner` for *levels* and swap levels as spawned children. That is the official "scene replication" approach.

**Other Godot 4.x gotchas:**
- Errors like "Node not found: /root/Game/Players/2" or "unauthorized" spam mean either the names differ (missing `add_child(n, true)`) or authority was set too late.
- If a MultiplayerSynchronizer's `root_path` node lacks a property, it errors every tick.
- Don't sync `Node` references or `Resource`s. Sync ids/ints instead.
- `call_local` on an `any_peer` RPC run by the host makes `get_remote_sender_id()` return `1`, which is correct for host-as-player.
- `is_multiplayer_authority()` is per node. Children inherit authority only when it is set recursively (`set_multiplayer_authority(id, true)`, the default).
- `rpc()` called before the peer connects, or on a node not yet spawned on the remote, is silently dropped.
- Physics: run `move_and_slide` only on the server, plus the local predictor. Clients should not simulate others or they will fight the sync.
- Use `OfflineMultiplayerPeer`, never `null`.

## 2. Testing two instances on one machine
- CLI: `godot.exe --path . -- --host --name=Alice` and `godot.exe --path . -- --join=127.0.0.1 --name=Bob`. Everything after `--` is returned by `OS.get_cmdline_user_args()` and is ignored by the engine.
```gdscript
# in Net._ready() or TitleScreen
func _ready():
    var args := {}
    for a in OS.get_cmdline_user_args():
        var kv := a.trim_prefix("--").split("=", true, 1)
        args[kv[0]] = kv[1] if kv.size() > 1 else true
    if args.has("host"): host(args.get("name","Host")); _goto_lobby()
    elif args.has("join"): join(str(args["join"]) if args["join"] is String else "127.0.0.1", args.get("name","Guest"))
    if args.has("autostart"): await get_tree().create_timer(3).timeout; if multiplayer.is_server(): load_level.rpc("res://levels/...tscn")
    if args.has("quit_after"): get_tree().create_timer(float(args["quit_after"])).timeout.connect(get_tree().quit)
```
- Headless smoke test: `godot.exe --headless --path . -- --host --autostart --quit_after=20` alongside `godot.exe --headless --path . -- --join=127.0.0.1 --quit_after=20`. Check the exit codes and logs. Use `--log-file`, or `print` output redirected to a file per instance. `--headless` disables rendering and audio, so guard any UI-only code.
- Windowed side by side: add `--position 0,0 --resolution 1280x720` before `--`. These are engine args.
- Editor: **Debug > Customize Run Instances** (4.3+) lets you set the instance count and per-instance args, e.g. `-- --host` / `-- --join=127.0.0.1`. F5 then launches all of them.
- Discovery on one machine: only the first instance can bind 24566. Test discovery with host plus one listener, or across two PCs.
- A `.bat` like `run_game.bat` could get a `run_mp_test.bat` that launches two instances with `start`.

## 3. HUD and lobby layout reference (original art; layouts only)

**Valorant in-match HUD** (16:9):
- Top center: round score bar. Your team's score is on the left (teal/green), the enemy's on the right (red/coral), with a round timer or spike icon between them. Ally agent portraits run left and enemy portraits right; portraits grey out on death.
- Top left: minimap, roughly 18–22% of screen height. It is square or rotating and shows teammate cones.
- Top right: kill feed, stacked downward with about 4–6 rows that fade after about 5 s. Each row reads killer portrait/name → weapon icon (plus headshot/wallbang icons) → victim. Your own kills get a highlighted border.
- Bottom center: one horizontal strip.
  - Left part: health number (large) with a thin armor/shield bar or number above or beside it.
  - Middle: 4 ability slots (C, Q, E, X). Each shows a key label, charge pips, and the ultimate as a points ring (e.g. ○○●●).
  - Right part: ammo, large magazine count / small reserve, with the weapon silhouette nearby.
- Center: minimal crosshair. Hit markers and damage numbers are optional.
- Bottom left: chat and comms.
- Design language: flat geometric shapes, angled cuts and chamfers, thin 1–2 px lines, translucent dark panels (about 40–60% black), off-white (#ECE8E1-ish) primary text, a single accent red (#FF4655-ish) for alerts, and teal (#4FFFD0-ish) for allies. Type is a condensed uppercase sans with wide letter-spacing for labels and big tabular numerals for values.

**Apex Legends in-match HUD:**
- Bottom left: squad cards, two compact teammate cards stacked above your own larger card. Each teammate card has a legend icon, name, and segmented shield bar over a health bar, plus a down/bleedout state with a timer and a banner icon when dead.
- Your own card: a larger shield bar split into 25-point segments and colored by armor tier (white/blue/purple/gold/red), a health bar below it, and the tactical ability icon to the right with its cooldown wedge.
- Bottom center: ultimate charge %, plus heal/grenade quick slots.
- Bottom right: weapon block with the active weapon name, a large ammo count / reserve, fire mode, a second weapon greyed above it, and the attachment row.
- Top left: minimap (circular), with a ring timer under it.
- Top center: compass strip with bearings and pings.
- Top right: squads left / players left / kills counters, with the kill feed below them.
- Center: hit markers and colored damage numbers (shield color vs. red health).
- Design language: chunky industrial labels, a red/orange accent, and slanted parallelogram panels. Strong use of tier color coding, small icon-first readouts, high-contrast white numbers on dark translucent backing.

**Recommended original HUD for 5-player co-op** (2560x1440, 32 px safe margin):
- **Top left:** minimap at about 260 px, with the objective tracker beneath it: mission title plus 1–3 checklist lines and a distance/timer.
- **Top center:** compass or objective marker strip, and a boss bar when active.
- **Top right:** kill/event feed, up to 5 rows, right-aligned, fading after 6 s.
- **Bottom left:** squad cards. Show 4 teammates as compact cards (name, color chip, shield over health, downed timer, ping/connection dot) stacked above your own large card (health, segmented shield, tactical cooldown).
- **Bottom center:** ability row with key labels and cooldown sweeps.
- **Bottom right:** ammo and weapon.
- **Center:** crosshair, hit markers, and a revive progress ring.
- Use `MarginContainer` + anchors (`PRESET_BOTTOM_LEFT`, etc.) so the canvas_items/expand stretch holds on ultrawide.

**Lobby layouts:**
- **Valorant:**
  - Top: navigation bar with a big PLAY tab centered, plus Collection/Store/etc.
  - Center: party of up to 5 shown as **tall vertical player cards in a row** (player card art, name, title, rank, ready status). The leader's card sits in the middle and empty slots show "+".
  - Bottom center: large **START** button. The mode/queue selector sits above it.
  - Party privacy toggle, "Open party" and **party code** (generate/copy/enter) sit near the party area. A friends/social list sits on the right edge.
- **Apex:**
  - The player's 3D legend stands in the center, with teammate legends to the left and right. Empty slots show a "+" invite badge, and player names/badges hover above each model.
  - Bottom left: big **READY** button, with the mode/map selector above it and the fill/no-fill toggle.
  - Top: tabs (Play, Legends, Armory, Store). Top right: friends/party icons.
- **Ours (5-player LAN):**
  - Top bar: game logo left, plus "LAN LOBBY – Host: Alice – IP 192.168.1.23:24565" with a copy-IP button.
  - Center: row of 5 equal player cards, each about 300×560. Each card shows a color strip, name, chosen loadout, ping, and a READY check badge. The host card has a crown, and empty slots read "Waiting… / Join by IP".
  - Bottom right: big READY button, which toggles to "CANCEL". The host's button becomes START when everyone is ready, with a disabled state and a tooltip explaining why.
  - Bottom left: mission/difficulty selector (host only; clients see it read-only).
  - Right panel or modal: server browser listing discovered hosts (name, players n/5, ping) with a manual IP field.
- **Color and type principles:**
  - Keep one dominant dark neutral, one brand accent, and semantic colors: ally teal/cyan, enemy/damage red, shield blue, heal green, warning amber.
  - Text: ≥4.5:1 contrast. Numbers ≥36 px at 1440p, labels 18–22 px uppercase with +5–10% tracking, using ChakraPetch SemiBold/Bold.
  - Panels: 8–15° chamfered corners, translucent with blur where affordable. Keep animation under 150 ms for state changes and use pulses for alerts only.

## 4. Anti-repetition audio
```gdscript
class_name SoundBank extends Resource
@export var streams: Array[AudioStream]
@export var pitch_range := Vector2(0.94, 1.06)
@export var volume_jitter_db := 1.5
@export var cooldown_ms := 60        # min gap between plays of this bank
@export var max_voices := 4
@export var priority := 5            # higher wins voice stealing
var _bag: Array[int] = []; var _last := -1; var _last_play := -99999

func next_stream() -> AudioStream:   # shuffle bag, never repeats across refills
    if _bag.is_empty():
        _bag.assign(range(streams.size())); _bag.shuffle()
        if _bag.size() > 1 and _bag.back() == _last: _bag.reverse()   # pop_back is next
    _last = _bag.pop_back(); return streams[_last]
func can_play() -> bool:
    var now := Time.get_ticks_msec()
    if now - _last_play < cooldown_ms: return false
    _last_play = now; return true
```
- **No-repeat history (alternative to a bag):** pick at random but reject indices in the last N (`N = min(2, size-1)`). Store history in a ring buffer.
- **Built-in option:** `AudioStreamRandomizer` (Godot 4) has `playback_mode = PLAYBACK_RANDOM_NO_REPEATS`, `random_pitch` and `random_volume_offset_db`. Use it for simple footsteps and impacts, and the custom bank when you need cooldowns or priority.
- **Voice pool with priority/stealing** (autoload `Sfx`):
```gdscript
var pool: Array[AudioStreamPlayer3D] = []   # 32 pre-made
var active := {}  # bank -> Array[player]
func play(bank: SoundBank, pos: Vector3):
    if not bank.can_play(): return
    var list: Array = active.get(bank, []); list = list.filter(func(p): return p.playing)
    if list.size() >= bank.max_voices: list.pop_front().stop()       # steal oldest same-bank voice
    var p := _free_player()
    if p == null: p = _lowest_priority_player(bank.priority); if p == null: return
    p.stream = bank.next_stream()
    p.pitch_scale = randf_range(bank.pitch_range.x, bank.pitch_range.y)
    p.volume_db = randf_range(-bank.volume_jitter_db, 0)
    p.global_position = pos; p.set_meta("prio", bank.priority); p.play()
    list.append(p); active[bank] = list
```
  `AudioStreamPlayer3D.max_polyphony` also caps voices per player, and the "Bus" plus a Limiter/Compressor effect on SFX prevents clipping when 5 players fire at once.
- **More variation:**
  - Layer sounds, e.g. gunshot = transient + body + tail, each from its own bank, so combinations multiply.
  - Pick a distance-based tail (near/far banks), and pick footstep banks by surface.
  - Duck low-priority SFX under VO via the bus side-chain (`AudioEffectCompressor.sidechain`).
  - Barks/VO: per-line cooldowns (e.g. 20–60 s), a global VO gate (one at a time), and "said recently" tracking per event type.
- **Dynamic music layers:** stems of equal length (pad, percussion, bass, lead) in an `AudioStreamSynchronized` (Godot 4.3+), all started together.
  - Drive each stem's volume from a combat-intensity value (0–1), smoothed: `set_sync_stream_volume(i, linear_to_db(clamp(intensity*k - offset, 0, 1)))` with a tween over 1–2 s.
  - For section changes (explore → combat → boss), use `AudioStreamInteractive` (4.3+) with clips and transitions on the next bar/beat with crossfade, plus `AudioStreamPlaylist` for shuffled ambient beds.
  - Intensity is a server-computed value (enemies alerted, boss active), synced ON_CHANGE so all clients' music matches.
- **Networking audio:** play your own weapon sound locally right away. Others' sounds come from the `fire_fx` RPC (unreliable). Never play gameplay sounds from synchronized property changes on the shooter's own client, or they play twice.

## Things to verify in-editor
- Exact 4.6 inspector names for MultiplayerSynchronizer replication modes (Spawn / Replicate: Always / On Change / Never).
- Whether `AudioStreamInteractive` and `AudioStreamSynchronized` fit the existing `AudioSynthesizer` autoload. That autoload may generate procedural audio; I did not open it.
