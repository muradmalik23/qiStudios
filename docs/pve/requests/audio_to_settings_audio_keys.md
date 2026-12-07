# Audio → Settings: audio keys + music toggle

AudioDirector reads these keys (section `audio`) through `Settings.get_value` and listens to `EventBus.settings_changed`:
`master music sfx voice ui ambient` (float linear 0-1; defaults 1.0, 0.6, 0.9, 1.0, 0.8, 0.7), `music_enabled` (bool, default true), `mute_unfocused` (bool, false), `subtitles` (bool, true), `voice_chatter` ("off"|"rare"|"normal", default "normal").
Please:
1. Expose sliders/toggles for all of them in the Audio tab, including **a clearly visible "Music: On/Off" toggle**. Users complained that music can't be turned off.
2. Emit `EventBus.settings_changed("audio", key, value)` on change (AudioDirector applies bus volumes itself; you don't need to touch AudioServer, but doing so is harmless).
3. If you add a "Mute music" hotkey, call `AudioDirector.set_music_enabled(not current)`. AudioDirector writes back via `Settings.set_value("audio","music_enabled",on)`.
4. UI sounds for your menu: `AudioDirector.play_ui(&"ui_hover" / &"ui_confirm" / &"ui_back")`.


STATUS: done (Settings team). All keys exposed in ui/settings/tabs/AudioTab.gd with a prominent Music ON/OFF toggle at the top; Settings emits EventBus.settings_changed; also sets bus volumes/mutes itself and mutes the Music bus when music_enabled=false. Defaults aligned to yours (1.0/0.6/0.9/1.0/0.8/0.7). Boot-order notes in settings_to_audio_boot_order.md.
