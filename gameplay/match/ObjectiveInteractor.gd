extends Node
## Client-side objective interaction (every peer; created by Match). No class_name:
##   const ObjectiveInteractor := preload("res://gameplay/match/ObjectiveInteractor.gd")
##
## Each frame: find the local player, look at the active objective's get_interact_points()
## ([{sub_id, pos, radius, prompt, hold}]), pick the nearest point in range and
##   * show/clear the prompt via EventBus.interaction_prompt_changed(visible, "[E]", prompt) on transitions only.
##     We only clear prompts we showed; if another system shows its own prompt while ours is up we step
##     back (stop owning) and re-show ours once theirs is hidden and we are still in range.
##   * while Input "interact" is held in range: Match.request_hold.rpc_id(1, objective_id, sub_id, true) on press,
##     false on release / leaving range / objective change / death. Offline or on the host Match.request_hold()
##     is called directly (Match should treat remote sender 0 as the local peer).
## get_hold_info() -> {active, objective_id, sub_id, prompt, progress, in_range} for the HUD progress ring.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")

const KEY_HINT: String = "[E]"
const ACTION: StringName = &"interact"

var match_node: Node = null
## Tests / special cases: force the local player node or the pressed state (-1 = read Input).
var local_player_override: Node = null
var force_pressed: int = -1

var _owns_prompt: bool = false
var _emitting: bool = false
var _foreign_prompt: bool = false
var _cur_prompt: String = ""
var _in_range: bool = false
var _cur_obj_id: StringName = &""
var _cur_sub: int = -1
var _holding: bool = false
var _hold_obj_id: StringName = &""
var _hold_sub: int = -1
var _sent_log: Array = []   # [{objective_id, sub_id, holding}] last few sends (tests/debug)


func _ready() -> void:
	if match_node == null:
		match_node = MatchUtil.get_autoload("Match")
	MatchUtil.connect_bus(&"interaction_prompt_changed", _on_prompt_changed)


func _exit_tree() -> void:
	_release_hold()
	_hide_prompt()


func _process(_delta: float) -> void:
	tick()


func tick() -> void:
	var player: Node = _find_local_player()
	var obj: Object = _active_objective()
	var best: Dictionary = {}
	if player != null and obj != null and MatchUtil.is_alive(player):
		best = _nearest_point(obj, MatchUtil.pos_of(player))
	var oid: StringName = &""
	if obj != null and obj.get("objective_id") != null:
		oid = StringName(str(obj.get("objective_id")))
	if best.is_empty():
		_in_range = false
		_cur_obj_id = &""
		_cur_sub = -1
		_release_hold()
		_hide_prompt()
		return
	var sub: int = int(best.get("sub_id", 0))
	var prompt: String = str(best.get("prompt", "Interact"))
	var target_changed: bool = (oid != _cur_obj_id or sub != _cur_sub)
	_in_range = true
	_cur_obj_id = oid
	_cur_sub = sub
	if target_changed:
		_release_hold()
	if prompt != _cur_prompt or not _owns_prompt:
		_show_prompt(prompt)
	var pressed: bool = _is_pressed()
	if pressed and not _holding:
		_send_hold(oid, sub, true)
		_holding = true
		_hold_obj_id = oid
		_hold_sub = sub
	elif not pressed and _holding:
		_release_hold()


func get_hold_info() -> Dictionary:
	var prog: float = 0.0
	var obj: Object = _active_objective()
	if obj != null and obj.get("progress") is float:
		prog = float(obj.get("progress"))
	return {
		"active": _holding,
		"objective_id": _hold_obj_id if _holding else _cur_obj_id,
		"sub_id": _hold_sub if _holding else _cur_sub,
		"prompt": _cur_prompt if _in_range else "",
		"in_range": _in_range,
		"progress": prog,
	}


func get_sent_log() -> Array:
	return _sent_log


func owns_prompt() -> bool:
	return _owns_prompt


# ---- internals -----------------------------------------------------------------------------------
func _is_pressed() -> bool:
	if force_pressed >= 0:
		return force_pressed == 1
	if not InputMap.has_action(ACTION):
		return false
	return Input.is_action_pressed(ACTION)


func _nearest_point(obj: Object, ppos: Vector3) -> Dictionary:
	if not obj.has_method(&"get_interact_points"):
		return {}
	var pts: Variant = obj.call(&"get_interact_points")
	if not (pts is Array):
		return {}
	var best: Dictionary = {}
	var best_d2: float = INF
	for p: Variant in pts:
		if not (p is Dictionary):
			continue
		var d: Dictionary = p
		if not (d.get("pos") is Vector3):
			continue
		var r: float = float(d.get("radius", 2.5))
		var d2: float = (d["pos"] as Vector3).distance_squared_to(ppos)
		if d2 <= r * r and d2 < best_d2:
			best_d2 = d2
			best = d
	return best


func _active_objective() -> Object:
	if match_node == null or not is_instance_valid(match_node):
		return null
	var v: Variant = null
	if match_node.has_method(&"get_active_objective"):
		v = match_node.call(&"get_active_objective")
	else:
		v = match_node.get("active_objective")
	if v is Object and is_instance_valid(v):
		var o: Object = v
		if o.has_method(&"is_active") and not bool(o.call(&"is_active")):
			return null
		return o
	return null


func _find_local_player() -> Node:
	if local_player_override != null and is_instance_valid(local_player_override):
		return local_player_override
	if not is_inside_tree():
		return null
	var my_id: int = multiplayer.get_unique_id() if multiplayer != null else 1
	var fallback: Node = null
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if p.has_method(&"is_local") and bool(p.call(&"is_local")):
			return p
		if MatchUtil.peer_of(p) == my_id:
			fallback = p
	return fallback


func _send_hold(oid: StringName, sub: int, holding: bool) -> void:
	_sent_log.append({"objective_id": oid, "sub_id": sub, "holding": holding})
	if _sent_log.size() > 16:
		_sent_log.pop_front()
	if match_node == null or not is_instance_valid(match_node) or not match_node.has_method(&"request_hold"):
		return
	var mp: MultiplayerAPI = multiplayer if is_inside_tree() else null
	var offline: bool = mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer
	if offline or mp.is_server():
		match_node.call(&"request_hold", oid, sub, holding)
	else:
		match_node.rpc_id(1, &"request_hold", oid, sub, holding)


func _release_hold() -> void:
	if _holding:
		_send_hold(_hold_obj_id, _hold_sub, false)
	_holding = false
	_hold_obj_id = &""
	_hold_sub = -1


func _show_prompt(text: String) -> void:
	_cur_prompt = text
	if _foreign_prompt:
		return
	_emitting = true
	MatchUtil.emit_bus(&"interaction_prompt_changed", [true, KEY_HINT, text])
	_emitting = false
	_owns_prompt = true


func _hide_prompt() -> void:
	_cur_prompt = ""
	if not _owns_prompt:
		return
	_owns_prompt = false
	if _foreign_prompt:
		return
	_emitting = true
	MatchUtil.emit_bus(&"interaction_prompt_changed", [false, KEY_HINT, ""])
	_emitting = false


func _on_prompt_changed(vis: bool, _key: String, _label: String) -> void:
	if _emitting:
		return
	if vis:
		# Someone else (the player's own interactables) took the prompt: step back.
		_foreign_prompt = true
		_owns_prompt = false
	else:
		_foreign_prompt = false
		_owns_prompt = false  # forces a re-show next tick if we are still in range
