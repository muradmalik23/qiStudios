# Frontend & Lobby â€” Team Report

Owner: Frontend lead (565cee8f). Scope: `ui/frontend/**`, `ui/TitleScreen.*` (now a redirect stub), `ui/MenusOverlay.gd`, `tests/pve/frontend/`.

## What works

| Screen | Files | Notes |
|---|---|---|
| Kit | `FeStyle.gd`, `FeButton.gd`, `FeApi.gd`, `Toasts.gd`, `fonts/` | ChakraPetch, dark chamfered panels, Rush gold #DAAA00 / #CFB991. Animations run under 150 ms. Button styles: primary / secondary / menu / ghost / danger. Primary is always solid gold, and focus adds an offset ring. Secondary focus is a gold outline plus a 14% wash. Player palette matches the HUD. FeApi wraps every Net, Settings, AudioDirector, Match and LanDiscovery call in a guard, and maps UI sound ids to SoundRegistry ids. `player_name()` treats ""/"Boilermaker" as unset. |
| Title | `FrontEnd.gd/.tscn`, `TitleBackdrop.gd` | Animated campus skyline backdrop. CLOCK IN reveals PLAY / SETTINGS (Settings.open_menu) / QUIT. Editable player name. Footer key hints change per screen. |
| Host panel | `HostPanel.gd` | Mode cards (Short Shift / Full Semester / Dead Week) with sector and boss rows, plus a difficulty picker. |
| LAN browser | `ServerBrowser.gd` | Lists LanDiscovery hosts: host name, n/5, version status, refresh. Join by IP remembers last_ip through Settings. |
| Lobby | `Lobby.gd/.tscn`, `PlayerCard.gd`, `LoadoutPicker.gd` | Up to 5 player cards with a colour strip, avatar, name, loadout, ping and READY / NOT READY / HOST tags. The host gets a crown, and empty slots show "Waitingâ€¦ / Join by IP". Host IP:port has a COPY button. READY/CANCEL. START is host-only, enabled only when everyone is ready, with a reason tooltip and status line. Mode and difficulty selectors are host-only. The loadout picker uses the starter weapons. Solo mode shows a briefing panel instead. |
| Results "Transcript" | `Results.gd/.tscn`, `MatchOverlay.gd/.tscn` | Reads `Match.get_results()`: first the `results_ready` payload, buffered even if it arrives early, then a local tally as fallback. Outcomes: victory, defeat, abandoned (INCOMPLETE). Shows kills, BB, revives, downs, boss damage, sectors, grade, GPA and credit hours. Honours follow the table ranking and need a stat above 0. |
| Pause menu | `ui/MenusOverlay.gd` | Resume, Settings, Leave match. Esc uses the canonical `pause` action only, through `_unhandled_input`. In multiplayer it does **not** pause the tree; solo pauses it, and only a tree it paused itself gets unpaused. Hides the HUD (group `hud`, `set_hud_hidden`). Joins `ui_blocking_input` and `modal_ui` while open. Stays closed during cinematics. |
| Toasts | `Toasts.gd` | Disconnects, joins and errors (Net `toast` and `pop_pending_toast`). |

Integration:
- `project.godot` main_scene is `ui/frontend/FrontEnd.tscn` (Foundation).
- `ui/TitleScreen.*` is a redirect stub to FrontEnd.
- `gameplay/mounts/hud_mount.gd` instances `MatchOverlay.tscn`.
- `PveHUD` provides `set_hud_hidden`.

## How it was verified (final run, 2026-12-07 ~05:15)
- `powershell -File build/logs/frontend/check_only.ps1`: all 22 frontend scripts pass `--check-only`, exit 0.
- `Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/<t>.gd`:

  | Test | PASS | FAIL |
  |---|---|---|
  | test_kit | 11 | 0 |
  | test_frontend | 54 | 0 |
  | test_lobby | 55 | 0 |
  | test_results | 73 | 0 |
  | test_pause | 67 | 0 |

  Total: **260 PASS, 0 FAIL**. On the first final run, test_lobby crashed on exit (access violation) after all its PASS lines. Two reruns exited 0. See known gaps.
- Headless main-scene boot (`--quit-after 600`): no frontend errors, exit 0.
- Real 2-instance LAN loop on 127.0.0.1, using the lobby worker's `net_loop.ps1` and `test_lobby --net_start_host` / `--net_ready_joiner`:
  - Host and joiner both reach the lobby.
  - Joiner READY makes START available on the host; START puts both into `PurdueOneToOneWorld` with `in_match=true`.
  - When the host leaves, the joiner gets a "Host disconnected" toast and returns to FrontEnd.
  - Logs: `build/logs/frontend/lobby_net_host.log`, `lobby_net_join.log`.
- Visual QA: two rounds by a dedicated reviewer.
  - Round 1: 12 P1s, all fixed.
  - Round 2 (AA, no P0s): 3 P1s and the P2s, all fixed and re-shot.
  - Reports: `build/logs/frontend/qa/visual_qa.md`, `visual_qa_round2.md`.

## Screenshots (`build/logs/frontend/shots/`, 114 PNGs)
- Title and play: `frontend_title_*`, `frontend_play_host_*`, `qa2_frontend_play_browse_1920x1080.png`.
- Lobby:
  - `lobby_host_waiting_1920x1080.png`, `lobby_host_waiting_1920x1200.png`
  - `lobby_solo_1920x1080.png`, `lobby_solo_1920x1200.png`
  - `fe_btn_lobby_1920x1080.png` (focused secondary), `fe_btn_allready_1920x1080.png` (focused primary START)
- Results: `results_victory_1920x1080.png`, `results_defeat_1920x1080.png`.
- Pause: `pause_online_1920x1080.png`, `pause_solo_1920x1080.png`.
- Full QA sets: `qa_*`, `qa2_*` at 1280x720, 1920x1080, 1920x1200, 2560x1080 and 2560x1440.
- Capture tool: `tests/pve/frontend/capture.ps1 -Scene <res://...> -Name <n> -Size WxH [-Demo <state>]`.

## Cross-team requests
- **Filed by Frontend, done:** match_results_api, weapons_starter_list, hud_mount_match_overlay, hud_pause_hide, foundation_main_scene, settings_frontend_keys.
- **Filed by Frontend, open:**
  - `frontend_to_net_lobby_options_ping.md`: no STATUS yet.
  - `frontend_to_audio_ui_sounds.md`: optional polish.
- **Addressed to Frontend, STATUS appended:** settings_open_menu, cinematics_pause_during_intro, foundation_deleted_refs, hud_cinematics_player_palette, audio_double_triggers, settings_to_all_modal_input_gating.

## Known gaps (honest)
1. **Net does not sync match options yet.** Mode and difficulty chosen by the host aren't replicated, so clients' lobby selectors and Results show defaults. `can_start_reason()` is also missing; the lobby works out the reason itself from `players`.
2. **Pings have only been tested on localhost (127.0.0.1).** LAN-browser rows show no ping because LanDiscovery doesn't provide one.
3. **Multiplayer pause (no tree pause) is unit-tested only.** It hasn't been tried in a live two-instance match.
4. **The results schema test feeds a dict directly, not a live Match.** The headless net loop never played a match through to the end.
5. **UI sound ids are approximate.** They map to the nearest existing SoundRegistry entries (`ui_hover`, `ui_confirm`, `ui_back`, `ui_deny`, `ui_ready`, `sfx_ui_click`). There are no dedicated frontend sounds.
6. **Art is placeholder-tier** (QA's "gap to AAA"). All avatars share one body and differ only by helmet. Gadget pictograms are plainer than the weapon art.
7. **Godot sometimes crashes on exit after tests finish.** test_lobby, test_results and capture.ps1 have each occasionally exited with an access violation (-1073741819) during shutdown, after all PASS lines. Reruns exit 0. It looks like ObjectDB leaks or a teardown race, not test failures.
8. Minor P2s:
   - 720p text is small but legible.
   - The GPA sub-lines in Results are tightly spaced.
   - Lobby demo names use mixed case ("PriyaR").
   - The pause menu's "Return to title" forces `paused=false` on purpose, so the title screen isn't frozen after a scene change.
   - The in-match HUD uses Godot's default font. That belongs to the HUD team; QA flagged it.

## Addendum: project-wide theme (hud_to_frontend_project_theme_font)
- `ui/frontend/ProjectTheme.tres` is set as `gui/theme/custom`. It makes Chakra Petch the default font everywhere and changes no styleboxes or font sizes.
- `ui/UIThemeFactory.gd` display/body roles now use Chakra Petch, so AureliusBanner uses it too.
- ShopMenu still uses SystemFont through its own root theme. Request filed: `frontend_to_shop_chakra_font.md`.
- Verified by `tests/pve/frontend/test_theme.gd` (13 PASS). All 6 frontend suites pass (273 PASS); check_only and boot are OK.

## Addendum: Net lobby API wired (match options, can_start_reason, ping, discovery)
- **Lobby:**
  - Host selectors call `Net.set_match_option`. On open, the host pushes its last mode/difficulty.
  - Clients show the options read-only and update live on `match_options_changed`.
  - The START tooltip and status line come from `can_start_reason()`.
  - Card pings come from `get_ping` every 2 s; unknown shows as '—'.
  - The address shown is the real one: host = top-ranked LAN IP + the actual ENet port; client = the address it joined.
- **FeApi.local_ips():** ranks addresses (`rank_ips`) so physical LAN comes first and WSL/Hyper-V/VPN adapters come last. This fixes the WSL 172.18.x IP being shown.
- **ServerBrowser:** rows show the advertised mode and a signal glyph from `age_ms` (LIVE/FAIR/STALE). The tooltip says 'Last seen N s ago'. No fake ms are shown, because LanDiscovery doesn't measure latency.
- **Verified with the real 2-instance loop** (`build/logs/frontend/lobby_net_host.log`, `lobby_net_join.log`, port 24611):
  - The joiner sees options on join.
  - The host changes mode/difficulty to full/hard while the joiner sits in Lobby.tscn, and the joiner's UI updates live.
  - The START reason goes from 'Waiting for JoinB…' to ''.
  - Both peers end with `match_config.difficulty == hard`.
  - Host ping is about 25–107 ms on localhost.
  - When the host leaves, the joiner gets a toast and returns to the front end.
- **Shots:** `lobby_client_realnet_1920x1080.png`, `lan2_frontend_play_browse_1920x1080.png`.
- **Suites:** theme 13, kit 12, frontend 62, lobby 55, results 73, pause 67 (282 PASS, 0 FAIL); check_only OK.
- **Remaining gaps:**
  - Only tested on localhost; no second physical machine.
  - The client address fallback reads Net's private `_join_ip`.
  - Net keeps a client's READY when options change. Product call: should option changes un-ready everyone?
