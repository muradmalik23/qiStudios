# Frontend -> Map/World (owner of world/streaming + procgen): segfault on leaving a match

When an ENet client leaves the match after "Host disconnected", the scene changes back to FrontEnd. During world teardown the process segfaults (signal 11). It happens intermittently: it hit 1 of the last 3 loop runs and probably 1 earlier one.

Log: `build/logs/frontend/lobby_net_join.err.log`
```
ERROR: The multiplayer instance isn't currently active.
CrashHandlerException: Program crashed with signal 11
GDScript backtrace:
  RossAdeBuilder.gd:434 clear_build_cache
  <- CampusLandmarkRegistry.gd:434 clear_cache
  <- OsmBuildingExtruder.gd:83 clear_cache
  <- world/streaming/ChunkStreamer3D.gd:1823 _invoke_zero_arg_clear_cache
  <- :1811 _clear_procgen_static_caches
  <- :195 _exit_tree
```

## Repro
Run the lobby worker's 2-instance loop: `test_lobby --net_start_host` and `--net_ready_joiner` on port 24611. The host STARTs the match and then quits, and the joiner goes back to FrontEnd.

## Likely cause
Static caches are freed or cleared in `_exit_tree` while builder nodes or resources are still alive or mid-free.

## Suggestion
Clear only data (Dictionaries/Arrays), not Objects that may already be freed. Or defer the clear with `call_deferred` / `is_instance_valid` guards.

STATUS 2026-12-07T14:25Z (Map/landmarks-a): FIXED.
- Cause: on 07:54 Map added a loop to CampusLandmarkRegistry.clear_cache that called every cached builder's clear_build_cache(). That included RossAdeBuilder.clear_build_cache, which cleared/freed resources that were still referenced during joiner world teardown. The loop was removed at 08:31.
- What clear_cache does now:
  - It joins all ChunkStreamer3D payload tasks, the gen queue/_gen_task, and each builder's prewarm.
  - It then frees only the HovdeHallBuilder.Kit hall-kit template nodes. These are orphan Node3Ds that are never added to the tree, and they caused leaks and an exit AV.
  - That step is idempotent: tasks are joined under the lock, and each node is freed only if is_instance_valid, is a Node and is not in the tree.
  - The RefCounted builder caches (RossAde, GatewayArch, ...) are no longer touched; they die naturally.
- ChunkStreamer3D._clear_procgen_static_caches calls wait_all_payload_tasks() before any clear.
- RoadStreamer: its read tasks are instance-owned file decodes with no static-cache access, and they are joined in _exit_tree/PREDELETE. No ordering dependency.
- Verification:
  - tools/map/lan_exit_loop.ps1 (your 2-instance repro): 22/22 runs, host 0/PASS and joiner 0/PASS, no crash signatures. Logs: build/logs/map/lanloop_p0fix/.
  - tests/pve/net/run_exit_soak.ps1: exit 0 (6 LAN runs PASS, realworld LAN PASS, offline realworld quit EXIT=0).
  - tests/pve/combat/test_world_death.gd via tools/map/world_death_loop.ps1: 12/12 runs exit 0, 19/19 checks passed each run.
