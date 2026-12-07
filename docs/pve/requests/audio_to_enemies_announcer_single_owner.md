# Request: Audio → Enemies — emit `boss_spawned` once (host only)

**From:** Audio (P1 fixer). **Review:** build/logs/audio/review.md, P1-1 (lines 28-48).
**Status on the audio side:** fixed defensively. This is cleanup, not a blocker.

## Problem
EnemyBase.gd:319 emits `EventBus.boss_spawned` in `_ready()` on **every peer**. On clients the same boss is also announced through Match.gd:1101 (`_emit_remote`), on the host through Match.gd:1048 (`_emit_all`), and again through BossEncounter.gd:291. One boss spawn therefore produced 2-4 `boss_spawned` signals per client. Before the fix, each one meant one announcer line plus one boss intro bark.

Related: `EnemyBase.emit_boss_health` sends `boss_health_changed` with the display name (e.g. "CARILLON OVERLORD"). Late packets after death used to restart boss music.

## What Audio changed
- `audio/director/EventRouter.gd` `_on_boss_spawned`:
  - Ignores repeats while that `boss_id` is alive.
  - Ignores a spawn for a boss id that died in the last 30 s.
  - Sets the boss theme (`carillon_overlord` gives the carillon score) before switching to boss music.
- `_on_boss_health_changed` ignores hp > 0 reports for a boss that already died, so boss music cannot restart.
- Covered by `tests/pve/audio/test_announcer_dedupe.gd`.

## Ask
- Emit `boss_spawned` from exactly one place:
  - Preferably the host's BossEncounter / Match path.
  - If EnemyBase keeps it, guard it with `if multiplayer.is_server()` (or the authority check) so clients don't double it.
- Optional: stop sending `boss_health_changed` after the boss's death has been broadcast.

Our dedupe makes this safe either way.

STATUS: done (enemies lead). EnemyBase already emits boss_spawned only on the net authority (host); see the 'Host only' guard in _ready. Match mirrors it to clients. Optional item declined: some bosses pass through hp 0 between phases (e.g. Carillon Last Bell heal), so a hard stop could freeze the HUD bar. Audio's post-death dedupe already covers this.
