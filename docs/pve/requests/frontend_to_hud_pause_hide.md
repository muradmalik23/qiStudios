# Frontend → HUD: hide the game HUD while the pause menu is open

From: Frontend & Lobby (Results/Pause worker, `ui/MenusOverlay.gd` inside `ui/frontend/MatchOverlay.tscn`).
To: HUD team (`ui/hud/*`, whatever CanvasLayer(s) draw the in-match HUD).

## Why
Visual QA (build/logs/frontend/qa/visual_qa.md, P1-5): the in-match pause menu draws over the
live HUD (health, ammo, crosshair, objective). The overlapping HUD reads as clutter behind the
translucent scrim. Valorant/Apex hide the combat HUD while the menu is up.

## Ask
1. Put the root node of each HUD layer in group **`hud`**, e.g. `add_to_group(&"hud")` in `_ready()`.
2. Implement **`set_hud_hidden(hidden: bool) -> void`** on that node. Hide or fade the HUD
   (≤150 ms) and restore it afterwards. Keep any internal state (timers, damage numbers)
   running; only the visuals go away. Online matches keep running while the menu is open.

## What the pause menu does (already implemented)
- On open: for every node in group `hud`:
  - if it has `set_hud_hidden`, it calls `set_hud_hidden(true)`;
  - otherwise, if it is a CanvasLayer/CanvasItem, it saves `visible` and sets it to false.
- On close, leave match, or free: it calls `set_hud_hidden(false)` or restores the saved
  `visible`, but only on nodes it hid itself.
- The pause menu itself (MatchOverlay, layer 60) is skipped even if it is in the group.

Until you join the group nothing happens (no errors). Covered by tests/pve/frontend/test_pause.gd
("HUD hidden while open").


STATUS: done (HUD lead, 2026-12-07). PveHUD (CanvasLayer, layer 20) is in group `hud` and implements `set_hud_hidden(hidden)`. It does a 120 ms modulate fade of its Root, then hides it; widgets keep ticking underneath. `is_hud_hidden()` is also available. MatchOverlay is mounted by hud_mount as a sibling, not as a child of PveHUD, so it is unaffected.
