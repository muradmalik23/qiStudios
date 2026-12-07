# ENEMY NET CONTRACT (Enemies & Bosses team, BOILER DOWN PvE LAN co-op)

Every enemy and boss extends `res://entities/enemies/EnemyBase.gd` (bosses extend `res://entities/bosses/BossBase.gd`, which extends EnemyBase).
**No new `class_name`.** Use `extends "res://..."` and `preload()`. **Every file must parse at all times.** Sounds go through AudioDirector only, which EnemyBase does for you.

Design source: `docs/pve/GDD.md`. §3 enemies are at lines 154-172, §4 bosses at 175-207, §8 scaling at 275-292, §9 taunts at 334-351.

## 1. Authority model
- **Host** (`multiplayer.is_server()`; offline uses OfflineMultiplayerPeer, which is also the host) runs the AI, physics, damage, phases and spawns.
- **Clients** never simulate. They interpolate `net_pos`/`net_yaw`, about 100 ms behind, and play visuals from synced state plus FX RPCs.
- `is_net_authority()` returns true on the host.
- EnemyBase builds a child `MultiplayerSynchronizer` "NetSync" (in `_ready`). It syncs:
  - every tick: `net_pos`, `net_yaw`
  - on change: `hp`, `shield`, `max_hp`, `max_shield`, `ai_state`, `net_phase`, `net_flags`, `net_aux`
  - **To sync your own state, pack it into `net_aux` (int bitfield) or `net_phase`.** Do not add more synchronizers.

### Subclass `_physics_process` rule (MANDATORY)
```gdscript
func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)   # base runs client interpolation + _client_visual_tick
		return
	... host-only pre-work ...
	super._physics_process(delta)       # base: status timers, acquire_target, _ai_tick, move_and_slide, publish
	... host-only post-work ...
```
- Prefer overriding `_ai_tick(dt, target)` (host only) instead of `_physics_process`.
- Do client-side animation (wheels, rotors, glow, telegraph visuals driven by `ai_state`/`net_aux`/`net_phase`) in `_client_visual_tick(dt)`. It runs on clients only.
- Host-side visuals go in your `_ai_tick` or post-super code. To share code, make a `_animate(dt)` helper and call it from both.

## 2. Host helpers (call only on the host)
| API | Notes |
|---|---|
| `acquire_target() -> Node3D` | Nearest valid target in group `player_alive` (legacy fallback `player`), plus `escort_target`, `player_faction_decoy`, occupied vehicles in `robot_target` and player-faction robots. Skips `in_safe_zone`. Honors `apply_taunt`. Player-faction robots target other robots. |
| `get_target_players()`, `get_nearest_player(range)`, `get_player_count()` | |
| `damage_player(target, amount, dmg_type, hit_pos)` | **The only way to hurt players** (or vehicles/decoys/robots). Auto-detects the legacy signature. |
| `damage_players_in_radius(center, r, amount, type, falloff_min=0.35, require_los=false)` | Also hits vehicles, decoys and hacked robots. |
| `push_player(target, impulse)` | Knockback/wind on a player. |
| `fire_projectile(from, vel, dmg, opts)` | Networked projectile (EnemyProjectiles). opts: `gravity`, `radius` (**AoE** radius, >0 means it explodes with falloff), `life`, `color`, `size`, `kind` (&"bolt", &"shell", &"orb", &"rocket"...), `dmg_type`, `falloff_min`, `telegraph` (bool: red ground circle at the predicted landing, for gravity shells), `push`. |
| `fire_hitscan(from, to, dmg, opts) -> Node` | Instant beam; returns the player hit. opts: `color`, `width`, `dmg_type`. |
| `telegraph_circle(center, r, sec, color)`, `telegraph_line(from, to, sec, color, width)` | Replicated ground and laser telegraphs. **Every big attack must be telegraphed.** |
| `explode_at(center, r, dmg, type, color)` | Replicated explosion plus AoE damage. |
| `EnemyProjectilesScript.ballistic_velocity(from, to, g, t)` | Static helper for lobbing shells. |
| `set_ai_state(AIState.X)` | IDLE, PATROL, CHASE, ATTACK, TELEGRAPH, STUNNED, SPECIAL, FLEE, DEAD. Synced, so clients animate from it. |
| `net_phase` / `net_aux` | Set on the host; synced on change. |
| `net_fx(kind, a:Vector3, b:Vector3, f:float, s:StringName)` / `net_fx_reliable(...)` | One-shot FX on all peers. Override `_play_fx(kind, a, b, f, s)` and call super for unknown kinds. Built-in kinds: `&"sfx"` (s = sfx id, a = pos), `&"bark"`. |
| `net_sfx(id, pos, volume_db)` | Replicated `AudioDirector.play_sfx`. |
| `try_taunt(trigger, chance, pool_override)` | Robot bark via `AudioDirector.bark(taunt_pool)`. Has a per-enemy cooldown (`taunt_cooldown_sec`) and a 3 s global gap. Set `taunt_pool` in `_init`/`_ready` (see the registry pools). It is called automatically on first spotting a target; also call it on kills, special attacks and so on. |
| `apply_hp_multiplier(m)` | Applied automatically from the spawn data `m`/`hp_mult`. Don't call it yourself. |

## 3. Status hooks already on EnemyBase (don't break them)
- Combat: `apply_damage(amount, ...)` accepts both arg orders.
  - Weapons use legacy `(amount, hit_pos, source, type, is_weakpoint)`.
  - Vehicles and the new API use `(amount, &"type", source, hit_pos)`.
  - **If you override it, keep the signature** `apply_damage(amount: float, arg2: Variant = Vector3.ZERO, arg3: Variant = null, arg4: Variant = &"kinetic", is_weakpoint: bool = false) -> float` and call `super`.
  - For damage rules such as a frontal blade blocking 90% or a resonance shield, prefer overriding `_apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)` and calling super with the modified amount.
- Status effects:
  - `apply_emp`, `apply_cryo`, `apply_stagger`, `apply_brittle_frozen`, `apply_quickhack`
  - `apply_knockback(impulse)`: override `knockback_scale()`. Base is 1, bosses 0.1.
  - `apply_slow`, `apply_taunt`, `apply_status(id, params)` (detour/burn/reveal/slow/stun), `clear_cryo`
- Other: `heal`, `set_health`, `alert_to(pos)`, `set_faction(&"player", sec)` + virtual `_on_faction_changed()`, `is_player_faction()`.
- If you override `get_effective_move_speed()`, multiply by `get_status_speed_mult()`.
- Weakpoints: Marker3D/Area3D via `register_weakpoint_area(...)` (see existing types), with meta `weakpoint_multiplier`. Make them **emissive** (visible glow) so players can read them.

## 4. Spawning
- **Never `add_child` an enemy yourself in gameplay.** Use the EnemyService (host):
  ```gdscript
  var svc := get_tree().get_first_node_in_group("enemy_service")
  svc.spawn_enemy(&"scooter", pos, {"x": {...}})          # caps/MAX_ALIVE respected unless "force": true
  svc.spawn_adds(&"ta_bot", 2, center, 12.0)               # boss adds, count x GDD §8 BOSS_ADDS
  ```
- Spawn data arrives in `apply_spawn_data(data)` **before tree entry on every peer**. Override `_apply_spawn_options(opts: Dictionary)` to read `data.x`. Bosses get `arena_center` and `arena_radius`.
- Registry: `res://entities/enemies/EnemyRegistry.gd` holds ids, paths, cost, cap, bounty and taunt pools. A `.gd` path is instanced with `.new()`, so **a script-only enemy needs no .tscn**. Build visuals and collision procedurally in `_ready` (use `procgen/RobotMeshBuilder.gd` helpers or your own).
- Set `bounty_credits` to the GDD BB value. Economy (Match) pays from `EventBus.enemy_killed`. **Never pay BB yourself.**

## 5. Visual quality bar (AAA, readable)
- Distinct silhouettes at 30 m.
- Emissive weakpoints.
- Neon cyberpunk accents (use `EnemyFX.neon_material(color, energy)`, `EnemyFX.hull_material(color)`).
- Telegraphs clearly visible in daylight.
- Death: EnemyBase does the burst, scrap and char overlay. Override `_death_scrap_color()`, and `_on_death_presented(wp)` for extra flair.
- `res://entities/enemies/EnemyFX.gd` (static) provides: `neon_material`, `hull_material`, `make_projectile`, `make_circle_telegraph`, `make_beam`, `make_explosion`, `make_scrap_piece`, `make_shield_bubble`, `make_holo_wall`.

## 6. Debug hooks for tests and screenshots
- `debug_set_phase(n: int)` (bosses): jump to phase n on the host, with visuals.
- `debug_showcase()`: put the unit into its most characteristic visual state (telegraph visible, shield bubble up, laser on, hatch open...) and hold it for screenshots.
- Screenshots: `powershell -File tests/pve/enemies/capture.ps1 -Type <id> -Extra "dist=7","yaw_deg=40","showcase=1"` writes `build/screens/enemies/<id>.png`. It holds `.tools\capture.lock` automatically. **Open the PNG with read_file and actually look at it.** Iterate until it looks good.
- Headless tests: `tests/pve/enemies/test_<id>.gd`, a SceneTree script that prints `PASS:`/`FAIL:` and quits 0/1. Use `tests/pve/enemies/test_net_base.gd` as the template (FakePlayer, world, mount).
  - Run: `.tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_<id>.gd`
  - Parse check: add `--check-only -s res://path.gd`.
  - Logs go to `build/logs/enemies/`.

## 7. Bosses (`res://entities/bosses/BossBase.gd`)
- `extends "res://entities/bosses/BossBase.gd"`. In `_init()` call `super._init()` first, then set `enemy_type` (= registry id, e.g. `&"hydra_pump"`), `enemy_display_name`, `max_hp`, `max_shield`, `bounty_credits`, `phase_thresholds` (descending hp ratios, e.g. `[0.66, 0.33]`), `taunt_pool`. In `_ready()` call `super._ready()` (it builds NetSync, the arena dressing and phase 1).
- Phases: one-way, synced via `net_phase` (1..N+1). Override `_on_phase_entered(phase)`. It runs **once per phase on host AND clients** (phase 1 at spawn); start host mechanics behind `if is_net_authority():`.
- Host AI: override `_boss_tick(dt, target)` (NOT `_ai_tick` / `_physics_process`). All-peer visuals: `_boss_visual_tick(dt)`.
- Scheduler: `after(sec, callable)` (cancelled on death), `cooldown_ready(&"key")`, `start_cooldown(&"key", sec)`. `fight_time` and `fight_active` are available.
- Adds: `spawn_adds(&"delivery_bot", base_count, radius)` goes through EnemyService and is scaled by GDD §8.
- Arena: `arena_center` and `arena_radius` come from `EnemyService.spawn_boss` (poi.json landmark or registry fallback). Override `_build_arena_dressing(root)` to layer **cyberpunk add-ons on the present-day landmark** (neon strips, holo signage, cables, scaffolds). It is built locally on every peer and is visual only. Don't rebuild the landmark itself; the Map team renders the real building. A holo barrier ring shows while the fight is active.
- `debug_set_phase(n)` exists already. Override `debug_showcase()` (call super) to show the signature telegraph.
- Death: override `_boss_on_death(wp, source)`. EnemyBase emits `boss_defeated` and `enemy_killed`.
- Test template: `tests/pve/enemies/test_boss_base.gd` (StubBoss). Test **every phase transition** and each phase's signature attack.

## 8. Player-side effects (guarded)
Players have `apply_damage`, `apply_knockback(impulse)`, `apply_emp(sec, dmg, src)` and `apply_cryo`. Pin, screen effects and generic status are *requested* (`docs/pve/requests/enemies_to_combat_player_cc_hooks.md`): `apply_pin(sec, src)`, `clear_pin()`, `apply_screen_effect(id, sec)`, `apply_status(id, opts)`. Always call them as `if p.has_method(&"apply_pin"): p.call(&"apply_pin", 2.0, self)`.

## 9. Team rules for sub-workers
- Touch ONLY the files you were assigned. EnemyBase.gd, BossBase.gd, EnemyRegistry.gd, EnemyService.gd, enemy_mount.gd, EnemyFX.gd and RobotMeshBuilder.gd belong to the lead or the VFX artist. If you need a change there, message the lead with the exact diff/API you need.
- Other teams edit the repo concurrently. Never revert or reformat files you don't own. No git commits.
- Commands are slow (1-2 min each), so batch them. If `edit_file` fails with "user-mapped section", retry, or write the file whole with `write_file` Overwrite.
- Bark lines: append your pool lines to `docs/pve/requests/enemies_to_audio_robot_bark_pools.md` under a heading for your pool. Do not edit other sections.

## 10. New EnemyFX helpers (from the VFX artist; `const EnemyFX = preload("res://entities/enemies/EnemyFX.gd")`)
Dressing:
- `make_neon_sign(text, color, size=0.5, billboard=false) -> Label3D`
- `make_holo_panel(size=Vector2(1.6,0.9), color) -> Node3D`: faces +Z, child "Panel"
- `make_cable(from, to, color, thickness=0.04, sag=-1) -> Node3D`: points in local space
- `make_warning_stripes_material(a, b, stripe_width, glow, scroll) -> ShaderMaterial`
- `make_wind_cone(length, angle_half_deg, color) -> Node3D`: opens along -Z
- `make_spotlight_cone(length, angle_half_deg, color) -> Node3D`: child "SpotLight"
- `make_shield_hex_material(color) -> ShaderMaterial`: params "hit_flash" and "intensity"

Telegraph/FX:
- `set_telegraph_progress(circle_node, k)`
- `make_laser_telegraph(color, width) -> Node3D`: unit length along -Z, scale Z to set length. Animate with `step_laser_telegraph(node, k, t)`.
- `make_death_explosion(k, color, boss) -> Node3D`. Animate with `step_death_explosion(node, t) -> bool`.
- `make_fireball`, `make_spark_burst`, `make_smoke_puff`, `make_shock_ring`, `make_scorch_decal`, `make_hot_scrap_body`, `heat_material`
- `is_headless()`, `use_cpu_particles()`

EnemyProjectiles `telegraph_circle`/`telegraph_line`/`explosion` use the upgraded visuals automatically.
