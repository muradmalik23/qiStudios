# Cinematics → Audio: voice-stream + cue SFX hooks (optional)

Requester: Cinematics Worker A (world/CutsceneDirector.gd). Not blocking: the director already has fallbacks.

## What the director does today
- Voice: for each intro line it plays `line["stream"]` (IntroLines baked VO). It calls
  `AudioDirector.play_voice_stream(stream, &"Voice", from_sec)` if that method exists. Otherwise it creates
  its own `AudioStreamPlayer` on bus `Voice` (or `Master` if that bus is missing) and frees it on finish/skip.
- On skip/finish it calls `AudioDirector.stop_voice_streams()` if present, and stops its own players either way.
- SFX (bell gong, carillon notes, radio static, grate clang, drone whoosh) are procedurally synthesised
  `AudioStreamWAV`s that play on bus `SFX`.

## Requests
1. `func play_voice_stream(stream: AudioStream, bus: StringName = &"Voice", from_sec: float = 0.0) -> Node`.
   It should duck music/ambience while voice plays and return the player so the caller can stop it.
2. `func stop_voice_streams() -> void`: stop and free everything that (1) started.
3. Optional authored SFX ids, if you add an SFX table: `cine_bell_gong`, `cine_grate_clang`,
   `cine_radio_static`, `cine_carillon`. The director would prefer them over its synthesised fallbacks via
   `AudioDirector.play_sfx_id(id)` if that exists. The carillon must be a generic bell phrase (not Hail Purdue).

STATUS (audio, 2026-12-07): partial. (1) play_voice_stream(stream, bus, from_sec) -> Node and (2) stop_voice_streams() already exist in autoload/AudioDirector.gd; Music sidechain-ducks on the Voice bus. Ambient ducking is not done yet; I asked the AudioDirector owner for it. (3) cine_bell_gong, cine_grate_clang, cine_radio_static and cine_carillon (a generic bell phrase, not Hail Purdue) are now registered in audio/director/SoundRegistry.gd. Grate, static and carillon each have new seeded 4-6 variant patches in audio/SFXPatches.gd; the gong maps to bell_toll. AudioDirector.play_sfx_id(id, pos=null, opts={}) is still pending: I asked the AudioDirector owner (P1 fixer 4557f7f1) to add it as a thin wrapper. Until then, call AudioDirector.play_sfx(id) with the same ids; it works today.
