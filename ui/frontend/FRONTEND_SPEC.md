# FRONTEND & LOBBY: internal spec (binding for Frontend sub-workers)

Repo `C:\Users\Murad\Documents\Projects\qiStudios`, Godot 4.6.3, GDScript, tabs, typed. **No `class_name`**. Every file must parse at all times.
Read first: `docs/pve/TEAM_BRIEF_COMMON.md`, `docs/pve/ARCHITECTURE.md` §0, §1, §6, §9, and `docs/pve/NET_HUD_AUDIO_RESEARCH.md` §3 (Valorant/Apex lobby notes, "Ours (5-player LAN)").
Net API: `docs/pve/requests/net_to_all_spawning_api.md` and `net/NET_SPEC.md`. Our open requests are in `docs/pve/requests/frontend_to_*.md`.
Game title: **BOILER DOWN**, subtitle "Reclaim West Lafayette". Tone: witty Purdue humor and premium tactical-shooter polish (Valorant-inspired, but original: no copied art or wording).

## Shared kit (lead owns it; read it, do not edit. Ask the lead for changes)
- `ui/frontend/FeStyle.gd`: palette (GOLD #CFB991, GOLD_HOT #DAAA00, BLACK, PANEL, TEXT, READY, WARN, ALERT, PLAYER_COLORS), `font(weight)` / `tracked(weight, spacing)` for ChakraPetch, `box()` chamfered StyleBoxFlat, `panel_box()`, `theme()`, `kicker()`, `label()`, `heading()`, `ping_color()`, `player_color()`, `hairline()`. ANIM_FAST 0.08, ANIM 0.12. **Keep every state animation under 150 ms.**
- `ui/frontend/FeButton.gd`: animated chamfered button. `FeButton.new().setup("PLAY", &"primary"|"secondary"|"menu"|"ghost"|"danger", font_size)`. Exports `hint` and `sublabel`. Plays hover/click through AudioDirector.
- `ui/frontend/FeApi.gd`: **all** Net/LanDiscovery/Settings/AudioDirector/Match access goes through it. It is guarded, so it works when those autoloads are missing. Use `FeApi.ui_sound(&"hover"|"click"|"back"|"confirm"|"error"|"ready"|"unready"|"toast"|"start"|"join"|"leave"|"tab")`, plus `FeApi.music(&"menu")`, `FeApi.open_settings(parent)`, `FeApi.player_name()/set_player_name()`, `FeApi.last_ip()/set_last_ip()`, `host_game/join_game/leave_game/start_offline/set_ready/set_loadout/set_match_option/match_options/start_match/return_to_lobby/can_start/can_start_reason/players/is_host/local_peer_id/ping_ms/local_ips/game_port/lan_servers/lan_start_listen/lan_stop_listen/lan_refresh/pop_pending_toast/match_results/goto_scene`, and `connect_safe(obj, sig, cb)` / `disconnect_safe`. Constants: `MODES`, `DIFFICULTIES`, `FRONTEND_SCENE`, `LOBBY_SCENE`, `RESULTS_SCENE`.
- Never write `Net.`/`Settings.`/`AudioDirector.`/`EventBus.` as identifiers, because the autoloads may not be registered. Use `FeApi.net()` and so on.
- `ui/frontend/Toasts.gd`: `Toasts.new()` gives a full-rect toast stack, with `show_toast(text, kind)`. It auto-binds `Net.toast` and pops the pending toast.
- Fonts: `ui/frontend/fonts/ChakraPetch-*.ttf` (OFL). FeStyle loads them even if they have not been imported.
- Root Control of each screen: `theme = FeStyle.theme()`.

## Design rules
- Design space is 2560x1440 (project stretch = canvas_items/expand). Must look right at 1920x1080 and 2560x1440. Use anchors/containers and never hard-code absolute screen positions without anchors. Safe margin 64 px.
- Look: dark translucent chamfered panels (FeStyle.panel_box), 1–2 px hairlines, gold accent used sparingly, big tracked uppercase labels, and tabular big numbers. Original Purdue flavor: rivets/girders, gold-and-black, steam/boiler motifs, and campus landmark silhouettes (Bell Tower, Engineering Fountain, water tower, Ross-Ade arches). No neon cyan everywhere.
- Mouse **and** keyboard: every screen has sensible initial focus (`grab_focus` on the primary action), focus neighbors/Tab order, `ui_cancel` (Esc) = back/close, and Enter activates.
- Sounds only via `FeApi.ui_sound`. Music: `FeApi.music(&"menu")` in FrontEnd/Lobby.
- Each screen script implements `func fe_demo(state: String) -> void`. It fills the screen with believable fake data (fake players/servers/results) without Net so we can screenshot it. The capture tool calls it.
- Each screen gets a headless test in `tests/pve/frontend/` (SceneTree script, prints PASS:/FAIL:, exit 0/1). The test instances the scene, checks key nodes/buttons exist, drives the logic (e.g. the button-enabled state for START), and checks there are no script errors.

## Screenshots (required, inspect them!)
`powershell -File tests/pve/frontend/capture.ps1 -Scene res://ui/frontend/X.tscn -Name x -Demo <state> -Size 1920x1080` (and `-Size 2560x1440`).
The script acquires `.tools\capture.lock` (it waits if busy) and writes `build/logs/frontend/shots/<name>_<size>.png`. **Open the PNG with read_file and critique it honestly.** Check alignment, clipping, contrast, empty-looking areas, and text overflow. Iterate until it looks premium. Keep capture runs short (they hold a global lock).
Headless test run: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/<test>.gd`. Logs go to `build/logs/frontend/`.
Never run `--import`/`--editor` (the lead handles imports).

## Screens and owners
| Worker | Files (exclusive) |
|---|---|
| title | `ui/frontend/FrontEnd.tscn`, `FrontEnd.gd`, `TitleBackdrop.gd` (animated campus backdrop, reusable with `dim` 0..1 and a `parallax` toggle), `HostPanel.gd`, `ServerBrowser.gd`, `NameField.gd` (optional), `tests/pve/frontend/test_frontend.gd` |
| lobby | `ui/frontend/Lobby.tscn`, `Lobby.gd`, `PlayerCard.gd`, `LoadoutPicker.gd`, `tests/pve/frontend/test_lobby.gd` |
| results/pause | `ui/frontend/Results.tscn`, `Results.gd` (Transcript), `MatchOverlay.tscn`, `MatchOverlay.gd`, `ui/MenusOverlay.gd` (rewrite as pause menu), `tests/pve/frontend/test_results.gd`, `tests/pve/frontend/test_pause.gd` |
| lead | kit files above, `capture.gd/.ps1`, `test_kit.gd`, `FRONTEND_SPEC.md`, requests, report, `ui/TitleScreen.*` retirement |

### FrontEnd.tscn (title)
- Animated title over an original stylized campus backdrop (`TitleBackdrop.gd`). Use procedural 2D layered silhouettes with slow parallax: Bell Tower, Purdue water tower, Engineering Fountain, Ross-Ade arches, girders. Add a dusk/night gradient sky, drifting steam, distant red robot "eyes" or drone searchlights sweeping, and a subtle gold scanline/grain. Use a shader if you like (`shader_type canvas_item`). Embedding the shader code in GDScript via `Shader.new()` is fine. 60 fps-cheap.
- Title "BOILER DOWN" is big, gold/black, and gets a short intro animation (< 1.2 s total, skippable by any key). Subtitle "RECLAIM WEST LAFAYETTE". Version tag in a corner.
- Left column menu (FeButton "menu" style): PLAY, SETTINGS, QUIT, each with a witty sublabel. Player name field (persists via `FeApi.set_player_name`) in a top-right profile chip.
- PLAY opens a panel with tabs or cards: **HOST** (HostPanel: mode from `FeApi.MODES`, difficulty from `FeApi.DIFFICULTIES`, "Host LAN game" → `FeApi.host_game(name)`, then `FeApi.set_match_option(&"mode"/&"difficulty")` and goto Lobby; also "Play Solo" → `FeApi.start_offline(name)` + goto Lobby), **BROWSE LAN** (ServerBrowser: list from `FeApi.lan_servers()` refreshed on `LanDiscovery.servers_changed` and on a 1 s timer. Rows show host name, mode, players n/5, ping (FeStyle.ping_color, "—" if -1), and state; a full/in-game/incompatible row is disabled with the reason. Refresh button. If `lan_start_listen()` returns false, show the inline notice "Another instance on this PC is listening — use Join by IP". Empty state: "No hosts found on your network yet…" with a firewall hint), and **JOIN BY IP** (a field prefilled with `FeApi.last_ip()`, validated, Enter submits, saves `set_last_ip`). Join → `FeApi.join_game(ip, name)` → "Connecting…" state with a cancel button. On Net `connection_succeeded` → goto Lobby. On `connection_failed(reason)` → inline error + toast.
- SETTINGS → `FeApi.open_settings(self)`. If it returns null, toast "Settings unavailable".
- QUIT → confirm → `get_tree().quit()`.
- Toasts layer present. `_ready` pops the pending toast. Calls `FeApi.music(&"menu")`. If `FeApi.net()` exists and `in_match` is false, `FeApi.leave_game()` is NOT called automatically (don't drop someone mid-join). Esc backs out of sub-panels.
- `fe_demo` states: `title`, `play_host`, `play_browse` (6 fake servers incl. full/in-game), `play_join`, `connecting`.

### Lobby.tscn
- Top bar: logo left, "LAN LOBBY · Host: <name> · IP 192.168.x.y:24565" with COPY (DisplayServer.clipboard_set + toast "Copied"). Offline/solo shows "SOLO".
- Center: 5 tall player cards in a row (~300×560 at 1440p; scale down at 1080p). Each card: top color strip (FeStyle.player_color(p.color)), big name, host crown icon (drawn), chosen loadout (weapon names + small slot labels), ping (colored), and a READY badge (green check, animated pop < 150 ms) or "NOT READY". The local player's card has a gold outline and "YOU" tag. Empty slots show "WAITING…" + "Join by IP: <ip>" with a subtle animated pulse.
- Bottom-left: mode + difficulty selectors (host editable via `FeApi.set_match_option`; clients see read-only from `FeApi.match_options()`, updated on `match_options_changed` / `player_list_changed`). Show the mode blurb and time.
- Bottom-center/right: LOADOUT button opens LoadoutPicker (starter weapons per GDD: primary `zucrow_carbine` Zucrow Pulse Carbine, secondary `slide_rule_sidearm` Slide-Rule Sidearm, melee `boilermaker_sledge` Boilermaker Sledge, gadget1 one of `textbook_grenade` MA 26100 Textbook Grenade / `blue_light_emp` Blue-Light EMP Charge / `detour_wall` Orange-Barrel Detour Wall, with flavor blurbs from `docs/pve/GDD.md` §1). If `res://data/weapons/starters.json` exists, read options from it. Confirm → `FeApi.set_loadout({primary:{id,tier:0,mods:[]},…})` and persist the last loadout in `FeApi.set_setting(&"network",&"last_loadout",…)`.
- READY toggle button (READY ↔ CANCEL) → `FeApi.set_ready(b)`. Host: START (primary) enabled only when `FeApi.can_start()`. When disabled, `tooltip_text = FeApi.can_start_reason()` and a visible small reason line under the button. START → `FeApi.start_match(mode)`. LEAVE (danger) → `FeApi.leave_game()` + goto FrontEnd. Esc = leave (with confirm).
- Rebuild on `Net.player_list_changed`. Ping refresh every 1 s. Toasts layer. Watches `session_ended(reason)` → goto FrontEnd (Net may already do it; guard double change).
- `fe_demo` states: `host_waiting` (3 players, 1 not ready), `host_all_ready` (5 players), `client` (4 players, you not ready), `solo`, `loadout` (picker open).

### Results.tscn (Transcript) + MatchOverlay.tscn + pause menu
- Transcript is styled like a Purdue academic transcript ("OFFICIAL TRANSCRIPT · OFFICE OF THE REGISTRAR (OF ROBOT REMOVAL)"), but modern. Header shows outcome (VICTORY "Dean's List" / DEFEAT "Academic Probation"), mode, difficulty, duration, and sectors liberated n/N. Per-player rows/cards show kills, BB earned, revives, downs, boss damage, and a letter grade computed from contribution (A+…F). Add funny "awards" (e.g. "Most Likely to Revive", "Weakpoint Major"). Buttons: BACK TO LOBBY (host → `FeApi.return_to_lobby()`; client shows "Waiting for host…"), MAIN MENU (leave). Data comes from `FeApi.match_results()`, else `fe_demo` / fallback tallies.
- MatchOverlay.tscn: CanvasLayer (layer 60) with the pause menu (`ui/MenusOverlay.gd` instance), a Toasts instance, and the Transcript overlay (instance Results scene as a child, hidden until `EventBus.match_state_changed(&"results"|&"failed")`). Add it to group "match_overlay".
- `ui/MenusOverlay.gd` → rewrite as a lean in-match pause menu (extends Control). Keep these signals: `menu_opened(tab_name)`, `menu_closed`. Keep these methods: `open_menu(tab=&"pause")`, `close_menu()`, `toggle_pause()`, `is_open()`, `is_any_open()`, `set_overlay_open(b)`, `return_to_title_screen()`. Buttons: RESUME, SETTINGS (`FeApi.open_settings(self)`), LEAVE MATCH (confirm; host warning "Leaving ends the match for everyone"; → `FeApi.leave_game()` + goto FrontEnd). Show the squad list with pings, and the mode. **Online: never pause the tree.** Offline/solo: `get_tree().paused = true` while open, and the menu `process_mode = ALWAYS`. Mouse visible while open, captured restored on close. Esc toggles (action `pause` if it exists, else `ui_cancel`). Group "pause_menu"; while open, add self to group "ui_blocking_input". Emit `EventBus.ui_menu_toggled(open)` if that signal exists.
- `fe_demo` states: Results `victory`, `defeat`. MatchOverlay `pause_online`, `pause_solo`, `toast`.

## Done = for each of your screens
A headless test passes, there are no `SCRIPT ERROR`/parse errors in the logs, 1080p and 1440p screenshots were captured and inspected (list their paths), keyboard-only navigation works, and you have reported back to the lead with an honest summary and known gaps.
