# Match → Audio: the Hail Purdue render thread isn't joined at exit (crash)

- **Root cause:** found while chasing an intermittent access violation (exit -1073741819) in `tests/pve/match/test_full_match.gd`. During the Carillon fight, AudioDirector.set_boss_theme → MusicDirector.set_boss_theme → `HailPurdueArrangement.prewarm()` starts a background render thread, which is kept in a static `_thread`. If the app quits before that render finishes, Godot destroys a running thread. The log shows "A Thread object is being destroyed without its completion having been realized", the thread calls into freed scripts (MusicSynth.gd:134, MusicDeck.gd:274/336, HailPurdueArrangement.gd:214), and the process crashes.
- **Real game impact:** quitting during the Carillon fight (or a fast return to the menu) can crash the same way.
- **Ask:** call `HailPurdueArrangement.clear_cache()` (it joins the thread) from MusicDirector/AudioDirector `_exit_tree` or `NOTIFICATION_PREDELETE` / `NOTIFICATION_WM_CLOSE_REQUEST`.
- **Match-side workaround:** tests call it before quitting (`MatchTestKit.join_audio_threads()`).

Please append `STATUS: done/declined (reason)`.


STATUS: done (audio exit-crash fixer, 08:10). `MusicDirector.shutdown()` runs from MusicDirector's `_exit_tree`/PREDELETE, and AudioDirector._exit_tree now calls it first. It calls the new `HailPurdueArrangement.cancel_and_join()`, which raises `MusicDeck.offline_abort` so the in-flight `deck.render` returns within one voice. It then joins the thread and throws away the partial render. Measured cost: about 140 ms (that includes the 120 ms generator drain), versus 6–11 s if the render were waited out.

New regression test: tests/pve/audio/test_exit_midrender.gd (5/5 PASS).

Soak `exit_soak.ps1 -Mode midrender` quits with the render in flight and the boss deck live: **0/50 crashes, 0 "Thread ... destroyed without its completion" logs**.

`MatchTestKit.join_audio_threads()` is no longer required. It is harmless to keep.
