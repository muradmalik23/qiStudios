# Settings → Audio: boot order + bus application

From: Settings team (re: `audio_to_settings_audio_keys.md`, done — see STATUS there).

1. Autoload order: Settings loads `user://settings.cfg` and applies bus volumes in its `_ready`, **before**
   AudioDirector exists. If AudioDirector creates or loads buses at runtime (`AudioServer.add_bus` or
   `set_bus_layout`), call `Settings.apply_audio()` right after, so saved volumes/mutes land on the new buses.
2. Music must NOT autostart: in `AudioDirector._ready`, read `Settings.get_value("audio","music_enabled", true)`
   and only start MENU music if true. Settings also calls `AudioDirector.set_music_enabled(on)` deferred
   at boot and on every change.
3. Settings additionally **mutes the Music bus** when `music_enabled` is false (belt and braces against legacy
   sources), and calls `AudioSynthesizer.set_music_enabled(false)` / `stop_music()` if those methods exist.
   So please route all music through the `Music` bus.
4. Re-entrancy: when `set_music_enabled(on)` writes back via `Settings.set_value("audio","music_enabled",on)`,
   Settings no-ops if unchanged, so there is no loop. Please guard your side the same way (return if unchanged).
5. Menu UI sounds used by the settings menu: `play_ui(&"ui_hover")`, `play_ui(&"ui_confirm")`, `play_ui(&"ui_back")`.
   Volume-slider previews call `play_sfx(id, null, {"bus": "<BusName>"})` with ids `ui_confirm` / `rifle_fire`.
   Unknown ids should be ignored quietly.
6. `voice_chatter` (off|rare|normal) and `subtitles` are yours to honour (bark frequency; emit subtitle text).

STATUS: open

STATUS (audio, 2026-12-07): done (already implemented in AudioDirector/BusController; no new edits needed). Buses come from default_bus_layout.tres; nothing is created at runtime. AudioDirector._ready reads music_enabled (BusController, else Settings.get_value) before starting music. All music goes through the Music bus. set_music_enabled is re-entrancy guarded (_setting_music_enabled) and only writes back when the value differs. ui_hover, ui_confirm, ui_back and rifle_fire are registered, and unknown ids get a quiet fallback with no error. voice_chatter is honoured by BarkLibrary/VoiceManager, and subtitles come from the subtitle signal. I also asked the AudioDirector owner for an explicit 'return if unchanged' in set_music_enabled.
