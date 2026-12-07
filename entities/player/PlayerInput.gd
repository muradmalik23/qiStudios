extends Node
## PlayerInput — child node "Input" of a Player.
##
## Multiplayer authority of this node = the owning peer (set by the Player root in _enter_tree from
## its name). On the owning peer it samples local devices every physics tick into a compact command.
## A client sends that command to the host over an unreliable_ordered RPC on channel 1; the host
## (which simulates every player) and the owning client (which predicts its own player) both read the
## latest command from this node.
##
## Edge-triggered actions (jump / crouch / interact / vehicle / spectate cycle) are transmitted as
## monotonically increasing press counters, so a dropped packet can never eat a jump.

const BTN_JUMP: int = 1
const BTN_SPRINT: int = 2
const BTN_CROUCH: int = 4
const BTN_INTERACT: int = 8
const BTN_FIRE_PRIMARY: int = 16
const BTN_FIRE_SECONDARY: int = 32
const BTN_RELOAD: int = 64

const SEND_HZ: float = 60.0
const MAX_COUNTER_STEP: int = 8
const PITCH_LIMIT_RAD: float = 1.5

# ---- Latest command (owner: sampled; host: received; everyone may read) ----
var move: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var pitch: float = 0.0
var buttons: int = 0
var lean: float = 0.0
var jump_count: int = 0
var crouch_count: int = 0
var interact_count: int = 0
var vehicle_count: int = 0
var seq: int = 0
var last_recv_msec: int = 0

## Set false while a menu / shop / text field owns the keyboard (pause menu, shop UI, chat).
var input_enabled: bool = true

var _debug_active: bool = false
var _send_accum: float = 0.0
var _player: Node3D = null

# Settings-driven toggle state (owning client only). When controls/toggle_crouch or
# controls/toggle_ads is on, a press flips these and the held bit sent to the host follows them.
var _crouch_toggled: bool = false
var _ads_toggled: bool = false
var _was_blocked: bool = false


func _ready() -> void:
	# Sample before the Player root simulates in the same physics frame.
	process_physics_priority = -20
	_player = get_parent() as Node3D


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	if not _debug_active:
		_sample_devices()
	seq += 1
	if multiplayer.is_server():
		return  # Host / offline: the Player reads this node directly.
	_send_accum += delta
	if _send_accum + 0.0001 >= 1.0 / SEND_HZ:
		_send_accum = 0.0
		send_input.rpc_id(1, pack())


func is_held(btn: int) -> bool:
	return (buttons & btn) != 0


## ADS request as sent to the host (honours controls/toggle_ads on the owning client).
func is_ads_requested() -> bool:
	return (buttons & BTN_FIRE_SECONDARY) != 0


func pack() -> Array:
	return [seq, move, yaw, pitch, buttons, lean, jump_count, crouch_count, interact_count, vehicle_count]


## Owning client -> host. Channel 1 keeps the input stream off the reliable lane.
@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func send_input(cmd: Array) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return  # anti-spoof: only the owning peer may drive this player
	_apply_cmd(cmd)


func _apply_cmd(cmd: Array) -> void:
	if cmd.size() < 10:
		return
	var s: int = int(cmd[0])
	if s <= seq and seq - s < 1_000_000:
		return  # stale / duplicate
	seq = s
	var mv: Variant = cmd[1]
	move = (mv as Vector2).limit_length(1.0) if (mv is Vector2 and (mv as Vector2).is_finite()) else Vector2.ZERO
	var y: float = float(cmd[2])
	yaw = wrapf(y, -PI, PI) if is_finite(y) else yaw
	var p: float = float(cmd[3])
	pitch = clampf(p, -PITCH_LIMIT_RAD, PITCH_LIMIT_RAD) if is_finite(p) else pitch
	buttons = int(cmd[4]) & 0xFF
	var ln: float = float(cmd[5])
	lean = clampf(ln, -1.0, 1.0) if is_finite(ln) else 0.0
	jump_count = _accept_counter(jump_count, int(cmd[6]))
	crouch_count = _accept_counter(crouch_count, int(cmd[7]))
	interact_count = _accept_counter(interact_count, int(cmd[8]))
	vehicle_count = _accept_counter(vehicle_count, int(cmd[9]))
	last_recv_msec = Time.get_ticks_msec()


func _accept_counter(cur: int, incoming: int) -> int:
	if incoming <= cur:
		return cur
	return cur + mini(incoming - cur, MAX_COUNTER_STEP)


func _input_allowed() -> bool:
	if not input_enabled or not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return false
	var vp: Viewport = get_viewport()
	if vp != null:
		var focus: Control = vp.gui_get_focus_owner()
		if focus != null and (focus is LineEdit or focus is TextEdit):
			return false
	if is_modal_ui_open(self):
		return false
	return true


## True while the Settings menu (or any visible node in group "modal_ui") owns input.
## Static so the camera / other local-input readers can share it. Safe without Settings.
static func is_modal_ui_open(ctx: Node) -> bool:
	if ctx == null or not ctx.is_inside_tree():
		return false
	var settings: Node = ctx.get_node_or_null(^"/root/Settings")
	if settings != null and settings.has_method(&"is_menu_open") and bool(settings.call(&"is_menu_open")):
		return true
	for n: Node in ctx.get_tree().get_nodes_in_group(&"modal_ui"):
		if not is_instance_valid(n) or not n.is_inside_tree():
			continue
		if n is CanvasItem:
			if (n as CanvasItem).is_visible_in_tree():
				return true
		else:
			return true
	return false


func _setting_bool(section: String, key: String, fallback: bool) -> bool:
	if not is_inside_tree():
		return fallback
	var settings: Node = get_node_or_null(^"/root/Settings")
	if settings == null or not settings.has_method(&"get_value"):
		return fallback
	var v: Variant = settings.call(&"get_value", section, key, fallback)
	if v == null:
		return fallback
	return bool(v)


func _sample_devices() -> void:
	var allow: bool = _input_allowed()
	if allow:
		var toggle_crouch: bool = _setting_bool("controls", "toggle_crouch", false)
		var toggle_ads: bool = _setting_bool("controls", "toggle_ads", false)
		var jump_pressed: bool = Input.is_action_just_pressed(&"jump")
		var crouch_pressed: bool = Input.is_action_just_pressed(&"crouch")
		var sprint_pressed: bool = Input.is_action_just_pressed(&"sprint")
		# Swallow presses that were already down when a menu closed (e.g. the click that closed it).
		if _was_blocked:
			jump_pressed = false
			crouch_pressed = false
			sprint_pressed = false
		# Toggle crouch: press flips; jump / sprint press stands you up (Apex/CoD convention).
		if toggle_crouch:
			if crouch_pressed:
				_crouch_toggled = not _crouch_toggled
			elif jump_pressed or sprint_pressed:
				_crouch_toggled = false
		else:
			_crouch_toggled = false
		# Toggle ADS: press flips; sprinting cancels it.
		if toggle_ads:
			if Input.is_action_just_pressed(&"fire_secondary") and not _was_blocked:
				_ads_toggled = not _ads_toggled
			elif sprint_pressed:
				_ads_toggled = false
		else:
			_ads_toggled = false
		move = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		var b: int = 0
		if Input.is_action_pressed(&"jump"):
			b |= BTN_JUMP
		if Input.is_action_pressed(&"sprint"):
			b |= BTN_SPRINT
		if (_crouch_toggled if toggle_crouch else Input.is_action_pressed(&"crouch")):
			b |= BTN_CROUCH
		if Input.is_action_pressed(&"interact"):
			b |= BTN_INTERACT
		if Input.is_action_pressed(&"fire_primary"):
			b |= BTN_FIRE_PRIMARY
		if (_ads_toggled if toggle_ads else Input.is_action_pressed(&"fire_secondary")):
			b |= BTN_FIRE_SECONDARY
		if Input.is_action_pressed(&"reload"):
			b |= BTN_RELOAD
		buttons = b
		lean = Input.get_axis(&"lean_left", &"lean_right")
		if jump_pressed:
			jump_count += 1
		if crouch_pressed:
			crouch_count += 1
		if Input.is_action_just_pressed(&"interact") and not _was_blocked:
			interact_count += 1
		if Input.is_action_just_pressed(&"vehicle_enter_exit") and not _was_blocked:
			vehicle_count += 1
		_was_blocked = false
	else:
		move = Vector2.ZERO
		buttons = 0
		lean = 0.0
		_was_blocked = true
	# Look angles come from the FP camera (mouse look rotates the body yaw + head pitch locally).
	if _player != null and is_instance_valid(_player):
		yaw = wrapf(_player.rotation.y, -PI, PI)
		var cam: Node = _player.get_node_or_null("HeadPivot/FirstPersonCamera3D")
		if cam != null and cam.has_method(&"get_pitch_rad"):
			pitch = float(cam.call(&"get_pitch_rad"))


# ---------------------------------------------------------------------------
# Test / bot hooks (also used by PlayerController.set_move_input_override)
# ---------------------------------------------------------------------------

## Drive this input from code instead of devices (works on any peer for tests; on a real client
## the host still only accepts commands from the owning peer).
func debug_set(move_vec: Vector2, held_buttons: int = 0, lean_val: float = 0.0) -> void:
	_debug_active = true
	move = move_vec.limit_length(1.0) if move_vec.is_finite() else Vector2.ZERO
	buttons = held_buttons
	lean = clampf(lean_val, -1.0, 1.0) if is_finite(lean_val) else 0.0


## Convenience for tests: hold / release Interact (revive) without touching movement.
func debug_set_buttons(interact_held: bool) -> void:
	_debug_active = true
	if interact_held:
		buttons |= BTN_INTERACT
	else:
		buttons &= ~BTN_INTERACT


func debug_press(btn: int) -> void:
	_debug_active = true
	match btn:
		BTN_JUMP:
			jump_count += 1
		BTN_CROUCH:
			crouch_count += 1
		BTN_INTERACT:
			interact_count += 1


func debug_press_vehicle() -> void:
	_debug_active = true
	vehicle_count += 1


func debug_clear() -> void:
	_debug_active = false
	move = Vector2.ZERO
	buttons = 0
	lean = 0.0


func is_debug_driven() -> bool:
	return _debug_active
