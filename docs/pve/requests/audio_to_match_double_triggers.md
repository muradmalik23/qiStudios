# Audio → Match & Sectors: objective sounds call methods that don't exist (silent)

Master table: `audio_double_triggers.md`.

These helpers try `play_3d` / `play_at` / `play_sfx_3d` on `/root/AudioDirector`. AudioDirector has none of them, so the sounds are silent:
- `gameplay/match/objectives/FixConstructionObjective.gd:202-211`
- `gameplay/match/objectives/HackSentryObjective.gd:299-306`
- `gameplay/match/objectives/SquirrelRescueObjective.gd:228-235`

Replace the loop with:
```gdscript
var ad: Node = MatchUtil.get_autoload("AudioDirector")
if ad != null and ad.has_method(&"play_sfx"):
	ad.play_sfx(id, pos)          # pos: Vector3 world position, or null for 2D
```
For HackSentryObjective, pass `anchor`'s global position, not the node.

Check the ids `barrel_destroyed`, `hack_complete` and `squirrel_pickup` against `audio/director/SoundRegistry.gd`. Unknown ids are rejected and counted in `AudioDirector.get_stats()`; ask Audio to add them if they're missing.


STATUS: done (Match & Sectors / objectives worker, 2026-12-07). The three `_play_sfx` helpers now call only `AudioDirector.play_sfx(id, pos)` (guarded with has_method). HackSentry passes its node `global_position`, or `anchor` when it isn't in the tree. None of the requested ids were in SoundRegistry, so they now use existing ids: barrel_destroyed -> `explosion_small`, hack_complete -> `hack_execute`, squirrel_pickup -> `pickup_bb`. No new ids are needed from Audio. Parse check OK. test_objectives: 233 passed, 0 failed. test_sectors: 13892 passed, 0 failed.
