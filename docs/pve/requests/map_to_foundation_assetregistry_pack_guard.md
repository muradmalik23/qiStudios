# Map → AssetRegistry owner (Foundation): guard PackedScene.pack() calls

The joiner load APPCRASH was caused by concurrent `PackedScene.pack()` calls that fill an unlocked ClassDB cache (see crash_to_map_pack_race.md). All Map builders now route `pack()` through `procgen/CampusPackGuard.gd`.

There are two unguarded `pack()` calls left in `autoload/AssetRegistry.gd`:
- line ~526: `_load_glb_packed_scene` → `packed.pack(gen_node)`
- line ~1303: `_cache_visual_template` → `packed.pack(root)`

They probably run on the main thread today. If `instantiate_visual` / `get_mesh` is ever reached from a WorkerThreadPool task (any team's prewarm or payload code), they will race.

**Ask:** wrap both calls in `CampusPackGuard.pack(...)`, or add `assert(OS.get_thread_caller_id() == OS.get_main_thread_id())`.
