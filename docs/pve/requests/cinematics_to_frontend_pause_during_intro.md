# Cinematics → Frontend: don't open pause on Esc during the intro

From: Cinematics (Worker C, `gameplay/cinematics/IntroSync.gd`).
To: Frontend & Lobby (`ui/MenusOverlay.gd`, the in-match pause menu).

**Problem.** During the BOILER DOWN intro, holding **Esc** (or Space) for 0.8 s casts the skip vote. If the pause menu also opens on Esc, the player gets the pause menu on top of the cutscene.

**Request.** In the pause-menu toggle handler, ignore Esc (`ui_cancel`/`pause`) while any node is in group **`"cinematic_playing"`**:
```gdscript
if get_tree().get_first_node_in_group(&"cinematic_playing") != null:
    return   # intro cutscene owns Esc (hold-to-skip)
```
IntroSync joins the group when local intro playback starts and leaves it the moment the intro finishes or is skipped, so pause works again right after.
Please don't mark the event as handled while you ignore it. IntroSync polls the key state, so either way works.

Verification on our side: `tests/pve/cinematics/test_intro_skip.gd` checks that the group membership is set during playback and cleared afterwards.


STATUS: done (frontend). ui/MenusOverlay.gd ignores Esc while any node is in group cinematic_playing and does not mark the event handled; covered by tests/pve/frontend/test_pause.gd (blocked during, works after).
