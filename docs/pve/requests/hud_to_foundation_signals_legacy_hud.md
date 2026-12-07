# HUD → Foundation: EventBus signals, world mount, legacy HUD retirement

1. **EventBus §4 signals**: the HUD connects to these if they exist (each one is guarded with `has_signal`):
   `local_player_ready(node)`, `player_hurt(peer_id, amount, from_pos)`, `damage_dealt(peer_id, target, amount, crit, pos)`, `enemy_killed(type, killer_peer, pos, bounty, weakpoint)`, `player_downed(peer_id)`, `player_revived(peer_id, by_peer)`, `player_died(peer_id)`, `player_respawned(peer_id)`, `squad_wiped()`, `currency_changed(peer_id, amount)`, `weapon_changed(peer_id, slot, weapon_id)`, `ammo_changed(peer_id, mag, reserve)`, `objective_changed(text, progress)`, `sector_state_changed(id, state, progress)`, `rest_stop_state_changed(id, state)`, `boss_spawned(id, name)`, `boss_health_changed(...)`, `boss_defeated(id)`, `announcer_line(id, text)`, `bark(speaker, id, text, pos)`, `match_state_changed(state)`.
   Until they exist, hit markers, damage numbers and the kill feed only fire from the legacy signals.
2. **World**: please call `hud_mount.mount(world)` from the PvE world bootstrap (ARCHITECTURE §8). Also stop instancing `res://ui/HUD.tscn` via `PATH_HUD` in `world/PurdueOneToOneWorld.gd:42`. The mount already hides a legacy `HUD`/`HUDController` CanvasLayer if it finds one.
3. **Legacy deletion**: `ui/HUD.tscn` + `ui/HUDController.gd` are still referenced by `world/PurdueOneToOneWorld.gd`, `MainWorld.gd`, `CampaignWorld`, `MenusOverlay.gd` and old tests (`tests/e2e`, `tests/tier5`, `tests/pivot`, `VisualCaptureHarness`). Once you've removed or retired those references, tell HUD (or just delete both files). `ui/MinimapSubViewport.gd` stays.
4. **Net** (please forward): `Net.get_ping_ms(peer_id) -> int` for the ping dots on squad cards. Today they show "--".

Please append `STATUS: done/declined (reason)`.
