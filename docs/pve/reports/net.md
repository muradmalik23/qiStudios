# NET team report — BOILER DOWN LAN co-op

Status: **working, verified in real headless multi-process runs.** Nothing committed.

## Delivered (all Net-owned)
| File | What |
|---|---|
| `autoload/Net.gd` | ENet host/join/leave/offline. `players` dict + `player_list_changed`. Two-step handshake: SceneMultiplayer **auth** (game id, protocol version, full, in-match checked before the peer is admitted), then a register RPC. Name sanitize/dedupe, colors, ready flags, loadout updates (sanitized, rate-limited 4/s, frozen in match). `start_match` → `load_match` via `rpc_id` to registered peers (threaded load, stale-load generation guard). `level_ready` barrier → `all_peers_level_ready` (60 s timeout kicks laggards). `return_to_lobby`. Disconnect handling + toasts (`toast` signal, `pop_pending_toast()` survives scene change). ENet timeouts (5–20 s), 8 s connect, 6 s handshake. Ping table (`get_ping_ms`). Spawn registry (`register_spawnable` / `spawn_entity` / `despawn_entity`, queued until the barrier). Full CLI (§1 + `--offline --match_scene --port`). Structured `NET_*` log lines, `NET_SUMMARY` + exit code. `server_relay=false`. |
| `autoload/LanDiscovery.gd` | 2 Hz JSON beacon to 255.255.255.255 + each /24 subnet broadcast + 127.0.0.1 (ephemeral socket, never binds 24566). Listener on 24566 fails gracefully (`listen_failed`, `listen_error`). Validation (magic/version/size/port), dedupe by beacon id, 3.5 s pruning, `servers_changed` only on real changes, `get_servers()`. Advertises Net's actual port. |
| `gameplay/mounts/net_mount.gd` | Creates/reuses `Players/Enemies/Pickups/Vehicles` + 4 MultiplayerSpawners, sets spawn_functions before any spawn. Spawn points: `get_player_spawn_points()` → group `player_spawn` → `DEFAULT_PLAYER_SPAWN_POS`, 2.5 m fan-out. Host spawns all players after the barrier and frees them on disconnect. Emits `EventBus.player_spawned` / `local_player_ready` (deferred, in tree). Offline/direct-load fallback. |
| `net/NetEntitySync.gd` (+ `net/ENTITY_SYNC_USAGE.md`) | Reusable component: `attach(target, extra_props)` builds a MultiplayerSynchronizer (net_pos/net_yaw ALWAYS; extras ON_CHANGE). Authority side writes, remote side interpolates 100 ms behind (inner `Interp`: lerp/lerp_angle, ≤150 ms extrapolation, >8 m snap). Mirrors the target's authority. `make_synchronizer()` generic helper. |
| `net/NetBoot.tscn/.gd`, `net/NetTestWorld.tscn/.gd` | Boot scene (adds Net/LanDiscovery only if not autoloaded; minimal fallback lobby with START when windowed). Lightweight test world. |
| `tools/run_lan_test.ps1` | Host + N−1 clients headless on 127.0.0.1 (`--autostart --expect=N --quit_after`). Flags: `-Scene test`, `-Players`, `-Port 0` (random free), `-Windowed`, `-StrictErrors`. Per-instance logs in `build/logs/net/`. Asserts exit codes, `NET_MATCH_READY players=N`, `NET_ALL_READY`, registration. Top-error summary. |
| `run_lan_host.bat`, `run_lan_join.bat`, `run_lan_firewall_allow.bat` | Windowed launchers with input sanitization. Firewall helper self-elevates, removes Windows' auto Block rules for the Godot exes, and adds inbound UDP 24565–24566 allow (Private/Domain). |
| `tests/pve/net/` | `test_net_core.gd` (44 checks incl. a real in-process ENet handshake), `test_discovery.gd` (33), `test_entity_sync.gd` (57), `test_offline.gd` (10), `run_all.ps1`. |

## Verified (real runs, 2026-12-07 ~01:30)
- `powershell -File tests\pve\net\run_all.ps1` → **all PASS**: discovery, entity_sync, net_core, offline, plus `run_lan_test -Scene test` on a random port. Host and client both log `NET_MATCH_READY players=2`; client summary `match_ready:true, max_spawned:2`.
- **Single-player offline** (`test_offline.gd`, OfflineMultiplayerPeer): match loads, Players/1 spawned, `local_player_ready` fired.
- **Real world** `tools\run_lan_test.ps1 -Port 0 -Timeout 180` (PurdueOneToOneWorld) → **PASS at net level**: both peers load the match, the barrier completes, and both see 2 spawned players (exit 0 both). The log is very noisy from other teams (see Known gaps).
- An adversarial review was done; all P0/P1 and most P2 findings were fixed and re-tested.

## Round 2 (2026-12-07 ~06:35): exit crash, loadout P0, lobby API
- **Exit access violation (-1073741819), root cause on the Net side:** Net loaded the match world with `ResourceLoader.load_threaded_request` + `change_scene_to_packed`. A/B probe `tests/pve/net/probe_exit_crash.gd` (run with `run_probe_exit.ps1`): threaded load crashed at exit every time; `change_scene_to_file` exited 0.
  - Fix: `_begin_scene_load` now does a deferred, **synchronous** `change_scene_to_file`, keeping the `_load_gen` stale guard.
  - Added an orderly quit (`_graceful_quit`): close ENet, switch to OfflineMultiplayerPeer, unload the scene, flush 3 frames, then quit.
  - In `--quit_after` runs, a client that loses the host now quits right away instead of loading the frontend mid-teardown. That race caused one remaining intermittent client crash.
  - Map also made its threaded builders wait on their tasks.
  - Verified (`tests/pve/net/run_exit_soak.ps1`): 6/6 test-world LAN runs, the real-world LAN run with `-Timeout 180`, and the offline real-world run all **exit 0**. `run_all.ps1` all PASS.
- **Loadout P0:** `_host_set_loadout` stores `Loadout.sanitize_lobby_dict(...)`. Tests cover it (tier forced to 0, non-starter ids and unknown slots dropped).
- **Lobby API** (`frontend_to_net_lobby_options_ping.md`):
  - `match_options` + `match_options_changed` + `set_match_option` (host only, validated) + `get_match_options`, synced to clients on join and on change.
  - `match_config.difficulty` is set on all peers, and the beacon advertises the mode.
  - Also added `can_start_reason()`, `get_ping()` (alias of `get_ping_ms()`, which already existed), and `age_ms`/`ping:-1` in `LanDiscovery.get_servers()`.

## Known gaps (honest)
- **Not tested across two physical PCs** or with real broadcast on a LAN. Same-PC discovery works via the 127.0.0.1 path. The windowed `.bat` launchers and the firewall `.bat` were **not executed** (they need a desktop session / UAC).
- Real-world run errors outside Net: Map's `OsmStreetLifePopulator.spawn_chunk_patrols` adds enemies into `World/Enemies` directly (auto-spawn "reserved name" errors, client NetSync not found), and `EnemyBase.gd:1305` threw 26k `bool` constructor errors. Filed in `docs/pve/requests/net_to_map_enemies_realworld_errors.md`.
- Foundation still mounts the legacy single `Player` node alongside `Players/<id>` (request filed). Combat must make camera/listener/input local-only per peer (request filed). Until then, a windowed 2-player run may show camera/control oddities even though networking is correct.
- `server_relay=false`: client-owned Input synchronizers reach only the host. Remote-player visuals must come from host-authority synced vars (told Combat).
- Only the first instance on a PC can listen for discovery (Windows can't bind 24566 twice). The UI must offer Join by IP (API exposes `listen_error`).
- World load blocks the main thread. This is now deliberate: threaded loading crashed at exit. ENet timeout max is 20 s; a client whose world build exceeds that would be dropped. Real-world loads in the tests stay well under that.

## Windows firewall note
On first run Windows asks to allow Godot. If the user picks only **Public**, or the network profile is Public, inbound UDP (game 24565, discovery 24566) is silently dropped: clients can't see the beacon or connect to that host. Fix: set the network to **Private** and run `run_lan_firewall_allow.bat` (admin), or allow manually: `netsh advfirewall firewall add rule name="BoilerDown" dir=in action=allow protocol=UDP localport=24565-24566`. Campus Wi-Fi (eduroam) usually blocks peer-to-peer traffic, so use a home router or hotspot. Join by IP is always available.

## Requests filed
`docs/pve/requests/net_to_foundation_autoloads_and_world.md`, `net_to_combat_player_authority.md`, `net_to_all_spawning_api.md`, `net_to_map_enemies_realworld_errors.md`.
