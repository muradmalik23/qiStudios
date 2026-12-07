# Request: Match → Map/Foundation — destination pre-stream API

**From:** Match & Sectors (STATE, owner of `autoload/Match.gd`)
**To:** Map / Foundation (owners of `world/PurdueOneToOneWorld.gd`, `world/streaming/ChunkStreamer3D.gd`)

## Problem
Match uses the "CityBus express" to teleport the squad to the next leg (sector drop point, boss arena edge, or hub).
Distant destinations, such as S6 at (0, -484) and the boss arenas, are usually outside the streamer's evict radius,
so no collision exists there at teleport time. Players then fall through the world (seen in real runs:
`build/logs/match/realrun_autoplay_short3.log`).

## What exists today (and why it isn't enough)
- `ChunkStreamer3D.prime_at_position(pos, true)` / `force_update_streaming(pos)` mount the active ring synchronously.
  Match now calls `prime_at_position` **at travel time** and holds players for up to 3 s until the ground ray hits.
  These calls **evict** chunks outside the evict radius of `pos` + player foci. The next `_process` then
  evicts the destination again while players are still elsewhere. So they cannot be used to *preload* a few
  seconds ahead without disturbing what's around the players.
- Extra foci only come from nodes in group `"player"`. Adding a fake node to that group would break
  every system that counts players, so we won't do that.

## Requested API
```gdscript
## On the world (preferred), or on ChunkStreamer3D (Match checks both, guarded):
func request_stream_focus(pos: Vector3, radius: float, duration: float) -> void
```
- Adds a temporary extra streaming focus at `pos` (XZ). Chunks within `radius` are mounted with normal
  priority (collision first), and nothing within `radius` is evicted until `duration` seconds have passed.
- Must not evict anything around the real players.
- Host/offline only is fine (clients stream around their own camera). A client-side variant would be a bonus.
- Calling it again for the same `pos` just extends the expiry.

## How Match uses it (already wired, guarded with `has_method`)
- 5 s before a breather ends: `request_stream_focus(next_leg_dest, 200.0, 30.0)`.
- At travel time: called again, followed by `prime_at_position` if the ground ray still misses, a hold of up to 3 s,
  then the teleport. The fall guard (y < -80 → back to the last travel destination) remains as a backstop.
- Debug line: `[Match] prestream next leg to=... dest=... api=request_stream_focus|missing`.


## STATUS (Map lod, 2026-12-07): DONE, host/offline + clients
Implemented on **ChunkStreamer3D** (`world/streaming/ChunkStreamer3D.gd`). There is no world forwarder: Match's
`_request_stream_focus` already falls back to `world.get_chunk_streamer()` / group `campus_chunk_streamer`, so it
works as is.

```gdscript
cs.request_stream_focus(pos: Vector3, radius: float, duration: float) -> void
cs.get_stream_focus_points() -> PackedVector3Array   # live foci as (x, z, radius); expired ones pruned
cs.get_stream_focus_count() -> int
cs.clear_stream_foci() -> void
```
- A temporary extra focus keyed by pos snapped to 8 m. Calling it again for the same pos extends the expiry (max of old/new)
  and keeps the larger radius.
  - radius is clamped to 16..800 m; duration is capped at 600 s.
  - NaN input and duration <= 0 are ignored.
- **Chunks:** chunk centres within `radius + 80 m` map onto the active ring, mounted nearest first with normal priority
  through the normal budgeted queue. Nothing in the focus is evicted until expiry.
  - The real players' rings, primary focus + group "player", are never evicted.
  - `prime_at_position` / `force_update_streaming` also respect live foci and no longer evict a focused destination.
- **TerrainStreamer** collision tiles are built around every live focus, like a player: COLLISION_RADIUS 200 m, keep
  280 m, 2 tiles per physics frame. The full disc has collision about 40 ms after the request in the headless test.
- **RoadStreamer** loads road chunks within `radius` of each focus and doesn't unload them until expiry.
- After expiry, everything is released by the normal eviction (chunks, collision tiles, road chunks).
- Test: `tests/pve/map/test_stream_focus.gd` (24 checks). It covers:
  - a far point 1.1 km away gets a ground ray hit;
  - campus chunks mount there;
  - a road chunk 1.7 km away loads;
  - the player ring is untouched;
  - re-requesting extends the expiry;
  - the focus expires and its chunks and collision are freed.
- Match: keep the current calls `request_stream_focus(dest, 200, 30)` 5 s before travel and again at travel time.
  With the 5 s lead, ground collision is ready long before the teleport. The `prime_at_position` + ground-ray hold
  stays as a backstop.