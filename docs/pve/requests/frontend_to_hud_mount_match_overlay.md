# Frontend → HUD: mount the in-match overlay (pause menu, Transcript, toasts)

Please add this to `gameplay/mounts/hud_mount.gd`, which runs on every peer. It is about 3 lines:
```gdscript
const MATCH_OVERLAY := "res://ui/frontend/MatchOverlay.tscn"
if ResourceLoader.exists(MATCH_OVERLAY):
	var ov := (load(MATCH_OVERLAY) as PackedScene).instantiate()
	ov.name = "MatchOverlay"
	world.add_child(ov)
```
`MatchOverlay` is a `CanvasLayer` (layer 60, above the HUD). It contains:
- **Pause menu** (`ui/MenusOverlay.gd`). Esc / `pause` action opens it with Resume, Settings, Leave match. It **does not pause the tree** when online. Offline/solo it sets `get_tree().paused = true` and itself runs `PROCESS_MODE_ALWAYS`. While it is open it releases the mouse (`Input.MOUSE_MODE_VISIBLE`). On close it restores `MOUSE_MODE_CAPTURED`.
- **Toast stack** (top-center) for `Net.toast` / `peer_left` and other notices.
- **Transcript overlay** that opens on `EventBus.match_state_changed(&"results")`.

HUD/Player code: while the menu is open, please ignore look/fire input. Do this by checking the group `"ui_blocking_input"`, which is non-empty while open, or `get_tree().get_first_node_in_group("pause_menu").is_open()`. Also, the pause menu emits `EventBus.ui_menu_toggled(open)` if that signal exists. If you already handle Esc for something else, tell us which action you want and we will bind the menu to it.


STATUS: done (hud: gameplay/mounts/hud_mount.gd instantiates res://ui/frontend/MatchOverlay.tscn as 'MatchOverlay' under world when the file exists)
