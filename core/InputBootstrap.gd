class_name InputBootstrap
extends RefCounted
## Programmatic, idempotent InputMap bootstrapper mirroring project.godot [input] 1-to-1.
## Guarantees every gameplay action (incl. the 2 mouse-wheel actions and the loadout
## melee/gadget_1/gadget_2 actions) exists even in headless/CI runs.

const DEFAULT_DEADZONE: float = 0.2

## Maps action_name (StringName) -> Array of Dictionary specs:
##   {"type": "key", "code": Key} or {"type": "mouse", "button": MouseButton}
const ACTION_BINDINGS: Dictionary = {
	&"move_forward": [{"type": "key", "code": KEY_W}],
	&"move_back": [{"type": "key", "code": KEY_S}],
	&"move_left": [{"type": "key", "code": KEY_A}],
	&"move_right": [{"type": "key", "code": KEY_D}],
	&"jump": [{"type": "key", "code": KEY_SPACE}],
	&"vehicle_handbrake": [{"type": "key", "code": KEY_SPACE}],
	&"sprint": [{"type": "key", "code": KEY_SHIFT}],
	&"vehicle_boost": [{"type": "key", "code": KEY_SHIFT}],
	&"crouch": [
		{"type": "key", "code": KEY_CTRL},
		{"type": "key", "code": KEY_C},
	],
	&"lean_left": [
		{"type": "key", "code": KEY_Z},
		{"type": "key", "code": KEY_BRACKETLEFT},
	],
	&"lean_right": [
		{"type": "key", "code": KEY_ALT},
		{"type": "key", "code": KEY_BRACKETRIGHT},
	],
	&"fire_primary": [{"type": "mouse", "button": MOUSE_BUTTON_LEFT}],
	&"fire_secondary": [{"type": "mouse", "button": MOUSE_BUTTON_RIGHT}],
	&"reload": [{"type": "key", "code": KEY_R}],
	&"weapon_1": [{"type": "key", "code": KEY_1}],
	&"weapon_2": [{"type": "key", "code": KEY_2}],
	&"weapon_3": [{"type": "key", "code": KEY_3}],
	&"weapon_4": [{"type": "key", "code": KEY_4}],
	&"weapon_next": [{"type": "mouse", "button": MOUSE_BUTTON_WHEEL_UP}],
	&"weapon_prev": [{"type": "mouse", "button": MOUSE_BUTTON_WHEEL_DOWN}],
	&"throw_grenade": [{"type": "key", "code": KEY_G}],
	&"toggle_grenade": [{"type": "key", "code": KEY_X}],
	# 6-slot loadout (docs/pve/requests/weapons_to_settings_input_actions.md). gadget_1/gadget_2
	# intentionally share defaults with their legacy fallbacks throw_grenade/toggle_grenade
	# (Q = hack_execute and C = crouch are taken); ControlsTab doesn't flag default aliases.
	&"melee": [{"type": "key", "code": KEY_V}],
	&"gadget_1": [{"type": "key", "code": KEY_G}],
	&"gadget_2": [{"type": "key", "code": KEY_X}],
	# Y, not Tab: Tab is the scoreboard (docs/pve/requests/weapons_to_settings_hack_visor_key.md).
	&"hack_visor": [{"type": "key", "code": KEY_Y}],
	&"hack_execute": [{"type": "key", "code": KEY_Q}],
	&"hack_cycle": [{"type": "key", "code": KEY_T}],
	&"interact": [{"type": "key", "code": KEY_E}],
	# Mirrors project.godot; contextual alias of interact (E / Pad D-Down).
	&"revive": [{"type": "key", "code": KEY_E}],
	&"vehicle_enter_exit": [{"type": "key", "code": KEY_F}],
	&"vehicle_camera_toggle": [{"type": "key", "code": KEY_V}],
	&"vehicle_horn": [{"type": "key", "code": KEY_H}],
	&"map_toggle": [{"type": "key", "code": KEY_M}],
	&"radio_toggle": [{"type": "key", "code": KEY_B}],
	&"advisor_consult": [{"type": "key", "code": KEY_K}],
	&"provost_wheel": [{"type": "key", "code": KEY_P}],
	# Canonical pause/back (coordinator decision). Legacy pause_menu is kept in project.godot
	# with NO events so stale is_action_* calls don't error and Esc no longer double-fires.
	&"pause": [{"type": "key", "code": KEY_ESCAPE}],
	&"graphics_menu": [{"type": "key", "code": KEY_F2}],
}


## Default gamepad bindings (one per action = the "Gamepad" slot in Settings > Controls).
## Standard FPS layout: A jump, B crouch, X reload (only), Y next weapon, LT aim, RT fire, LB grenade/gadget 1, RB quickhack, L3 sprint,
## R3 melee, D-pad up visor / right cycle hack / left gadget 2 / down USE (interact, revive,
## enter-exit vehicle: one contextual 'use' button, whitelisted alias; 17 pad actions > 16 inputs),
## Back map, Start pause. Vehicle actions reuse A/L3/R3/LB (separate conflict context).
## Only ADDED by ensure_actions(), only if the action has no gamepad event yet, and
## never for actions the player rebound (user_bound_actions).
##   {"type": "joy_button", "button": JoyButton} or {"type": "joy_axis", "axis": JoyAxis, "dir": 1|-1}
const GAMEPAD_BINDINGS: Dictionary = {
	&"move_forward": {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "dir": -1},
	&"move_back": {"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "dir": 1},
	&"move_left": {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "dir": -1},
	&"move_right": {"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "dir": 1},
	&"jump": {"type": "joy_button", "button": JOY_BUTTON_A},
	&"crouch": {"type": "joy_button", "button": JOY_BUTTON_B},
	&"sprint": {"type": "joy_button", "button": JOY_BUTTON_LEFT_STICK},
	&"fire_primary": {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "dir": 1},
	&"fire_secondary": {"type": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "dir": 1},
	&"reload": {"type": "joy_button", "button": JOY_BUTTON_X},
	&"interact": {"type": "joy_button", "button": JOY_BUTTON_DPAD_DOWN},
	&"revive": {"type": "joy_button", "button": JOY_BUTTON_DPAD_DOWN},
	&"weapon_next": {"type": "joy_button", "button": JOY_BUTTON_Y},
	&"melee": {"type": "joy_button", "button": JOY_BUTTON_RIGHT_STICK},
	&"throw_grenade": {"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER},
	&"gadget_1": {"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER},
	&"toggle_grenade": {"type": "joy_button", "button": JOY_BUTTON_DPAD_LEFT},
	&"gadget_2": {"type": "joy_button", "button": JOY_BUTTON_DPAD_LEFT},
	&"hack_execute": {"type": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER},
	&"hack_visor": {"type": "joy_button", "button": JOY_BUTTON_DPAD_UP},
	&"hack_cycle": {"type": "joy_button", "button": JOY_BUTTON_DPAD_RIGHT},
	&"vehicle_enter_exit": {"type": "joy_button", "button": JOY_BUTTON_DPAD_DOWN},
	&"vehicle_handbrake": {"type": "joy_button", "button": JOY_BUTTON_A},
	&"vehicle_boost": {"type": "joy_button", "button": JOY_BUTTON_LEFT_STICK},
	&"vehicle_camera_toggle": {"type": "joy_button", "button": JOY_BUTTON_RIGHT_STICK},
	&"vehicle_horn": {"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER},
	&"map_toggle": {"type": "joy_button", "button": JOY_BUTTON_BACK},
	&"pause": {"type": "joy_button", "button": JOY_BUTTON_START},
}


## Actions whose events were set by the player (Settings autoload). ensure_actions()
## must never re-add default events to these, or user rebinds would silently revert.
static var user_bound_actions: Dictionary = {}


static func ensure_actions() -> void:
	for action_key: Variant in ACTION_BINDINGS.keys():
		var action_name: StringName = action_key
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, DEFAULT_DEADZONE)
		if user_bound_actions.has(action_name):
			continue
		var existing: Array[InputEvent] = InputMap.action_get_events(action_name)
		var specs: Array = ACTION_BINDINGS[action_name]
		for spec_variant: Variant in specs:
			var spec: Dictionary = spec_variant
			var kind: String = String(spec.get("type", ""))
			if kind == "key":
				var code: Key = int(spec.get("code", KEY_NONE)) as Key
				if not _has_key_event(existing, code):
					var ev := InputEventKey.new()
					ev.device = -1
					ev.keycode = KEY_NONE
					ev.physical_keycode = code
					InputMap.action_add_event(action_name, ev)
					existing.append(ev)
			elif kind == "mouse":
				var button: MouseButton = int(spec.get("button", MOUSE_BUTTON_NONE)) as MouseButton
				if not _has_mouse_event(existing, button):
					var ev := InputEventMouseButton.new()
					ev.device = -1
					ev.button_index = button
					ev.factor = 1.0
					InputMap.action_add_event(action_name, ev)
					existing.append(ev)
		_add_default_gamepad(action_name, existing)


static func _add_default_gamepad(action_name: StringName, existing: Array[InputEvent]) -> void:
	if not GAMEPAD_BINDINGS.has(action_name):
		return
	for e: InputEvent in existing:
		if e is InputEventJoypadButton or e is InputEventJoypadMotion:
			return  # already has a pad binding (project.godot / other system): keep it
	var spec: Dictionary = GAMEPAD_BINDINGS[action_name]
	var kind: String = String(spec.get("type", ""))
	if kind == "joy_button":
		var jb := InputEventJoypadButton.new()
		jb.device = -1
		jb.button_index = int(spec.get("button", JOY_BUTTON_INVALID)) as JoyButton
		InputMap.action_add_event(action_name, jb)
		existing.append(jb)
	elif kind == "joy_axis":
		var jm := InputEventJoypadMotion.new()
		jm.device = -1
		jm.axis = int(spec.get("axis", JOY_AXIS_INVALID)) as JoyAxis
		jm.axis_value = 1.0 if int(spec.get("dir", 1)) >= 0 else -1.0
		InputMap.action_add_event(action_name, jm)
		existing.append(jm)


static func get_action_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for action_key: Variant in ACTION_BINDINGS.keys():
		names.append(action_key as StringName)
	return names


static func validate_all_actions() -> Array[StringName]:
	var missing: Array[StringName] = []
	for action_key: Variant in ACTION_BINDINGS.keys():
		var action_name: StringName = action_key
		if not InputMap.has_action(action_name) or InputMap.action_get_events(action_name).is_empty():
			missing.append(action_name)
	return missing


static func has_no_qe_lean_conflict() -> bool:
	var left_events: Array[InputEvent] = InputMap.action_get_events(&"lean_left") if InputMap.has_action(&"lean_left") else []
	var right_events: Array[InputEvent] = InputMap.action_get_events(&"lean_right") if InputMap.has_action(&"lean_right") else []
	if _has_key_event(left_events, KEY_Q) or _has_key_event(left_events, KEY_E):
		return false
	if _has_key_event(right_events, KEY_Q) or _has_key_event(right_events, KEY_E):
		return false
	var hack_events: Array[InputEvent] = InputMap.action_get_events(&"hack_execute") if InputMap.has_action(&"hack_execute") else []
	var interact_events: Array[InputEvent] = InputMap.action_get_events(&"interact") if InputMap.has_action(&"interact") else []
	return _has_key_event(hack_events, KEY_Q) and _has_key_event(interact_events, KEY_E)


static func _has_key_event(events: Array[InputEvent], code: Key) -> bool:
	for ev: InputEvent in events:
		if ev is InputEventKey:
			var key_ev: InputEventKey = ev
			if key_ev.physical_keycode == code or key_ev.keycode == code:
				return true
	return false


static func _has_mouse_event(events: Array[InputEvent], button: MouseButton) -> bool:
	for ev: InputEvent in events:
		if ev is InputEventMouseButton:
			var mb_ev: InputEventMouseButton = ev
			if mb_ev.button_index == button:
				return true
	return false
