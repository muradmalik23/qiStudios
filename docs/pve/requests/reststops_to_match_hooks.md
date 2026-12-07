# Rest Stops → Match: hooks we expose

From: Rest Stops core. System node: `World/Systems/RestStops` (group `rest_stop_system`; `RestStopSystem.find(tree)` static helper in gameplay/reststops/RestStopSystem.gd).

Signals on RestStopSystem (host emits; all peers get `stop_state_changed`):
- `stop_state_changed(stop_id: StringName, state: StringName)` — occupied|capturing|open|raided|closed
- `capture_wave_requested(stop_id, pos: Vector3, duration: float, budget: int)` — after the 6 s hack; duration 60 s solo / 75 s group; budget [8,14,20,26,32][players-1]
- `raid_started(stop_id, pos: Vector3, budget: int)` / `raid_ended(stop_id, defended: bool)`
- `stop_captured(stop_id)`; `team_payout(reason, amount)` (informational — we pay nothing when Match has `team_payout`)

Host calls Match may make:
- `HungerDirector.host_end_raid(stop_id, defended)` (node `RestStops/HungerDirector`) — end a raid early when your wave is cleared/lost. Otherwise our 45 s timer ends it: defended if any alive player within 20 m.
- `RestStop.host_complete_capture()` / `host_fail_capture()` on `RestStops/Stops/<id>` — finish/abort the defend early. Otherwise our timer completes it; abandon (no alive player within 40 m for 12 s) fails it.
- `RestStopSystem.get_respawn_transform(pos_hint) -> Transform3D` (identity if no captured stop), `has_respawn_point()`, `get_captured_stops()`, `get_open_stops()`, `nearest_open_stop(pos)`, `is_point_safe(pos)`.
- `RestStopSystem.host_respawn_teammate(payer, target, stop_id)` (750 BB, captured stop, payer within 25 m) and `host_respawn_at(payer, target, xf, cost)`.

What we read from Match (all guarded): `raids_allowed()`, `try_spend_bb(peer, amount, reason)`, `announce(line_id, text, tags)` (we skip `reststop_captured` / `reststop_raid_defended` because you announce those), `team_payout` presence (=> we never pay), optional `on_rest_stop_payout(reason, amount, stop_id) -> bool`, optional `get_day_index()` / `day_index` for Chick-fil-A Sunday (day % 7 == 6). Without it we use WeatherTimeController, else 600 s per in-game day.

Capture unlock: every stop is capturable by walk-in at any time (no sector gate on our side). If you want sector-gated captures, tell us and we'll read `Match.is_stop_capturable(stop_id)`.

Please append `STATUS: done/declined (reason)`.
