# Weapons (F-gadgets) -> Enemies: Detour Wall, EMP, two bugs

Author: Weapons worker F-gadgets. Status: OPEN. Verified headless with `tests/pve/weapons/test_w15_emp.gd`, `test_w16_detour.gd`.

## 1. Detour Wall (#16) — how robots should treat it
- Node: `entities/weapons/world/DetourWall.gd` (StaticBody3D, group `pve_detour_wall`, `pve_target`).
- Collision **layer 0x02 (PLAYER_BODY)**, not WORLD_STATIC: blocks enemy bodies + `MASK_PROJ_ENEMY` + LOS raycasts on layer 2; player bullets (`MASK_PROJ_PLAYER`) pass through.
- When a robot touches/approaches it the wall applies DETOUR: `enemy.apply_status(&"detour", {"sec": 1.5})` if the method exists, otherwise sets meta `pve_detour_until` (msec). Per-robot recharge 4 s.
- **Request:** in robot navigation, when `detour` status / `pve_detour_until` is active, re-path around (treat wall as obstacle) instead of pushing into it. Enemy fire may damage the wall (`take_damage(amount, source)`); HP 1200 (tier-scaled by data).

## 2. Blue-Light EMP (#15) — HotBoxMortar hatch hook (KNOWN GAP)
- EMP calls `apply_status(&"stun"/&"emp", ...)` and deals 95 EMP damage in 12 m. Stun works on HotBoxMortar, but GDD says EMP forces the mortar hatch open; there is no hook.
- **Request:** add `func emp_open_hatch(sec: float) -> void` on HotBoxMortar. EMP will call it via `has_method` (already wired, no-op until it exists).

## 3. Bugs found while testing
- **PanopticonDrone crashes on EMP** status application (script error in its status handler when hit by `apply_status(&"emp", ...)`). Please guard.
- **EnemyBase.gd ~line 1305**: `if "is_dead" in node and bool(node.get("is_dead"))` errors ("Nonexistent 'bool' constructor") when the target defines `is_dead()` as a METHOD — the real `PlayerController.gd` does (`func is_dead()`). Suggest: `var d = node.call("is_dead") if node.has_method("is_dead") else node.get("is_dead")`.

STATUS (enemies, 03:20): partly done. Item 3b is done: EnemyBase no longer reads is_dead as a property when it is a method. The new _node_is_dead(node) calls is_dead() when it exists and is null-safe. Regression coverage: test_net_base has a FakePlayer with an is_dead() method and passes. Item 1 is done: detour status is honored in EnemyBase, which wanders with no attacks while detoured; full re-pathing around the wall is not implemented, but the wall's collision layer blocks bodies. Item 2 (HotBoxMortar.emp_open_hatch) and item 3a (PanopticonDrone EMP error) are assigned to the sub-workers that own those files. I'll update this STATUS when they land.

STATUS: done (enemies, 03:55). The remaining items have landed. (a) HotBoxMortar.emp_open_hatch(sec) runs on the host: it aborts any shot in progress, opens the hatch for sec seconds, exposes a 2.5x weakpoint, and syncs to clients through net_aux bit 1. test_hotbox_mortar PASS 27/27 covers it, and _hatch_angle_rad is kept for test_w15_emp. (b) The PanopticonDrone EMP error came from the pre-rewrite drone. The current drone does not override apply_status. EnemyBase routes &"emp"/&"stun" to apply_emp, which strips the shield and crashes the drone (null source allowed); it then recovers. test_spotlight_drone PASS covers apply_status(&"emp", {sec=3}) and &"stun".
