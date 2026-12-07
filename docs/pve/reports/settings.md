# Settings team report

Owner: Settings lead. All claims below were checked in real Godot 4.6.3 runs (headless tests with `--audio-driver Dummy`, plus non-headless Vulkan captures). Anything not verified is marked as such.

## What shipped

| Area | Files |
|---|---|
| Settings autoload (schema, defaults, validation, migration v0→v2, corrupt-file backup, atomic + debounced save, apply on boot, bindings API, post filter, FPS counter, menu host kept as root's last child) | `autoload/Settings.gd` |
| Menu shell (6 tabs, Reset tab with confirm, Back/Esc/Joy-B, Q/E · Ctrl+Tab · PgUp/PgDn · LB/RB tab cycling, status toast cleared on tab switch, focus trap in dialogs, swallows unhandled input, no tree pause) | `ui/settings/SettingsMenu.gd/.tscn`, `ui/settings/SettingsTheme.gd` |
| AUDIO: Music ON/OFF at the top, Master/Music/SFX/Voice/UI/Ambient sliders with live preview and % labels, mute when unfocused, subtitles, voice chatter | `ui/settings/tabs/AudioTab.gd` |
| VIDEO: window mode, resolution, vsync (staged, then Apply/Revert with a 10 s Keep/Revert confirm), FPS cap, quality preset via GraphicsPresetManager ("Auto (recommended: X)"), render scale + FSR1/FSR2, FOV, brightness + gamma strip, motion blur, hardware telemetry | `ui/settings/tabs/VideoTab.gd`, `autoload/GraphicsPresetManager.gd` (writes `video/preset` back; initial fog lowered per Map request) |
| GraphicsMenu retired → thin shim; legacy API kept; F2 opens Settings on the VIDEO tab | `ui/GraphicsMenu.gd` |
| CONTROLS: mouse sens, ADS multiplier, invert Y, toggle/hold ADS and crouch, gamepad sens/deadzone, full rebinding (every InputMap action, grouped, 2 KB/M slots + 1 pad slot, conflict dialog Replace/Swap/Keep Both/Cancel, CONFLICT badges, per-row ↺, Reset All), read-only RESERVED section with LOCKED badges (`pause` = Esc/Start, the canonical action; graphics_menu). Legacy `pause_menu` is hidden and has no events. | `ui/settings/tabs/ControlsTab.gd`, `core/InputBootstrap.gd` |
| GAMEPLAY: crosshair editor (7 styles, swatches, picker, hex, size/gap/thickness/outline/opacity/center dot) with pixel-snapped live preview on 3 backdrops at 1:1/2x; HUD scale, damage numbers, hit markers, show FPS, skip intro | `ui/settings/tabs/GameplayTab.gd`, `ui/settings/widgets/Crosshair{Renderer,Node,Preview}.gd` |
| ACCESSIBILITY: colorblind protan/deutan/tritan (global daltonize post filter on CanvasLayer 126 + colorblind-safe HUD palette via `Settings.get_palette_color`), strength, subtitle size/background with live sample, reduce camera shake, high-contrast HUD | `ui/settings/tabs/AccessibilityTab.gd`, `ui/settings/widgets/ColorblindPreview.gd` |
| NETWORK: player name (sanitized, max 16, pushed live to `Net.set_player_name`), last join address (validated), LAN addresses/ports/firewall hint, copy address. Schema also holds the frontend keys `last_mode`, `last_difficulty`, `last_loadout`. | `ui/settings/tabs/NetworkTab.gd` |

### Input defaults (InputBootstrap)
- New actions: `melee` = V, `gadget_1` = G, `gadget_2` = X.
- `hack_visor` = **Y** (coordinator-approved Weapons request), set in InputBootstrap and project.godot. Tab is now the scoreboard only.
- Full gamepad defaults (`GAMEPAD_BINDINGS`).
- `DEFAULT_ALIASES` whitelist of intentional shared keys that are not flagged as conflicts: interact↔revive↔vehicle_enter_exit (one contextual "use": E, or D-pad Down on a gamepad), gadget_1↔throw_grenade, and gadget_2↔toggle_grenade. Pad X is reload only. The pad has 17 actions for 16 inputs, so exactly one contextual share remains.
- Any other duplicate binding is detected and flagged.
- Binding dicts loaded from disk are validated: key mask, known name, sane mouse/joy indices.

## Music: the original complaint
- `audio/music_enabled` is applied at boot, because the Settings autoload loads before AudioSynthesizer and AudioDirector.
  - Settings calls `AudioDirector.set_music_enabled()` and also mutes the `Music` bus directly.
  - So any music routed to that bus stays silent even if a module ignores the flag.
- The toggle is the first row of the AUDIO tab. **Reset Audio never turns music back on.**
- Verification:
  - `test_music_toggle`: the real AudioDirector's `is_music_enabled()` follows the toggle, and the Music bus is muted after load and apply.
  - The reviewer read the boot order: AudioDirector reads the setting before menu music starts, and no music playback bypasses AudioDirector.

## Verification
`powershell -ExecutionPolicy Bypass -File tests/pve/settings/run_all.ps1` → **ALL SETTINGS TESTS PASSED** (8 suites, 637 checks, 0 fail):

| Suite | Pass |
|---|---|
| test_persistence | 127 |
| test_audio_apply | 48 |
| test_music_toggle | 28 |
| test_menu_smoke (all 6 tabs real; placeholder = FAIL) | 94 |
| test_rebinding | 150 |
| test_video_tab | 95 |
| test_gameplay_tab | 57 |
| test_accessibility_network | 38 |

- Logs: `build/logs/settings/<suite>.log`.
- The runner fails on any SCRIPT ERROR in settings files.
- Tests use a temp config path, so the user's real `settings.cfg` is never touched.

### Screenshots (Vulkan, `build/logs/settings/`)
- 1080p and 1440p:
  - `tab_{audio,video,controls,gameplay,accessibility,network}_{1080,1440}.png` and `tab_*_bottom_*.png`.
  - States: `state_controls_capturing_*`, `state_accessibility_deutan_*`, `state_video_confirm_*`, `state_reset_confirm_*`.
  - Worker captures: `gameplay_tab_*.png`, `acc_*.png`, `net.png`.
- 720p: `build/logs/settings/review/*_720.png`.
- All of them were inspected: the correct tab is highlighted, the focus ring is visible, and nothing clips or overlaps.
- Description text was raised to 21 px and its column widened after the 720p review.
- Capture scripts: `build/logs/settings/capture_all.ps1` (runs `tests/pve/settings/capture_all_tabs.gd`) and `build/logs/settings/review/capture720.ps1`.

## Adversarial review
A separate reviewer found 1 P0, 4 P1 and 5 P2 issues (scripts: `tests/pve/settings/review_*.gd`). All were fixed and re-verified:
- **P0:** gameplay keys leaked through the open menu. The menu now swallows unhandled input, and the menu layer is kept last so it receives input first.
- **P1:**
  - Freeing the host during the video confirm saved the unconfirmed display mode.
  - Focus could escape modal dialogs.
  - Saved bindings for actions registered late were lost.
  - Mouse mode was restored after a scene change.
- **P2:**
  - Invalid binding codes were accepted.
  - Reset Audio turned music back on.
  - The capture hint was unclear.
  - Default-alias keys were listed as conflicts.
  - TextEdit didn't count as typing.

Also fixed:
- Several tab buttons stayed highlighted (ButtonGroup).
- The post filter now uses `filter_nearest`.
- Protan/deutan palettes now use a magenta crit and a light-cyan good, so the two are distinguishable.
- The P0 parse break in Settings.gd caused by a half-applied edit. All edits now go through temp copy → `--check-only` → atomic move.

## Requests filed / answered
- Filed: `settings_to_combat_player_settings.md`, `settings_to_frontend_open_menu.md`, `settings_to_audio_boot_order.md`, `settings_to_audio_music_getter.md`, `settings_to_cinematics_intro_subtitles.md`, `settings_to_hud_crosshair.md`, `settings_to_all_modal_input_gating.md`.
- Answered (STATUS: done): `audio_to_settings_audio_keys.md`, `weapons_to_settings_input_actions.md`, `weapons_to_settings_hack_visor_key.md`, `frontend_to_settings_frontend_keys.md`, `map_to_settings_fog_defaults.md`.

## Known gaps (honest)
- **Consumers live in other teams' files.**
  - These settings are stored, validated and emitted: `video/fov`, `video/motion_blur`, `controls/*sens*`, `invert_y`, the toggles, `accessibility/reduce_shake`, `high_contrast_hud`, `gameplay/crosshair`, `hud_scale`, `damage_numbers`, `hit_markers` and `show_fps`.
  - Helpers exist for them: `get_mouse_sensitivity`, `get_camera_shake_scale`, `get_crosshair_color`, `get_palette_color` and `CrosshairNode`.
  - Whether Combat, HUD and Camera actually read them is up to those teams (see the request docs).
  - The FPS counter and the colorblind filter are applied by Settings itself.
- **Input polling.** Gameplay code that polls `Input.is_action_*` can still react while the menu is open until its owners add the `modal_ui` check (request filed). This covers PlayerController carry punt, VehicleController, CyberDeck and the HUD map toggle.
- **Key hints.** `ui/HUDController.gd` (HUD team) still hardcodes "[Tab]" visor and "Q" hints. They should use `Settings.get_binding_label(action)`.
- **Esc: resolved.** `pause` (Esc / pad Start) is canonical. `pause_menu` still exists in project.godot but has no events, so any stale calls do nothing instead of erroring. HUD/Frontend/Combat need to read `pause`.
- **Pad X: resolved.** X is reload only. Interact and revive moved to D-pad Down, which they share with vehicle enter/exit (no PvE code reads `vehicle_enter_exit` today). D-pad Down means taking the thumb off the left stick; a "hold X to interact" alternative needs gameplay code.
- **Project rename.** Renaming to "BOILER DOWN" moved the `user://` directory, so settings saved under the old name are not migrated (users start from defaults once).
- **Frontend default name.** `network/player_name` defaults to "Boilermaker", not empty. FeApi should treat that value as unset if it wants the OS-username fallback.
- **Display apply.**
  - Window mode, vsync and render scale are skipped in headless runs, so tests check stored values and widget states.
  - The Vulkan capture exercised the windowed and borderless paths, and showed the vsync confirm dialog with a real apply/revert.
  - Exclusive fullscreen was not tried.
  - Resolution only applies in windowed mode, by design.
- **Mouse-mode restore** after the menu closes was checked by reading the code only. It restores only when the scene is unchanged.
- **Rebinding limits.** Esc, Backspace and Delete can't be bound because they are capture controls. No key chords.
- **Not clicked through live.** OptionButton popups and the ColorPicker popup were only checked headlessly.
