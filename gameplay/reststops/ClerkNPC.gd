extends Node3D
## ClerkNPC — procedural low-poly clerk (apron + cap in the stop's colors) with idle bob, wave, and
## turn-to-face-nearest-player. Interact = open the shop on the interacting client (routed by RestStop).
## Barks: AudioDirector pools "clerk_<key>_<event>" (Audio team, data/audio/barks/clerks.json) when available,
## else our own shuffle bag of the stop's 8 barks (stops.json) + EventBus.bark. >= 25 s between barks per clerk,
## no repeat until all played. Chick-fil-A: first line is always "My pleasure!", the Sunday line only when closed.
## A floating subtitle Label3D shows the line for 4 s. All cosmetic + local on every peer.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")
const RestStopInteractable := preload("res://gameplay/reststops/RestStopInteractable.gd")

const BARK_MIN_GAP_MS: int = 25000
const SUBTITLE_MS: int = 4000
const GREET_RADIUS: float = 10.0
const IDLE_RADIUS: float = 16.0
const IDLE_EVERY_MS: int = 45000
const ANIM_MAX_DIST: float = 90.0
## stops.json signage.style / stop id -> Audio team pool key (audio_to_reststops_clerk_barks.md)
const AUDIO_KEYS: Dictionary = {
	"ford": "ford", "wiley": "wiley", "earhart": "earhart", "hillenbrand": "hillenbrand", "windsor": "windsor",
	"chickfila": "chickfila", "chick_fil_a": "chickfila", "starbucks": "starbucks",
	"on_the_go": "onthego", "onthego": "onthego", "petes_za": "petesza", "petesza": "petesza",
	"onebowl": "onebowl", "1bowl": "onebowl",
}

var stop: Node = null
var barks: Array = []
var audio_key: String = ""
var speaker: StringName = &"clerk"
var colors: Dictionary = {}
var is_chickfila: bool = false

var _bag: Array = []
var _last_bark_ms: int = -BARK_MIN_GAP_MS
var _first_done: bool = false
var _subtitle: Label3D = null
var _subtitle_until_ms: int = 0
var _body: Node3D = null
var _arm_r: Node3D = null
var _arm_l: Node3D = null
var _t: float = 0.0
var _wave_left: float = 0.0
var _local_near: bool = false
var _last_idle_ms: int = 0
var _anim_tick: float = 0.0
var _rng := RandomNumberGenerator.new()
var _queue_actor: WeakRef = null
var _queue_left: float = 0.0
var _queue_start: Vector3 = Vector3.ZERO
var last_bark_text: String = ""


func configure(p_stop: Node, data: Dictionary) -> void:
	stop = p_stop
	var b: Variant = data.get("barks", [])
	barks = (b as Array).duplicate() if b is Array else []
	var signage: Dictionary = data.get("signage", {}) if data.get("signage", {}) is Dictionary else {}
	colors = signage.get("colors", {}) if signage.get("colors", {}) is Dictionary else {}
	var style: String = str(signage.get("style", ""))
	var sid: String = str(data.get("id", ""))
	audio_key = str(AUDIO_KEYS.get(style, AUDIO_KEYS.get(sid, "")))
	is_chickfila = style == "chickfila" or sid.contains("chick")
	speaker = StringName("clerk_" + (audio_key if not audio_key.is_empty() else sid))
	_rng.seed = hash(sid)


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"clerk_npc")
	if stop == null:
		stop = get_parent()
	_build_body()
	if get_node_or_null("InteractArea") == null:
		# Extends toward the street (+Z) so the interact ray hits it before the counter collider.
		RestStopInteractable.make_area(self, Vector3(2.6, 2.2, 3.2), Vector3(0, 1.1, 1.3))
	_subtitle = Label3D.new()
	_subtitle.name = "Subtitle"
	_subtitle.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_subtitle.pixel_size = 0.0045
	_subtitle.font_size = 40
	_subtitle.outline_size = 12
	_subtitle.width = 900.0
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.position = Vector3(0, 2.35, 0)
	_subtitle.modulate = Color(1, 1, 0.92)
	_subtitle.visible = false
	add_child(_subtitle)
	_connect_purchase_signal()


func _build_body() -> void:
	if get_node_or_null("Body") != null:
		return
	var primary: Color = RestStopGeo.color_of(colors.get("primary", ""), Color(0.8, 0.1, 0.15))
	var secondary: Color = RestStopGeo.color_of(colors.get("secondary", ""), Color(0.95, 0.95, 0.95))
	var accent: Color = RestStopGeo.color_of(colors.get("accent", ""), Color(0.1, 0.1, 0.1))
	var skin_tones: Array = [Color(0.96, 0.8, 0.66), Color(0.78, 0.57, 0.42), Color(0.55, 0.38, 0.26), Color(0.36, 0.24, 0.16)]
	var skin: Color = skin_tones[_rng.randi() % skin_tones.size()]
	var pants := Color(0.12, 0.13, 0.16)
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	var m_pants := RestStopGeo.make_mat(pants)
	var m_shirt := RestStopGeo.make_mat(secondary)
	var m_apron := RestStopGeo.make_mat(primary)
	var m_skin := RestStopGeo.make_mat(skin)
	var m_cap := RestStopGeo.make_mat(primary)
	var m_acc := RestStopGeo.make_mat(accent)
	RestStopGeo.add_box(_body, Vector3(0.17, 0.82, 0.19), Vector3(-0.11, 0.41, 0), m_pants, "LegL")
	RestStopGeo.add_box(_body, Vector3(0.17, 0.82, 0.19), Vector3(0.11, 0.41, 0), m_pants, "LegR")
	RestStopGeo.add_box(_body, Vector3(0.2, 0.08, 0.28), Vector3(-0.11, 0.04, 0.04), m_acc, "ShoeL")
	RestStopGeo.add_box(_body, Vector3(0.2, 0.08, 0.28), Vector3(0.11, 0.04, 0.04), m_acc, "ShoeR")
	RestStopGeo.add_box(_body, Vector3(0.5, 0.66, 0.28), Vector3(0, 1.15, 0), m_shirt, "Torso")
	RestStopGeo.add_box(_body, Vector3(0.44, 0.78, 0.03), Vector3(0, 1.0, 0.155), m_apron, "Apron")
	RestStopGeo.add_box(_body, Vector3(0.2, 0.12, 0.02), Vector3(0.08, 1.1, 0.172), m_acc, "NameTag")
	RestStopGeo.add_box(_body, Vector3(0.12, 0.1, 0.12), Vector3(0, 1.52, 0), m_skin, "Neck")
	var head := MeshInstance3D.new()
	head.name = "Head"
	var sm := SphereMesh.new()
	sm.radius = 0.135
	sm.height = 0.29
	sm.radial_segments = 10
	sm.rings = 6
	head.mesh = sm
	head.material_override = m_skin
	head.position = Vector3(0, 1.69, 0)
	_body.add_child(head)
	var cap := MeshInstance3D.new()
	cap.name = "Cap"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.13
	cm.bottom_radius = 0.145
	cm.height = 0.09
	cm.radial_segments = 10
	cap.mesh = cm
	cap.material_override = m_cap
	cap.position = Vector3(0, 1.8, 0)
	_body.add_child(cap)
	RestStopGeo.add_box(_body, Vector3(0.2, 0.02, 0.14), Vector3(0, 1.765, 0.16), m_cap, "Brim")
	_arm_l = _make_arm(m_shirt, m_skin, -0.31)
	_arm_r = _make_arm(m_shirt, m_skin, 0.31)


func _make_arm(m_shirt: Material, m_skin: Material, x: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "ArmPivotL" if x < 0.0 else "ArmPivotR"
	pivot.position = Vector3(x, 1.44, 0)
	_body.add_child(pivot)
	RestStopGeo.add_box(pivot, Vector3(0.12, 0.42, 0.13), Vector3(0, -0.21, 0), m_shirt, "Upper")
	RestStopGeo.add_box(pivot, Vector3(0.1, 0.24, 0.1), Vector3(0, -0.54, 0), m_skin, "Hand")
	return pivot


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if _subtitle != null and _subtitle.visible and now > _subtitle_until_ms:
		_subtitle.visible = false
	_tick_queue(delta)
	_anim_tick += delta
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var far: bool = cam != null and cam.global_position.distance_to(global_position) > ANIM_MAX_DIST
	if _anim_tick < (0.5 if far else 0.1):   # #29: 10 Hz near, 2 Hz far
		return
	var dt: float = _anim_tick
	_anim_tick = 0.0
	_t += dt
	_animate(dt)
	_check_proximity(now)


func _animate(dt: float) -> void:
	if _body == null:
		return
	_body.position.y = sin(_t * 2.1) * 0.012
	if _arm_l != null:
		_arm_l.rotation.x = sin(_t * 1.3) * 0.06
	if _arm_r != null:
		if _wave_left > 0.0:
			_wave_left -= dt
			_arm_r.rotation = Vector3(0, 0, 2.6 + sin(_t * 12.0) * 0.35)
		else:
			_arm_r.rotation = Vector3(-sin(_t * 1.3) * 0.06, 0, lerpf(_arm_r.rotation.z, 0.0, clampf(dt * 6.0, 0.0, 1.0)))
	# Face nearest player (yaw only), else back to facing the street (+Z).
	var target_yaw: float = 0.0
	var best: float = 12.0
	for p: Node in RestStopGeo.players(self):
		var d: float = (p as Node3D).global_position.distance_to(global_position)
		if d < best:
			best = d
			var lp: Vector3 = to_local((p as Node3D).global_position)
			target_yaw = atan2(lp.x, lp.z)
	_body.rotation.y = lerp_angle(_body.rotation.y, clampf(target_yaw, -1.4, 1.4), clampf(dt * 4.0, 0.0, 1.0))


func _check_proximity(now: int) -> void:
	var lp: Node = RestStopGeo.local_player(self)
	if lp == null:
		_local_near = false
		return
	var d: float = (lp as Node3D).global_position.distance_to(global_position)
	var near: bool = d <= GREET_RADIUS
	if near and not _local_near:
		_wave_left = 1.6
		bark(&"greet")
		_last_idle_ms = now
	elif d <= IDLE_RADIUS and now - _last_idle_ms > IDLE_EVERY_MS:
		_last_idle_ms = now
		bark(&"idle")
	_local_near = near


func wave() -> void:
	_wave_left = 2.0


func _state() -> StringName:
	return stop.get("state") if stop != null and "state" in stop else &"open"


## Bark for an event: greet|idle|buy|broke|raid|captured. Returns the line shown ("" if suppressed).
func bark(event: StringName, force: bool = false) -> String:
	var now: int = Time.get_ticks_msec()
	if not force and now - _last_bark_ms < BARK_MIN_GAP_MS:
		return ""
	var closed: bool = _state() == &"closed"
	var text: String = ""
	var ad: Node = RestStopGeo.audio(self)
	var pos: Vector3 = global_position + Vector3(0, 1.7, 0)
	var used_director: bool = false
	if is_chickfila and not _first_done and not closed:
		text = _find_line("my pleasure")
		if text.is_empty():
			text = "My pleasure!"
		if ad != null and ad.has_method(&"play_voice"):
			ad.call(&"play_voice", StringName(str(speaker) + "_my_pleasure"), &"bark", 1, 3.0, text)
	elif ad != null and not audio_key.is_empty() and ad.has_method(&"bark"):
		var pool: StringName = StringName("clerk_chickfila_sunday") if (closed and is_chickfila) else StringName("clerk_%s_%s" % [audio_key, event])
		var known: bool = true
		if ad.has_method(&"has_pool"):
			known = bool(ad.call(&"has_pool", pool))
		if known:
			var tags := {"stop": str(stop.get("display_name")) if stop != null and "display_name" in stop else "", "event": str(event)}
			text = str(ad.call(&"bark", pool, speaker, pos, tags))
			used_director = ad.has_method(&"has_pool")  # trust "" as "suppressed" only from a real director
			if text.is_empty() and used_director:
				return ""
	if text.is_empty():
		text = _pick_own(closed)
		if text.is_empty():
			return ""
		if not used_director:
			RestStopGeo.emit_bus(self, &"bark", [speaker, StringName("%s_%d" % [speaker, barks.find(text)]), text, pos])
	_first_done = true
	_last_bark_ms = now
	last_bark_text = text
	_show_subtitle(text)
	return text


func _find_line(substr: String) -> String:
	for l: Variant in barks:
		if str(l).to_lower().contains(substr):
			return str(l)
	return ""


func _is_sunday_line(l: String) -> bool:
	var s: String = l.to_lower()
	return s.contains("sunday")


func _pick_own(closed: bool) -> String:
	if barks.is_empty():
		return ""
	if closed:
		for l: Variant in barks:
			if _is_sunday_line(str(l)):
				return str(l)
	if _bag.is_empty():
		for l2: Variant in barks:
			if not _is_sunday_line(str(l2)):
				_bag.append(str(l2))
		# Fisher-Yates
		for i: int in range(_bag.size() - 1, 0, -1):
			var j: int = _rng.randi_range(0, i)
			var tmp: Variant = _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = tmp
		if _bag.size() > 1 and _bag[0] == last_bark_text:
			_bag.push_back(_bag.pop_front())
	if _bag.is_empty():
		return ""
	return str(_bag.pop_front())


func _show_subtitle(text: String) -> void:
	if _subtitle == null:
		return
	_subtitle.text = text
	_subtitle.visible = true
	_subtitle_until_ms = Time.get_ticks_msec() + SUBTITLE_MS


func reset_bark_cooldown() -> void:
	_last_bark_ms = -BARK_MIN_GAP_MS


func _connect_purchase_signal() -> void:
	var sys: Node = stop.get("system") if stop != null and "system" in stop else null
	if sys == null:
		return
	var shop: Node = sys.get_node_or_null("ShopService")
	if shop != null and shop.has_signal(&"purchase_result"):
		var cb := Callable(self, &"_on_purchase_result")
		if not shop.is_connected(&"purchase_result", cb):
			shop.connect(&"purchase_result", cb)


func _on_purchase_result(peer_id: int, _item_id: StringName, ok: bool, reason: String, _bal: int) -> void:
	if peer_id != RestStopGeo.local_peer_id(self):
		return
	var lp: Node = RestStopGeo.local_player(self)
	if lp == null or (lp as Node3D).global_position.distance_to(global_position) > 20.0:
		return
	if ok:
		bark(&"buy")
	elif reason == "insufficient_funds":
		bark(&"broke")


# ------------------------------------------------------------------------------------------------
# Interaction + Chick-fil-A queue (local, cosmetic: no gameplay mutation)
# ------------------------------------------------------------------------------------------------
func interact(actor: Node = null) -> void:
	if stop != null and stop.has_method(&"on_part_interact"):
		stop.call(&"on_part_interact", &"shop", actor)


func interact_hold(actor: Node, _delta: float) -> void:
	if not has_meta(&"_held_ms") or Time.get_ticks_msec() - int(get_meta(&"_held_ms")) > 400:
		interact(actor)
	set_meta(&"_held_ms", Time.get_ticks_msec())


func is_queueing() -> bool:
	return _queue_left > 0.0


## Starts the 1.5 s queue for `actor` (local player). Calls stop.on_queue_done(actor) when finished.
func start_queue(actor: Node, sec: float) -> void:
	_queue_actor = weakref(actor) if actor != null else null
	_queue_left = sec
	_queue_start = (actor as Node3D).global_position if actor is Node3D else global_position
	_show_subtitle("You're in line... (press again: Mobile Order)")


func cancel_queue() -> void:
	_queue_left = 0.0
	_queue_actor = null


func _tick_queue(delta: float) -> void:
	if _queue_left <= 0.0:
		return
	var a: Node = _queue_actor.get_ref() as Node if _queue_actor != null else null
	if a == null or not is_instance_valid(a):
		cancel_queue()
		return
	if a is Node3D and (a as Node3D).global_position.distance_to(_queue_start) > 3.0:
		cancel_queue()
		_show_subtitle("You left the line. Bold.")
		return
	_queue_left -= delta
	if _queue_left <= 0.0:
		_queue_left = 0.0
		_queue_actor = null
		if stop != null and stop.has_method(&"on_queue_done"):
			stop.call(&"on_queue_done", a)


func get_interaction_prompt() -> String:
	if stop != null and stop.has_method(&"get_part_prompt"):
		return str(stop.call(&"get_part_prompt", &"shop"))
	return "Shop"
