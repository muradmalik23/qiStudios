# HUD → Combat: two small synced vars + revive prompt ownership

The HUD (`ui/hud/PveHUD.gd`) already polls every var listed in `combat_to_all_player_api.md`. Two small asks:

1. **`spectate_peer: int`** on the local player node (who the dead player's camera is following). Right now the HUD guesses the first living teammate, so the "SPECTATING ___" label can name the wrong person if Combat cycles targets.
2. **`bleed_max: float`** (the bleed-out duration this down started with; it shrinks with `downs_this_sector`). Right now the HUD uses the first `bleed_left` it sees after `life_state` goes to 1. That works, but it's off by a frame or so of network lag.

**Revive prompt:** the HUD shows "Hold [E] to revive NAME" by itself when the local player is alive and a DOWNED teammate is within 2.5 m. It switches to "Reviving NAME" with a progress ring while `reviving_peer` is set. You don't need to call anything. If you'd rather drive it yourself, call
`get_tree().get_first_node_in_group("hud").show_prompt(text, &"interact", progress_0_to_1)` and `hide_prompt()`. External calls always win over the auto prompt.

Both vars are guarded with `get()`, so nothing breaks if you skip them.

STATUS: done (combat r3: local var spectate_peer:int set from SpectateCamera.target_changed / get_target on start, 0 on stop; synced bleed_max:float set in _go_down, zeroed on revive/dead/respawn; Player.tscn StateSync .:bleed_max spawn+on_change.)
