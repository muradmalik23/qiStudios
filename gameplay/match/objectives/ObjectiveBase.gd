extends Node3D
## Base class for sector objectives (no class_name: `const ObjectiveBase := preload("res://gameplay/match/objectives/ObjectiveBase.gd")`).
##
## Lifecycle (identical node path on every peer: World/Systems/Match/Sector_<id>/<objective_id>):
##   setup(id, type, sector_id, anchor, params)  -> before add_child; deterministic data only
##   _ready()                                     -> build visuals (all peers) via _build_visuals()
##   activate()                                   -> becomes the active objective (all peers; host starts logic)
##   host_tick(delta, players)                    -> host only, while active
##   get_net_state()/apply_net_state()            -> host -> clients (5 Hz via Match)
##   reset_progress()                             -> squad wipe (host; clients get it through net state)
##   cleanup()                                    -> despawn helpers (host) before queue_free
## Subclasses override the _virtual hooks; keep everything Variant-serialisable in net state.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")

signal completed(objective: Node)
signal progress_changed(objective: Node, progress: float)
signal text_changed(objective: Node, text: String)

enum ObjState { PENDING, ACTIVE, COMPLETE }

var objective_id: StringName = &""
var objective_type: StringName = &""
var sector_id: StringName = &""
var anchor: Vector3 = Vector3.ZERO          ## world position (Y snapped to ground in _ready)
var params: Dictionary = {}                  ## from SectorDefs slot + seed; e.g. {label, duration, path:[...]}
var obj_state: int = ObjState.PENDING
var progress: float = 0.0                    ## 0..1
var match_node: Node = null                  ## /root/Match
var world: Node3D = null                     ## match world root
var elapsed: float = 0.0                     ## seconds active (host)
var _last_text: String = ""


func setup(p_id: StringName, p_type: StringName, p_sector: StringName, p_anchor: Vector3, p_params: Dictionary) -> void:
	objective_id = p_id
	objective_type = p_type
	sector_id = p_sector
	anchor = p_anchor
	params = p_params.duplicate(true)
	name = String(p_id)


func _ready() -> void:
	if match_node == null:
		match_node = MatchUtil.get_autoload("Match")
	if world == null and match_node != null:
		var w: Variant = match_node.get("world")
		if w is Node3D:
			world = w
	anchor = MatchUtil.snap_to_ground(world, anchor)
	global_position = anchor
	_build_visuals()


func is_host() -> bool:
	return MatchUtil.is_server_now()


func is_active() -> bool:
	return obj_state == ObjState.ACTIVE


func is_complete() -> bool:
	return obj_state == ObjState.COMPLETE


func activate() -> void:
	if obj_state != ObjState.PENDING:
		return
	obj_state = ObjState.ACTIVE
	elapsed = 0.0
	_on_activated()
	_emit_text()


func host_tick(delta: float, players: Array) -> void:
	if obj_state != ObjState.ACTIVE:
		return
	elapsed += delta
	_host_tick(delta, players)
	_emit_text()


## Subclasses call this (host) to set progress; completes at 1.0.
func set_progress(p: float) -> void:
	var np: float = clampf(p, 0.0, 1.0)
	if np >= 0.9999:
		np = 1.0
	if np >= 1.0 and obj_state == ObjState.ACTIVE:
		progress = 1.0
		progress_changed.emit(self, progress)
		complete()
		return
	if is_equal_approx(np, progress):
		return
	progress = np
	progress_changed.emit(self, progress)


func complete() -> void:
	if obj_state == ObjState.COMPLETE:
		return
	obj_state = ObjState.COMPLETE
	progress = 1.0
	_on_completed()
	completed.emit(self)


func reset_progress() -> void:
	if obj_state == ObjState.COMPLETE:
		return
	progress = 0.0
	elapsed = 0.0
	_on_reset()
	progress_changed.emit(self, progress)


func cleanup() -> void:
	_on_cleanup()


## Display text for HUD objective line, e.g. "Hack the Turnstile Sentry  (2.1 / 4.0 s)".
func get_display_text() -> String:
	return String(params.get("label", objective_type))


## World points for markers / compass.
func get_marker_points() -> Array:
	return [anchor]


## [{sub_id:int, pos:Vector3, radius:float, prompt:String, hold:bool}] — clients show prompts, send holds.
func get_interact_points() -> Array:
	return []


## Host: a validated player is holding/releasing interact on sub_id.
func on_interact_hold(_peer_id: int, _sub_id: int, _holding: bool) -> void:
	pass


## Multiplier hint for WaveDirector budget while this objective is active (1.0 = normal).
func get_wave_pressure() -> float:
	return 1.0


## Where WaveDirector should bias spawns / enemy targets.
func get_spawn_focus() -> Vector3:
	return anchor


func get_net_state() -> Dictionary:
	var d: Dictionary = {"s": obj_state, "p": progress, "e": elapsed}
	d.merge(_get_extra_net_state(), true)
	return d


func apply_net_state(d: Dictionary) -> void:
	var prev_state: int = obj_state
	obj_state = int(d.get("s", obj_state))
	var np: float = float(d.get("p", progress))
	elapsed = float(d.get("e", elapsed))
	_apply_extra_net_state(d)
	if not is_equal_approx(np, progress):
		progress = np
		progress_changed.emit(self, progress)
	if prev_state != obj_state:
		if obj_state == ObjState.ACTIVE and prev_state == ObjState.PENDING:
			_on_activated()
		elif obj_state == ObjState.COMPLETE:
			_on_completed()
			completed.emit(self)
	_emit_text()


func _emit_text() -> void:
	var t: String = get_display_text()
	if t != _last_text:
		_last_text = t
		text_changed.emit(self, t)


# ---- virtual hooks ---------------------------------------------------------
func _build_visuals() -> void:
	pass


func _on_activated() -> void:
	pass


func _host_tick(_delta: float, _players: Array) -> void:
	pass


func _on_completed() -> void:
	pass


func _on_reset() -> void:
	pass


func _on_cleanup() -> void:
	pass


func _get_extra_net_state() -> Dictionary:
	return {}


func _apply_extra_net_state(_d: Dictionary) -> void:
	pass


# ---- helpers ---------------------------------------------------------------
func get_wave_director() -> Object:
	if match_node == null:
		return null
	var wd: Variant = match_node.get("wave_director")
	return wd if (wd is Object and is_instance_valid(wd)) else null


func announce(line_id: StringName, text: String) -> void:
	if match_node != null and match_node.has_method(&"announce"):
		match_node.call(&"announce", line_id, text)


func players_within(players: Array, center: Vector3, radius: float, alive_only: bool = true) -> Array:
	var out: Array = []
	var r2: float = radius * radius
	for p: Node in players:
		if p == null or not is_instance_valid(p):
			continue
		if alive_only and not MatchUtil.is_alive(p):
			continue
		if MatchUtil.pos_of(p).distance_squared_to(center) <= r2:
			out.append(p)
	return out
