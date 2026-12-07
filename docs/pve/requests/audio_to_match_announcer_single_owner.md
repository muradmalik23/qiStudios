# Request: Audio → Match — single announcer owner (remove duplicate boss/extraction/rest-stop announces)

**From:** Audio (P1 fixer). **Review:** build/logs/audio/review.md, P1-1 (lines 28-48) and P1-3 (lines 62-70).
**Status on the audio side:** fixed defensively. The change below is cleanup, not a blocker.

## What Audio changed
- `audio/director/EventRouter.gd` is now the **single announcer owner** for event announcements.
  - Each event is keyed: `boss_spawn:<id>`, `boss_down:<id>`, `extraction`, `rest_stop_open`, `hunger_raid:<stop>`, `sector_won:<id>`, and so on. Each key is voiced at most once per window (20 s for boss/extraction/victory/match start, 12 s for rest stops, 6-10 s for others).
  - Foreign `EventBus.announcer_line` lines are mapped to the same keys via `EXTERNAL_EVENT_KEYS` (`ann_boss_engaged`, `ann_final_exam`, `announcer_07`, `announcer_13`, `ann_boss_defeated`, `ann_extract_1/2`, `ann_stop_captured_1/2`, …). They are dropped when the event was already voiced inside the window. Direct `AudioDirector.announce()` calls get the same treatment.
  - `boss_spawned` is a no-op while that boss is alive. A late `boss_spawned` or `boss_health_changed` for a boss that already died is ignored for 30 s.
- `VoiceManager`:
  - The announcer category has a 2.5 s minimum gap between lines.
  - Any announcer line whose text or event key is already queued, or played in the last 6 s, is dropped.
- Regression test: `tests/pve/audio/test_announcer_dedupe.gd`.

## Please remove the duplicate emits and announces you own
Match currently voices each event a second time, alongside the router:

| Site | What it does | Router already does |
|---|---|---|
| Match.gd:1028 | `announce_event(boss_engaged / final_boss)` → `ann_boss_engaged` / `ann_final_exam` | `boss_spawned` → `announcer_boss_spawn` + `boss_<id>_intro` bark |
| Match.gd:1048 (`_emit_all`) and Match.gd:1101 (`_emit_remote`) | re-emit `boss_spawned` (clients have also run EnemyBase.gd:319) | dedupes by boss id |
| Match.gd:1140 | `announce_event(boss_defeated)` → `ann_boss_defeated` | `boss_defeated` → `announcer_boss_down` + stinger |
| Match.gd:1170 | extraction → `ann_extract_1/2` | match_state `extract` → `announcer_extraction` |
| Match.gd:1605 | `rest_stop_captured` announce | rest_stop_state `open` (bark) |
| Match.gd:1745 / 1841 | `Match.announce` emits `announcer_line` | voiced (deduped) by the router |
| BossEncounter.gd:208-213 | `announcer_07` (+ `announcer_13` for the final boss), plus a direct `set_music_state("boss")` | boss_spawned → boss theme + boss music |
| BossEncounter.gd:291 | another `boss_spawned` emit | deduped |

**Ask:**
1. Emit `boss_spawned` once, from the host-authoritative path only. Drop the extra re-emits at Match.gd:1048/1101 and BossEncounter.gd:291, or keep exactly one of them.
2. Drop the event announces at Match.gd:1028/1140/1170/1605 and BossEncounter.gd:208-213. Keep only lines that have no router equivalent, such as flavour lines with a distinct id. Those remain voiced through `announcer_line`.
3. Stop calling `AudioDirector.set_music_state("boss")` from BossEncounter. The router does it after setting the boss theme (carillon).

Our dedupe makes this safe either way. With or without these removals, players hear exactly one line per event.
