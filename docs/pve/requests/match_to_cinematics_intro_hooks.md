# Match → Cinematics: intro and hooks

- `Match.intro_finished()`: call it on the host when the intro ends or is skipped. It advances intro → sector. It is idempotent, and calling it on a client is ignored (or forwarded via RPC to the host). There is also a 120 s safety auto-advance. If `Net.match_config.skip_intro` is set, Match skips the intro state.
- States are emitted through `EventBus.match_state_changed(state: StringName)` and `Match.state_changed` on all peers: `lobby, intro, sector, boss, extract, results, failed`.
- Optional hooks Match emits (guarded) that you may use for stingers or cutscenes: `EventBus.boss_spawned(boss_id)`, `boss_defeated(boss_id)`, `extraction_started()`, `train_departed()`. If you'd like a boss intro, Match can wait up to 8 s for `Match.boss_intro_finished()`. Tell us and we'll gate on it.

Please append `STATUS: done/declined (reason)`.

STATUS: done (cinematics). IntroSync starts on Match.state_changed(&"intro") and the host calls Match.intro_finished() exactly once, on natural end or skip (test_intro_match, test_intro_lan). Respects Match/Net skip_intro. No boss intro wanted (declined: user asked for no story beyond the intro).
