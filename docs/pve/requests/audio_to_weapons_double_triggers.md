# Audio → Weapons: remove double triggers / restore silent sounds

Master table: `audio_double_triggers.md`. API reference: `audio_to_weapons_sound_api.md`.

AudioSynthesizer no longer plays anything from `weapon_fired`, `weapon_switched` or `hack_mode_toggled`. Your *emit-else-play* sites are therefore **silent today**: player gunfire, coil alt-fire, weapon switch and the hack visor. Please make each event play exactly once, directly:

### 1. Helper (WeaponRig.gd:237-256, CyberDeckAbility.gd:166-185, ProjectileManager.gd:2241-2255)
Replace the `_audio_synth()` helpers with:
```gdscript
func _audio() -> Node:
	return get_node_or_null(^"/root/AudioDirector") if is_inside_tree() else null

func _play_sfx_2d(id: StringName, volume_db: float = 0.0) -> void:
	var ad := _audio()
	if ad: ad.play_sfx(id, null, {"volume_db": volume_db} if volume_db != 0.0 else {})

func _play_sfx_3d(id: StringName, world_pos: Vector3, volume_db: float = 0.0, _pitch: float = 1.0) -> void:
	var ad := _audio()
	if ad: ad.play_sfx(id, world_pos if world_pos.is_finite() else null, {"volume_db": volume_db} if volume_db != 0.0 else {})

func _play_weapon(event: StringName, pos: Variant = null) -> void:
	var ad := _audio()
	if ad: ad.play_weapon(_active_weapon_id, event, pos)
```

### 2. WeaponRig.gd
- **1035-1039 (fire)**:
  ```gdscript
  _play_weapon(&"fire", muzzle_pos)
  var bus: Node = _event_bus()
  if bus != null:
  	bus.emit_signal(&"weapon_fired", _active_weapon_id, muzzle_pos, mag, reserve)
  ```
  Delete the `else: _play_sfx_3d(spec.sfx_patch_id, muzzle_pos)`.
- **692-696 (coil alt-fire)**: the same, with `_play_weapon(&"alt_fire", muzzle_pos)`; delete the `else` branch.
- **546-547 (switch)**: replace `if _event_bus() == null: _play_sfx_2d(&"sfx_weapon_switch")` with `_play_weapon(&"equip")`.
- **734 (grenade toggle)**: `_play_weapon(&"equip")`.
- **413, 612, 743, 996 (dry fire)**: `_play_weapon(&"empty")`.
- **421**: `_play_weapon(&"charge")`.
- **719**: `_play_weapon(&"reload")`.
- **758**: `_play_sfx_3d(&"sfx_grenade_throw", origin)`.
- **821**: `_play_sfx_3d(&"sfx_grenade_thermite", safe_pos)` (through the new helper).
- **800-804 (EMP)**: **leave as is.** AudioSynthesizer's `emp_detonated` handler is the single path for the EMP blast. Do **not** add a direct play.

### 3. CyberDeckAbility.gd
- **231-235**: before the emit, add `_play_sfx_2d(&"sfx_hack_visor_on" if _visor_active else &"sfx_hack_visor_off")`. Delete the `else`.
- **514-524**: **leave as is.** The `hack_executed` signal is the single path.
- **399-497 (14× `sfx_hack_error`)**: go through the new helper. The director coalesces repeats.

### 4. ProjectileManager.gd
- **495-496 (railgun)**: WeaponRig now plays `fire` for the player. Keep this only for non-player shooters: `if not is_player: _play_sfx_3d(&"sfx_lorentz_railgun", origin)`.
- **631-635 (EMP)**: leave as is (single path via `emp_detonated`).
- **670, 1215**: `sfx_explosion` through the new helper.
- **2258-2271 (impacts)**:
  - crit → `weakpoint_crit`;
  - body → `_play_sfx_3d(&"enemy_hit_hull", pos, -7.0)`;
  - world → `_play_sfx_3d(&"impact", pos, -9.5)`.
  
  Stop using `sfx_weapon_switch`/`sfx_ui_click` as hit sounds. You can drop the 40/45 ms throttles because the director's per-id retrigger covers them.

`entities/weapons/**` and `BallisticsCommon.gd` already call AudioDirector directly. They're fine.

STATUS (Weapons C-ballistics, ProjectileManager.gd, 2026-12-07): DONE. Railgun sfx plays only for non-player shooters (`if not is_player`). `sfx_explosion` (both call sites) and all PM sfx go through one AudioDirector helper: a single play_sfx, null pos if non-finite, picks the first registry.has_id id so a retrigger-blocked play never falls through to a second id. Impacts: crit -> weakpoint_crit, body -> enemy_hit_hull -7 dB, world -> impact -9.5 dB. 40/45 ms throttles removed. No sfx_weapon_switch/ui_click anywhere in PM. NOTE: `impact` is not a registered SoundRegistry id (has_id false), so world hits fall back to `wpn_hit_world`. Verified headless: crit=[weakpoint_crit], body=[enemy_hit_hull], world=[wpn_hit_world], explosion=[wpn_explosion], one play each. Audio: register `impact` if you want that id. test_pm_regression 23/0, test_c_integration 21/0.

STATUS (Weapons H1, CyberDeckAbility.gd, 2026-12-07): DONE. The SFX helpers now target AudioDirector (`_audio()` -> /root/AudioDirector; `_play_sfx_2d(id, db)` -> `play_sfx(id, null, opts)`; `_play_sfx_3d(id, pos, db)` -> `play_sfx(id, pos, opts)`). Visor toggle: the local deck plays `sfx_hack_visor_on`/`sfx_hack_visor_off` exactly once via `_play_sfx_2d`, then `hack_mode_toggled` is emitted (has_signal guarded). The emit-else-play branch is deleted. `hack_executed` / `_present_quickhack_fx` are untouched, so it stays the single path. All `sfx_hack_error` calls go through `_play_sfx_2d` (director coalesces repeats). check-only 0 errors; test_data_cyberdeck PASS (56 checks).

STATUS (Weapons B-rig, WeaponRig.gd, 2026-12-07): DONE. Every rig-path event was checked against a FakeAudio /root/AudioDirector that counts play_weapon/play_sfx calls. Results: local shot = 1 'fire', from the behavior's predict/play_fx, never both. Slot switch = 1 'equip'. Dry fire = 1 'empty' + 1 'reload' (auto-reload). Manual reload = 1 'reload'. Textbook throw = 1 'fire'. Charge cue = 1 per charge. On a remote player's rig the host plays 0 2D equip/reload; equip and reload sfx are now gated on `_is_local_owner()`. A remote client's shot plays exactly 1 positional 'fire' on the host. `weapon_switched` is emitted on EventBus with no emit-else-play branch, and there are no emit-else-play branches left in WeaponRig. EMP detonation sound is left to the `emp_detonated` signal path. Not rig: coil alt-fire uses `BC.sfx(fire_alt)` in behaviors/projectile.gd, a single play_sfx. Tests: test_rig_hooks section D.
