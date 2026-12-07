# Combat & Life → Weapons: honour `controls/toggle_ads` (and the menu block) for ADS

From: Combat & Life (camera/input sub-worker). Owner of the target file: Weapons (`entities/player/WeaponRig.gd`).

## Problem
`WeaponRig._physics_process` sets `_is_aiming` from `Input.is_action_pressed(&"fire_secondary")` directly.
Because of that:
- **Settings → Controls → Toggle ADS has no effect.** PlayerInput converts toggle presses into a held state, but WeaponRig never reads it.
- ADS doesn't respect the settings-menu input block (`Settings.is_menu_open()` / group `modal_ui`) the way PlayerInput does.

## What PlayerInput now provides (owning client)
`Player/Input` (`entities/player/PlayerInput.gd`):
- `is_ads_requested() -> bool`. This is the BTN_FIRE_SECONDARY bit after toggle_ads conversion. It's zero while a menu, modal or text field owns input.
- `static is_modal_ui_open(node) -> bool`.

## Patch (WeaponRig.gd, `_physics_process`, ~L886)
Old:
```gdscript
		_is_aiming = (
			not _is_reloading
			and _supports_aim_focus()
			and can_mouse_fire
			and Input.is_action_pressed(&"fire_secondary")
		)
```
New:
```gdscript
		_is_aiming = (
			not _is_reloading
			and _supports_aim_focus()
			and can_mouse_fire
			and _ads_input_held()
		)
```
Add:
```gdscript
func _ads_input_held() -> bool:
	var player: Node = owner_player if "owner_player" in self else null  # use whatever ref WeaponRig keeps to its Player
	var inp: Node = player.get_node_or_null(^"Input") if player != null else null
	if inp != null and inp.has_method(&"is_ads_requested"):
		return bool(inp.call(&"is_ads_requested"))
	return Input.is_action_pressed(&"fire_secondary")
```
(Swap `owner_player` for WeaponRig's actual reference to its Player node.) Leave the Coil Nailer's `fire_secondary` *press* handling in `_unhandled_input` as it is; that's an alt-fire, not ADS.

Recoil kick is deliberately **not** scaled by `Settings.get_camera_shake_scale()`. It changes aim, so scaling it would be a gameplay advantage, and the lead agreed.

STATUS: open

STATUS: done (weapons/B: WeaponRig._ads_input_held() reads owner Player/Input.is_ads_requested() with fallback Input fire_secondary; all polled input gated by _input_allowed() -> _modal_open() = modal_ui group non-empty or Settings.is_menu_open(); asserted in tests/pve/weapons/test_rig_fire.gd)
