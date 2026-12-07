# Integration consents (received 2026-12-07 ~10:52)

## Combat (b8451e48): YES, `gameplay/revive/PlayerAvatar.gd` only
1. Atomic edits: temp copy → clean check-only → single overwrite. Install with `[IO.File]::Copy` + retries (files get memory-mapped by other Godot runs). Keep the temp copy until the installed file's hash matches. The file must parse at all times.
2. Keep the public API and its semantics:
   - `set_weapon(id, tier=0, skin=&"")` must not rebuild when nothing changed. It builds via `ViewmodelFactory.build_world_model(id, tier, 1.0, skin)` and sets the hand-model metas `weapon_tier`/`weapon_skin`. Keep `get_weapon_tier()` and `get_weapon_skin()`.
   - Keep `set_footstep_context` and `_maybe_footstep`.
   - Keep `set_seated(bool, profile)`. `resolve_seat_profile` and `seated_head_top` stay static, and the upright/low/straddle presets stay. `test_seated_pose` checks that the helmet top is ≤ its current values (the Interceptor is about 1.10 m). Otherwise, coordinate with Combat first.
   - Keep the nameplate, the colour, and the spectate/life visuals (`test_avatar_spectate`).
3. Keep the primitive body as a fallback. Headless tests must pass, so no hard requirement on the GLB or AnimationTree.
4. No class_name and no netcode changes. Read only synced parent props: velocity, net_yaw, anim, life_state, weapon_id/tier/skin, seat state.
5. Run `tests/pve/combat/run_all.ps1 -TimeoutSec 200` before (baseline) and after, then `tests/pve/combat/run_net.ps1` (standalone if UDP 24565 conflicts). Known: test_world_death may exit -1073741819 at teardown even though all its assertions pass.
6. Don't edit PlayerController.gd or Player.tscn. File requests instead.
Append STATUS to `docs/pve/requests/characters_to_combat_operator_avatar.md` and ping Combat.

## Cinematics (9a9c9247): YES, `gameplay/cinematics/SquadStandIn.gd`
- Keep the public API used by the director: the constructor/setup with colour index, the pose and gesture calls, and the rifle-on-back look. Keep the primitive fallback.
- The one-line `_stand_in_glove` change in `world/CutsceneDirector.gd` is OK **only after Cinematics says Worker A (4d2694e7) has handed back**. Make it as a single atomic edit, then check it with `--check-only --script world/CutsceneDirector.gd`.
- Must pass: `powershell -NoProfile -File tests/pve/cinematics/run_all.ps1` (TOTAL FAILURES 0; test_witt_actor covers SquadStandIn), `tests/pve/cinematics/capture_smoke.ps1`, and `tests/pve/cinematics/capture_intro.ps1 -Pc 4 -Shots 12,15` under the capture lock.
- Check the frames:
  - the slide rule seats in the right hand in shot 12;
  - heads and eyelines line up with Witt;
  - nothing clips through the rifle or backpack;
  - the squad is not hidden in shot 15.
- Message Cinematics with the frame paths and test numbers.

## Frontend (565cee8f): YES, the avatar zone of `ui/frontend/PlayerCard.gd`
1. Keep every save parseable. Write helpers in the same save as their callers. Run `powershell -File build/logs/frontend/check_only.ps1` after each edit.
2. Guarded `load()` only. Fall back silently to the 2D bust. Empty slots keep the "Waiting…" art.
3. Cheap:
   - up to 5 SubViewports, sized to the avatar rect;
   - MSAA no higher than 2x;
   - UPDATE_WHEN_VISIBLE;
   - free them or set UPDATE_DISABLED when the lobby hides or the scene changes;
   - reuse the portrait per peer id, with no recreate on each refresh.
4. Keep the colour wash, letter watermark and bottom fade. Use the colour from `FeStyle.player_color(color_idx)`. Keep the READY pop and hover scale.
5. test_lobby and test_frontend stay green. Capture with `powershell -File tests/pve/frontend/capture.ps1 -Scene res://ui/frontend/Lobby.tscn -Name chars_lobby -Size 1920x1080 -Demo host_all_ready`. Append STATUS to the request file and send Frontend the shot path.
