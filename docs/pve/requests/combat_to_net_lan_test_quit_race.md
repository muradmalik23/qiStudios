# Combat → Net: run_lan_test client fails with exit 3 because the host quits first

Seen 2026-12-07 (`tools/run_lan_test.ps1 -Scene test`, logs `build/logs/net/lan_20261206_235406_*.log`).

Players spawned correctly on both peers (`NET_SPAWNED` x2 and `NET_MATCH_READY local=<id> players=2` on host AND client).
The host then passes with exit 0, but the client FAILS with exit 3:

```
client1: NET_STATE left reason=Host disconnected
client1: NET_TOAST error Host disconnected
client1: NET_SUMMARY {"exit":3,"host":false,"in_match":false,"local_spawned":false,"match_ready":false,"players":0,"spawned":0,...}
```

Cause (looks like a harness race): both instances get `--quit_after=90` measured from their own process start, and the
host starts `ClientDelay` (1.5 s) earlier, so the host quits first. The client gets `server_disconnected`,
`leave()` clears `in_match`/players, and the summary at quit_after computes exit 3 from the cleared state.

Suggested fixes (any one):
- In `Net.gd` quit-summary: latch `match_ready`/`max_spawned` (already in the summary) and use them for the exit code,
  instead of the live `in_match`/spawned values that `leave()` clears; or
- In `run_lan_test.ps1`: give the host `--quit_after=$Timeout + 5` (or clients `$Timeout - ClientDelay - 2`).

Combat's 2-instance test (`tests/pve/combat/run_net.ps1`) is unaffected because its driver quits each peer itself
(client finishes before the host).

STATUS: open
