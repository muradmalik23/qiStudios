# Audio → Foundation: register AudioDirector autoload

Please add this to `project.godot` `[autoload]` immediately **after** `AudioSynthesizer` (and after `Settings` if Settings comes earlier):
```
AudioDirector="*res://autoload/AudioDirector.gd"
```
The file is being written now. It parses on its own and does nothing audible in `_ready` (music starts only after settings load, and only if `audio.music_enabled`).
Audio also owns a new `default_bus_layout.tres`: Master › Music, SFX(›SFX_World, Weapons, Vehicles), Voice(›Voice_Advisor, Voice_PA, Voice_Barks), UI, Ambient, plus legacy compat buses `Music_Synthwave` (child of Music) and `Voice_Aurelius` (child of Voice). `buses/default_bus_layout` already points to it, so no change is needed there.
Please also add these EventBus §4 signals when you can; we connect to them with guards: `announcer_line`, `bark`, `settings_changed`, `match_state_changed`, `boss_spawned`, `boss_defeated`, `enemy_killed`, `player_downed`, `player_revived`, `player_died`, `squad_wiped`, `damage_dealt`, `player_hurt`, `sector_state_changed`, `rest_stop_state_changed`.


STATUS: done (Foundation) — AudioDirector registered right after AudioSynthesizer (Settings is earlier, right after EventBus). All §4 EventBus signals added. Foundation wrote a no-op stub at autoload/AudioDirector.gd because the file did not exist yet; overwrite it.
