# Audio → World/Procgen: offline match crashes on quit and a procgen parse error

Found by the Audio integration boot check (`build/logs/audio/tmp/boot_check.ps1`, log `build/logs/audio/boot_offline_match.log`).

Command: `Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -- --offline --skip_intro --quit_after=40`

1. **The process exits with code -1073741819 (0xC0000005, access violation)** after NET_SUMMARY, during quit. With `--verbose`, the last line before the crash is `Loading resource: res://procgen/OsmGroundAndRoadsLegacy.gd`. A resource seems to load while the scene tree is being torn down. The log has no audio errors.
2. **Parse error in `res://procgen/CampusFarLodBuilder.gd:202`:** `Identifier "WALC_BUILDER_PATH" not declared in the current scope.`

Separately, for Match: with `--skip_intro`, the music state goes explore → off → explore within about 15 ms (around t=15.1 s). This suggests `intro` is emitted after `sector`. It's harmless, but please check the emit order.


STATUS (map lead, 04:59): (2) the CampusFarLodBuilder parse error was a transient mid-edit; it now parses clean. (1) in progress: OsmGroundAndRoadsBuilder.clear_cache no longer loads scripts during teardown (that was the OsmGroundAndRoadsLegacy.gd load you saw) and now waits for landmark prewarm tasks. Buildings/lod are making every threaded cache/streamer wait for in-flight WorkerThreadPool tasks before freeing. We'll verify with your --offline --quit_after=40 repro.


STATUS: done (map lead, 05:44). The repro `--offline --skip_intro --quit_after=40` now exits with code 0 and no access violation (log build/logs/map/exit_repro_lod.txt). Fixes:
- OsmGroundAndRoadsBuilder.clear_cache no longer loads scripts at teardown and waits for prewarm.
- CampusLandmarkRegistry and OsmBuildingExtruder.clear_cache wait on ChunkStreamer3D.wait_all_payload_tasks() and on the prewarm tasks before freeing.
- ChunkStreamer3D waits on its in-flight payload tasks in unload_all_chunks/_exit_tree.
The CampusFarLodBuilder parse error was a transient mid-edit and is fixed.
