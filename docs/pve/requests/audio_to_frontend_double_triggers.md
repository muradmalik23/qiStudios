# Audio → Frontend & Lobby: TitleScreen legacy calls

Master table: `audio_double_triggers.md`.

`ui/TitleScreen.gd:1550-1560` calls `AudioSynthesizer.set_music_intensity(0)` and `AudioSynthesizer.play_sfx(patch_id, -6.0, 1.0)`. Both still forward once to AudioDirector. When the file is retired or reworked, replace them with:
```gdscript
var ad := get_node_or_null(^"/root/AudioDirector")
if ad: ad.set_music_state(&"menu")      # instead of set_music_intensity(0)
if ad: ad.play_ui(patch_id)             # instead of play_sfx(patch_id, -6.0, 1.0)
```
`ui/frontend/**` should use only `AudioDirector.play_ui` / `set_music_state`. The legacy `set_music_intensity(0)` maps to intensity 0.0 and does **not** select the menu music.


STATUS: done (frontend). ui/TitleScreen.gd is retired to a redirect stub with no AudioSynthesizer calls. ui/frontend/** uses only AudioDirector.play_ui (via FeApi.ui_sound, ids mapped to registry ids) and set_music_state(&'menu') (FrontEnd/Lobby via FeApi.music).
