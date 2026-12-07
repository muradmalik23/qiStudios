# Sub-worker common brief (Enemies & Bosses team, BOILER DOWN)

Your lead is the Enemies & Bosses team lead. Lead conversation id: **6be50a1e-626b-4cca-830d-ce09b71f7af2**. Report ONLY through `send_message` to that id; the lead can't see your plain text. Repo: `C:\Users\Murad\Documents\Projects\qiStudios` (Godot 4.6.3, branch pve-lan, Windows/PowerShell).

## Read first
- `entities/enemies/ENEMY_NET_CONTRACT.md` (mandatory, all of it)
- `docs/pve/TEAM_BRIEF_COMMON.md`, and the enemy/entity parts of `docs/pve/ARCHITECTURE.md`
- `docs/pve/GDD.md`: §3 enemies (lines ~154-172), §4 bosses (~175-207), §8 scaling, §9 taunts (~334-351)
- `entities/enemies/EnemyBase.gd` (large; read the parts you need) and `entities/enemies/EnemyRegistry.gd` (your registry id, bounty, taunt pool)
- Bosses: also `entities/bosses/BossBase.gd` and `tests/pve/enemies/test_boss_base.gd`

## Hard rules
- Edit ONLY your assigned files, plus your new test file(s) `tests/pve/enemies/test_<id>*.gd` and your section in `docs/pve/requests/enemies_to_audio_robot_bark_pools.md`.
- Never edit EnemyBase/BossBase/EnemyRegistry/EnemyService/enemy_mount/EnemyFX/RobotMeshBuilder. Ask the lead for any change you need there.
- No new `class_name`. Use `extends "res://..."` and preload. Every file must parse at all times. No git commits.
- Server-authoritative: the host runs AI and damage; clients only animate from synced state. Sounds only via the EnemyBase helpers / AudioDirector. Original IP only.
- Use `null`-safe checks: never `bool(x)` on a value that might be null or an Object. Use `x != null` / `is_instance_valid` / EnemyBase `_as_bool(v)`.
- Godot: always `--audio-driver Dummy`. Headless for tests. Screenshots ONLY via `tests/pve/enemies/capture.ps1`, which holds `.tools\capture.lock` itself (it waits if another worker holds it; never delete the lock yourself). Never run `--import`/`--editor` without `.tools\import.lock`.
- Commands take 1-2 min each because the machine is shared, so batch work. Write logs to `build/logs/enemies/`. Commands with `>` / `<=` / nested quotes go in a .ps1 run via `powershell -File`.
- Other teams edit the repo concurrently, and a parse error in a different team's autoload (e.g. Settings.gd) may show in logs. Ignore it unless it blocks you, and mention it in your report.

## Quality bar
AAA, readable, fun and witty (robot puns). Each unit needs:
- a distinct silhouette at 30 m
- emissive weakpoints (with `weakpoint_multiplier` meta per GDD)
- neon cyberpunk accents
- clear telegraphs for every big attack
- GDD stats, attacks and behaviors
- bounty_credits per the registry/GDD
- taunts via `try_taunt`
- `debug_showcase()` (and `debug_set_phase` for bosses)

## Definition of done
1. Parse check passes: `--check-only -s res://<file>`.
2. Headless test `tests/pve/enemies/test_<id>.gd` passes (template: `test_net_base.gd` / `test_boss_base.gd`). It spawns through EnemyService (`MOUNT.mount(world)` then `svc.spawn_enemy`/`spawn_boss`), checks GDD stats, the core behavior (attack damages FakePlayer via apply_damage; the special mechanic), weakpoint multiplier, death emits enemy_killed once with bounty, and for bosses EVERY phase transition plus the signature attack per phase. Grep the log for `SCRIPT ERROR` (from your files) and fix all of them.
3. Screenshots: `powershell -File tests/pve/enemies/capture.ps1 -Type <id> -Extra "dist=7","yaw_deg=35","showcase=1" -Out build/screens/enemies/<id>.png`. For bosses, add per-phase shots with `"phase=N"` and `-Out ..._pN.png`. Other args: `height`, `fov`, `look_y`, `night=1`, `frames`. **Open every PNG with read_file and look at it critically** (silhouette, glow, framing, nothing missing or black). Iterate until it looks good.
4. Send the lead a concise, HONEST report:
   - files changed
   - test result line + log path
   - screenshot paths, plus what you saw in them
   - known gaps or anything you could not verify
   - any API you need from the lead
