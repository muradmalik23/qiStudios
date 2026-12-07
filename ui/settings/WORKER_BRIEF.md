# Settings team — worker brief (shared)

Repo `C:\Users\Murad\Documents\Projects\qiStudios` (Godot 4.6.3, GDScript). Read first:
`docs/pve/TEAM_BRIEF_COMMON.md`, `docs/pve/ARCHITECTURE.md` (§0 rules, §6 Settings), then the code below.
The user explicitly complained "music was always on with no way to change it" and asked for an
*entire swarm on settings*. Quality bar: AAA-shooter settings menu (Valorant/Apex/Destiny). Be honest.

## Already built by the lead (read these; do not rewrite them without asking the lead)
- `autoload/Settings.gd` — autoload `/root/Settings`. Schema+defaults+validation+migration, ConfigFile
  `user://settings.cfg`, apply on boot, bindings API, post filter (colorblind/brightness), FPS counter,
  `open_menu(parent)`. API summary in the header comment. `set_value(section,key,value,persist:=true)`;
  persist=false = live preview without save. Nested dict helper `set_subvalue`.
- `ui/settings/SettingsTheme.gd` (preload as `ST`) — theme + row builders: `make_tab_body`,
  `section_header`, `slider_row`, `toggle_row`, `option_row`, `button_row`, `line_edit_row`,
  `set_slider_silent/set_toggle_silent/select_option_silent`, `play_ui`, `wire_sounds`, colors/fonts.
  You may ADD helpers to SettingsTheme.gd only if you tell the lead (small additive changes OK).
- `ui/settings/SettingsMenu.gd/.tscn` — shell: tab bar, content, footer (Reset tab w/ confirm, Back),
  Esc/back handling, Q/E/Ctrl+Tab/PgUp/PgDn/LB/RB tab cycling. Tab contract in its header comment
  (`setup(settings, menu)`, `refresh()`, `reset_to_defaults()`, `handle_back()->bool`, `first_focus()`,
  `on_menu_closing()`, `is_capturing()->bool`, `on_tab_shown/hidden`). Menu helpers you can call:
  `menu.show_status(text, color)`, `menu.confirm(text, confirm_text, callable)`.
- `ui/settings/tabs/AudioTab.gd` — reference implementation of a tab. Copy its patterns.

## Rules
- Only write the files your assignment lists (plus new files under your listed dirs).
- UI coordinates are in the 2560x1440 base viewport (stretch canvas_items) — sizes look big on purpose.
- Every widget keyboard/gamepad navigable (focus_mode ALL), visible focus ring (theme handles it).
- No `class_name`. Use `preload`/`load`. Files must parse:
  `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . --check-only -s res://path.gd`
- Godot CLI always `--audio-driver Dummy`. Vulkan captures only while holding `.tools\capture.lock`
  (create atomically with `New-Item -ItemType File`, delete in `finally`). Never `--import`/`--editor`
  without `.tools\import.lock`. Logs to `build/logs/settings/`.
- PowerShell: write `.ps1` scripts for anything with `>`/`<=`/nested quotes. The shell is slow (~40 s/command) — batch work.
- Tests: `tests/pve/settings/test_*.gd`, `extends SceneTree`, print `PASS:`/`FAIL:`, `quit(0|1)`.
  Run: `godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_x.gd`.
  Autoloads (incl. Settings) are live in -s runs. Tests must NOT clobber the player's real settings:
  set `Settings.config_path = "user://test_settings_<name>.cfg"` before mutating, restore after.
- Other teams edit the tree concurrently. Never revert their files. No commits.
- When done, message the lead (send_message) with: files written, what works, how verified, known gaps.
