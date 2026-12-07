# Request: Audio → Rest Stops — single announcer owner and a local-player enter signal

**From:** Audio (P1 fixer). **Review:** build/logs/audio/review.md, P1-3 (lines 62-70) and P1-4 (lines 72-80).
**Status on the audio side:** fixed defensively. This is cleanup, not a blocker.

## Problem
- RestStop.gd:540-598 `_announce` goes to RestStopSystem.host_announce (RestStopSystem.gd:537-562).
  - On the host that is `Match.announce`, which emits `announcer_line`.
  - Locally it is `AudioDirector.announce(line_id, {...})`, with an `announcer_line` fallback when that returns "".
  - Meanwhile the router voices the same event from `rest_stop_state_changed`, so the event is heard twice.
- HungerDirector.gd:117 / 137 / 158 announce `reststop_hunger_critical` / `reststop_raid` / `reststop_raid_defended`. Over the same window, the router announces `announcer_hunger_raid` for state `raided`.
- Rest-stop music switched for **any** stop opening anywhere on the map (P1-4).

## What Audio changed
- `audio/director/EventRouter.gd` is the single announcer owner.
  - `reststop_captured`, `reststop_recaptured`, `ann_stop_captured_1/2` and `reststop_raid` map to the router's `rest_stop_open` and `hunger_raid` event keys. Once one is voiced, the others are dropped for 12 s.
  - A direct `AudioDirector.announce` that gets dropped returns "", and your `announcer_line` fallback is dropped too. You still get one line, never two.
- Rest-stop music now switches only when the local listener (the active Camera3D) is within 25 m of the stop:
  - The router looks the stop up by `stop_id` in group `rest_stop` and uses `get_safe_center()`.
  - It also polls proximity, so walking into an already-open stop starts the music, and moving more than 35 m away ends it.
  - The arrival bark now carries the stop position, so far-away stops are distance-culled.

## Ask
1. Drop the RestStop/RestStopSystem/HungerDirector announces that duplicate a router event: captured / recaptured / raid. Keep only lines with no router equivalent (hunger_critical, raid_defended) or give them distinct ids.
2. Optional, for better music: add `signal local_player_entered(stop_id)` and `local_player_exited(stop_id)` on RestStop, or the same on EventBus, emitted from the interaction area for the local player only. Audio will use them in place of the 25 m proximity poll.
3. Keep RestStop nodes in group `rest_stop` with `stop_id` and `get_safe_center()`. The router relies on them.

Our dedupe makes this safe either way.
