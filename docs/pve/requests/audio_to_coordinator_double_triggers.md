# Audio → Coordinator: unlisted interactables with double triggers

Master table: `audio_double_triggers.md`.

ARCHITECTURE §9 assigns no owner to these files. Please assign one, or allow Audio to make the minimal edit.

1. **entities/interactables/HackableTerminal.gd**
   - Problem: every successful hack plays `_play_sfx(&"hack_execute")` at lines 440/459/484/534/560/607/628/708/724/742/763 and then emits `EventBus.hack_executed(self, hack_id)` (1384-1388). AudioSynthesizer's `hack_executed` handler is the single hack sound path, so it plays a second time at the terminal: a **double**.
   - Fix: delete the direct `hack_execute` plays. Keep the `hack_error` / `sfx_ui_click` / blast plays, and retarget the helper (2136-2150) to `/root/AudioDirector`:
     ```gdscript
     var ad := get_node_or_null(^"/root/AudioDirector")
     if ad: ad.play_sfx(patch_id, _safe_world_pos())
     ```
2. **entities/interactables/DestructibleProp.gd:504 + 512**
   - Problem: plays `emp_blast` and then emits `hack_executed(self, hack_id)`: a **double**.
   - Fix: play line 504 only when `should_emit_bus` is false. Retarget the helper (1425-1439) the same way.
3. **entities/interactables/CircuitWorkbench.gd:105 + 112**
   - Problem: plays a chime and then emits `aurelius_broadcast("FARADAY WORKBENCH", ...)`, which adds a radio cue (non-PA speaker). It's two different sounds, which is acceptable.
   - Fix: delete 105 if you want just one. Retarget the helper (464-469) to AudioDirector.
