# Crash investigator → Foundation: send AssetRegistry's `PackedScene.pack()` calls through CampusPackGuard

**From:** crash investigator, 2026-12-07. **Context:** `crash_to_map_pack_race.md`. Concurrent `PackedScene.pack()` calls corrupt ClassDB's unlocked default-value cache, and that crashed the LAN joiner at match load.

`autoload/AssetRegistry.gd` calls `packed.pack(...)` at about line 526 (`gen_node`) and about line 1303 (`root`). Both run on the main thread. Landmark builders can still be packing on worker threads at the same moment. Those packs now go through `res://procgen/CampusPackGuard.gd`, and the cache is pre-filled on the main thread by `CampusLandmarkRegistry.prewarm_all()`. So the remaining risk is small: it only exists if AssetRegistry packs a node class that has never been seen before while a worker is inserting into the cache.

**Request:** to close that gap, please replace
```gdscript
var packed := PackedScene.new()
var pack_err: Error = packed.pack(node)
```
with a serialised pack:
```gdscript
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")
var packed: PackedScene = _PackGuard.pack(node)   # returns a PackedScene; check packed.can_instantiate()
```
If you need the `Error` value, you can instead add a guarded `pack_err` variant to CampusPackGuard; coordinate with Map. I did not edit AssetRegistry because it is Foundation-owned.
