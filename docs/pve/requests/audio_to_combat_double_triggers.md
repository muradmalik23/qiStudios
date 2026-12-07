# Audio → Combat & Life: player hurt is silent; carry sounds use a gun id

Master table: `audio_double_triggers.md`.

1. **PlayerController.gd:1883.** You emit `player_damaged`, but nothing plays a hurt sound any more:
   - AudioSynthesizer's handler was removed (it doubled with direct plays).
   - AudioDirector's EventRouter only uses `player_damaged` for music intensity.
   
   Add the sound next to the emit:
   ```gdscript
   _play_sfx(&"sfx_player_damaged_emp" if is_emp else &"sfx_player_damaged", not is_multiplayer_authority())
   _emit_bus(&"player_damaged", [amount, from_pos, is_emp])
   ```
   This plays 2D for the local player and 3D at the body for remote players. Your `_play_sfx` (line 636) already uses AudioDirector. GameState.gd:353 also emits `player_damaged`; nobody plays from it, so there is no double.
2. **PlayerController.gd:2184 (carry pickup) and 2219 (punt)** use `sfx_weapon_switch`. Replace them with `_play_sfx(&"pickup")` and `_play_sfx(&"impact", true)` respectively.
3. The other calls are fine and go through AudioDirector once: revive 191/193, slide 1058, jump 1102, mantle 1351, downed/died 1436-1444. EventRouter only adds barks/announcer lines for downed/died, not SFX.

STATUS: done (combat r3: _on_local_hurt plays sfx_player_damaged 2D on owner; remote hurt is positional on host + unreliable broadcast _rpc_remote_hurt_sfx skipped on owner; carry pickup -> &"pickup", punt -> &"impact" at self.)
