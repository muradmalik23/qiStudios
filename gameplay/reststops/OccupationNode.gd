extends Node3D
## OccupationNode — the robot "Occupation Node" capture terminal of a rest stop (CONTRACT §2/§4, GDD §2).
## Visual: procedural terminal (pedestal, tilted state-coloured screen, gold trim, emissive base ring).
## Capture logic is ours (host-authoritative):
##   - interact(actor): starts a channel that auto-progresses while the actor stays alive within 3 m.
##   - interact_hold(actor, delta): hold-to-interact callers; progress only advances while holds keep coming.
## Hack time comes from stop.hack_time() (6 s first capture, 3 s recapture after a lost raid).

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")
const RestStopInteractable := preload("res://gameplay/reststops/RestStopInteractable.gd")
const CHANNEL_MAX_DIST: float = 3.0
const HOLD_TIMEOUT_MS: int = 350

var stop: Node = null
var _channels: Dictionary = {}  # peer -> {progress:float, hold:bool, last_ms:int}
var _label: Label3D = null
var _light: OmniLight3D = null
var _holo_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null
var _tip_mat: StandardMaterial3D = null
var _glyph: Label3D = null
const GOLD := Color(0.812, 0.725, 0.569)   # Purdue gold #CFB991
const TERMINAL_TOP: float = 2.06
const LABEL_SHOW_DIST: float = 8.0
var _client_hold_sent_ms: int = 0
var _last_visual_key: String = ""


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"occupation_node")
	if stop == null:
		stop = get_parent()
	_build_visual()
	refresh_visual()


func _build_visual() -> void:
	if get_node_or_null("Terminal") != null:
		return
	# Procedural capture terminal (polish round): plinth + column with Purdue-gold trim, a tilted head
	# whose screen glows the state colour (red occupied / gold capturing / green secured), an emissive
	# base ring and a "HOLD E" glyph on the screen. No shared scene, so nothing salmon-and-black.
	var term := Node3D.new()
	term.name = "Terminal"
	add_child(term)
	var dark := RestStopGeo.make_mat(Color(0.09, 0.1, 0.12))
	var body := RestStopGeo.make_mat(Color(0.16, 0.17, 0.2))
	body.metallic = 0.5
	body.roughness = 0.45
	var gold := RestStopGeo.make_mat(GOLD)
	gold.metallic = 0.7
	gold.roughness = 0.35
	RestStopGeo.add_box(term, Vector3(0.9, 0.12, 0.75), Vector3(0, 0.06, 0), dark, "Plinth")
	RestStopGeo.add_box(term, Vector3(0.42, 1.0, 0.32), Vector3(0, 0.62, 0), body, "BodyMesh")
	RestStopGeo.add_box(term, Vector3(0.47, 0.05, 0.37), Vector3(0, 0.3, 0), gold, "TrimLow")
	RestStopGeo.add_box(term, Vector3(0.47, 0.05, 0.37), Vector3(0, 1.06, 0), gold, "TrimHigh")
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.32, 0.04)
	head.rotation_degrees = Vector3(-28, 0, 0)
	term.add_child(head)
	RestStopGeo.add_box(head, Vector3(0.86, 0.58, 0.14), Vector3.ZERO, body, "Housing")
	for f: Array in [[Vector3(0.8, 0.04, 0.03), Vector3(0, 0.255, 0.075)], [Vector3(0.8, 0.04, 0.03), Vector3(0, -0.255, 0.075)],
			[Vector3(0.04, 0.47, 0.03), Vector3(0.38, 0, 0.075)], [Vector3(0.04, 0.47, 0.03), Vector3(-0.38, 0, 0.075)]]:
		RestStopGeo.add_box(head, f[0], f[1], gold, "Frame")
	_holo_mat = RestStopGeo.make_mat(Color(1, 0.2, 0.15), 2.2)
	RestStopGeo.add_box(head, Vector3(0.72, 0.46, 0.02), Vector3(0, 0, 0.075), _holo_mat, "HoloDisplayMesh")
	_glyph = Label3D.new()
	_glyph.name = "Glyph"
	_glyph.text = "HOLD E"
	_glyph.pixel_size = 0.003
	_glyph.font_size = 48
	_glyph.outline_size = 0
	_glyph.modulate = Color(0.06, 0.02, 0.02)
	_glyph.position = Vector3(0, 0, 0.088)
	head.add_child(_glyph)
	RestStopGeo.add_box(term, Vector3(0.05, 0.5, 0.05), Vector3(0.3, 1.75, -0.04), body, "Antenna")
	_tip_mat = RestStopGeo.make_mat(Color(1, 0.2, 0.15), 3.0)
	RestStopGeo.add_box(term, Vector3(0.09, 0.09, 0.09), Vector3(0.3, 2.02, -0.04), _tip_mat, "AntennaTip")
	var ring := MeshInstance3D.new()
	ring.name = "BaseRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.52
	tm.outer_radius = 0.6
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	_ring_mat = RestStopGeo.make_mat(Color(1, 0.2, 0.15), 2.5)
	ring.material_override = _ring_mat
	ring.position = Vector3(0, 0.025, 0)
	ring.scale = Vector3(1, 0.35, 1)
	term.add_child(ring)
	_light = OmniLight3D.new()
	_light.name = "StatusLight"
	_light.omni_range = 3.0
	_light.light_energy = 0.8
	_light.shadow_enabled = false
	_light.position = Vector3(0, 1.4, 0.5)
	term.add_child(_light)
	RestStopInteractable.make_area(term, Vector3(1.2, 2.0, 1.0), Vector3(0, 1.0, 0))
	# Status text: small, billboarded, 0.6 m above the terminal, faded out past ~9 m and only shown
	# within LABEL_SHOW_DIST of the local player (toggled at 3 Hz in _process).
	_label = Label3D.new()
	_label.name = "StatusLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.0025
	_label.font_size = 40
	_label.outline_size = 8
	_label.visibility_range_end = 9.0
	_label.visibility_range_end_margin = 1.5
	_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_label.position = Vector3(0, TERMINAL_TOP + 0.6, 0)
	_label.visible = false
	add_child(_label)


func _state() -> StringName:
	return stop.get("state") if stop != null and "state" in stop else &"occupied"


func is_capturable() -> bool:
	var st: StringName = _state()
	return st == &"occupied"


func hack_time() -> float:
	if stop != null and stop.has_method(&"hack_time"):
		return float(stop.call(&"hack_time"))
	return 6.0


## Max channel progress (seconds) over all channeling players.
func get_channel_progress() -> float:
	var best: float = 0.0
	for c: Dictionary in _channels.values():
		best = maxf(best, float(c["progress"]))
	return best


func is_channeling() -> bool:
	return not _channels.is_empty()


# ------------------------------------------------------------------------------------------------
# Host channel API
# ------------------------------------------------------------------------------------------------
func host_start_channel(peer: int) -> bool:
	if not multiplayer.is_server() or not is_capturable():
		return false
	var p: Node = RestStopGeo.find_player(self, peer)
	if p == null or not RestStopGeo.is_alive(p) or not _in_range(p):
		return false
	if not _channels.has(peer):
		_channels[peer] = {"progress": 0.0, "hold": false, "last_ms": Time.get_ticks_msec()}
		if stop != null and stop.has_method(&"on_channel_started"):
			stop.call(&"on_channel_started", peer)
	else:
		_channels[peer]["last_ms"] = Time.get_ticks_msec()
	return true


func host_hold(peer: int, delta: float) -> void:
	if not multiplayer.is_server() or not is_capturable():
		return
	if not _channels.has(peer):
		if not host_start_channel(peer):
			return
	var c: Dictionary = _channels[peer]
	c["hold"] = true
	c["last_ms"] = Time.get_ticks_msec()
	c["progress"] = float(c["progress"]) + delta
	_check_complete(peer)


func host_cancel(peer: int, _reason: StringName = &"cancel") -> void:
	_channels.erase(peer)


func host_cancel_all() -> void:
	_channels.clear()


## Host: advance auto channels (called from _physics_process; tests may call directly).
func host_tick(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if _channels.is_empty():
		return
	if not is_capturable():
		_channels.clear()
		return
	var now: int = Time.get_ticks_msec()
	for peer: int in _channels.keys():
		var c: Dictionary = _channels.get(peer, {})
		if c.is_empty():
			continue
		var p: Node = RestStopGeo.find_player(self, peer)
		if p == null or not RestStopGeo.is_alive(p) or not _in_range(p):
			_channels.erase(peer)
			continue
		if bool(c["hold"]):
			if now - int(c["last_ms"]) > HOLD_TIMEOUT_MS:
				_channels.erase(peer)
			continue
		# #21: auto channels need E held. Players with a replicated Input node (buttons bit 8 =
		# BTN_INTERACT) cancel ~300 ms after release; bots/tests without Input keep auto-progress.
		if not _interact_held(p):
			if not c.has("released_ms"):
				c["released_ms"] = now
			elif now - int(c["released_ms"]) > RELEASE_CANCEL_MS:
				_channels.erase(peer)
				continue
		else:
			c.erase("released_ms")
		c["progress"] = float(c["progress"]) + delta
		if _check_complete(peer):
			return


const RELEASE_CANCEL_MS: int = 300
const BTN_INTERACT: int = 8


func _interact_held(p: Node) -> bool:
	var inp: Node = p.get_node_or_null("Input")
	if inp == null or not ("buttons" in inp):
		return true
	return (int(inp.get("buttons")) & BTN_INTERACT) != 0


func _check_complete(peer: int) -> bool:
	if not _channels.has(peer):
		return false
	if float(_channels[peer]["progress"]) >= hack_time():
		_channels.clear()
		if stop != null and stop.has_method(&"host_on_hack_complete"):
			stop.call(&"host_on_hack_complete", peer)
		return true
	return false


func _in_range(p: Node) -> bool:
	var a: Vector3 = (p as Node3D).global_position
	var b: Vector3 = global_position
	return Vector2(a.x - b.x, a.z - b.z).length() <= CHANNEL_MAX_DIST + 0.6 and absf(a.y - b.y) < 4.0


func _physics_process(delta: float) -> void:
	host_tick(delta)


func _process(delta: float) -> void:
	_vis_acc += delta
	if _vis_acc >= 0.2:   # #27: 5 Hz
		_vis_acc = 0.0
		refresh_visual()
	_lbl_acc += delta
	if _lbl_acc >= 0.33:   # label proximity toggle, 3 Hz
		_lbl_acc = 0.0
		_update_label_visibility()


var _lbl_acc: float = 0.0


func _update_label_visibility() -> void:
	if _label == null:
		return
	var lp: Node = RestStopGeo.local_player(self)
	var show: bool = false
	if lp is Node3D and is_inside_tree():
		show = (lp as Node3D).global_position.distance_to(global_position) <= LABEL_SHOW_DIST
	if _label.visible != show:
		_label.visible = show


var _vis_acc: float = 0.0


# ------------------------------------------------------------------------------------------------
# Interaction (PlayerController contract)
# ------------------------------------------------------------------------------------------------
func interact(actor: Node = null) -> void:
	if stop != null and stop.has_method(&"on_part_interact"):
		stop.call(&"on_part_interact", &"capture", actor)
	elif multiplayer.is_server():
		host_start_channel(RestStopGeo.peer_of(actor))


func interact_hold(actor: Node, delta: float) -> void:
	if multiplayer.is_server():
		host_hold(RestStopGeo.peer_of(actor), delta)
	else:
		var now: int = Time.get_ticks_msec()
		if now - _client_hold_sent_ms > 250:
			_client_hold_sent_ms = now
			interact(actor)


func get_interaction_prompt() -> String:
	var st: StringName = _state()
	var nm: String = str(stop.get("display_name")) if stop != null and "display_name" in stop else "Rest Stop"
	match st:
		&"occupied":
			var prog: float = float(stop.get("capture_progress")) if stop != null and "capture_progress" in stop else 0.0
			if prog > 0.0:
				return "Hacking Occupation Node... %d%%" % int(prog * 100.0)
			return "Hack Occupation Node (%.0fs) — liberate %s" % [hack_time(), nm]
		&"capturing":
			return "Defend %s!" % nm
		_:
			return "%s liberated" % nm


func refresh_visual() -> void:
	var st: StringName = _state()
	var prog: float = float(stop.get("capture_progress")) if stop != null and "capture_progress" in stop else 0.0
	var key: String = "%s:%d" % [st, int(prog * 100.0)]
	if key == _last_visual_key:
		return
	_last_visual_key = key
	var col := Color(1.0, 0.2, 0.15)
	var txt: String = "OCCUPIED\nhold [E] to hack"
	match st:
		&"occupied":
			if prog > 0.0:
				txt = "HACKING %d%%" % int(prog * 100.0)
				col = Color(1.0, 0.75, 0.2)
		&"capturing":
			txt = "DEFEND! %d%%" % int(prog * 100.0)
			col = Color(1.0, 0.75, 0.2)
		&"raided":
			txt = "RAID IN PROGRESS"
			col = Color(1.0, 0.45, 0.1)
		&"closed":
			txt = "LIBERATED"
			col = Color(0.3, 0.8, 1.0)
		_:
			txt = "LIBERATED"
			col = Color(0.25, 1.0, 0.45)
	if _label != null:
		_label.text = txt
		_label.modulate = col
	if _light != null:
		_light.light_color = col
	if _holo_mat != null:
		_holo_mat.albedo_color = col
		_holo_mat.emission = col
	for m: StandardMaterial3D in [_ring_mat, _tip_mat]:
		if m != null:
			m.albedo_color = col
			m.emission = col
	if _glyph != null:
		match st:
			&"occupied":
				_glyph.text = "HACKING" if prog > 0.0 else "HOLD E"
			&"capturing":
				_glyph.text = "DEFEND"
			&"raided":
				_glyph.text = "RAID!"
			_:
				_glyph.text = "SECURED"
