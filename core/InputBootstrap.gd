class_name InputBootstrap
extends RefCounted
## Programmatic, idempotent InputMap bootstrapper mirroring project.godot [input] 1-to-1.
## Guarantees all 35 actions (33 canonical + 2 mouse-wheel) exist even in headless/CI runs.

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
	&"hack_visor": [{"type": "key", "code": KEY_TAB}],
	&"hack_execute": [{"type": "key", "code": KEY_Q}],
	&"hack_cycle": [{"type": "key", "code": KEY_T}],
	&"interact": [{"type": "key", "code": KEY_E}],
	&"vehicle_enter_exit": [{"type": "key", "code": KEY_F}],
	&"vehicle_camera_toggle": [{"type": "key", "code": KEY_V}],
	&"vehicle_horn": [{"type": "key", "code": KEY_H}],
	&"map_toggle": [{"type": "key", "code": KEY_M}],
	&"radio_toggle": [{"type": "key", "code": KEY_B}],
	&"advisor_consult": [{"type": "key", "code": KEY_K}],
	&"provost_wheel": [{"type": "key", "code": KEY_P}],
	&"pause_menu": [{"type": "key", "code": KEY_ESCAPE}],
	&"graphics_menu": [{"type": "key", "code": KEY_F2}],
}


static func ensure_actions() -> void:
	for action_key: Variant in ACTION_BINDINGS.keys():
		var action_name: StringName = action_key
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, DEFAULT_DEADZONE)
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
