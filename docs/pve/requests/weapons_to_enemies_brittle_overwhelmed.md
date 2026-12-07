# Weapons (C-ballistics) → Enemies: BRITTLE shatter cooldown + boss BRITTLE (balance P0 #1)

From: Weapons worker C (ballistics), for the Weapons lead. Status: **open**. Source: `docs/pve/reports/weapons_balance.md` P0 #1.
Owner of the fix: **Enemies (EnemyBase.gd)**. Weapons code never multiplies the shatter: BallisticsCommon, projectile, rail and melee all leave the x3 to EnemyBase.

## Problem (verified in code, 2026-12-07)

- `EnemyBase.take_damage` (around lines 545-549): every kinetic/railgun hit on a BRITTLE_FROZEN robot is multiplied by `BRITTLE_SHATTER_MULTIPLIER` (3.0), then `_consume_brittle_frozen()` runs.
- `_consume_brittle_frozen()` (around line 1761) zeroes only `brittle_frozen_timer`. **`cryo_stacks` stays at 2 or more.**
- The next `apply_cryo()` (around lines 629-638) sees `cryo_stacks >= BRITTLE_FREEZE_THRESHOLD` and re-freezes **immediately**. With Cryo Scatter-12 (8 pellets, each adding stacks) that is one fresh BRITTLE per blast, about every 0.6 s. So every kinetic/rail follow-up gets x3 indefinitely.
- There is no boss special case. Bosses are fully frozen (`brittle_frozen_speed_scale` defaults to 0.0) and take x3.

## Exact fix (EnemyBase.gd)

1. Constants next to the other BRITTLE constants:
   ```gdscript
   const BRITTLE_SHATTER_COOLDOWN_SEC: float = 4.0   # per target
   const BOSS_BRITTLE_SPEED_SCALE: float = 0.5       # bosses are slowed, never locked
   const BOSS_BRITTLE_SHATTER_MULTIPLIER: float = 1.5
   var _shatter_ready_at_ms: int = 0
   ```
2. A public query, so weapons can predict a shatter (melee.gd checks `is_brittle_frozen()` before its damage call):
   ```gdscript
   func can_shatter() -> bool:
       return is_brittle_frozen() and Time.get_ticks_msec() >= _shatter_ready_at_ms
   ```
3. `take_damage`: replace the shatter block:
   ```gdscript
   var did_shatter: bool = false
   if (damage_type == &"kinetic" or damage_type == &"railgun") and can_shatter():
       raw_dmg *= BOSS_BRITTLE_SHATTER_MULTIPLIER if is_boss else BRITTLE_SHATTER_MULTIPLIER
       did_shatter = true
       _consume_brittle_frozen()
       _shatter_ready_at_ms = Time.get_ticks_msec() + int(BRITTLE_SHATTER_COOLDOWN_SEC * 1000.0)
   ```
   Do **not** consume the freeze on a kinetic hit that lands during the cooldown. It just deals normal damage.
4. Boss speed: in `get_effective_move_speed()` (around line 898), and anywhere else that treats `brittle_frozen_speed_scale <= 0` as "locked" (around lines 411-412 and 2613):
   ```gdscript
   var speed_scale: float = clampf(brittle_frozen_speed_scale, 0.0, 1.0) if is_finite(brittle_frozen_speed_scale) else 0.0
   if is_boss:
       speed_scale = maxf(speed_scale, BOSS_BRITTLE_SPEED_SCALE)
   ```
   This applies to line 2613 too (`frozen_locked` must be false for bosses), so bosses keep attacking while BRITTLE.
5. Optional, recommended: in `_consume_brittle_frozen()`, set `cryo_stacks = 0.0` after a shatter, so re-freezing needs a fresh 2 stacks rather than a single pellet. Even without this, the cooldown alone fixes the x3 spam.
6. Network: the shatter is authority-only (already inside the `is_net_authority()` branch); `_shatter_ready_at_ms` needs no replication.

## Acceptance tests (Enemies-side; C will add a weapons-side check once this lands)

- BRITTLE robot, kinetic hit: x3, freeze consumed. Re-apply cryo at once (refreezes), then a kinetic hit within 4 s: **x1**. After 4 s, refreeze and hit: x3 again.
- BRITTLE boss: x1.5 shatter; `get_effective_move_speed()` is 0.5 of normal, not 0.
- Melee/rail fx "shatter" flags match `can_shatter()`, not `is_brittle_frozen()`.

## Weapons follow-ups once `can_shatter()` exists (C will do these)

- `BallisticsCommon` gets `will_shatter(target)`, which prefers `can_shatter()` and falls back to `is_brittle_frozen()`, for fx text and tests. E's melee.gd should switch to it too (I'll tell E).
- Pellets' Ice Cream Social still keys off "was BRITTLE when it died" (`is_brittle_frozen`). That's unaffected.

## Balance P0 #3 (Overwhelmed last-write-wins): NOT an EnemyBase issue

EnemyBase only *reads* `pve_overwhelmed_until` / `pve_overwhelmed_mult` (around lines 526-527 and 989-990), and its `apply_status` has no `overwhelmed` case. The overwrite happens in Weapons code: `WeaponContext.apply_status(&"overwhelmed")` (B-rig, around lines 694-704: `set_meta` without merging, plus `_apply_slow(t, 1.0 - slow, sec)` which for EMP's `slow = 0` writes `pve_slow_mult = 1.0`), and the fallback in `ThrownGadget.apply_overwhelmed` (F-gadgets, around lines 346-347). The fix has gone to B and F directly. Nothing is needed from Enemies.


STATUS: done (Enemies lead, 2026-12-07). EnemyBase: BRITTLE_SHATTER_COOLDOWN_SEC=4.0 per target, public can_shatter(). A shatter only happens when can_shatter(); kinetic hits during the cooldown deal x1 and do NOT consume BRITTLE. Bosses: x1.5 shatter and a minimum 0.5 speed scale while BRITTLE, never frozen_locked/STUNNED by BRITTLE (both the physics gate and the ai_state publish). cryo_stacks was already zeroed on consume. Test: tests/pve/enemies/test_brittle_aggro.gd PASS. Weapons can switch fx/melee to can_shatter().
