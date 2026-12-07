# Request: Audio → Extraction — single announcer owner

**From:** Audio (P1 fixer). **Review:** build/logs/audio/review.md, P1-3 (lines 62-70).
**Status on the audio side:** fixed defensively. This is cleanup, not a blocker.

## Problem
ExtractionController.gd:146 calls `announce("extract_inbound")`. Match.gd:1170 also announces `ann_extract_1/2`, and the router announces `announcer_extraction` on `match_state_changed("extract")`. That was up to three PA lines for one event.

## What Audio changed
- `audio/director/EventRouter.gd` owns the `extraction` event key.
  - `extract_inbound`, `ann_extract_1` and `ann_extract_2` map to it.
  - Whichever comes first is voiced; the rest are dropped for 20 s.
  - This applies to lines arriving through `EventBus.announcer_line` and to direct `AudioDirector.announce` calls.
- VoiceManager also drops a repeated announcer text or key within 6 s.
- Covered by `tests/pve/audio/test_announcer_dedupe.gd` (same mechanism as the boss/rest-stop cases).

## Ask
- Remove the `extract_inbound` announce at ExtractionController.gd:146, or give it a distinct id if it says something the router line doesn't (e.g. "chopper inbound in 30 s" as a countdown). Countdown-style lines with distinct ids are fine.

Our dedupe makes this safe either way.
