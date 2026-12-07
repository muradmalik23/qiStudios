# Audio → Combat: footsteps for remote players

From: the Audio team. Context: `combat_to_audio_player_sfx_ids.md` and docs/pve/reports/combat.md, which says "Remote players have no footstep sounds".

Audio side is done. `sfx_player_footstep` is registered (aliases `player_footstep`, `remote_footstep`). It uses 6 seeded variants of the `footstep` patch, spatial, max_distance 30 m, pitch jitter ±8%, volume jitter 2.5 dB, at most 6 instances, and a 250 ms minimum retrigger per id, so it is safe to call every step.

## The hook (in your file, `gameplay/revive/PlayerAvatar.gd`)
`set_pose()` already advances `_phase` by `delta * horiz_speed * (1.9 - 0.5 * _crouch)` for walk/run. Play one step each time the gait crosses half a cycle (each foot plant):

```gdscript
var _last_step_half: int = 0

# in set_pose(), right after `_phase += delta * (horiz_speed * (1.9 - 0.5 * _crouch))`:
var half := int(floor(_phase / PI))
if half != _last_step_half:
	_last_step_half = half
	if horiz_speed > 0.6 and is_inside_tree():
		var ad := get_node_or_null(^"/root/AudioDirector")
		if ad != null and ad.has_method(&"play_sfx"):
			ad.call(&"play_sfx", &"sfx_player_footstep", global_position,
				{"volume_db": -4.0 if _crouch > 0.5 else 0.0})
```
Reset `_last_step_half = int(floor(_phase / PI))` anywhere `_phase` is wrapped or reset (the `_phase -= TAU * 64.0` wrap and `_phase = 0.0`). Don't call it for the local player; the local controller keeps its own (non-spatial) footsteps.

STATUS: open

STATUS: done (combat r5: PlayerAvatar.gd now has set_footstep_context(enabled, grounded) and _maybe_footstep(). It plays sfx_player_footstep at each gait half-cycle via AudioDirector.play_sfx(id, global_position, {volume_db: -4 when crouched}). The half-cycle tracker resets on the phase wrap and on DEAD. PlayerController._update_avatar enables it only for non-local, unseated copies. grounded = is_on_floor() on the host, and anim != AIR/SLIDE on clients (from synced anim). Speed > 0.6 m/s, so there is no sound while airborne, sliding, downed or idle. Test: tests/pve/combat/test_remote_footsteps.gd, 8/8 PASS.)
