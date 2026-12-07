# ECONOMY TUNING: Boiler Bucks (BB)

Owner: Match & Sectors / economy worker. Code: `gameplay/match/Economy.gd` (runtime) and `gameplay/match/EconomySim.gd` (Monte Carlo).
Gates: `tests/pve/match/test_economy.gd` (unit) and `tests/pve/match/test_economy_sim.gd` (sim gate, 200 seeds per player count).
Re-tuning helper: `tests/pve/match/test_economy_tune.gd -- seeds=80 [k=..] [mid=..] [eval=obj,sector,stop,raid,nodown,mid,fin,k]`.

## 1. Final table

| Source | GDD value | **Tuned** | Notes |
|---|---|---|---|
| Objective (team, each player) | 250 | **200** | |
| Sector capture | 600 | **500** | |
| Rest-stop capture | 300 | **250** | |
| Raid defended | 200 | **100** | Raids recur every 3–4 min. At 200 they inflate the late game. |
| Mid-boss (`boss`) | 1,500 | **900** | Largest deviation; see §3. |
| Final boss (`final_boss`) | (GDD: "each boss pays 1,500") | **0 BB** + `FINAL_BOSS_CREDIT_HOURS` = 100 | BB is useless after the final boss: the match ends. |
| No-one-went-down sector bonus | 250 | **200** | |
| Squirrel core (personal) | 25 | **25** | Unchanged |
| Kill bounties | §3 table | §3 table × **`KILL_BB_MULT` 0.25** | Weakpoint ×1.25 and Scaling `bb_per_kill` (1.25/1.0/1.0/0.95/0.9) are unchanged. Assists = 40% of base. |
| Starting wallet | (not specified) | **300** | Covers any single perk (120–300) at the first stop. Not counted as earnings. |
| Late join | team avg −20% | same | |
| Wipe | −20% of balance | same | Floored, never negative |

Effective killer bounties at 2–3 players (no weakpoint / weakpoint): scooter 1/1, delivery bot 3/3, drone 4/5, groundskeeper 8/9, hound 9/11, sniper 10/13, TA-bot 11/14, sentry 13/16, mortar 19/23, dozer 23/28.

Constants code can read: `Economy.PAYOUTS`, `KILL_BB_MULT`, `STARTING_BB`, `TARGETS`, `EXPECTED_CHECKPOINTS`, and `Economy.expected_checkpoints(mode, players)`. The last one returns the sim p50 `{sector_a, pre_mid, total}`. The sim test fails if those numbers drift more than 3% from a fresh sim.

## 2. Simulated results (200 seeds per player count, every player is one sample; metric = `earned_total`)

Checkpoints:
- **Sector A**: end of sector A.
- **Pre-mid**: when the mid-boss starts, i.e. "by the mid-boss" (end of sector B).
- **Total**: end of the match.

Wipe loss is the BB lost to wipe penalties, assuming players spend 70% of their balance at each breather. Dead Week "Fail" counts runs lost to a boss wipe. Dead Week totals cover finished runs only.

| Mode | P | Sector A p10/p50/p90 | Pre-mid p10/p50/p90 | After mid p50 | Pre-final p50 | Total p10/p50/p90 | Kill share | Kills p50 | Wipe loss p50/p90 | Min p50 | Fail |
|---|---|---|---|---|---|---|---|---|---|---|---|
| full | 1 | 1680 / 1898 / 2194 | 3661 / 4032 / 4442 | 5064 | 7203 | 6922 / 7453 / 7954 | 25% | 274 | 196/454 | 36.0 | 0% |
| full | 2 | 1632 / 1838 / 2082 | 3471 / 3868 / 4203 | 4840 | 6833 | 6484 / 6993 / 7479 | 22% | 247 | 0/261 | 35.4 | 0% |
| full | 3 | 1656 / 1858 / 2081 | 3530 / 3925 / 4312 | 4890 | 6926 | 6542 / 7054 / 7613 | 23% | 238 | 0/257 | 35.5 | 0% |
| full | 4 | 1628 / 1822 / 2069 | 3497 / 3855 / 4211 | 4814 | 6815 | 6439 / 6927 / 7421 | 21% | 231 | 0/272 | 35.4 | 0% |
| full | 5 | 1617 / 1780 / 2014 | 3432 / 3748 / 4123 | 4705 | 6661 | 6352 / 6763 / 7265 | 20% | 214 | 0/257 | 35.5 | 0% |
| short | 1 | 1715 / 1938 / 2196 | - | - | 3990 | 3810 / 4153 / 4545 | 25% | 174 | 0/269 | 22.7 | 0% |
| short | 2 | 1654 / 1835 / 2064 | - | - | 3808 | 3572 / 3892 / 4232 | 24% | 165 | 0/234 | 22.4 | 0% |
| short | 3 | 1678 / 1860 / 2101 | - | - | 3874 | 3580 / 3951 / 4354 | 25% | 156 | 0/226 | 22.4 | 0% |
| short | 4 | 1624 / 1800 / 2041 | - | - | 3806 | 3523 / 3874 / 4231 | 23% | 149 | 0/161 | 22.2 | 0% |
| short | 5 | 1594 / 1774 / 2003 | - | - | 3733 | 3462 / 3802 / 4153 | 22% | 140 | 0/242 | 22.2 | 0% |
| dead | 1 | 1721 / 1951 / 2174 | 3700 / 4067 / 4495 | 5029 | 9766 | 9227 / 9983 / 10609 | 27% | 380 | 0/302 | 46.4 | 29% |
| dead | 2 | 1640 / 1849 / 2087 | 3493 / 3892 / 4314 | 4839 | 9360 | 8773 / 9494 / 10206 | 25% | 360 | 0/279 | 46.5 | 17% |
| dead | 3 | 1654 / 1863 / 2108 | 3589 / 3923 / 4287 | 4838 | 9351 | 8841 / 9457 / 10146 | 25% | 334 | 0/257 | 46.3 | 17% |
| dead | 4 | 1634 / 1825 / 2059 | 3499 / 3887 / 4222 | 4804 | 9241 | 8721 / 9341 / 9960 | 24% | 327 | 0/274 | 46.4 | 20% |
| dead | 5 | 1548 / 1769 / 1991 | 3458 / 3773 / 4108 | 4700 | 9055 | 8608 / 9146 / 9694 | 22% | 300 | 0/253 | 46.2 | 22% |

**Full Semester vs the GDD targets:**
- Sector A p50 is 1,780–1,898. The target is 1,800, so it is within 6%.
- Pre-mid p50 is 3,748–4,032. The target is 4,000, so it is within 6.3%.
- Total p50 is 6,763–7,453. The target range is 6,500–7,500, so all player counts are in range.

The solo total (7,453) sits only 47 BB under the cap, so solo is the binding case. The 1.25× solo kill multiplier is what pushes it up. The sim is deterministic, so the gate is stable. Any change to the model or to the payouts can push solo over the cap, though.

**Spending power.** A sink package of 2 Rare weapons (2 × 900 × 2.0 = 3,600) + 3 mods (about 1,650) + consumables and perks (about 1,000) comes to about 6,250. Every Full Semester p50 covers it, and the 300 starting wallet adds a little more. A wipe costs a median of 0 (p90 is about 250–450). A teammate respawn costs 750, about 10% of a match's earnings, so it is a real choice without being crippling. Short Shift (about 3.8–4.2k) buys 1 Rare weapon + 1–2 mods + perks. Dead Week (about 9.1–10k) adds roughly one Senior tier upgrade (1,500).

## 3. Why the GDD numbers had to move

1. **The GDD payout list contradicts its own targets.** Payouts alone come to 3×250 + 600 + 300 + 250 = 1,900 per sector, before a single kill. The target is 1,800 for all of sector A.
2. **Kills are the bigger problem.** The model below has the alive budget turned over every 60–90 s, capped by a per-player kill capacity of about 8 enemies/min, growing with gear. At that rate a player kills about 30 enemies per sector (about 240 per Full match). At the §3 bounties that alone is roughly 3,000–5,000 BB per match. A grid search (`EconomySim.tune`) at the GDD bounties (k = 1.0) could not get near 7,500. The sweep results:
   - The best fit sits at **k = 0.2–0.3** and team payouts at **≈ 0.8× GDD**.
   - With k = 0.5 and the mid-boss pinned at 1,500, the best mean error was 10–20%. Totals came out at 7.4–8.6k and solo always went over.
3. **The pacing curve is front-loaded.** The targets imply sector A ≈ 1,800, sector B ≈ 2,200, and everything after (sector C + mid-boss + final boss) ≈ 3,000. Sector C alone earns about 2,000 at the same per-minute rate, so the mid-boss plus the final boss can pay only about 1,000 together. That leads to:
   - **Mid-boss 900** (GDD 1,500).
   - **Final boss 0 BB.** It pays Credit Hours (meta progression), as the brief suggested. BB earned at the final boss can't be spent anyway.
4. **Solo vs 5 players.** Per-player kill BB at 5 players is about 0.54× solo before assists: the spawn budget is ×3.0 for 5× the players, and bb_per_kill is 0.9 vs 1.25. Assists close part of the gap. Team payouts are identical for every player count, so a smaller kill share means a smaller player-count spread. The total p50 spread is about 690 at k = 0.25 vs about 800 at k = 0.3. Both fit inside the 1,000-wide target window, but k = 0.3 left only about 30 BB of margin. So kills end up at about 20–25% of income. **Objectives drive the economy; kills are the spice.** That is a deliberate design call. If playtests show kills feel unrewarding, raise `KILL_BB_MULT` and lower `objective`/`sector` in step. Re-run the tune helper.
5. Raids went from 200 to 100. A raid every 3–4 min from sector B on is 3–6 raids per match. At 200 they flattened the "pre-mid → total" curve the wrong way.

## 4. Sim model (EconomySim.DEFAULT_PARAMS)

- **Timeline:**
  - Full Semester (GDD §5): intro 1.5, A 7.5, breather 1.5, B 7.5, mid-boss 4, C 6, final 7 min.
  - Short Shift: intro 1.5, A 7.5, breather 1.5, B 7, boss 4.5.
  - Dead Week: intro 1.5, A 7.5, breather 1.5, B 7.5, mid 4, breather 1, C 7.5, breather 1, D 7.5, final 7.
  - Sector and boss lengths vary ±15%.
- **Kills:** the alive budget is min((40 + 12·t) × spawn_budget(P), max_enemies(P) × average points), killed every U(60, 90) s. That rate is capped at P × 24 pts/min × (1 + 0.02·t) × team skill (normal, σ 0.15).
  - **Assumption:** about 8 kills/min per player early on, rising with purchases.
  - The composition shifts from fodder-heavy to elite-heavy over 35 min (`COMP_EARLY`/`COMP_LATE`, average about 2.7–3.6 points/enemy).
  - Kills are split by per-player share weights U(0.7, 1.3), with 25% landing on weakpoints.
  - A teammate gets an assist on a kill with probability 0.30/0.26/0.23/0.20 at 2/3/4/5 players.
  - During bosses, add kills come in at 14 pts/min × boss_adds(P).
- **Objectives:** 3 per sector. 1 in 9 is a squirrel rescue: 6 cores split at random between players, 25 each.
- **Rest stops:** 0/1/2 captures per sector with probability 10/80/10%.
- **Raids:** start with sector B, one per Scaling raid interval while a sector or breather runs. 70% are defended; a lost raid closes a stop.
- **No-down bonus:** probability per sector is 0.40/0.30/0.25/0.20/0.15 for 1–5 players. It is never paid in a wiped sector.
- **Sector wipes:** probability 12/7/6/6/7%. A wipe adds 1.5 min to the sector and applies the −20% penalty.
- **Boss wipes:** probability 15/10/10/10/10%. In Full and Short Shift the team retakes the fight (+2 min). In Dead Week a boss wipe loses the run.
- **Vending machines:** Poisson(1) per player per sector, 10–40 BB each.
- Payouts come from count decomposition: the sim stores counts and `evaluate()` applies the exact Economy rounding (`kill_reward`/`assist_reward`).
- Per-step counts use stochastic rounding rather than one draw per enemy. Macro variance (durations, skill, wipes, rest stops, no-down) dominates the percentiles. Fine-grained per-kill variance is slightly underestimated.

## 5. Runtime API notes (Economy.gd)

- `earned_total` covers real income: kills, assists, payouts, squirrel cores and other `add_bb` reasons. It excludes `start`, `late_join`, `transfer_in` and `admin`.
- Assist tracking:
  - `on_damage_dealt(peer, target, amount, crit, pos)` keys each target by its instance id (Objects) or by the id given.
  - `on_enemy_killed(type, killer, pos, bounty, weakpoint, target=null)` first matches on `target` (or on `pos` if it is a Node3D). Failing that, it takes the nearest track within 4 m that was damaged in the last 10 s, preferring tracks the killer damaged.
  - Tracks expire after a 10 s TTL, with a hard cap of 768.
- `team_payout(key, mult=1.0)` pays every peer in the ledger.
  - **The final boss must use `&"final_boss"`.** Using `&"boss"` pays the mid-boss amount.
  - Squirrel cores are personal: call `on_squirrel_core(peer)`.
- Mirroring to players: `Economy.mirror_to_player(node, balance)` or `economy.mirror_all(nodes)`. Both use `add_boiler_bucks(delta)` when available and otherwise set `boiler_bucks`.

## 6. Known gaps / risks

- **The kill-rate model is the biggest uncertainty.** All tuning depends on about 8 kills/min per player and the 60–90 s turnover. The tuning should be updated once real WaveDirector telemetry exists:
  - Log `stats.kills` and `earned_total` at the checkpoints in real matches.
  - Feed the measured kills/min into `params.kill_cap_pts`.
  - Re-run `test_economy_tune.gd`.
- Solo Full Semester sits at the top edge (7,453 / 7,500).
- Vending-machine pickups are modelled at 10–40 BB, but no code pays them yet. Match or Props must call `add_bb(peer, n, &"vending")`.
- The mid-boss pays 900 instead of the 1,500 that GDD §4 says ("each boss pays 1,500"). Boss-team text or UI that quotes 1,500 needs updating.
- Credit Hours are only a suggested constant here. Results/SaveManager own them.
