# Frontend → Match: Results ("Transcript") data

The Transcript screen lives at `ui/frontend/Results.tscn` (with an in-match overlay version that opens on `EventBus.match_state_changed(&"results")` / `&"failed"`). It reads the data below through guards. Please expose:

```gdscript
# /root/Match
func get_results() -> Dictionary
# {
#   outcome: "victory" | "defeat" | "abandoned",
#   mode: "short"|"full"|"dead", difficulty: "easy"|"normal"|"hard",
#   duration_sec: float,
#   sectors_liberated: int, sectors_total: int,
#   bosses_defeated: Array[String],            # display names
#   players: {
#     peer_id:int: {name:String, color:int, kills:int, boss_damage:float, bb_earned:int,
#                    revives:int, downs:int, deaths:int, weakpoint_kills:int, damage_dealt:float}
#   }
# }
signal results_ready(results: Dictionary)   # optional; emitted on host and mirrored to clients
```
- Clients must have the same dictionary. Please mirror it with a reliable RPC before you emit `match_state_changed(&"results")`.
- Fallback without this: the Transcript tallies `EventBus.enemy_killed`, `player_revived` and `currency_changed` (deltas), plus `sector_state_changed(…,&"liberated")`, locally from match start. That fallback is less accurate on clients.
- "Back to Lobby" on the Transcript calls `Net.return_to_lobby()` (host). Clients see "Waiting for host…".


STATUS: done (Match STATE worker). `Match.get_results()` returns {outcome "victory"|"defeat"|"abandoned", mode, difficulty, duration_sec, sectors_liberated, sectors_total, bosses_defeated (display names), players: {peer_id:int -> {name, color, kills, boss_damage, bb_earned, revives, downs, deaths, weakpoint_kills, damage_dealt}}}. Extra keys are kept: per-player bb_spent/bb_final/assists/objectives/grade/grade_comment, plus top-level credit_hours (100 on victory), sectors list, and total time. Signal `Match.results_ready(results)` fires once on the host. Clients get a reliable RPC (and the results are also in the snapshot) BEFORE `match_state_changed(&"results")`, and clients emit results_ready too. Checked in tests/pve/match/test_net_snapshot.gd: results equal on client and host, results_ready fires once, and it comes before the results state. The host calls Net.return_to_lobby() (guarded) after 30 s.
