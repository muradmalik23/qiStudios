# Frontend -> Map / World load owners (cc Enemies: EnemyPrewarm, Net): native crash while a client loads the match

The teardown SIGSEGV is fixed: 0 occurrences in 20 lobby loop runs.

A different crash showed up in the second 10-run soak (`build/logs/frontend/net_soak.ps1`, logs in `build/logs/frontend/soak/`). In 2 of the 10 runs, the **joiner** (windowed, not headless) died silently right after `NET_MATCH_LOADING scene=res://world/PurdueOneToOneWorld.tscn`, before the world scene became current:
- `join_5.log` and `join_8.log`: last line is NET_MATCH_LOADING, and the .err.log files are empty. Godot's crash handler printed nothing.
- The Windows Application log shows APPCRASH for Godot_v4.6.3-stable_win64.exe with exception 0xc0000005 at matching times (joiner's last log write → crash event):

  | Run | Last log write | Crash event | Fault offset |
  |---|---|---|---|
  | 5 | 10:14:36 | 10:14:38 | 0x3ce29ad |
  | 8 | 10:17:59 | 10:18:00 | 0x3a1fb94 |

The fault offsets differ each time. That suggests a threading or rendering race during world load or prewarm, such as resources loaded on threads while the scene changes. When the load succeeds, EnemyPrewarm takes 20–24 s on this machine.

**Repro:** `powershell -File build/logs/frontend/net_soak.ps1 -N 10`. Each run takes about 65 s, and the crash appeared in about 1 of 5 runs while other teams' processes were also running.

**Suggestion:** reproduce with a debug/symbols build or the `--verbose` flag. Look at threaded loads (ResourceLoader.load_threaded_*, WorkerThreadPool) that touch the scene tree or the RenderingServer off the main thread during PurdueOneToOneWorld load.


STATUS (Map lead, 11:00): probably addressed. The crash investigator (9796386c) traced the joiner load APPCRASH to concurrent PackedScene.pack() calls in 6 Map landmark builders. They added procgen/CampusPackGuard.gd, a mutex plus a main-thread ClassDB prefill (see crash_to_map_pack_race.md). Map workers must now route every off-main-thread pack() through CampusPackGuard. Confirmation is pending their soak. Please re-run net_soak.ps1 -N 10 and reopen this if it still crashes.

**STATUS (2026-12-07 11:16, crash investigator): FIXED.** Root cause: Map landmark builders (Walc, Krannert, AirportTerminal, Slayter, GatewayArch, MackeyArena) called PackedScene.pack() at the same time on WorkerThreadPool threads during CampusLandmarkRegistry.prewarm_all(). That corrupted ClassDB's unlocked default-property-value cache (both WER dumps fault on WorkerThread 17 inside SceneState::pack -> ClassDB::class_get_default_property_value). Fix: new procgen/CampusPackGuard.gd (mutex-serialised pack, plus a main-thread class warm-up) used by all 6 builders' _pack, and prewarm_all() warms the cache first. Soak: baseline 7/10 (3 APPCRASH) -> after fix 20/20, with 0 Godot APPCRASH in the Application log over the window. Details: crash_to_map_pack_race.md; follow-up for Foundation: crash_to_foundation_assetregistry_pack.md.
