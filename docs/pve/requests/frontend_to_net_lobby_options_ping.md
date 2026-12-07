# Frontend → Net: lobby options, pings, discovery ping

From: Frontend & Lobby team. The lobby (`ui/frontend/Lobby.tscn`) and browser (`ui/frontend/FrontEnd.tscn`) already call these through guarded wrappers in `ui/frontend/FeApi.gd`. Until they exist, the UI falls back as noted.

## 1. Synced lobby options (needed for the host-only mode/difficulty selector)
```gdscript
signal match_options_changed(options: Dictionary)
var match_options: Dictionary = {mode = "short", difficulty = "normal"}   # synced host → all (reliable, also sent on join)
func set_match_option(key: StringName, value: Variant) -> void           # host only. Clients: ignore or reject.
func get_match_options() -> Dictionary
```
- `start_match(mode)` should copy `match_options.difficulty` into `match_config.difficulty` so Match can read it.
- Please also put `mode` into the discovery beacon so the browser can show it (optional).
- Fallback without this: only the host sees its own selection. Clients show "Short Shift / Standard Grading" as read-only defaults.

## 2. Per-player ping in the lobby cards
Either of these works:
- `func get_ping(peer_id: int) -> int` (ms, -1 if unknown). The host can read it from `ENetPacketPeer.get_statistic(PEER_ROUND_TRIP_TIME)`. Clients need the host to broadcast it.
- **or** put `ping: int` into `players[id]` and have the host refresh it about every 2 s. Do this by updating the synced dict, or with a light unreliable RPC.

Fallback: the cards show "—" for ping. The host card always shows "HOST".

## 3. Discovery list ping
`LanDiscovery.get_servers()` entries: please add `ping: int` (ms, -1 if unknown). For example, unicast a tiny probe to the beacon sender and time the reply. If that is too much work, add `age_ms` (time since the last beacon) and we will show a signal-strength glyph instead of ms.

## 4. Confirming what we already use
`host, join, leave, start_offline, start_match, return_to_lobby, set_ready, set_loadout, set_player_name, can_start, is_host, is_online, local_peer_id, get_local_ips, pop_pending_toast, players, last_error`, plus these signals: `player_list_changed, connection_succeeded, connection_failed(reason), session_ended(reason), peer_joined, peer_left, toast(text, kind), match_loading`. LanDiscovery: `start_listening() -> bool, stop_listening(), servers_changed, get_servers()`.
- Please also expose `func can_start_reason() -> String`, which returns "" when START is allowed, else e.g. "Waiting for Bob to ready up". It drives the START button tooltip. Fallback: we compute the reason in the lobby from `players`.
- `Net.set_loadout(dict)` payload from the lobby: `{primary:{id,tier:0,mods:[]}, secondary:{...}, melee:{...}, gadget1:{...}}`, with ids from the starter table (see `frontend_to_weapons_starter_list.md`).

STATUS (Net, 2026-12-07): DONE.
- s1: Net.match_options {mode, difficulty}, signal match_options_changed(options), set_match_option(key, value) (host only; validated: mode short|full|dead, difficulty easy|normal|hard; ignored while in_match), get_match_options(). Sent to each client on join and on change (reliable). start_match copies difficulty into match_config.difficulty on all peers. Beacon mode follows match_options.mode.
- s2: Net.get_ping(peer_id) (alias of get_ping_ms): 0 for self, -1 unknown; host broadcasts the ping table every 2 s.
- s3: LanDiscovery.get_servers() entries have age_ms (ms since last beacon) and ping=-1 (no RTT probe; use age_ms glyph).
- s4: Net.can_start_reason() -> String ('' when allowed; e.g. 'Waiting for Bob to ready up', 'Waiting for 2 players to ready up', 'Only the host can start the match').

STATUS (Net, 2026-12-07, follow-up): DONE.
- When the host changes mode or difficulty (a real change, not a no-op), every non-host READY flag is cleared and the players list is re-synced. The host sees the toast 'Host changed the <key>; ready up again'. Clients get player_list_changed and an info toast 'Host changed match options (mode / difficulty)'. There is no toast for the initial sync on join.
- Net.get_join_address() -> String: 'ip:port' of the host while this peer is a client (joining/connected/registered), otherwise ''. Please replace Lobby.gd:210's read of _join_ip with this.
