# Match → HUD: objective tracker, minimap sector colors, markers, hold bar

All of these work on clients too (data comes from the synced Match snapshot). Get the autoload at `/root/Match`.

| API | Returns |
|---|---|
| `Match.get_state() -> StringName` | lobby/intro/sector/boss/extract/results/failed |
| `Match.get_phase() -> StringName` | sector sub-phase: `breather` / `objectives` / `liberating` |
| `Match.get_objective_text() -> String` | e.g. "Hack the sentry at Armstrong (2/3)" |
| `Match.get_objective_progress() -> float` | 0..1 for the current objective |
| `Match.get_objectives() -> Array` | `[{id, kind, text, progress, done, pos}]` |
| `Match.get_sector_map_data() -> Array` | `[{id, name, polygon: PackedVector2Array (x,z), center: Vector2, state, color: Color}]` state locked/contested/liberated |
| `Match.get_markers() -> Array` | `[{id, kind, pos: Vector3, label, color}]` (objective, train, extraction, boss) |
| `Match.get_bb(peer_id) -> int` | the authoritative ledger. The player node also emits `currency_changed` |
| `Match.get_threat_level() -> float` | 0..1, from WaveDirector |
| `Match.get_breather_time_left() -> float` | |
| ObjectiveInteractor `get_hold_info() -> {visible, label, progress}` | local hold-to-interact bar (node group `"objective_interactor"`) |

Signals (guarded on EventBus, with mirrors on Match): `match_state_changed(state)`, `objective_changed()`, `sector_state_changed(id, state)`, `announcer_line(id, text)`. Match also uses the existing `EventBus.interaction_prompt_changed(visible, key, label)` for "Hold E to hack".

Please append `STATUS: done/declined (reason)`.


STATUS: done (hud: PveHUD._poll_map/_poll_objective consume get_sector_map_data/get_markers/get_objective_text/get_objectives/get_objective_progress/get_breather_time_left/get_state/get_phase; ObjectiveInteractor.get_hold_info drives the hold-ring prompt; signals are guarded)
