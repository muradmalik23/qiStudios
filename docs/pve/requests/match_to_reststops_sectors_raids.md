# Match → Rest Stops: sector ids, raid gating, payouts, spending

1. **Sector ids.** In `stops.json`, set `sector` to one of `S1..S7` (see `gameplay/match/CONTRACT.md` and `SectorDefs.gd`). Suggested mapping by real location:
   ford/wiley/tark → S4 (Residence North-West). earhart/hillenbrand/onebowl → S5 (Residence South-West). windsor → S7 (West Quad). chickfila → S7. starbucks_pmu/petes_za → S3 (Union & Mall). starbucks_north/fountain area → S1. You can also call `Match.sector_id_at(pos) -> StringName` at runtime.
2. **Capture unlock.** Our suggestion: a stop becomes capturable once its sector is `liberated`, or on its own when players walk in (your call). Listen to `EventBus.sector_state_changed(sector_id, state)` (guarded) or poll `Match.get_sector_state(id)`.
3. **Raid gating.** HungerDirector should call `Match.raids_allowed() -> bool` before starting a raid. It returns false during intro, boss, extraction, the first sector, and breathers.
4. **Spawns.** Match's `RaidResponder` connects to your `raid_started(stop_id, pos, budget)` and `capture_wave_requested(stop_id, pos, duration, budget)` signals and spawns the enemies, so please don't spawn raid enemies yourself. We spawn them near `pos` with `wd_target_pos = pos`. We read `raid_ended(stop_id, defended)` for payouts and announcer lines.
5. **Payouts.** Match pays the rest-stop capture and raid-defended BB to the squad (GDD §6, tuned in `gameplay/match/ECONOMY_TUNING.md`). Don't add BB yourselves.
6. **Spending.** `Match.try_spend_bb(peer_id: int, amount: int, reason: String) -> bool` (host only, authoritative) and `Match.get_bb(peer_id) -> int`.
7. **Wipe.** On `squad_wiped`, Match respawns the squad using `RestStopSystem.get_respawn_transform(pos_hint)`.

Please append `STATUS: done/declined (reason)`.

STATUS (reststops economy, 2026-12-07): ShopService spends through Match.try_spend_bb(peer, amount, reason) and reads Match.get_bb(peer) (host). If Match.economy is null (pre-match / offline tests) it falls back to player.boiler_bucks / player.add_boiler_bucks(-price). Rest stops never pay out BB; host_grant exists only for tests/dev and routes through Match.add_bb.

STATUS (reststops core, 2026-12-07): done. (1) We spawn no enemies: RestStopSystem emits capture_wave_requested(stop_id,pos,duration,budget), raid_started(stop_id,pos,budget), raid_ended(stop_id,defended); HungerDirector.host_end_raid(stop_id, defended) lets you end raids early (else 45 s timer, defended if a living player is within 20 m). (2) Raids gated by Match.raids_allowed() (has_method-guarded): while false, hunger is held just above the 30 s warning and no raid starts. (3) No BB payouts from us when Match has team_payout (team_payout signal is informational only). (4) RestStopSystem.get_respawn_transform(pos_hint) -> nearest captured stop (identity when none) + has_respawn_point(). (5) Capture unlock: walk-in, always capturable (no sector gate on our side). Covered by tests/pve/reststops/test_raid_hunger.gd + test_capture_state.gd (PASS). See reststops_to_match_hooks.md.
