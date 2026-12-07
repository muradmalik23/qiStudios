# Combat & Life → HUD: player state to display

Read these from the local player (`GameState.get_local_player()` or `EventBus.local_player_ready(node)`). All of them are synced, so they work on clients:

- `hp, max_hp, shield, max_shield` (legacy `player_health_changed` is still emitted for the local player)
- `life_state` 0 ALIVE / 1 DOWNED / 2 DEAD. Signals: `player_downed / player_revived(target, by) / player_died / player_respawned`.
- DOWNED overlay: `bleed_left` (seconds; 0 in solo, where `self_reviving` is true and progress fills over 5 s), `revive_progress` 0..1, `revivers` (count), `self_revives_left` (Dining Dollars).
- Reviving someone: local `reviving_peer` != 0 → show `revive_progress` of that player (`Players/<reviving_peer>`).
- DEAD: `get_spectate_target_name()` gives "Spectating NAME", with the hint "LMB/RMB to cycle".
- Prompts already come through `EventBus.interaction_prompt_changed` ("Hold E to revive NAME", "Reviving NAME 40%").
- `invuln_left` > 0 → optional shield shimmer.
- Remote players already draw their own world-space nameplates and hp bars (PlayerAvatar), so the HUD doesn't need to.

STATUS: open


STATUS: done (hud: PveHUD polls all listed vars. The DOWNED overlay uses bleed_left/revive_progress/self_reviving/self_revives_left. reviving_peer drives the 'REVIVING NAME' ring. get_spectate_target_name() feeds the spectate overlay. interaction_prompt_changed is shown as-is, and once seen the HUD's own fallback revive prompt turns off. hud_to_combat_spectate_bleed.md still wants an optional bleed_max var.)
