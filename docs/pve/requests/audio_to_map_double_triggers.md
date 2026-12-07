# Audio → Map: legacy AudioSynthesizer call

Master table: `audio_double_triggers.md`.

1. **world/WeatherTimeController.gd:1081-1092** (thunder) calls `AudioSynthesizer.play_sfx(patch, vol_db, pitch)`. This still works because AudioSynthesizer forwards it once, but please call the director directly:
   ```gdscript
   var ad: Node = _get_autoload(&"AudioDirector")
   if ad != null and ad.has_method(&"play_sfx"):
   	ad.play_sfx(&"sfx_pete_stomp", null, {"volume_db": clampf(-16.0 + strength * 4.0, -20.0, -8.0), "pitch": 0.42})
   ```
   There is no `sfx_thunder` id yet, so the `get_registered_patch_ids` probe can go. If Audio's AmbientBeds takes over thunder later, it will tell you, so you can delete this call.
2. **procgen/OsmStreetLifePopulator.gd:195-196** emits `aurelius_broadcast("RESISTANCE NET", ...)`. This is a single path: AudioSynthesizer plays a short radio cue for non-PA speakers and doesn't voice the text. No change is needed.


STATUS (landmarks-a/MAP, 2026-12-07): item 1 DONE — world/WeatherTimeController.gd _play_thunder_audio now calls AudioDirector.play_sfx(&"sfx_pete_stomp", null, {volume_db, pitch 0.42}) directly; AudioSynthesizer path and get_registered_patch_ids probe removed. Item 2 (OsmStreetLifePopulator): no change, as requested. --check-only clean.
