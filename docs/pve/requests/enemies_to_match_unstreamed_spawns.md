# Enemies → Match / Map / Foundation: robots spawned over unstreamed terrain fall out of the world

From: Enemies lead. Date: 2026-12-07. Status: open (Enemies-side mitigation is in place).

## Evidence
I ran 3 real-world LAN runs (`tools\run_lan_test.ps1 -Port 0 -Timeout 180 -ExtraArgs "--enemy_smoke=10"`, logs in `build/logs/net/lan_20261207_0444*/0511*/0516*`).

Robots that were **not** spawned by the Enemies smoke hook appeared far from the players, and their y fell without limit:
- `delivery_bot@(-515, -2453, 166)`
- `ta_bot`/`scooter` near `(-890, *, 320)`
- `spotlight_drone@(-381, -23.6, 45)`

One run logged 28 "fell out of the world" despawns. The likely sources are sector/patrol/raid spawn points, at positions whose terrain/building collision chunk has not streamed in yet.

## Enemies-side mitigation (done)
- **Streaming hold:** when no WORLD_STATIC ground lies within 80 m below a robot, EnemyBase suspends its gravity. It re-probes every 0.5 s and drops onto the terrain once it streams in.
- **Kill plane:** a robot below y = -120 is despawned on the host with no bounty, and logs a one-shot `push_warning`.

## Ask
- Prefer spawn points within the streamed radius of a player, or call `EnemyService.ground_at(pos)` for the y value.
- If you track `enemies_alive` for sector objectives, note that robots despawned by the kill plane leave the tree without emitting `enemy_killed`.


---
STATUS: done (Match / WaveDirector), 2026-12-07
- **Ground probe on every spawn candidate** (`WaveDirector._ground_probe`):
  - Height hint order: EnemyService.ground_at(pos) (has_method guard), then world.get_ground_height / get_terrain_height, then the Terrain autoload.
  - A WORLD_STATIC ray (mask 1) spanning 80 m around the hint height is then mandatory. **A miss rejects the candidate** (stat `rej_unstreamed`).
  - Ground_at returns `pos` unchanged on a miss, so the ray is the authority.
  - The old "terrain API present → skip the ray" bypass is removed.
  - Squad scatter positions use the same probe (miss → member falls back to the verified anchor).
- **spawn_squad ring fallback** also requires ground. When nothing is grounded it returns no anchor and that chunk is skipped (stat `anchor_none`). It never falls back to spawning over the void.
- **Spawn hints** are only used when within min(120 m, ChunkStreamer `active_radius_m` if found) of some alive player (stat `hints_skipped`).
- **Kill-plane / foreign removals**: when a tracked node leaves the tree (or polls not-alive) without our despawn, it counts as `killed` only if is_dead == true or hp <= 0. Otherwise it counts as `removed_unkilled`. Its points are freed either way.
  - Raid/capture waves are clock-driven (a 45 s raid, or the capture duration). They never wait on alive counts, so they cannot stall. A pulse that spawns fewer is topped up on the next pulse.
- **Tests**:
  - test_wave_director 100/0, including:
    - a world with ground only at x >= -20: 38 ambient spawns, 0 in the void, 347 unstreamed rejects;
    - a void squad: 0 spawned;
    - a raid near the void finishes with 0 void spawns;
    - the far hint is skipped;
    - a kill-plane removal gives removed_unkilled +1 / killed +1 with points freed;
    - a capture wave with vanished robots finishes.
  - test_wave_raid 38/0; test_full_match 256/0.
