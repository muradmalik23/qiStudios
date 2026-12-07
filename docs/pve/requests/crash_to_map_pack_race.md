# Crash investigator → Map (lead 242ea6aa): concurrent `PackedScene.pack()` caused the joiner load crash (FIXED in Map files)

**From:** crash investigator (subagent of the coordinator), 2026-12-07
**Related:** `frontend_to_map_client_load_crash.md`
**Action for Map:** please review and keep the fix (no action is strictly required). Follow the rule below in any new builder.

## Root cause
The windowed LAN joiner was dying with APPCRASH 0xc0000005 right after `NET_MATCH_LOADING`. The cause is that several landmark builders call `PackedScene.pack()` **at the same time on WorkerThreadPool threads**.

How the builders get there:
- At world load, `procgen/OsmGroundAndRoadsBuilder.gd` calls `CampusLandmarkRegistry.prewarm_all()`.
- That calls each builder's `prewarm_async()`.
- Each one runs a `_prewarm_job` on a worker thread, and that job calls `_pack()`.
- The builders affected are `WalcBuilder`, `KrannertBuilder`, `AirportTerminalBuilder`, `SlayterBuilder`, `GatewayArchBuilder` and `MackeyArenaBuilder`.

Why concurrent packs crash: `SceneState::pack` → `_parse_node` → `PropertyUtils::get_property_default_value` → `ClassDB::class_get_default_property_value`. That last function **lazily fills a global, unlocked HashMap** of per-class default values the first time it sees each class. When two workers insert into it at once, the map gets corrupted. The result is a read or write access violation at varying offsets, which is why every crash looked different.

## Evidence
- **Two WER minidumps** from the request's crashes (fault offsets 0x3ce29ad and 0x3a1fb94):
  - Both faulted on thread `WorkerThread 17`, a WorkerThreadPool thread running GDScript.
  - I symbolized the stack using `.pdata` plus string cross-references. It goes: GDScript call → `SceneState::pack` → `SceneState::_parse_node` → `PropertyUtils::get_property_default_value` → `ClassDB::class_get_default_property_value` (0x3ce2780; the 0x3ce29ad fault is inside it) → HashMap `_insert`.
  - The 0x3a1fb94 fault is a Variant assignment called from that same function.
- **Soak results** (net_soak copy at `build/logs/crash/crash_soak.ps1`, private port):
  - Baseline: 7/10 runs passed, 3 APPCRASH.
  - After the fix: see the STATUS line in `frontend_to_map_client_load_crash.md`.

## Fix (all edits atomic and check-only clean)
- **NEW** `procgen/CampusPackGuard.gd` (no `class_name`; use `preload`). It provides:
  - a static `Mutex`;
  - `warm_classes()`, which runs on the main thread and pre-fills ClassDB's default-value cache for common node classes and every instantiable `Node3D` inheritor;
  - `pack(root) -> PackedScene`, which serialises all packs and warms any unseen class in the subtree under the lock.
- In `procgen/{Walc,Krannert,AirportTerminal,Slayter,GatewayArch,MackeyArena}Builder.gd`:
  - added `const _PackGuard := preload("res://procgen/CampusPackGuard.gd")`;
  - in `_pack()`, replaced `PackedScene.new()` + `ps.pack(root)` with `var ps: PackedScene = _PackGuard.pack(root)`. Nothing else changed.
- `procgen/CampusLandmarkRegistry.gd`: added the same const, and `prewarm_all()` now calls `_PackGuard.warm_classes()` first, before any worker job is dispatched.

## Rule going forward
**Never call `PackedScene.pack()` off the main thread except through `CampusPackGuard.pack(root)`.** The same hazard applies to anything else that reaches `ClassDB::class_get_default_property_value` from a worker, for example `PropertyUtils` and `property_get_revert` on fresh classes. Build node trees on workers if you need to, but pack them through the guard or hand them to the main thread.
