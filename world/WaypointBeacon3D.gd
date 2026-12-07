class_name WaypointBeacon3D
extends Node3D
## Compatibility wrapper (BOILER DOWN PvE). The legacy story beacon (MissionManager routing, campaign
## missions, steam-tunnel hatch routing) has been removed. This node now just hosts one
## MatchMarker3D and exposes a tiny manual API. Match objective markers are owned by
## gameplay/match/MarkerManager.gd; this beacon stays hidden unless someone calls set_target().
##
##   beacon.set_target(pos, color, label)   # shows a gold-style sky-beam at pos (color blends the tint)
##   beacon.clear()
## Legacy members kept as harmless shims for world/PurdueOneToOneWorld.gd:
##   setup(world, player), set_suppressed(bool), is_suppressed(), refresh_target(force) -> Dictionary,
##   get_target_info() -> Dictionary, is_routed_to_hatch() -> false.

const MatchMarker3D := preload("res://gameplay/match/MatchMarker3D.gd")

const COLOR_PURDUE_GOLD: Color = Color(0.8118, 0.7255, 0.5686, 1.0)  # #CFB991
const PROXIMITY_FADE_MIN_M: float = 3.0
const PROXIMITY_FADE_MAX_M: float = 8.0

var _world: Node3D = null
var _player: Node3D = null
var _suppressed: bool = false
var _has_active_target: bool = false
var _target_world_pos: Vector3 = Vector3.ZERO
var _target_label: String = ""
var _target_color: Color = COLOR_PURDUE_GOLD
var _marker: Node3D = null


func _ready() -> void:
	_ensure_marker()
	_apply_visibility()


func _ensure_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		return
	_marker = MatchMarker3D.new()
	_marker.name = "Marker"
	add_child(_marker)
	_marker.call(&"configure", &"waypoint", &"objective", Vector3.ZERO, "")
	_marker.position = Vector3.ZERO


# ---- new API -----------------------------------------------------------------
func set_target(pos: Vector3, color: Color = COLOR_PURDUE_GOLD, label: String = "") -> void:
	if not pos.is_finite():
		clear()
		return
	_ensure_marker()
	_has_active_target = true
	_target_world_pos = pos
	_target_label = label
	_target_color = color
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	_marker.call(&"set_label", label)
	var blend: float = 0.0 if color.is_equal_approx(COLOR_PURDUE_GOLD) else 1.0
	_marker.call(&"set_color_override", Color(color.r, color.g, color.b, blend))
	_apply_visibility()


func clear() -> void:
	_has_active_target = false
	_target_label = ""
	_apply_visibility()


func get_marker() -> Node3D:
	_ensure_marker()
	return _marker


# ---- legacy shims ------------------------------------------------------------
func setup(world: Node3D, player: Node3D) -> void:
	_world = world if is_instance_valid(world) else null
	_player = player if is_instance_valid(player) else null
	_ensure_marker()
	_apply_visibility()


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	_apply_visibility()


func is_suppressed() -> bool:
	return _suppressed


func is_routed_to_hatch() -> bool:
	return false


func refresh_target(_force_update: bool = false) -> Dictionary:
	_apply_visibility()
	return get_target_info()


func get_target_info() -> Dictionary:
	return {
		"active": _has_active_target and visible,
		"world_pos": _target_world_pos,
		"raw_target_pos": _target_world_pos,
		"routed_to_hatch": false,
		"hatch_id": &"",
		"source": &"manual" if _has_active_target else &"",
		"label": _target_label,
	}


func _apply_visibility() -> void:
	visible = _has_active_target and not _suppressed
