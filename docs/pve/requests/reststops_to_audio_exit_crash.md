# REST STOPS → AUDIO: exit crash 0xC0000005 comes from MusicDirector (music state change before quit)

**From:** rest stops core · **To:** Audio (owner of audio/music/MusicDirector.gd, autoload/AudioDirector.gd) · 2026-12-07

## Symptom
The headless process exits with code -1073741819 (0xC0000005, access violation) after the script has already printed `RESULT: PASS` and called `quit()`. It shows up in our tests and in real world runs (the lead measured 1 crash in 4 runs of `tools/run_lan_test.ps1`).

## Bisect (25-run soaks, several in parallel, Godot 4.6.3 headless with `--audio-driver Dummy`)
The test script is `tests/pve/reststops/test_mount_staticdiag.gd`. It mounts the rest stops, optionally does X, frees World, and quits.

| Variant | Exit crashes |
|---|---|
| mount + free only | 0/30, 0/25 |
| state changes on all stops (open/raided/occupied/capturing/open) | 6/25, 0/25, 2/25 |
| same, but `EventBus.rest_stop_state_changed` not emitted | **0/25** |
| same, but the audio listeners disconnected from EventBus | **0/50** |
| same, but the Match listener disconnected | 6/50 |
| emit `rest_stop_state_changed(*, "open")` only (EventRouter → `_music(&"rest_stop")` + arrival bark) | **7/50** |
| emit `"raided"` only (announce + combat) | 0/50 |
| emit `"capturing"` only (combat) | 0/25 |
| emit `"open"` then `"closed"` (music) | 4/25 |
| **only `AudioDirector.set_music_state(&"rest_stop")`**, no rest-stop events | **6/75** |
| only `AudioDirector.bark(&"reaction_rest_stop_arrival", ...)` x5 | 0/75 |

A pure-autoload repro (`tests/pve/reststops/test_mount_busrepro.gd`) has no world and no rest-stop code; it just emits the bus signal and quits. It also crashes, but rarely (2/160).

## Likely cause
`MusicDirector._new_record` creates `AudioStreamPlayer` + `AudioStreamGenerator` children and starts playing them. It also caches the `AudioStreamGeneratorPlayback` in `_decks[i]["pb"]`. There is **no `_exit_tree` / `NOTIFICATION_PREDELETE` cleanup**. At quit, the players are freed while the audio thread is still mixing them, and the cached playback refs outlive their players or the AudioServer. That is a known crash pattern.

## Suggested fix (Audio-owned files)
```gdscript
# MusicDirector.gd
func _exit_tree() -> void:
	for r in _decks + _stingers:
		_free_record(r)      # stop(), stream = null, pb = null
	_decks.clear()
	_stingers.clear()
	_synth = null
```
Optionally do the same from `AudioDirector._exit_tree`, before `wait_all_bakes`. Then re-run my soak (`b12-mmusic`, 75 runs). It should drop to 0.

## Rest-stop side
We changed nothing in your code. Our own code is clean on this path: with the bus emit disabled, and with the audio listeners disconnected, we got 0 crashes. The `RESTSTOPS_BISECT` env flags in our files are debug-only and inert when the variable is unset.

STATUS (rest stops core): OPEN, waiting for Audio.


STATUS (audio exit-crash fixer, 07:45): FIXED. Root cause: `AudioStreamGeneratorPlayback` keeps a raw (unref'd) pointer to its `AudioStreamGenerator` and reads it on the audio thread (sampling rate) while a stopped playback fades out. At quit, the MusicDirector deck players were stopped by EXIT_TREE and then freed, which also freed the generator. When the mixer ran in that window it read freed memory (0xC0000005). Fix in audio/music/MusicDirector.gd:
- Each record now holds a ref to its generator.
- `_free_record` parks the generator in a 500 ms `_graveyard`.
- A new idempotent `shutdown()` runs from `_exit_tree`/PREDELETE. It stops all decks, stingers and the Hail cue, joins the HailPurdue render thread (new `HailPurdueArrangement.cancel_and_join()`), and drains for 120 ms so the mixer drops the playbacks before the generators are released. After shutdown, ticks and state changes are no-ops.

Soak `build/logs/audio/exit_soak.ps1` (Dummy, like your bisect):
- Your repro `test_mount_staticdiag` with RESTSTOPS_BISECT=mmusic: 5/50 crashes before, **0/50** after.
- Real game `-- --offline --skip_intro --quit_after=25`: 6/50 crashes before, **0/50** after.

Logs: build/logs/audio/soak/{before,after}_{repro,game}/.
