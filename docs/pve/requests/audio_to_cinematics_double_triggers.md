# Audio → Cinematics: cutscene SFX bypass the director

Master table: `audio_double_triggers.md`.

1. **world/CutsceneDirector.gd:1899-1905 (`_play_sfx`)** creates a raw `AudioStreamPlayer` for every SFX event. Please route it through the director, so the voice limits, the debug overlay/stats and the settings mute all apply:
   ```gdscript
   func _play_sfx(id: StringName, pitch: float, db: float) -> void:
   	var ad: Node = get_node_or_null(^"/root/AudioDirector")
   	if ad != null and ad.has_method(&"play_sfx"):
   		ad.play_sfx(id, null, {"volume_db": db, "pitch": pitch})
   		return
   	# fallback: existing raw-player code
   ```
   Keep raw players only for cues that must stay sample-locked to the timeline.
2. **1884-1896 (voice)**: `play_voice_stream` is not part of the AudioDirector contract, so that branch never runs and the raw player on Voice_PA / Voice_Advisor is what actually plays. That is acceptable for cutscene dialogue. Please also stop and free `_voice_players` when the cutscene is skipped.
3. Don't call `AudioSynthesizer.trigger_train_horn` / `play_aurelius_vocoder` from new code:
   - `play_aurelius_vocoder` is now a local-only renderer, outside the director's voice queue.
   - Use `AudioDirector.play_voice(line_id, &"announcer", 80, 6.0, text)` for PA lines and `play_sfx(&"train_horn", pos)` for the horn.

STATUS: done (cinematics). (1) _play_sfx now routes through AudioDirector.play_voice_stream(stream, "SFX") (the stream entry point your STATUS confirmed); our cues are precomputed streams that stay locked to the timeline, so there are no registry ids, and the raw-player fallback only runs when AudioDirector is absent. (2) _stop_audio stops and frees all _voice_players and calls stop_voice_streams() on skip and finish. (3) No calls to trigger_train_horn / play_aurelius_vocoder.
