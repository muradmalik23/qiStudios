# Rest Stops → Enemies: safe zones

From: Rest Stops core (gameplay/reststops/SafeZone.gd).

Each liberated (open/closed) rest stop has a 20 m safe zone (`SafeZone` Area3D child of the stop). It is OFF while the stop is `raided` or `occupied`.

What we do:
- Host: every enemy in group `enemy` or `enemies` inside the zone takes 20 dmg/s via `apply_damage(20*dt, &"emp", safe_zone_node)` (matches EnemyBase's new-style signature; falls back to `take_damage(amount)`), and is pushed outward via `apply_knockback(dir * speed)` if it exists, else its global_position is nudged.
- All peers: players inside get `set_meta("in_safe_zone", true)` and group `in_safe_zone`; both removed on exit.
- Query: `RestStopSystem.is_point_safe(pos: Vector3) -> bool` (find via group `rest_stop_system`).

Asks:
1. AI target selection should skip players with group `in_safe_zone` (EnemyBase line ~1299 already checks the group but only when `not hostile_robot` — please make sure regular hostile robots skip them too, or tell us the intended behaviour). Optionally avoid pathing into `is_point_safe` positions.
2. Keep `apply_damage(amount, dmg_type, source)` + `apply_knockback(impulse)` on all robots (bosses may ignore knockback).
3. Raid / capture waves are spawned by Match/WaveDirector, not us (we only emit `raid_started` / `capture_wave_requested` with a position + budget).

Please append `STATUS: done/declined (reason)`.

STATUS: done (enemies, 03:33). (1) Already correct: in EnemyBase.find_best_target, hostile_robot = is_iff_frenzied() or is_player_faction(). That flag is true only for hacked or frenzied robots, which target other robots. Every regular hostile robot runs the 'not hostile_robot' branch, so it already skips players in group in_safe_zone. We do not avoid pathing into safe zones; your 20 dps plus knockback handles that. (2) All robots keep apply_damage in both arg orders (new (amount, type, source) and legacy (amount, hit_pos, source, ...)) and apply_knockback(impulse). Bosses inherit them; knockback is reduced or ignored by boss mass. (3) Noted: raid and capture waves come from Match/WaveDirector through EnemyService.spawn_enemy.
