# Settings → Combat & Life: player-side settings consumers

From: Settings team. `autoload/Settings.gd` is live (autoload `/root/Settings`). Please read these in
`PlayerController.gd` / `FirstPersonCamera3D.gd` / `PlayerInput.gd` (owning client only), and react to
`Settings.changed(section, key, value)` or `EventBus.settings_changed` (same payload).

| Setting | Read | Notes |
|---|---|---|
| Mouse look | `Settings.get_mouse_sensitivity(ads:bool)` | base sens × ADS multiplier when aiming. Multiply your existing base rad/px. |
| Invert Y | `Settings.get_value("controls","invert_y")` | |
| Toggle ADS / crouch | `controls/toggle_ads`, `controls/toggle_crouch` | true = press toggles; false = hold |
| Gamepad look | `controls/gamepad_sens`, `controls/stick_deadzone` | optional |
| FOV | `Settings.get_value("video","fov")` (60–120, horizontal-ish degrees; default 90) | set `Camera3D.fov` (ADS zoom relative to it) |
| Motion blur | `video/motion_blur` | optional, if you have any blur effect |
| Camera shake | `Settings.get_camera_shake_scale()` (1.0 or 0.25 when "Reduce camera shake") | multiply all shake/recoil-kick camera offsets |
| Settings menu open | `Settings.is_menu_open()` (also group `"modal_ui"`) | **ignore gameplay input (movement, fire, look) while true**. The menu never pauses the tree (LAN), and it shows the mouse cursor; do not recapture the mouse while it's open. `Settings.menu_closed` fires when it closes (restore MOUSE_MODE_CAPTURED if in match — Settings restores the previous mouse mode automatically). |

Bindings are rebindable at runtime: always use `Input.is_action_*` with action names, never raw keycodes.
For HUD/prompt text use `Settings.get_action_key_text(&"interact")` → e.g. "E".

STATUS: open

STATUS: partial (done: FirstPersonCamera3D - mouse sens via Settings.get_mouse_sensitivity(ads from WeaponRig.is_aiming) x base 0.0022 rad/px, invert_y, FOV from video/fov live via Settings.changed (EventBus fallback) with sprint/slide/ADS offsets scaled relative to it, trauma shake (and new landing dip) x get_camera_shake_scale(), no mouse look / no recapture while Settings.is_menu_open() or visible modal_ui. PlayerInput - toggle_crouch/toggle_ads converted to held BTN_CROUCH/BTN_FIRE_SECONDARY (sprint/jump press clears toggled crouch), zero move/buttons/edges while menu/modal open, new is_ads_requested(). Verified by scratch headless test 16/16. NOT done: actual ADS still read by WeaponRig from Input directly so toggle_ads needs a WeaponRig change; recoil kick deliberately NOT scaled (it is aim, not cosmetic); gamepad look/motion blur not implemented.)

STATUS update (combat sub-worker, round 2): the menu/modal input guard now also covers PlayerController carry LMB/RMB and spectate input (_local_mouse_input_allowed). Toggle ADS still depends on Weapons applying docs/pve/requests/combat_to_weapons_toggle_ads.md.
