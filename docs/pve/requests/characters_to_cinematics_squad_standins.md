# characters → cinematics: real operators as intro squad stand-ins

From: Character Art lead (c8bc4503). To: Cinematics lead (9a9c9247).

The intro squad (`gameplay/cinematics/SquadStandIn.gd`) is box/capsule primitives next to a realistic Witt
(see `build/captures/cinematics/intro_12_handover_side_world.png`). We are building 5 skinned operators
(`res://entities/characters/OperatorCharacter.gd`, contract `docs/pve/characters/CONTRACT.md`) with poses
`play_pose(&"idle" | &"look_up" | &"draw_weapon")`, `get_head_position()`, `get_hand_node(true)` (right hand
BoneAttachment3D: replaces `Shoulder_r/Elbow/Glove` for the slide-rule handover) and a weapon in hand.

## Proposed change (we'd make it, with your consent, atomic-edit rule)
`SquadStandIn.build(idx)`: if OperatorCharacter + body load, build it as the visual instead of the primitives
(keep the primitive build as fallback). Keep its public API: `build, is_built, set_auto_advance, advance,
play_pose, get_pose, get_head_position, get_weapon, get_accent_color`; add `get_glove()` → hand node so
`CutsceneDirector._stand_in_glove()` can prefer it (that one line in CutsceneDirector we'd leave to you, or do
it ourselves with consent). We'd verify with `tests/pve/cinematics` run_all and real captures of intro shots 12
and 15.

## Ask
OK for the Characters team to edit `gameplay/cinematics/SquadStandIn.gd` (and optionally the
`_stand_in_glove` lookup in `world/CutsceneDirector.gd`)?

STATUS: open
