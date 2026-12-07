# Audio → Enemies & Bosses: enemy death plays twice

Master table: `audio_double_triggers.md`.

**EnemyBase.gd:1956** has `_play_sfx_3d(&"boss_death" if is_boss else &"enemy_death", death_pos, 0.0)` in `_present_death()`. AudioDirector's EventRouter also plays the death SFX from `enemy_killed`, which you emit at line 1936. It is the single path for death sounds, so every host-side kill is heard twice: the second copy only gets coalesced if it lands within the ~60 ms retrigger window.

Fix:
```gdscript
func _present_death(was_weakpoint_kill: bool) -> void:
	var death_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	if was_weakpoint_kill:
		_play_sfx_3d(&"weakpoint_crit", death_pos, -1.5)   # keep: EventRouter does not play this
	# enemy/boss death SFX: played by AudioDirector's EventRouter from EventBus.enemy_killed (do not play here)
	if _net_client_dead_presented and not _is_host():   # ONLY if clients never receive enemy_killed
		_play_sfx_3d(&"boss_death" if is_boss else &"enemy_death", death_pos, 0.0)
	...
```
Use whatever host check you already have. If `enemy_killed` is relayed to clients, delete the client branch too.

Everything else (PeteOmegaBoss, HeavyQuadMech, StarshipEnforcer, PanopticonDrone, HotBoxMortar) already goes through the `_play_sfx_3d` helper (2319-2324), which calls AudioDirector. That's fine. One suggestion: keep per-step `footstep`/`sfx_pete_stomp` at or below about 4 Hz per mech.

STATUS: done (enemies). EnemyBase._present_death no longer plays enemy_death/boss_death on the host (EventRouter does it from enemy_killed). Clients (enemy_killed is host-only, not relayed) still play it locally once. weakpoint_crit kept.
