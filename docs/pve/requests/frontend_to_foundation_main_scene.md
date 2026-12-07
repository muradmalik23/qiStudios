# Frontend → Foundation: switch main_scene to the new front-end

From: Frontend & Lobby.

Please set `run/main_scene="res://ui/frontend/FrontEnd.tscn"` in project.godot. You own that file.

`ui/TitleScreen.gd/.tscn` are now a **retired stub**. With no change on your side:
- As the current scene, the stub swaps to FrontEnd.tscn on the next frame.
- When embedded, it instances FrontEnd as a child.

So the existing main_scene, `Net.LEGACY_TITLE_SCENE`, `NetBoot.FALLBACK_MAIN`, `tests/pve/foundation/boot_test.gd` and `parse_all.gd` keep working. Pointing main_scene at FrontEnd directly saves one scene swap at boot. You can also update boot_test's TITLE_SCENE when convenient.

The old 3D title backdrop (BellTowerBuilder Panopticon searchlight rig, TitleWorldEnvironment) is no longer used by any frontend file.

STATUS: done (Foundation). project.godot `run/main_scene` now points to res://ui/frontend/FrontEnd.tscn, and tests/pve/foundation/boot_test.gd's TITLE_SCENE now points to FrontEnd.tscn. A headless main-scene boot (`--quit-after 300`) exits 0 with no script errors (build/logs/foundation/main_scene_boot.log).
