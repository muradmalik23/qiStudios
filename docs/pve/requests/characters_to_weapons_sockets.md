# Request: Characters → Weapons — world-model sockets + remote fire/reload signals

**From:** Character Art / animation & IK runtime (`entities/characters/OperatorCharacter.gd`)
**Priority:** medium. Everything already works without it, using AABB-derived fallbacks.

## 1. Marker3D sockets on world models (`ViewmodelFactory.build_world_model`)
OperatorCharacter IK-solves both hands onto the third-person weapon. Today it derives the grip
points from the model AABB plus a per-class table (see `entities/characters/OperatorWeaponProfile.gd`). That's good
enough for the current models, but the support hand has to slide back along the barrel when the
derived foregrip is out of reach, and odd shapes (sledge, railgun) are approximations.

Please add `Marker3D` children to each world model, in weapon-local space (−Z = muzzle):

| Name | Meaning | Orientation |
|---|---|---|
| `Grip` | centre of the trigger-hand palm on the pistol grip / handle | not needed |
| `Foregrip` | centre of the support-hand palm (handguard / pump / second handle). Omit for one-handed weapons | not needed |
| `Muzzle` | already present; keep it | — |

The character picks these up automatically (`find_child("Grip")`, `"Foregrip"` / `"Support"`).

## 2. Remote fire / reload visibility (WeaponRig)
Remote copies increment `_shot_count` / `_last_fire_t` in `_apply_fire_fx`. To drive
`OperatorCharacter.play_fire()` / `play_reload(duration)` on remote avatars without reading
privates, please expose:

- `get_shot_count() -> int` (monotonic), or a `fired` signal on remote copies
- a remote reload broadcast: a `reload_started(duration: float)` signal, or `is_reloading()` mirrored
  on remote copies together with the reload duration

Both character hooks are safe to call every frame: fire impulses coalesce at 40 ms and the
spring is clamped, and reload/switch calls are ignored while a gesture is running.
