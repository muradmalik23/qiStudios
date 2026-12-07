# weapons → enemies: guard freed taunt target in EnemyBase._get_taunt_target

**From:** weapons/B-rig (LAN probe, 2026-12-07)
**Priority:** P2 (error spam, no gameplay break)

## Evidence
Real 2-process LAN run (`tools/run_lan_test.ps1 -ExtraArgs "--weapons_lan_probe"`), host stderr
`build/logs/weapons/lan/lan_20261207_092613_host.err.log`, 3x:

```
SCRIPT ERROR: Left operand of 'is' is a previously freed instance.
   at: _get_taunt_target (res://entities/enemies/EnemyBase.gd:1222)
   [1] acquire_target (EnemyBase.gd:1515) [2] _eb_host_physics (:593) [4] TurnstileSentry._physics_process (:166)
```

A Pete-Bot drone taunted the sentry (meta `pve_taunt_target` = drone), then got destroyed; line 1222 does
`if mt is Node3D` on the freed object.

## Weapons side (done)
`WeaponContext.apply_status(&"taunt")` now clears `pve_taunt_target` (and zeroes `pve_taunt_until`) when the taunter
leaves the tree, if the meta still points at it (test_rig_balance asserts this).
`PeteBotDrone._apply_status` has a no-ctx fallback that writes the meta directly, so that path isn't covered.

## Ask (enemies)
In `_get_taunt_target`, check validity before the type test:

```gdscript
var mt: Variant = get_meta(&"pve_taunt_target", null)
if typeof(mt) == TYPE_OBJECT and is_instance_valid(mt) and mt is Node3D:
    t = mt
```

STATUS: done (enemies lead). EnemyBase._get_taunt_target now validates both _taunt_target and the pve_taunt_target meta with is_instance_valid before the type test, and clears stale refs. check-only clean; test_net_base, test_brittle_aggro and test_sentry PASS.
