extends Node
## NetEntitySync — host-authoritative transform (+ extra props) replication component.
##
## Usage (no class_name on purpose):
##   const NetEntitySync := preload("res://net/NetEntitySync.gd")
##   NetEntitySync.attach(enemy, [":hp", ":shield", ":ai_state"])   # BEFORE enemy enters the tree
##
## Tree produced:
##   target (Node3D)
##    └─ NetEntitySync (this script)      net_pos / net_yaw live here
##        └─ Sync (MultiplayerSynchronizer, root_path = "../..")
##
## Authority side (server, or offline): copies target.global_position / global_rotation.y into
## net_pos / net_yaw every physics tick (after the target's own _physics_process, because children
## process after parents). Never moves the target.
## Remote side (clients): buffers received samples and, when `drive_transform` is true, drives the
## target transform `interp_delay_ms` behind real time (lerp / lerp_angle, snap on teleports > 8 m,
## extrapolate at most 150 ms when packets are late).
## See net/ENTITY_SYNC_USAGE.md.

const COMPONENT_NAME := "NetEntitySync"
const SYNC_NAME := "Sync"
const DEFAULT_INTERVAL := 0.05
const DEFAULT_INTERP_DELAY_MS := 100

## Replicated (written on authority, read on remotes).
var net_pos: Vector3 = Vector3.ZERO
var net_yaw: float = 0.0

## Remote side: when true the component moves the target to the interpolated transform.
## Set false if the entity wants to read `get_interpolated()` and apply it itself.
@export var drive_transform: bool = true
## Extra target-relative props (":hp" style) — only used when the component is authored in a
## scene instead of created via attach(); attach() fills it too.
@export var extra_props: Array = []
@export var interval: float = DEFAULT_INTERVAL
@export var interp_delay_ms: int = DEFAULT_INTERP_DELAY_MS

var interp: Interp = Interp.new()
var _target: Node3D = null
var _sync: MultiplayerSynchronizer = null
var _have_pushed: bool = false
var _last_pushed_pos: Vector3 = Vector3.ZERO
var _last_pushed_yaw: float = 0.0


# ---------------------------------------------------------------------------------------------
# Static API
# ---------------------------------------------------------------------------------------------

## Creates (or returns the existing) NetEntitySync child on `target`, with its `Sync`
## MultiplayerSynchronizer already built. Must be called on EVERY peer before `target` enters the
## tree (e.g. inside a MultiplayerSpawner spawn_function, or the entity's _init), so the
## synchronizer exists with the same path everywhere when the spawn packet arrives.
static func attach(target: Node3D, extra: Array = [], sync_interval: float = DEFAULT_INTERVAL, delay_ms: int = DEFAULT_INTERP_DELAY_MS) -> Node:
	if target == null:
		push_error("NetEntitySync.attach: null target")
		return null
	var existing: Node = target.get_node_or_null(COMPONENT_NAME)
	if existing != null:
		return existing
	if target.is_inside_tree():
		push_warning("NetEntitySync.attach: '%s' is already inside the tree; clients may miss the synchronizer (attach before add_child / in spawn_function)" % target.name)
	var script: Script = load("res://net/NetEntitySync.gd")
	var comp: Node = script.new()
	comp.name = COMPONENT_NAME
	comp.extra_props = extra.duplicate()
	comp.interval = sync_interval
	comp.interp_delay_ms = delay_ms
	comp._build_sync()
	target.add_child(comp, true)
	return comp


## Generic helper: builds a MultiplayerSynchronizer named "Sync" whose replication config holds
## `props`. Each entry is either a String/NodePath "path:prop" (mode ALWAYS, spawn=true) or a
## Dictionary {path: String|NodePath, mode: "always"|"on_change"|"never", spawn: bool}.
## Property paths are relative to the synchronizer's root_path. By default root_path = ".." i.e.
## the caller must add the returned synchronizer as a DIRECT CHILD of `root`; pass `root_path`
## explicitly otherwise (attach() uses "../.."). `root` is accepted for API symmetry (may be null);
## props are not validated against it because entity scripts may add them later.
static func make_synchronizer(root: Node, props: Array, sync_interval: float = DEFAULT_INTERVAL, root_path: NodePath = NodePath("..")) -> MultiplayerSynchronizer:
	var cfg := SceneReplicationConfig.new()
	for entry in props:
		var path := NodePath()
		var mode: int = SceneReplicationConfig.REPLICATION_MODE_ALWAYS
		var spawn := true
		if entry is Dictionary:
			var d: Dictionary = entry
			path = NodePath(str(d.get("path", "")))
			mode = _mode_from(d.get("mode", "always"))
			spawn = bool(d.get("spawn", true))
		elif entry is String or entry is StringName or entry is NodePath:
			path = NodePath(str(entry))
		else:
			push_warning("NetEntitySync.make_synchronizer: ignoring prop entry %s" % [entry])
			continue
		if path.is_empty() or path.get_subname_count() == 0:
			push_warning("NetEntitySync.make_synchronizer: '%s' is not a 'node:property' path" % [path])
			continue
		if cfg.has_property(path):
			continue
		cfg.add_property(path)
		cfg.property_set_spawn(path, spawn)
		cfg.property_set_replication_mode(path, mode)
	var sync := MultiplayerSynchronizer.new()
	sync.name = SYNC_NAME
	sync.root_path = root_path
	sync.replication_config = cfg
	sync.replication_interval = maxf(sync_interval, 0.0)
	sync.delta_interval = maxf(sync_interval, 0.0)
	return sync


static func _mode_from(v: Variant) -> int:
	if v is int:
		return int(v)
	match str(v).to_lower():
		"on_change", "onchange", "watch", "delta":
			return SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE
		"never", "spawn", "spawn_only":
			return SceneReplicationConfig.REPLICATION_MODE_NEVER
		_:
			return SceneReplicationConfig.REPLICATION_MODE_ALWAYS


# ---------------------------------------------------------------------------------------------
# Instance
# ---------------------------------------------------------------------------------------------

func _build_sync() -> void:
	if _sync != null and is_instance_valid(_sync):
		return
	var existing := get_node_or_null(SYNC_NAME) as MultiplayerSynchronizer
	if existing != null:
		_sync = existing
		return
	var props: Array = [
		{"path": "%s:net_pos" % COMPONENT_NAME, "mode": "always", "spawn": true},
		{"path": "%s:net_yaw" % COMPONENT_NAME, "mode": "always", "spawn": true},
	]
	for p in extra_props:
		if p is Dictionary:
			var d: Dictionary = (p as Dictionary).duplicate()
			if not d.has("mode"):
				d["mode"] = "on_change"
			props.append(d)
		else:
			props.append({"path": str(p), "mode": "on_change", "spawn": true})
	_sync = make_synchronizer(null, props, interval, NodePath("../.."))
	add_child(_sync, true)


func _enter_tree() -> void:
	# Scene-authored component (not via attach): build the synchronizer now so it is present
	# on every peer before replication starts.
	_build_sync()
	_target = get_parent() as Node3D
	_mirror_authority()
	if _sync != null and not _sync.synchronized.is_connected(_on_synchronized):
		_sync.synchronized.connect(_on_synchronized)
		_sync.delta_synchronized.connect(_on_synchronized)


func _ready() -> void:
	if _target == null:
		push_warning("NetEntitySync: parent is not a Node3D; transform sync disabled")
		set_physics_process(false)
		set_process(false)
		return
	_mirror_authority()
	interp.delay_ms = interp_delay_ms
	if is_authority():
		_capture()
	else:
		_maybe_push_current(true)


## The TARGET's multiplayer authority is the source of truth. If gameplay changes it
## (set_multiplayer_authority(id, false), or after attach), mirror it onto this component and
## its Sync so the right peer writes net_* and the others interpolate. Cheap: two int reads.
func _mirror_authority() -> void:
	if _target == null:
		return
	var a := _target.get_multiplayer_authority()
	if get_multiplayer_authority() != a or (_sync != null and _sync.get_multiplayer_authority() != a):
		set_multiplayer_authority(a, true)


func is_authority() -> bool:
	if not is_inside_tree():
		return true
	if _target != null:
		return _target.get_multiplayer_authority() == multiplayer.get_unique_id()
	return multiplayer.is_server()


func get_synchronizer() -> MultiplayerSynchronizer:
	return _sync


## Remote side: the transform the entity should show now. {pos, yaw, ok}.
func get_interpolated() -> Dictionary:
	return interp.sample(Time.get_ticks_msec() - interp_delay_ms)


## Authority: force an immediate capture (e.g. right after a teleport).
func capture_now() -> void:
	if is_authority():
		_capture()


func _capture() -> void:
	if _target == null or not _target.is_inside_tree():
		return
	net_pos = _target.global_position
	net_yaw = _target.global_rotation.y


func _physics_process(_delta: float) -> void:
	_mirror_authority()
	if _target != null and is_authority():
		_capture()


func _process(_delta: float) -> void:
	_mirror_authority()
	if _target == null or is_authority():
		return
	_maybe_push_current(false)
	if not drive_transform:
		return
	var s := get_interpolated()
	if not bool(s.get("ok", false)):
		return
	_target.global_position = s["pos"]
	var r := _target.global_rotation
	r.y = float(s["yaw"])
	_target.global_rotation = r


func _on_synchronized() -> void:
	if is_authority():
		return
	_push_current()


# Spawn state and the first packets may be applied without a signal; catch value changes too.
func _maybe_push_current(_force: bool) -> void:
	if not _have_pushed:
		if net_pos == Vector3.ZERO and net_yaw == 0.0:
			return  # nothing received yet (defaults); the synchronized signal will push
		_push_current()
	elif net_pos != _last_pushed_pos or not is_equal_approx(net_yaw, _last_pushed_yaw):
		_push_current()


func _push_current() -> void:
	interp.push(Time.get_ticks_msec(), net_pos, net_yaw)
	_have_pushed = true
	_last_pushed_pos = net_pos
	_last_pushed_yaw = net_yaw


# ---------------------------------------------------------------------------------------------
# Interpolation buffer (usable standalone)
# ---------------------------------------------------------------------------------------------
class Interp extends RefCounted:
	var capacity: int = 32
	var delay_ms: int = 100
	var max_extrapolate_ms: int = 150
	var snap_distance: float = 8.0
	var _t: Array[int] = []
	var _p: Array[Vector3] = []
	var _y: Array[float] = []

	func clear() -> void:
		_t.clear()
		_p.clear()
		_y.clear()

	func size() -> int:
		return _t.size()

	## Add a sample (t in ms, monotonic). Older-than-last samples are dropped, equal t replaces.
	## A jump larger than snap_distance clears history (teleport: no sliding across the map).
	func push(t_ms: int, pos: Vector3, yaw: float) -> void:
		var n := _t.size()
		if n > 0:
			var last_t: int = _t[n - 1]
			if t_ms < last_t:
				return
			if _p[n - 1].distance_to(pos) > snap_distance:
				clear()
			elif t_ms == last_t:
				_p[n - 1] = pos
				_y[n - 1] = yaw
				return
		_t.append(t_ms)
		_p.append(pos)
		_y.append(yaw)
		while _t.size() > capacity:
			_t.pop_front()
			_p.pop_front()
			_y.pop_front()

	## Transform to show at render_t_ms (callers usually pass now - delay_ms). {pos, yaw, ok}.
	func sample(render_t_ms: int) -> Dictionary:
		var n := _t.size()
		if n == 0:
			return {"pos": Vector3.ZERO, "yaw": 0.0, "ok": false}
		if n == 1 or render_t_ms <= _t[0]:
			var i0 := 0 if render_t_ms <= _t[0] else n - 1
			return {"pos": _p[i0], "yaw": _y[i0], "ok": true}
		var last := n - 1
		if render_t_ms >= _t[last]:
			# Late packets: extrapolate along the last segment, capped.
			var dt_seg := float(_t[last] - _t[last - 1])
			var extra := float(mini(render_t_ms - _t[last], max_extrapolate_ms))
			if dt_seg <= 0.0 or extra <= 0.0 or _p[last - 1].distance_to(_p[last]) > snap_distance:
				return {"pos": _p[last], "yaw": _y[last], "ok": true}
			var k := extra / dt_seg
			var pos := _p[last] + (_p[last] - _p[last - 1]) * k
			var yaw := wrapf(_y[last] + angle_difference(_y[last - 1], _y[last]) * k, -PI, PI)
			return {"pos": pos, "yaw": yaw, "ok": true}
		# Binary search for the segment [lo, lo+1] containing render_t.
		var lo := 0
		var hi := last
		while hi - lo > 1:
			var mid := (lo + hi) >> 1
			if _t[mid] <= render_t_ms:
				lo = mid
			else:
				hi = mid
		var span := float(_t[hi] - _t[lo])
		var a := 0.0 if span <= 0.0 else clampf(float(render_t_ms - _t[lo]) / span, 0.0, 1.0)
		if _p[lo].distance_to(_p[hi]) > snap_distance:
			return {"pos": _p[hi], "yaw": _y[hi], "ok": true}
		return {"pos": _p[lo].lerp(_p[hi], a), "yaw": lerp_angle(_y[lo], _y[hi], a), "ok": true}
