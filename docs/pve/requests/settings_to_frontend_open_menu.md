# Settings → Frontend & Lobby: opening the settings menu

From: Settings team.

- Title screen **SETTINGS** button and the in-match pause menu (`ui/MenusOverlay.gd`) should call
  `var panel: Control = Settings.open_menu(self)` (pass your Control/CanvasLayer; pass `null` to let
  Settings host it on its own CanvasLayer 120 — recommended in-match so it sits above the HUD).
- The panel is full-screen, handles Esc/gamepad B itself (closes and swallows the event), and emits
  `Settings.menu_closed` when gone. Your pause menu should simply stay open behind it and regain focus on
  `menu_closed`. `Settings.is_menu_open()` lets you ignore your own Esc handling while it is open.
- It **never pauses the tree** (safe online). In offline single-player, pausing is your call; the menu has
  `process_mode = ALWAYS` so it works while paused.
- Mouse mode: Settings saves the current mouse mode on open, shows the cursor, and restores it on close.
- To open a specific tab: `Settings.open_menu(self).open_tab(&"audio")` (ids: audio, video, controls,
  gameplay, accessibility, network).
- Host name field default: `Settings.get_value("network","player_name")`; when the player edits it in
  the lobby, write it back with `Settings.set_value("network","player_name", name)`. Join-by-IP default:
  `network/last_ip` (write it on successful join).
- Please remove/redirect the old `GraphicsMenu` embed in MenusOverlay/TitleScreen to `Settings.open_menu`
  (GraphicsMenu.gd is being turned into a thin shim that opens the VIDEO tab).

STATUS: open


STATUS: done (frontend). FrontEnd SETTINGS and the in-match pause menu (ui/MenusOverlay.gd) both open Settings via FeApi.open_settings -> Settings.open_menu(parent), guarded. The pause menu skips its own Esc while Settings.is_menu_open() and takes focus back on menu_closed. The GraphicsMenu embed is gone (TitleScreen is a redirect stub; MenusOverlay rewritten). Tests: tests/pve/frontend/test_pause.gd, test_frontend.gd.
