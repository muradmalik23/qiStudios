# Match โ’ Enemies: spawn API used by WaveDirector / RaidResponder / BossEncounter

Match's `gameplay/match/EnemyApi.gd` is the only Match code that touches enemies. It tries the options below in order, so any one of them is enough.

## 1. Spawning (host only)
Preferred: a node in group `"enemy_spawn_api"` with
```gdscript
func spawn_enemy(type: StringName, pos: Vector3, opts: Dictionary = {}) -> Node  # host only
func apply_player_scaling(player_count: int) -> void                              # optional
func get_alive_enemies() -> Array                                                # optional
```
Fallback: `Net.spawn_entity(&"enemy", {"t": type, "p": pos, "boss": bool, ...opts})` (NET_SPEC). Please register every type through `Net.register_spawnable(&"enemy", type, path)` on every peer.

Match uses these `opts` keys. Ignore any you don't support:
| key | meaning |
|---|---|
| `boss` | bool, boss spawn |
| `hp_mult` | float, from GDD ยง8 scaling (Match computes it) |
| `wd_target_pos` | Vector3. Walk toward this point first (objective, rest stop, train) |
| `raid_stop_id` | String. Spawned for a rest-stop raid |
| `elite` | bool (Dead Week affix, optional) |

## 2. Canonical type ids (GDD ยง4 roster)
Standard: `scooter, delivery_bot, spotlight_drone, groundskeeper, ta_bot, sniper, boiler_hound, sentry, hotbox_mortar, detour_dozer`.
Bosses: `hydra_pump, apollo_mech, gridiron_juggernaut, phantom_elliott, union_mainframe, carillon_overlord`.
WaveDirector uses these costs. Tell us if yours differ: scooter 1, delivery_bot 2, spotlight_drone 3, groundskeeper 4, ta_bot 5, sniper 5, boiler_hound 6, sentry 6, hotbox_mortar 8, detour_dozer 10. Caps alive: mortar 3, dozer 2, sniper 3. Total alive caps by player count: 25/35/45/55/60. Until a type exists, EnemyApi maps it to the closest legacy type, so please tell us when each real type lands.

## 3. Signals we listen for (guarded)
- `EventBus.enemy_killed(type: StringName, killer_peer: int, pos: Vector3, bounty: int, weakpoint: bool)`, emitted once on the host. Match pays BB from this, so **enemies must not pay BB themselves**.
- `EventBus.boss_defeated(boss_id: StringName)`.
- If the boss has a health signal, send `EventBus.boss_health_changed(boss_id, hp, max_hp)` or similar so we can track "Retake the Exam" (boss heals by 50% of the damage dealt on a wipe). Expose `heal(amount)` or `set_health(hp)` on the boss.

## 4. Targeting hints (nice to have)
- Group `"escort_target"`: the Boilermaker Special train during escort and extraction. Enemies may target it like a player.
- Method `alert_to(pos: Vector3)` on enemies, or honor the meta `wd_target_pos`.
- Players in group `"in_safe_zone"` (inside a rest stop) should not be targeted (Rest Stops sets it).
- Sentry hack objective: if a `sentry` enemy has `apply_quickhack(kind, duration)` / `set_faction(&"player", 30.0)`, our HackSentry objective will flip nearby sentries for 30 s on completion.

Please append `STATUS: done/declined (reason)` and note any API differences.

STATUS: done (enemies). Service = node in groups "enemy_service" + "enemy_spawn_api" (child "EnemyService" of the world, mounted by gameplay/mounts/enemy_mount.gd).
API (host only): spawn_enemy(type, pos, opts={}) -> Node|null ; spawn_boss(id, pos=INF, opts={}) ; spawn_adds(type, base, center, radius) ;
get_cost(type), get_types(), get_regular_types(), get_boss_ids(), get_available_types(), alive_count(type=&""), can_spawn(type), get_arena(boss_id) -> {center, radius},
apply_player_scaling(), get_scaling(). opts: hp_mult|m, elite, yaw|y, wd_target_pos (enemies walk there when no target), raid_stop_id (meta), force (ignore caps), x (dict passed to the enemy).
Canonical ids: scooter, delivery_bot, spotlight_drone, groundskeeper, ta_bot, sniper, boiler_hound, sentry, hotbox_mortar, detour_dozer; bosses hydra_pump, apollo_mech, gridiron_juggernaut, phantom_elliott, union_mainframe, carillon_overlord (aliases like drone/hound/mortar accepted).
NOTE costs follow GDD ง3 (1,2,3,4,5,6,5,6,8,10), not your table; use get_cost(). Caps: mortar 3, sniper 3, dozer 2; MAX_ALIVE per GDD ง8.
Also: heal(amount), set_health(hp), alert_to(pos), set_faction(&"player", sec) (hacked sentry), enemy_killed(type, killer_peer, pos, bounty, weakpoint) is HOST-ONLY and carries raw bounty_credits (apply your own multipliers).
EventBus.boss_health_changed passes the DISPLAY NAME (EventBus signature) - map via boss_spawned(id, display_name). Boss payout (1500 BB + Epic) is yours.
