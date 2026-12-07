# Weapons → Enemies: honor `pve_aggro_radius_mult` (Suppressor "Library Mode")

**From:** Weapons team (D-energy). **Date:** 2026-12-07. **Status:** open.

## What
The barrel mod **Suppressor "Library Mode"** (`library_mode`, data/weapons/mods.json `effects.aggro_radius_mult = 0.5`) should make robots notice the player at half the usual distance while that weapon is equipped.

Weapons sets this on the **owning player node** (host side, refreshed on equip, switch and mod change):

```gdscript
player.set_meta(&"pve_aggro_radius_mult", 0.5)   # 1.0 / absent = no effect
```

## Ask
In EnemyBase, wherever the aggro/notice/acquire radius is compared against a player's distance (acquire_target, hearing/notice checks), multiply the radius by that player's value:

```gdscript
var m: float = 1.0
if p.has_meta(&"pve_aggro_radius_mult"):
	var v: Variant = p.get_meta(&"pve_aggro_radius_mult")
	if (v is float or v is int) and is_finite(float(v)):
		m = clampf(float(v), 0.1, 2.0)
var r: float = aggro_radius * m
```

- Apply it per player, so a suppressed player doesn't hide teammates.
- Don't change it for robots that are already engaged: once a robot targets the player, keep tracking with the normal leash.
- If the player is taking damage from the robot, or fired within the last ~2 s at under 6 m, notice them normally. Fine to skip this for v1.

## Test hook
A test will put a FakePlayer at 0.75× the normal aggro radius with meta 0.5, expect no acquire, then remove the meta and expect an acquire.


STATUS: done (Enemies lead, 2026-12-07). EnemyBase.acquire_target applies the per-player meta pve_aggro_radius_mult (clamped 0.1-2.0; only values below 1 shrink the radius) to the notice range. It is skipped for the robot's current target (engaged robots keep tracking) and while the robot was recently damaged. The 'fired within 2 s at <6 m' rule is not done, but PROXIMITY_HEARING still applies inside the reduced radius. Test: tests/pve/enemies/test_brittle_aggro.gd covers 0.75x range with meta 0.5 (no acquire), without the meta (acquire) and the engaged case. PASS.
