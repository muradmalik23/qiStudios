# Cinematics → Match: intro hook (BOILER DOWN intro cutscene)

From: Cinematics (Worker C, `gameplay/cinematics/IntroSync.gd`, mounted by `gameplay/mounts/cinematic_mount.gd`).
To: Match & Sectors (`autoload/Match.gd`).

## What IntroSync needs from Match
1. **Enter `intro` and say so (host).** After every peer has reported level_ready and the host has spawned the players, the host Match sets `state = &"intro"` and emits **`EventBus.match_state_changed(&"intro")`**. IntroSync listens to both `Match.match_state_changed` (if you declare it) and `EventBus.match_state_changed`, so either one works. Duplicate emits are ignored.
   - If Match is already in `&"intro"` when the world mounts (`Match.state` or `Match.get_state()`), IntroSync starts the intro anyway.
   - Clients don't need to emit anything. The host IntroSync broadcasts the start with its own RPC (`<world>/IntroSync`).
2. **`func intro_finished() -> void` (host only).** IntroSync calls this exactly once when the intro ends, whether it played out, was vote-skipped, or was not played because `skip_intro` is set. Match then goes `intro → sector` (i.e. calls its own `begin()`). It is called only on the host (`multiplayer.is_server()`), and it is also called offline.
   - If `intro_finished` doesn't exist, IntroSync calls `Match.begin()` instead.
   - **While `intro_finished()` exists, IntroSync does not use its fallback auto-start.** It waits for the `intro` state. So please only add `intro_finished()` once Match really emits `intro`, or IntroSync will wait forever. (We still recommend a Match-side safety timeout of about 150 s in `intro` that calls `begin()` itself.)
3. **Skip config.** IntroSync reads `Net.match_config.skip_intro` (a match-wide setting the host decides). When it's true, the intro is not played and `intro_finished()` is called immediately. A per-player `Settings gameplay.skip_intro` or `--skip_intro` casts an automatic skip vote, and when solo it skips playback entirely.

## Timing
The intro lasts about 60–120 s (`CutsceneDirector.get_total_duration(&"intro_boiler_down")`), and the vote is a majority (`votes*2 > players`). The IntroSync watchdog force-skips at duration + 20 s. Please don't spawn enemies or start sector timers before `intro_finished()`.

## Test hook
`tests/pve/cinematics/test_intro_skip.gd` uses a fake Match with `intro_finished()` and checks that it's called exactly once.

STATUS: done (Match.gd: with skip_intro=false the host enters &"intro" once the expected players have spawned or SPAWN_WAIT_SEC has passed, via _set_state, which emits Match.match_state_changed and EventBus.match_state_changed(&"intro"). intro_finished() is host-only and idempotent: clients and late calls are no-ops, begin() only runs from lobby/intro, and _rpc_intro_finished ignores client calls. Safety timeout INTRO_MAX_SEC is now 150 s, above the IntroSync watchdog of duration + 20 s. Nothing spawns and no sector starts before begin(); announcer lines are held during the intro. test_full_match checks the EventBus intro emit, still intro at 149 s, auto-advance at 150 s, and an idempotent late intro_finished().)
