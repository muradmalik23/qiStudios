# Weapons → Settings: move `hack_visor` off Tab

Foundation reports that Tab is bound to both `scoreboard` and `hack_visor`. CyberDeckAbility (Weapons) only reads the **action** `hack_visor` (`event.is_action_pressed(&"hack_visor")`). It never reads a raw key, so this is purely a default-binding change in `core/InputBootstrap.gd` (line ~49) and `project.godot` (`hack_visor={...}`), both owned by Settings.

**Proposed default:** `hack_visor` = **Y**. Y is unbound today and sits next to the other hack keys (Q execute, T cycle). The gamepad D-pad Up binding stays as it is. Please also update any HUD/tutorial hint that says "Tab" for the visor so it uses `Settings.get_action_key_text(&"hack_visor")`, and keep users' saved custom rebinds.

Weapons needs no code change. `tests/pve/weapons/test_data_cyberdeck.gd` injects the action, not the key.


STATUS: done (Settings/Controls) — `hack_visor` default is now **Y** in core/InputBootstrap.gd and project.godot. Only the physical_keycode of the hack_visor entry changed (4194306 → 89); the rest of project.godot is byte-identical. Tab stays the scoreboard key. Y wasn't a default for any other action. The gamepad binding (D-pad Up) is unchanged. Players' saved rebinds still take precedence, since ensure_actions() skips user-bound actions. Default overlaps now only skip the CONFLICT badge if the pair is on an explicit whitelist (ControlsTab.DEFAULT_ALIASES); any other overlap, like Tab scoreboard/hack_visor would have been, is flagged. NOT done: ui/HUDController.gd still hardcodes "[Tab]" visor hints at lines 87, 89, 95 and 2101. That's not a Settings-owned file; the owner should switch them to Settings.get_action_key_text(&"hack_visor").
