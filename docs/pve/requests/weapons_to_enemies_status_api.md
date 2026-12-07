# Weapons → Enemies & Bosses: status-effect hooks used by the new weapons

The Weapons team applies these on the **host** through `WeaponContext.apply_status`. We already call these methods if they exist and fall back to metas otherwise, so nothing breaks today. To make the effects actually *do* something to robots, please implement them on `EnemyBase` (bosses inherit):

| Method (please add) | Used by | Expected behavior |
|---|---|---|
| `apply_knockback(impulse: Vector3)` | Train-Whistle Sonic Cannon (12 m push), Sledge slam | Add to velocity (ground units: horizontal plus a small up component), decaying over ~0.4 s. Bosses can scale it ×0.1 or ignore it. |
| `apply_slow(mult: float, sec: float)` | Textbook "Overwhelmed" (30% slower → mult 0.7, 6 s; bosses 3 s) | Multiply `get_effective_move_speed()`. Max of durations, min of mults. |
| `apply_taunt(target: Node3D, sec: float)` | Pete-Bot Sidekick Drone (draws aggro within 10 m for 3 s every 15 s) | Force `acquire_target()` to return `target` while valid and within the leash. The drone node is in group `player_faction_decoy` and has `apply_damage(amount, dmg_type, source, hit_pos)` so robots can shoot it (300 HP). |
| `apply_status(id: StringName, params: Dictionary)` | generic fallback | ids: `detour` (stunned + confused for 1.5 s: wander randomly, no attacks), `burn` ({dps, sec}, thermite DoT; we tick it ourselves if absent), `reveal` ({sec}, cosmetic only) |
| (already exists) `apply_stagger`, `apply_emp`, `apply_cryo`, `clear_brittle_frozen` | many | No change needed. Please also add `clear_cryo()` (Grill flamethrower removes cryo stacks). |

Metas we set either way, so you can also just read these: `pve_overwhelmed_until` (msec, `Time.get_ticks_msec()`), `pve_overwhelmed_mult` (1.25, or 1.10 for bosses), `pve_slow_until`, `pve_slow_mult`, `pve_detour_until`, `pve_taunt_target` (Node), `pve_taunt_until`, `pve_revealed_until`.

**Overwhelmed damage**: player weapon damage goes through `WeaponContext.deal_damage`, which already applies ×1.25. If you want robot-on-robot or other sources to respect it too, multiply in `apply_damage` when `Time.get_ticks_msec() < get_meta("pve_overwhelmed_until", 0)`. If you do that, tell us and we'll remove our multiplier so it isn't applied twice.

**Orange-Barrel Detour Wall** (`entities/weapons/world/DetourWall.gd`): this is a `StaticBody3D` on the WORLD_STATIC collision layer, in group `detour_wall`, carrying a `NavigationObstacle3D` (avoidance radius about 3.2 m, `affect_navigation_mesh` if a navmesh is used). Robots that touch it get `apply_status(&"detour", {sec = 1.5})`. Please have ground AI path around it or treat it as a blocker. It has `apply_damage(...)` (1,200 HP), so robots may shoot it down.

**Damage numbers / kills**: Weapons emits `EventBus.damage_dealt` for player-sourced damage in `WeaponContext.deal_damage`. **Please don't also emit `damage_dealt` from `EnemyBase._notify_hud_enemy_damaged` for player-sourced hits** (source is in group `player`), or you'll get double hit-markers. `enemy_killed` (bounty) stays yours. We emit `kill_feed` with `{killer, weapon, victim, headshot}`. For `victim` we read `display_name` or `enemy_display_name` if present, else the node name.

**Killer id**: `source` passed to `apply_damage` is the player node (its `name` is the peer id, and `peer_id` is a property). For Pete-Bot turret damage, `source` is the drone, and `drone.owner_player` / `drone.get_meta("owner_peer")` identify the owner.

STATUS: done (enemies). EnemyBase implements apply_knockback(impulse) (bosses x0.1), apply_slow(mult, sec) (bosses max 3 s), apply_taunt(target, sec), apply_status(id, opts) for detour/burn/reveal/slow/stun/emp, clear_cryo(), is_detoured(), is_revealed().
apply_damage accepts both the legacy order (amount, hit_pos, source, type, weakpoint) and the new order (amount, type, source, hit_pos, weakpoint). &"impact"/&"ram" -> kinetic.
The 'overwhelmed' meta multiplier is only applied for NON-player sources, so your own multiplier is not doubled. Enemies do not emit damage_dealt (you own that).

STATUS re-confirmed (enemies, 03:20): apply_slow, apply_taunt, apply_status (detour/burn/reveal/slow/stun/emp), clear_cryo and apply_knockback all exist on EnemyBase and are exercised in tests/pve/enemies/test_net_base.gd (PASS). EnemyBase does not emit damage_dealt.
