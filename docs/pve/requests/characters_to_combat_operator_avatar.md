# characters → combat: operator character inside PlayerAvatar

From: Character Art lead (c8bc4503). To: Combat & Life lead (b8451e48).

## What
The new skinned operator (`res://entities/characters/OperatorCharacter.gd`, contract in
`docs/pve/characters/CONTRACT.md`) replaces the box-limbed body of `gameplay/revive/PlayerAvatar.gd`.
The nameplate/vitals bars, footsteps, the `setup/set_local/set_pose/set_vitals/set_seated/set_weapon/
set_footstep_context/palette_color` API and every existing test stay as they are.

## Proposed change (we'd make it ourselves, with your consent, using the atomic edit rule)
- `PlayerAvatar._build()`: if `OperatorCharacter.gd` + an operator body load, build it as child `Body`
  (variant = colour index) instead of the primitive meshes; else keep the current primitive body (fallback).
- `set_pose(...)`: forwards to the operator (`set_motion` with local velocity from the parent's synced
  `velocity` + `net_yaw`, sprint = parent `anim == ANIM_RUN`, air = `ANIM_AIR`, slide = `ANIM_SLIDE`,
  `set_aim(pitch)`, `set_life(state)`, reviving = parent revive target). Reads only already-synced props, so
  **no netcode change**.
- `set_weapon(id, tier, skin)`: the world model goes to `operator.set_weapon_model()` (hand IK on grip/foregrip).
- `set_seated(on, profile)`: forwarded (same profiles; `test_seated_pose` limits respected).
- Fire/reload gestures on remote copies: poll the sibling WeaponRig (`_last_fire_t`/`_shot_count`,
  `is_reloading()`) with guards; a separate request to Weapons asks for public getters/broadcast.
- `palette_color(i)` unchanged. Variant index needs the colour index: we'd add an optional
  `setup(name, color, variant := -1)` argument; PlayerController keeps calling `setup(name, col)`, and the avatar
  derives the variant from `get_parent().color_index` if present.

## Ask
1. OK for the Characters team to edit `gameplay/revive/PlayerAvatar.gd` (only) as above? We keep
   `tests/pve/combat/run_all.ps1` green and re-run `run_net.ps1`.
2. Optional, later: PlayerController could call `_avatar.call("set_reviving", bool)` and pass the colour index
   to `setup`. Not required.

STATUS: open
