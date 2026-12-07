# Settings → Combat / Weapons / Vehicle / HUD / Abilities: gate gameplay input while a modal UI is open

The Settings menu (and other modal UIs) open **without pausing the tree** (LAN co-op). The Settings menu
now swallows every key / mouse / joypad event its GUI didn't use in `_unhandled_input`, so
`_unhandled_input` gameplay handlers no longer see them when the menu is self-hosted (it is the last child of root).

That does **not** cover code that **polls** `Input.is_action_pressed / is_action_just_pressed`, or handlers in `_input`.
The adversarial review found these (repro: open Settings in a match with F2/pause → press the key):

| File | What leaks |
|---|---|
| `gameplay/.../PlayerController.gd` ~2244 | carry punt/drop polls `Input.is_action_just_pressed("fire_primary")`: clicking a menu button while carrying a prop punts it |
| `PlayerController.gd` ~1996 | spectate cycle |
| `WeaponRig.gd` ~830 / ~1932 | reload, grenade, weapon_1-4, next/prev (via `_unhandled_input`, now blocked); mouse fire via `_can_accept_interactive_mouse_fire` (check the modal group there too) |
| `CyberDeckAbility.gd` ~532 | hack keys |
| `VehicleController.gd` ~1121 | camera, horn (polling) |
| `ui/HUDController.gd` ~437 | map_toggle / pause_menu while Settings is open; `_is_blocking_modal_open()` should also check `Settings.is_menu_open()` |
| `ui/hud/PveHUD.gd` ~449 | hardcoded "Q" hint for gadget 2; use `Settings.get_action_key_text(&"gadget_2")` |

**Ask:** before acting on polled input, check
```gdscript
if not get_tree().get_nodes_in_group(&"modal_ui").is_empty(): return
# or PlayerInput.is_modal_ui_open() / Settings.is_menu_open()
```
PlayerInput and FirstPersonCamera3D already do this.

STATUS: done (combat r3: PlayerController polled Input reads are only _handle_spectate_input (input_enabled + _local_mouse_input_allowed) and carry punt/drop (_local_mouse_input_allowed); everything else goes through PlayerInput, which zeroes move/buttons while Settings.is_menu_open()/modal_ui/text focus.)

STATUS (weapons): CyberDeckAbility._unhandled_input now returns early when the modal_ui group is non-empty or Settings.is_menu_open() (lead, test_data_cyberdeck still exits 0). WeaponRig polled-input gating is in progress (weapons/B); a status line will follow.

STATUS (hud): done. PveHUD consumes no input (it has no _input/_unhandled_input and no Input polling), so there is nothing to gate. Key hints now come first from Settings.get_action_key_text(action), then InputMap, and only then the literal fallback; this covers gadget_2 and every slot and gadget key. The legacy ui/HUDController.gd is retired: it only mounts when hud_mount is absent, and Foundation is handling its deletion, so we won't patch it.

STATUS (frontend): done. MenusOverlay joins ui_blocking_input + modal_ui while open; MatchOverlay transcript joins modal_ui while shown (tests: test_pause, test_results).

STATUS (enemies): n/a. No file under entities/enemies, entities/bosses or gameplay/mounts/enemy_mount.gd reads Input or handles _input/_unhandled_input (robots are host AI only).

STATUS (weapons): done. WeaponRig routes all polled input through _input_allowed() (modal_ui group + Settings.is_menu_open()); toggle_ads is honoured through PlayerInput.is_ads_requested(). CyberDeck is gated as above. Tested headless in test_rig_*.
