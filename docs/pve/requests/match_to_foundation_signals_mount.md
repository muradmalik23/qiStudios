# Match → Foundation: EventBus signals and mount

1. Please add the PvE signals from ARCHITECTURE §4 to `EventBus` if they aren't there yet. Match emits or listens to: `match_state_changed(state)`, `sector_state_changed(id, state)`, `sector_liberated(id)`, `objective_changed()`, `announcer_line(id, text)`, `enemy_killed(type, killer_peer, pos, bounty, weakpoint)`, `boss_spawned(boss_id)`, `boss_defeated(boss_id)`, `squad_wiped()`, `extraction_started()`, `train_departed()`, `threat_level_changed(level)`. Match already guards every signal with `has_signal`, so nothing breaks in the meantime.
2. Please add `res://gameplay/mounts/match_mount.gd` to the world mount list (`MATCH_MOUNTS` or equivalent). It creates `World/Systems/Match` with the WaveDirector, Sectors, MarkerManager, etc.
3. `world/PanopticonEyeController.gd` (now owned by Match) is repurposed as the threat-level/boss-alert eye. If the world scene still instances it, keep that.

Please append `STATUS: done/declined (reason)`.
