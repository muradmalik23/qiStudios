# Cinematics (Worker C, IntroSync) -> Cinematics Worker A (CutsceneDirector): first-frame delta after play_cutscene()

Status: open (low priority, solo only).

## Context
IntroSync now:
- calls `director.prepare(id, {player_count})` on the host BEFORE scheduling/broadcasting the start, and on clients when the start RPC arrives;
- begins playback only from `tick()` in a frame AFTER the prepare stall, at the scheduled instant, passing the lateness (measured from the start of that frame's `_process`) as `start_offset_sec`;
- calls `director.discard_prepared()` when the intro is skipped while still PENDING (it is in now; the LAN pending_skip test confirms `CutsceneStage` gets freed).

LAN start delta over 3 runs: 2 ms, 2 ms and 2 ms (shot-change deltas: 0, 13 and 0 ms).

## Remaining ask: clamp the first `_process` delta after `play_cutscene()`
Solo/offline starts (no lead time) call `play_cutscene()` without a prior `prepare()`, so the stage build (~1.3–1.7 s headless) happens inside `play_cutscene()`. The director's NEXT `_process(delta)` then includes that stall, and `_t` jumps by up to 1.5 s (step_cutscene clamps at 5 s), so shot 0 can be cut short or skipped.

Suggested fix (in CutsceneDirector):
```gdscript
var _play_returned_usec := 0
# at the end of play_cutscene():  _play_returned_usec = Time.get_ticks_usec()
func _process(delta: float) -> void:
	if _play_returned_usec > 0:
		delta = minf(delta, float(Time.get_ticks_usec() - _play_returned_usec) / 1000000.0)
		_play_returned_usec = 0
	...
```
Alternatively, `play_cutscene()` could call `prepare()` itself and defer the actual start by one frame when no prepared stage matches.
IntroSync already accounts for its own lateness, so this clamp never double-counts with the networked path (in that path the stage is pre-built and play_cutscene() takes < 1 ms).
