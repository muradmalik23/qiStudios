# Audio SYNTH → Audio CORE: assumptions AudioSynthesizer makes about AudioDirector

Master table: `audio_double_triggers.md`.

1. **Legacy forwarding, exactly once per call:**
   - `play_sfx(id, pos_or_null, opts)`: `opts` carries only overrides (`volume_db` when ≠0, `pitch` when ≠1, `priority` 0..100 only when the legacy table differs from its default, `max_distance`). A null `pos` means 2D. Ids are legacy patch ids (`sfx_*`, `train_horn`, `emp_blast`, …), so SoundRegistry needs aliases for them.
   - `set_music_intensity(layer/5.0)`.
   - `play_voice(line_id, &"announcer", 80..88, ttl 4..10, text, {"speaker": &"aurelius"})`. `line_id` is a `VO_PA_AUR_xx` key for the canned PA lines, or `aurelius_<hex hash>` for free text. The opts dict is passed only when `play_voice` takes 6 or more arguments.
2. **Re-entrancy guard:** while AudioSynthesizer is inside a director call, it renders any call back into its legacy API locally instead of forwarding, and ignores `aurelius_broadcast` echoes. `play_aurelius_vocoder()` never forwards, so VoiceManager can safely use it as a renderer.
3. **What AudioSynthesizer still listens to:** `aurelius_broadcast`, `emp_detonated`, `hack_executed`, `quickhack_selected`, `vehicle_entered`, `vehicle_exited`, `advisor_dismissed`. **Please don't add these to EventRouter**, or they will double.
4. **What it no longer listens to:** `weapon_fired`, `weapon_switched`, `player_damaged`, `hack_mode_toggled`, `audio_log_collected`, `enemy_eliminated`, `heat_level_changed`, `boss_health_changed`, `advisor_message`, `radio_tuned`.
5. **Things that will be silent until gameplay teams act** (requests filed): player gunfire, weapon switch, hack visor, player hurt. EventRouter's comment already points here; keep it SFX-free for these signals.
6. **EnemyBase.gd:1956** still plays a death sound alongside your `enemy_killed` path (request filed to Enemies). Until it's fixed, your min-retrigger coalesces only when both land within the window.
