# Characters team: operator character contract (v1)

Owner: Character Art lead (conversation c8bc4503). This doc is the binding interface between the
character sub-workers and the teams that consume the operator (Combat/PlayerAvatar, Frontend/Lobby,
Cinematics/SquadStandIn). Same global rules as `docs/pve/TEAM_BRIEF_COMMON.md` (atomic .gd edits:
temp copy -> `--check-only` -> single overwrite; no class_name; no commits; `--audio-driver Dummy`;
`.tools\import.lock` for any `--import`, `.tools\capture.lock` for Vulkan captures).

## Skeleton (shared by every operator variant and every clip)
Quaternius **Universal Animation Library** (UAL, CC0 1.0), Rigify DEF skeleton, 53 joints:
`root, DEF-hips, DEF-spine.001..003, DEF-neck, DEF-head, DEF-shoulder.L/R, DEF-upper_arm.L/R,
DEF-forearm.L/R, DEF-hand.L/R, fingers (f_index/f_middle/f_ring/f_pinky .01-.03, thumb.01-.03),
DEF-thigh.L/R, DEF-shin.L/R, DEF-foot.L/R, DEF-toe.L/R`.
Source: `assets/models/characters/ual/AnimationLibrary_Godot_Standard.gltf` (+ .bin, LICENSE).
Clips: A_TPose, Idle_Loop, Walk_Loop, Jog_Fwd_Loop, Sprint_Loop, Crouch_Idle_Loop, Crouch_Fwd_Loop,
Jump_Start, Jump_Loop, Jump_Land, Death01, Hit_Chest, Hit_Head, Fixing_Kneeling, Sitting_Enter/Idle_Loop/Exit,
Driving_Loop, Pistol_Idle_Loop, Pistol_Aim_Up/Neutral/Down, Pistol_Shoot, Pistol_Reload, Roll, Interact, ...

**Rule:** operator meshes are skinned to *this exact skeleton* (same bone names, same rest
orientations; uniform scale allowed) so every UAL clip plays with no retargeting.

## Assets (paths are final)
| Path | Producer | What |
|---|---|---|
| `assets/models/characters/ual/*` | lead | UAL CC0 library (mannequin + clips) |
| `assets/models/characters/operator_<v>.glb`, v = 0..4 | mesh worker (final export) | skinned body + clothing + fitted gear per variant (UAL skeleton, armature object named `Rig` so the Godot path is `Rig/Skeleton3D`) |
| `tools/characters/blender/gear_kit.py` | gear worker | Blender module: `build_gear(variant:int, ctx:dict) -> dict` creating + fitting hard-surface gear to the variant body and skinning it to the UAL armature; called by the body build script before export |
| `assets/models/characters/tex/**` | mesh/gear workers | textures (<= 2K, prefer 1K; ORM packed where possible) |
| `tools/characters/**` | mesh/gear workers | Blender build scripts (tracked copies; run with `.tools\blender\blender.exe -b -P`) |

### Mesh naming inside `operator_<v>.glb` (runtime relies on it)
- `Operator_Base`: one skinned mesh = body + clothing + the variant's default gear, joined, surfaces grouped by
  material (target <= 6 surfaces).
- Cosmetic alternates are separate skinned meshes named `cos_<slot>_<name>` (slot in `helmet, face, back,
  head_acc`), hidden by default; the default piece for a slot is named `cos_<slot>_default` (separate so it can be
  hidden when an alternate is shown).
- Materials (runtime recolours by name): `M_Accent` (emissive trim: albedo+emission = player slot colour),
  `M_Visor` (glossy tinted visor/lens, emission = slot colour * low energy), `M_Gold` (Purdue old gold #CFB991
  anodised), `M_Skin`, `M_Eyes`, `M_Hair`, `M_Cloth*`, `M_Gear*`. Any material whose name starts with `M_Accent`
  or `M_Visor` is recoloured.
- Sockets (empties exported as nodes, parented to bones, optional): `sock_head_top`, `sock_back_weapon`,
  `sock_hip_holster`.

## Runtime API: `res://entities/characters/OperatorCharacter.gd` (extends Node3D)
Root origin at the feet, faces **-Z**, ~1.80 m tall. Cosmetic only: no collision, no physics, no sound.
```
build(variant:int, accent:Color, cosmetics:Dictionary = {}) -> void   # variant 0..4 (slot), idempotent
set_cosmetics(cosmetics:Dictionary)        # {helmet:&"..", visor:Color, face:&"..", back:&"..", body_tint:Color}
get_variant_count() -> int                 # static-ish: 5
# locomotion / state (call every frame, allocation-free)
set_motion(local_velocity:Vector3, grounded:bool, sprint:bool, crouch:bool, slide:bool) -> void  # m/s in character space (-Z fwd)
set_aim(pitch_rad:float, yaw_offset_rad:float = 0.0) -> void
set_life(state:int) -> void                # 0 ALIVE, 1 DOWNED, 2 DEAD (plays Death once)
set_reviving(on:bool) -> void              # this operator is reviving someone (kneel)
set_seated(on:bool, profile:Variant = &"upright") -> void   # same profiles as PlayerAvatar (upright/low/straddle or Dictionary)
# weapon
set_weapon_model(model:Node3D, weapon_id:StringName = &"") -> void   # ViewmodelFactory.build_world_model() output; null = unarmed
play_fire(strength:float = 1.0) -> void    # recoil kick
play_reload(duration:float = 2.0) -> void
play_switch() -> void
play_hit(from_dir:Vector3 = Vector3.ZERO) -> void
play_jump() -> void / play_land(impact:float) -> void
# presentation helpers
play_pose(name:StringName) -> void         # cutscene/lobby: &"idle", &"look_up", &"draw_weapon", &"lobby_idle", &"lobby_ready", &"lobby_inspect"
get_head_position() -> Vector3             # global
get_muzzle_world_position() -> Vector3     # global, falls back to head-forward
get_hand_node(right:bool = true) -> Node3D  # BoneAttachment3D on DEF-hand.R/L
set_lod_bias(b:float) / set_shadow(on:bool)
advance(delta:float) -> void ; set_auto_advance(on:bool)
```
Performance budget: <= 0.15 ms CPU per avatar per frame at 5 avatars; <= ~12 draw calls LOD0;
distance-based animation throttling (update every N frames beyond 25 m), mesh LODs from import.

## Ownership inside the Characters team
| Files | Worker |
|---|---|
| `tools/characters/blender/body_*.py`, `tools/characters/blender/build_operators.py`, `assets/models/characters/operator_*.glb`, `assets/models/characters/tex/body/**`, `build/characters/**` | mesh worker |
| `tools/characters/blender/gear_*.py`, `assets/models/characters/tex/gear/**`, `build/characters_gear/**` | gear worker |
| `entities/characters/OperatorCharacter.gd`, `entities/characters/Operator*.gd` (except Portrait), `tests/pve/characters/test_operator_*.gd`, `tests/pve/characters/capture_operator*.gd` | animation worker |
| `entities/characters/OperatorPortrait.gd`, `tests/pve/characters/test_portrait*.gd`, `tests/pve/characters/capture_portrait*.gd`, integration patches into other teams' files *only after their written consent* | integration worker |
| `docs/pve/characters/**`, `docs/pve/reports/characters.md`, `docs/pve/CREDITS_characters.md`, `tools/characters/import_locked.ps1` | lead |

## Squad variants (slot index = Net color index; accent = PlayerAvatar.PALETTE[slot])
Shared look: near-future tactical *student* operators, Purdue black + old gold base, slot accent on trim/visor.
No real Purdue logos/trademarks; original insignia only (gear-train / "BD" / boiler motifs).
| v | Callsign | Body (MPFB) | Default gear | Accent |
|---|---|---|---|---|
| 0 | LEAD "Anvil" | male, athletic, 1.82 m | high-cut ballistic helmet (rails, gold anodised shell, flip-down tinted visor), plate carrier + mag pouches, battle belt, knee pads, black softshell + gold-piped combat shirt, cargo pants, boots, gloves | old gold #CFB991 |
| 1 | TECH "Relay" | female, fit, 1.70 m | bump helmet + over-ear comms headset + flip-up monocular, light chest rig, cropped tech jacket over hoodie, utility pants, sneaker-boots, fingerless gloves, back antenna pack | cyan |
| 2 | BREACHER "Kiln" | male, heavy/broad, 1.86 m | full-face ballistic helmet with mandible guard + visor slit, heavy carrier with shoulder pads and groin flap, thigh rig, knee pads | magenta |
| 3 | SCOUT "Vector" | female, lean, 1.72 m | backwards ballcap + headset + wrap goggles, minimalist chest rig, long hooded tactical jacket, slim cargos, trail boots | lime |
| 4 | MEDIC "Patch" | male, lean, 1.78 m | hood + half-face respirator + goggles, sling med bag + trauma pouches, armband, softshell, knee pads | orange |
Cosmetic hooks: `helmet` (default / any of the others' headgear compatible with the head), `face`, `back`,
`visor` colour override, `body_tint` (cloth base tint), `accent` override.
