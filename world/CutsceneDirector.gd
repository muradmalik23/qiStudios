extends Node
class_name CutsceneDirector
## BOILER DOWN cutscene director (local-only; never networked).
##
## Plays the opening cinematic &"intro_boiler_down" (GDD §10). IntroSync tells every peer
## when to start; each peer plays its own copy here. Skip input belongs to IntroSync, which
## calls skip_cutscene().
##
## Engine pieces:
##   * timeline: beats -> shots (camera keys in anchor space) + absolute-time events
##   * camera:   Catmull-Rom position/look paths, eased fov, auto focus + DOF, handheld drift, shake
##   * lighting: a "dawn" preset applied over the world sun/env/sky, blended back on hand-back
##   * stage:    one Node3D root with every cosmetic actor (Witt, squad stand-ins, drones, bots...)
##   * audio:    voice lines (baked streams when present) and small procedural SFX
## Actor motion is a pure function of timeline time, so start_offset_sec is simply a seek.

signal cutscene_started(cutscene_id: StringName)
signal cutscene_finished(cutscene_id: StringName, was_skipped: bool)

const INTRO_ID := &"intro_boiler_down"

const INTRO_LINES_PATH := "res://gameplay/cinematics/IntroLines.gd"
const WITT_ACTOR_PATH := "res://gameplay/cinematics/WittActor.gd"
const STAND_IN_PATH := "res://gameplay/cinematics/SquadStandIn.gd"
const OVERLAY_PATH := "res://ui/CutsceneOverlay.gd"
const ROBOT_BUILDER_PATH := "res://procgen/RobotMeshBuilder.gd"
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"

const MAX_STEP := 0.1
const LINE_GAP := 0.18
const HANDBACK_SEC := 1.3
const ESTABLISH_SEC := 3.0
const DRAW_SEC := 1.6
const TITLE_SEC := 2.4
const TILT_SEC := 4.2
const GONG_TAIL := 0.6
const CLANG_AFTER_LINE := 3.35
const MIN_BEAT_SEC := 1.2
const TITLE_TEXT := "BOILER DOWN"
const TITLE_SUB := "Take back campus."

# ------------------------------------------------------------------ stage layout (anchor space)
# Anchor origin = Bell Tower base (world origin in PurdueOneToOneWorld). +X east, -Z north.
const TOWER_TOP := Vector3(0.0, 46.0, 0.0)
const SQUAD_SLOTS: Array[Vector3] = [
	Vector3(0.0, 0.0, 42.0), Vector3(-3.0, 0.0, 42.0), Vector3(3.0, 0.0, 42.0),
	Vector3(-6.0, 0.0, 42.0), Vector3(6.0, 0.0, 42.0),
]
const SQUAD_EYE := Vector3(0.0, 1.62, 42.0)
const WITT_MARK := Vector3(-0.3, 0.0, 39.0)
const WITT_HANDOVER_MARK := Vector3(-0.15, 0.0, 40.55)
const WITT_PATH: Array[Vector3] = [
	Vector3(-2.7, 0.0, 34.4), Vector3(-1.05, 0.0, 34.9), Vector3(-0.55, 0.0, 37.2), Vector3(-0.3, 0.0, 39.0),
]
const WITT_WALK_SPEED := 1.3
const GRATE_POS := Vector3(-0.3, 0.0, 36.9)
const SEAL_POS := Vector3(1.55, 0.0, 36.5)
const FENCE_Z := 35.6
const FENCE_X0 := -6.6
const FENCE_X1 := -1.5
const RADIO_CRATE := Vector3(-2.0, 0.0, 40.6)
const RADIO_POS := Vector3(-2.0, 0.66, 40.6)
const HOLO_CRATE := Vector3(1.2, 0.0, 39.7)
const HOLO_POS := Vector3(1.2, 1.42, 39.7)
const HOLO_WIDTH := 1.25
const SHACK_FACE_X := 25.0
const SHACK_Z0 := 17.0
const SHACK_Z1 := 31.0
const BOT_LANE_X := 21.6
## Low grassy rise east of the squad that the robots crest (centre, radii, sink depth).
const BERM_C := Vector3(19.0, 0.0, 43.0)
const BERM_R := Vector3(4.5, 1.35, 13.0)
const BERM_SINK := -0.25
# Prop groups are probed against real world collision and relocated (rotated about the squad) if
# they would intersect buildings; shots tied to a group move with it.
const SQUAD_PIVOT := Vector3(0.0, 0.0, 42.0)
const WORLD_MASK := 1   # WORLD_STATIC
const SHOT_GROUP := {"bots_track": &"shack", "shack_sign": &"shack", "robots_low": &"berm",
	"squad_react": &"berm", "draw_push": &"berm"}
const CAM_FIX_CANDIDATES: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(0.85, 0.0), Vector2(1.0, 0.5),
	Vector2(0.7, 0.0), Vector2(0.85, 0.6), Vector2(1.0, 1.2), Vector2(0.55, 0.0), Vector2(0.7, 1.2),
	Vector2(1.0, 2.5), Vector2(0.4, 0.0), Vector2(0.55, 2.0), Vector2(1.0, 4.0)]
const DRONE_COUNT := 4

const PLAYER_COLORS: Array[Color] = [
	Color(0.81, 0.69, 0.35), Color(0.78, 0.22, 0.20), Color(0.22, 0.45, 0.80),
	Color(0.25, 0.62, 0.33), Color(0.55, 0.33, 0.72),
]

# Campus dining courts for the hologram (OSM codes, fallback XZ when the loader is missing).
const DINING_COURTS: Array = [
	["FORD", Vector2(-470.0, -540.0)], ["WDCT", Vector2(-568.0, -139.0)],
	["WNDS", Vector2(-589.0, 71.0)], ["ERHT", Vector2(-923.0, 161.0)], ["PMU", Vector2(237.0, 257.0)],
]
const CAMPUS_CENTER := Vector2(-280.0, -88.0)
const CAMPUS_SPAN := 1480.0

# Built-in script used when IntroLines.gd is missing (same text as GDD §10).
const FALLBACK_SCRIPT: Array = [
	[&"witt_intro_02_radio", &"witt", 2, &"idle", true, "Is this thing on? It's analog, of course it's on."],
	[&"witt_intro_03_morning", &"witt", 3, &"dust_hands", false, "Good morning, Boilermakers. Or what passes for morning when an AI has scheduled the sunrise."],
	[&"witt_intro_04_lowdown", &"witt", 4, &"tap_holo", false, "Here's the lowdown. AURELIUS decided the best way to retain students is to never let anyone leave. It's taken every sector, every lab... and every dining court."],
	[&"witt_intro_05_even_that", &"witt", 5, &"idle", false, "Yes. Even that one. On a Sunday it would have been closed anyway, but that is beside the point."],
	[&"witt_intro_06_job", &"witt", 6, &"point", false, "Your job is to take campus back one sector at a time. Capture the dining courts, because robots don't eat but you do."],
	[&"witt_intro_07_landmarks", &"witt", 7, &"look_up", false, "The landmarks are worse. AURELIUS has turned them into \"final exams.\" The worst one is in this tower."],
	[&"witt_intro_08_together", &"witt", 8, &"point", false, "Stick together. Pick each other up. That's not a suggestion, that's the syllabus."],
	[&"witt_intro_solo_petebot", &"witt", 8, &"wave", false, "Going alone? Take Pete-Bot. He's terrible at small talk."],
	[&"witt_intro_09_slide_rule", &"witt", 9, &"hand_over", false, "Slide rule. Never needs batteries. Neither did I, until 2009."],
	[&"witt_intro_10a_office_hours", &"witt", 10, &"look_up", false, "Ah. Office hours are over. I'll be on 103.5. Whatever you do..."],
	[&"witt_intro_10b_seal", &"witt", 10, &"back_away", false, "...don't step on the seal."],
	[&"aurelius_count", &"aurelius", 11, &"", false, "ATTENTION. %s... UNENROLLED %s DETECTED."],
]
const COUNT_WORDS: Array[String] = ["ONE", "TWO", "THREE", "FOUR", "FIVE"]

# Lines whose suggested gesture is replaced by an explicitly timed one.
const GESTURE_TIMED_LINES: Array[StringName] = [&"witt_intro_03_morning", &"witt_intro_07_landmarks"]

# ------------------------------------------------------------------ state
var _world: Node = null
var _player: Node = null
var _hud: Node = null
var _overlay: Node = null
var _own_overlay: Node = null
var _camera: Camera3D = null
var _cam_attrs: CameraAttributesPractical = null

var _playing: bool = false
var _active_id: StringName = &""
var _t: float = 0.0
var _tl: Dictionary = {}
var _next_event: int = 0
var _shot_index: int = -1
var _player_count: int = 1
var _anchor: Transform3D = Transform3D.IDENTITY
var _timeline_cache: Dictionary = {}

var _stage: Node3D = null
var _witt: Node3D = null
var _witt_is_actor: bool = false
var _stand_ins: Array[Node3D] = []
var _local_stand_in: int = 0
var _drones: Array[Node3D] = []
var _drone_lights: Array[SpotLight3D] = []
var _bots: Array[Node3D] = []
var _robots: Array[Node3D] = []
var _robot_paths: Array = []
var _holo: Node3D = null
var _holo_pulse_mat: StandardMaterial3D = null
var _blink_mat: StandardMaterial3D = null
var _grate_lid: Node3D = null
var _shadow_caster: Node3D = null
var _slide_rule: Node3D = null
var _slide_rule_from: Transform3D = Transform3D.IDENTITY
var _slide_rule_state: int = 0   # 0 with Witt, 1 flying, 2 with the squad
var _targets: Dictionary = {}
var _grp_xf: Dictionary = {}       # StringName -> Transform3D (anchor space) of relocatable prop groups
var _grp_drop: Dictionary = {}     # StringName -> true when no collision-free spot was found
var _cam_fix: Dictionary = {}      # shot index -> Vector2(pull toward look, lift m) collision fix
var _cam_sight: Dictionary = {}    # shot index -> Vector2(side m, lift m) sight-line fix (world props occluding)
var _berm_hidden: bool = false     # robots placed among street props: skip the mound mesh
var _shack_facade: bool = false    # storefront dressed onto a real building facade
var _prepared_key: String = ""     # set by prepare(); play_cutscene() reuses a matching hidden stage
var _rule_in_hand: bool = false    # slide rule attached to Witt's hand for the handover

var _prev_camera: Camera3D = null
var _input_restore: Array = []      # [[node, method, value]]
var _visibility_restore: Array = [] # [[node, visible]]
var _light_snap: Array = []         # [[object, property, value, dawn_value]]
var _sky_snap: Array = []           # [[ShaderMaterial, param, value, dawn_value]]
var _sun: DirectionalLight3D = null
var _sun_basis_snap: Basis = Basis.IDENTITY
var _sun_basis_dawn: Basis = Basis.IDENTITY
var _sun_basis_set: Basis = Basis.IDENTITY   # last basis the director wrote (restore safety)
var _weather: Node = null
var _weather_auto_cycle: Variant = null
var _light_blend: float = 1.0

var _audio_root: Node = null
var _voice_players: Array[Node] = []
var _sfx_cache: Dictionary = {}


# ================================================================== public API

func setup(world: Node, player: Node = null, hud: Node = null) -> void:
	_world = world
	_player = player
	_hud = hud
	_ensure_camera()


func set_player(player: Node) -> void:
	_player = player


func set_overlay(overlay: CanvasLayer) -> void:
	_overlay = overlay


func get_cutscene_camera() -> Camera3D:
	_ensure_camera()
	return _camera


func is_playing() -> bool:
	return _playing


func get_current_shot_index() -> int:
	return _shot_index if _playing else -1


## player_count > 0 asks for that squad size; otherwise the playing/prepared size, else the live count.
func get_total_duration(id: StringName = &"", player_count: int = 0) -> float:
	var tl: Dictionary = _timeline_for(id, player_count)
	return float(tl.get("total", 0.0))


func get_shot_count(id: StringName = &"", player_count: int = 0) -> int:
	var tl: Dictionary = _timeline_for(id, player_count)
	return (tl.get("shots", []) as Array).size()


## Starts a cutscene. context: {player_count:int 1..5, start_offset_sec:float, anchor:Transform3D}.
## Unknown ids return false (old story ids are gone).
func play_cutscene(id: StringName, context: Dictionary = {}) -> bool:
	if id != INTRO_ID:
		return false
	if _playing:
		_finish(true, false)
	_ensure_camera()
	if _camera == null or not _camera.is_inside_tree():
		push_warning("CutsceneDirector: not inside the tree; cannot play %s" % id)
		return false
	_player_count = clampi(int(context.get("player_count", _count_players())), 1, 5)
	_anchor = _resolve_anchor(context)
	_prewarm_sfx()
	var reuse: bool = _prepared_key != "" and _prepared_key == _prep_key(id, _player_count, _anchor) \
			and _stage != null and is_instance_valid(_stage) and _timeline_cache.has(_player_count)
	_prepared_key = ""
	if reuse:
		_tl = _timeline_cache[_player_count]
	else:
		_tl = _build_intro_timeline(_player_count)
		_timeline_cache[_player_count] = _tl
	_active_id = id
	_playing = true
	_t = clampf(float(context.get("start_offset_sec", 0.0)), 0.0, maxf(0.0, float(_tl["total"]) - 0.05))
	_next_event = 0
	_shot_index = -1

	if reuse:
		_stage.visible = true
		_update_handback_targets()
	else:
		_build_stage()
	_take_control()
	_apply_lighting_snapshot()
	_overlay_begin()
	_seek_events(_t)
	_update_frame(0.0)
	_skip_next_delta = true
	cutscene_started.emit(id)
	return true


## Builds the stage (actors, props, collision probes, camera fixes, shot list) ahead of playback without
## touching camera, input, HUD or lighting; the stage stays hidden. play_cutscene() reuses it when the
## id, player count and anchor match (IntroSync calls this during the start lead so peers start in sync).
func prepare(id: StringName, context := {}) -> void:
	if id != INTRO_ID or _playing or not is_inside_tree():
		return
	_ensure_camera()
	_player_count = clampi(int(context.get("player_count", _count_players())), 1, 5)
	_anchor = _resolve_anchor(context)
	if _stage != null and is_instance_valid(_stage):
		_free_stage()
	_prewarm_sfx()
	_tl = _build_intro_timeline(_player_count)
	_timeline_cache[_player_count] = _tl
	_build_stage()
	_stage.visible = false
	_prepared_key = _prep_key(id, _player_count, _anchor)


## Frees a prepared-but-not-playing stage (actors, lights, props, audio players) and clears the
## prepared state. No-op while playing.
func discard_prepared() -> void:
	if _playing:
		return
	if _stage != null:
		_free_stage()
	_prepared_key = ""


func _prewarm_sfx() -> void:
	for sid: StringName in [&"bell", &"clang", &"static", &"whoosh"]:
		_sfx_stream(sid)


func _prep_key(id: StringName, pc: int, anchor: Transform3D) -> String:
	return "%s|%d|%s" % [id, pc, str(anchor)]


## Immediate skip: stops audio, frees the stage, restores camera/input/lighting, fades in from black.
func skip_cutscene() -> void:
	if not _playing:
		discard_prepared()
		return
	_finish(true, true)


## Advances playback. Also driven by _process; tests may call it directly.
func step_cutscene(delta: float) -> void:
	if not _playing or not is_finite(delta) or delta <= 0.0:
		return
	var remaining: float = minf(delta, 5.0)
	while remaining > 0.0 and _playing:
		var dt: float = minf(remaining, MAX_STEP)
		remaining -= dt
		_t += dt
		_fire_events(_t)
		if not _playing:
			return
		if _t >= float(_tl["total"]):
			_finish(false, true)
			return
		_update_frame(dt)


func _process(delta: float) -> void:
	if _playing:
		if _skip_next_delta:
			# The first frame after play_cutscene() carries the stage build time (≈1.5 s solo
			# without prepare()); clamp it so playback starts at its intended offset.
			_skip_next_delta = false
			delta = minf(delta, 1.0 / 60.0)
		step_cutscene(delta)


var _skip_next_delta: bool = false


func _exit_tree() -> void:
	if _playing:
		_finish(true, false)
	else:
		discard_prepared()


# ================================================================== playback core

func _timeline_for(id: StringName, player_count: int = 0) -> Dictionary:
	if id != &"" and id != INTRO_ID:
		return {}
	if player_count <= 0 and _playing and not _tl.is_empty():
		return _tl
	var pc: int = player_count
	if pc <= 0:
		pc = _player_count if _prepared_key != "" else _count_players()
	pc = clampi(pc, 1, 5)
	if not _timeline_cache.has(pc):
		_timeline_cache[pc] = _build_intro_timeline(pc)
	return _timeline_cache[pc]


func _update_frame(dt: float) -> void:
	_update_actors(_t, dt)
	_update_camera(_t)
	_update_lighting(_t)
	# World labels can spawn mid-cinematic (objective/waypoint tags): re-scan once a second.
	_label_scan_acc += dt
	if _label_scan_acc >= 0.5:
		_label_scan_acc = 0.0
		_hide_world_labels()


func _seek_events(t: float) -> void:
	var events: Array = _tl["events"]
	_next_event = 0
	while _next_event < events.size() and float(events[_next_event]["t"]) <= t:
		var ev: Dictionary = events[_next_event]
		match String(ev["kind"]):
			"line":
				var dur: float = float(ev["dur"])
				var into: float = t - float(ev["t"])
				if into < dur - 0.2:
					_start_line(ev, into)
			"pose", "letterbox":
				_run_event(ev)
		_next_event += 1


func _fire_events(t: float) -> void:
	var events: Array = _tl["events"]
	while _next_event < events.size() and float(events[_next_event]["t"]) <= t:
		var ev: Dictionary = events[_next_event]
		_next_event += 1
		_run_event(ev)
		if not _playing:
			return


func _run_event(ev: Dictionary) -> void:
	match String(ev["kind"]):
		"line":
			_start_line(ev, 0.0)
		"line_end":
			_overlay_call(&"clear_subtitle")
			if ev.get("speaker", &"") == &"witt" and _witt_is_actor and _witt.has_method(&"stop_talking"):
				_witt.call(&"stop_talking")
		"gesture":
			if _witt_is_actor and _witt.has_method(&"play_gesture"):
				_witt.call(&"play_gesture", ev["gesture"])
		"pose":
			for s: Node3D in _stand_ins:
				_stand_in_pose(s, ev["pose"])
		"sfx":
			_play_sfx(ev["sfx"], float(ev.get("pitch", 1.0)), float(ev.get("db", 0.0)))
		"title":
			_overlay_call(&"show_title_card", [TITLE_TEXT, TITLE_SUB, float(ev.get("dur", 3.0))])
		"letterbox":
			_overlay_call(&"show_letterbox", [bool(ev["on"]), float(ev.get("dur", 0.6))])
		"release_rule":
			_release_slide_rule()


func _start_line(ev: Dictionary, into: float) -> void:
	var line: Dictionary = ev["line"]
	var dur: float = float(ev["dur"])
	var remaining: float = maxf(0.1, dur - into)
	_overlay_call(&"show_subtitle", [String(line.get("speaker_name", "")), String(line.get("text", "")), 0.0])
	if line.get("speaker", &"") == &"witt" and _witt_is_actor and _witt.has_method(&"play_line"):
		var l2: Dictionary = line.duplicate()
		l2["start_offset"] = into
		_witt.call(&"play_line", l2)
	if into <= 0.05:
		var g: StringName = StringName(String(line.get("gesture", "")))
		if g != &"" and not GESTURE_TIMED_LINES.has(StringName(String(line.get("id", "")))) \
				and line.get("speaker", &"") == &"witt" and not bool(line.get("radio", false)):
			_run_event({"kind": "gesture", "gesture": g})
	_play_voice(line, into, remaining)


func _finish(was_skipped: bool, emit: bool = true) -> void:
	if not _playing:
		return
	var id: StringName = _active_id
	_playing = false
	_apply_shot_hides(-1)
	_stop_audio()
	if _witt_is_actor and is_instance_valid(_witt) and _witt.has_method(&"stop_talking"):
		_witt.call(&"stop_talking")
	_free_stage()
	_restore_lighting()
	_release_control()
	_overlay_end(was_skipped)
	_active_id = &""
	_shot_index = -1
	_tl = _timeline_cache.get(_player_count, {})
	if emit:
		cutscene_finished.emit(id, was_skipped)


# ================================================================== control (camera, input, avatars)

func _ensure_camera() -> void:
	if _camera != null and is_instance_valid(_camera):
		return
	_camera = Camera3D.new()
	_camera.name = "CutsceneCamera"
	_camera.near = 0.05
	_camera.far = 4000.0
	_camera.current = false
	_cam_attrs = CameraAttributesPractical.new()
	_cam_attrs.dof_blur_far_enabled = false
	_cam_attrs.dof_blur_near_enabled = false
	_camera.attributes = _cam_attrs
	add_child(_camera)


func _take_control() -> void:
	var vp: Viewport = get_viewport()
	_prev_camera = vp.get_camera_3d() if vp != null else null
	if _prev_camera == _camera:
		_prev_camera = null
	_camera.make_current()
	_input_restore.clear()
	_visibility_restore.clear()
	_layer_restore.clear()
	for p: Node in _local_players():
		if p.has_method(&"set_input_locked"):
			p.call(&"set_input_locked", true)
			_input_restore.append([p, &"set_input_locked", false])
		else:
			var inp: Node = p.get_node_or_null("Input")
			if inp != null:
				_input_restore.append([inp, &"set_process_input", inp.is_processing_input(), &"is_processing_input", false])
				_input_restore.append([inp, &"set_process_unhandled_input", inp.is_processing_unhandled_input(),
						&"is_processing_unhandled_input", false])
				_input_restore.append([inp, &"set_process", inp.is_processing(), &"is_processing", false])
				_input_restore.append([inp, &"set_physics_process", inp.is_physics_processing(), &"is_physics_processing", false])
				inp.set_process_input(false)
				inp.set_process_unhandled_input(false)
				inp.set_process(false)
				inp.set_physics_process(false)
	for p: Node in _all_players():
		for child_name: String in ["Avatar", "ViewmodelCanvasLayer"]:
			var c: Node = p.get_node_or_null(child_name)
			if c != null and "visible" in c:
				_visibility_restore.append([c, bool(c.get("visible"))])
				c.set("visible", false)
	_hide_gameplay_hud()
	_hide_ambient()


const AMBIENT_RADIUS := 60.0
const AMBIENT_NODE_NAMES: Array[String] = ["PedestrianCrowdManager", "TrafficManager"]
const AMBIENT_GROUPS: Array[StringName] = [&"pedestrian_crowd_manager", &"crowd_manager", &"traffic_manager",
	&"pedestrian", &"npc", &"ambient_npc", &"civilian", &"traffic", &"vehicle_ambient"]


## Hides + freezes client-local ambient life (student crowds, ambient traffic) and world Label3Ds near
## the stage for the duration of the cinematic; everything is restored by _release_control(). Nothing
## is freed. Crowd/traffic managers are single nodes, so their whole crowd pauses (they are cosmetic).
func _hide_ambient() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	var root: Node = _world if _world != null and is_instance_valid(_world) else tree.current_scene
	var found: Array[Node] = []
	for g: StringName in AMBIENT_GROUPS:
		for n: Node in tree.get_nodes_in_group(g):
			if not found.has(n):
				found.append(n)
	if root != null:
		for nm: String in AMBIENT_NODE_NAMES:
			var n: Node = root.find_child(nm, true, false)
			if n != null and not found.has(n):
				found.append(n)
	var centre: Vector3 = _anchor * SQUAD_PIVOT
	add_to_group(&"cinematic_playing")
	for n: Node in found:
		if _stage != null and (n == _stage or _stage.is_ancestor_of(n)) or n.is_in_group(&"player"):
			continue
		if n.has_method(&"set_cinematic_pause"):   # owner-provided API (see requests/cinematics_to_life_*)
			n.call(&"set_cinematic_pause", true, centre, AMBIENT_RADIUS)
			_input_restore.append([n, &"set_cinematic_pause", false])
			continue
		var is_manager: bool = AMBIENT_NODE_NAMES.has(String(n.name)) or n.is_in_group(&"crowd_manager") \
				or n.is_in_group(&"pedestrian_crowd_manager") or n.is_in_group(&"traffic_manager")
		if not is_manager and n is Node3D and (n as Node3D).is_inside_tree() \
				and (n as Node3D).global_position.distance_to(centre) > AMBIENT_RADIUS:
			continue
		_input_restore.append([n, &"set_process_mode", n.process_mode, &"process_mode", Node.PROCESS_MODE_DISABLED])
		n.process_mode = Node.PROCESS_MODE_DISABLED
		if "visible" in n:
			_visibility_restore.append([n, bool(n.get("visible"))])
			n.set("visible", false)
	_label_scan_acc = 0.0
	_hide_world_labels()
	if not get_tree().node_added.is_connected(_on_tree_node_added):
		get_tree().node_added.connect(_on_tree_node_added)


var _label_scan_acc: float = 0.0


## Labels spawned mid-cinematic (objective signs, waypoints) are hidden as soon as they enter the tree.
func _on_tree_node_added(n: Node) -> void:
	if _playing and n is Label3D:
		_maybe_hide_label.call_deferred(n)


func _maybe_hide_label(n: Variant) -> void:
	if not _playing or not is_instance_valid(n) or not is_inside_tree():
		return
	var lab := n as Label3D
	if lab == null or not lab.is_inside_tree():
		return
	if _stage != null and is_instance_valid(_stage) and _stage.is_ancestor_of(lab):
		return
	var d: Vector3 = lab.global_position - _anchor * SQUAD_PIVOT
	if not lab.no_depth_test and Vector2(d.x, d.z).length() > AMBIENT_RADIUS:
		return
	_cull_label(lab)


var _layer_restore: Array = []   # [[Label3D, original layers]]


## Hides a world label from every camera. Visibility alone is not enough: some owners re-set
## `visible` each frame (objective signs fade by camera distance), so the render layers are
## cleared too. Both are restored safely in _release_control().
func _cull_label(lab: Label3D) -> void:
	if lab.visible:
		_visibility_restore.append([lab, true])
		lab.visible = false
	if lab.layers != 0:
		_layer_restore.append([lab, lab.layers])
		lab.layers = 0


## World labels (rest-stop names, "[OCCUPIED]" tags, objective waypoints, ...): no_depth_test ones at
## any distance, the rest within AMBIENT_RADIUS. Scans the whole tree (some live outside the world node).
func _hide_world_labels() -> void:
	if not is_inside_tree():
		return
	var centre: Vector3 = _anchor * SQUAD_PIVOT
	var root: Node = get_tree().root
	if root != null:
		for l: Node in root.find_children("*", "Label3D", true, false):
			var lab := l as Label3D
			if lab == null or not lab.is_inside_tree() or (not lab.visible and lab.layers == 0):
				continue
			if _stage != null and _stage.is_ancestor_of(lab):
				continue
			# no_depth_test labels (rest-stop map icons, name/state tags) draw through buildings from
			# any distance, so they are hidden regardless of range.
			var d: Vector3 = lab.global_position - centre
			if not lab.no_depth_test and Vector2(d.x, d.z).length() > AMBIENT_RADIUS:
				continue
			_cull_label(lab)


## Hides the gameplay HUD (group "hud": PveHUD / HUDController) for the cinematic; restored by
## _release_control(). Front-end overlays (pause menu, results) are left alone.
func _hide_gameplay_hud() -> void:
	var huds: Array = get_tree().get_nodes_in_group(&"hud") if is_inside_tree() else []
	if _hud != null and is_instance_valid(_hud) and not huds.has(_hud):
		huds.append(_hud)
	for h: Node in huds:
		var scr: Variant = h.get_script()
		if scr is Script and String((scr as Script).resource_path).contains("/frontend/"):
			continue
		if h.has_method(&"set_cutscene_mode"):
			h.call(&"set_cutscene_mode", true)
			_input_restore.append([h, &"set_cutscene_mode", false])
		elif "visible" in h:
			_visibility_restore.append([h, bool(h.get("visible"))])
			h.set("visible", false)


func _release_control() -> void:
	if is_in_group(&"cinematic_playing"):
		remove_from_group(&"cinematic_playing")
	if is_inside_tree() and get_tree().node_added.is_connected(_on_tree_node_added):
		get_tree().node_added.disconnect(_on_tree_node_added)
	# Restore safety: only revert what still holds the value we set; if another system changed it
	# during the cinematic, leave its change alone.
	for entry: Array in _input_restore:
		var o: Variant = entry[0]
		if not is_instance_valid(o):
			continue
		var n: Node = o
		if entry.size() >= 5:
			var check: StringName = entry[3]
			var cur: Variant = n.call(check) if n.has_method(check) else n.get(check)
			if cur != entry[4]:
				continue
		n.call(entry[1], entry[2])
	_input_restore.clear()
	for entry: Array in _visibility_restore:
		var o: Variant = entry[0]
		if not is_instance_valid(o):
			continue
		var n: Node = o
		if n.get("visible") == false:
			n.set("visible", entry[1])
	_visibility_restore.clear()
	for entry: Array in _layer_restore:
		var o: Variant = entry[0]
		if is_instance_valid(o) and (o as Label3D).layers == 0:
			(o as Label3D).layers = int(entry[1])
	_layer_restore.clear()
	var target: Camera3D = _handback_camera()
	if target != null and target.is_inside_tree():
		target.make_current()
	elif _camera != null:
		_camera.current = false
	_prev_camera = null


func _all_players() -> Array[Node]:
	var out: Array[Node] = []
	if is_inside_tree():
		for n: Node in get_tree().get_nodes_in_group(&"player"):
			if n is Node3D:
				out.append(n)
	if out.is_empty() and _player != null and is_instance_valid(_player):
		out.append(_player)
	out.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	return out


func _local_players() -> Array[Node]:
	var out: Array[Node] = []
	for p: Node in _all_players():
		if not p.has_method(&"is_local") or bool(p.call(&"is_local")):
			out.append(p)
	return out


func _count_players() -> int:
	var net: Node = get_node_or_null("/root/Net")
	if net != null and "players" in net:
		var ps: Variant = net.get("players")
		if ps is Dictionary or ps is Array:
			var sz: int = (ps as Dictionary).size() if ps is Dictionary else (ps as Array).size()
			return clampi(sz, 1, 5)
	return clampi(_all_players().size(), 1, 5)


## Camera that receives control after the cutscene (and the hand-back glide target).
func _handback_camera() -> Camera3D:
	for p: Node in _local_players():
		if p.has_method(&"get_fp_camera"):
			var c: Variant = p.call(&"get_fp_camera")
			if c is Camera3D and is_instance_valid(c) and (c as Camera3D).is_inside_tree():
				return c
	if _prev_camera != null and is_instance_valid(_prev_camera) and _prev_camera.is_inside_tree():
		return _prev_camera
	return null


func _resolve_anchor(context: Dictionary) -> Transform3D:
	var a: Variant = context.get("anchor", null)
	if a is Transform3D:
		return a
	var xf := Transform3D.IDENTITY
	var w3d: Node3D = _world as Node3D
	if w3d != null and w3d.is_inside_tree():
		xf = w3d.global_transform
	# Snap the stage to the actual ground under the squad (plaza is flat; this only fixes offsets).
	var ground: float = _probe_ground(xf * SQUAD_SLOTS[0], 3.0)
	if is_finite(ground):
		xf.origin.y = ground
	return xf


func _probe_ground(at: Vector3, max_off: float) -> float:
	if not is_inside_tree():
		return NAN
	var w: World3D = get_viewport().world_3d if get_viewport() != null else null
	if w == null or w.direct_space_state == null:
		return NAN
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 20.0, at + Vector3.DOWN * 20.0)
	var exclude: Array[RID] = []
	for p: Node in _all_players():
		if p is CollisionObject3D:
			exclude.append((p as CollisionObject3D).get_rid())
	q.exclude = exclude
	var hit: Dictionary = w.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var y: float = (hit["position"] as Vector3).y
	return y if absf(y - at.y) <= max_off else NAN


# ================================================================== overlay

func _get_overlay() -> Node:
	if _overlay != null and is_instance_valid(_overlay):
		return _overlay
	if _own_overlay == null or not is_instance_valid(_own_overlay):
		if not ResourceLoader.exists(OVERLAY_PATH):
			return null
		var scr: Script = load(OVERLAY_PATH)
		if scr == null or not scr.can_instantiate():
			return null
		_own_overlay = scr.new()
		_own_overlay.name = "CutsceneOverlay"
		add_child(_own_overlay)
	return _own_overlay


func _overlay_call(method: StringName, args: Array = []) -> void:
	var ov: Node = _get_overlay()
	if ov != null and ov.has_method(method):
		ov.callv(method, args)


func _overlay_begin() -> void:
	_overlay_call(&"show_cutscene", [true])
	_overlay_call(&"clear_subtitle")


func _overlay_end(was_skipped: bool) -> void:
	_overlay_call(&"clear_subtitle")
	_overlay_call(&"reset_overlay")
	if was_skipped:
		_overlay_call(&"fade_to_black", [0.0])
		_overlay_call(&"fade_from_black", [0.5])


# ================================================================== intro timeline

func _fetch_lines(pc: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ResourceLoader.exists(INTRO_LINES_PATH):
		var scr: Script = load(INTRO_LINES_PATH)
		if scr != null:
			var got: Variant = scr.call(&"get_lines", pc)
			if got is Array:
				for v: Variant in got:
					if v is Dictionary:
						out.append(v)
	if not out.is_empty():
		return out
	for row: Array in FALLBACK_SCRIPT:
		var id: StringName = row[0]
		var text: String = row[5]
		if id == &"witt_intro_solo_petebot" and pc != 1:
			continue
		if id == &"aurelius_count":
			id = StringName("aurelius_count_%d" % pc)
			text = text % [COUNT_WORDS[pc - 1], "ENTITY" if pc == 1 else "ENTITIES"]
		var witt: bool = row[1] == &"witt"
		out.append({
			"id": id, "speaker": row[1], "speaker_name": "PROF. WITT" if witt else "AURELIUS PA",
			"text": text, "dur": maxf(1.2, float(text.split(" ", false).size()) / 2.55 + 0.4),
			"stream_path": "", "env": PackedFloat32Array(), "radio": row[4], "beat": row[2], "gesture": row[3],
		})
	return out


func _line_beat(line: Dictionary) -> int:
	if line.has("beat"):
		return int(line["beat"])
	var id: String = String(line.get("id", ""))
	if line.get("speaker", &"") == &"aurelius":
		return 11
	for pair: Array in [["radio", 2], ["morning", 3], ["lowdown", 4], ["even", 5], ["job", 6],
			["landmark", 7], ["together", 8], ["solo", 8], ["slide", 9], ["office", 10], ["seal", 10]]:
		if id.contains(pair[0]):
			return pair[1]
	return 6


## Key helper: k(t, cam_pos, look, fov). pos/look may be Vector3 or a target name (StringName);
## "po"/"lo" offsets are added to named targets. Focus defaults to |look - pos|.
static func _k(t: float, p: Variant, l: Variant, fov: float, extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"t": t, "p": p, "l": l, "fov": fov}
	d.merge(extra)
	return d


static func _shot(shot_name: String, keys: Array, opts: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"name": shot_name, "keys": keys, "w": 1.0, "ease": &"inout", "drift": 0.25, "dof": 0.0}
	d.merge(opts, true)
	return d


func _build_intro_timeline(pc: int) -> Dictionary:
	var lines: Array[Dictionary] = _fetch_lines(pc)
	var by_beat: Dictionary = {}
	for ln: Dictionary in lines:
		var b: int = _line_beat(ln)
		if not by_beat.has(b):
			by_beat[b] = []
		(by_beat[b] as Array).append(ln)
	var b10: Array = by_beat.get(10, [])
	var office: Array = b10.slice(0, 1)
	var seal: Array = b10.slice(1)

	# Picture cursor "t" and a separate dialogue cursor "line_end": beats may start their lines
	# before the cut (J-cut, negative lead) or cut away before the line ends (L-cut, negative tail).
	var tl: Dictionary = {"pc": pc, "total": 0.0, "shots": [], "events": [], "marks": {}, "shakes": [],
		"t": 0.0, "line_end": -LINE_GAP}
	var head := &"witt_head"
	var walk_len: float = _path_length(WITT_PATH) / WITT_WALK_SPEED

	# 1 — Establishing: dawn crane on the Bell Tower, drones circling, a shadow sweeps the plaza.
	_add_beat(tl, "establish", [], {"dur": ESTABLISH_SEC}, [
		_shot("establish_crane", [
			_k(0.0, Vector3(17.0, 1.4, 76.0), Vector3(19.0, 12.0, 0.0), 54.0),
			_k(0.55, Vector3(13.0, 5.5, 64.0), Vector3(15.0, 20.0, 0.0), 47.0),
			_k(1.0, Vector3(9.5, 10.0, 55.0), Vector3(11.0, 26.0, 0.0), 41.0),
		], {"drift": 0.12}),
	])
	# 2 — Radio close-up; Witt is off-screen. The line starts over the wide (J-cut) and runs on
	#     into the fence reveal (L-cut).
	_add_beat(tl, "radio", by_beat.get(2, []), {"lead": -1.2, "tail": -1.1}, [
		_shot("radio_cu", [
			_k(0.0, RADIO_POS + Vector3(0.8, 0.3, 1.05), RADIO_POS + Vector3(0.0, 0.15, 0.0), 30.0),
			_k(1.0, RADIO_POS + Vector3(0.66, 0.27, 0.85), RADIO_POS + Vector3(0.0, 0.16, 0.0), 28.0),
		], {"dof": 0.12, "drift": 0.18}),
	])
	# 3 — Witt reveal from behind the construction fence; he starts talking on his last steps.
	_add_beat(tl, "reveal", by_beat.get(3, []), {"lead": walk_len - 2.8, "tail": 0.25}, [
		_shot("reveal_wide", [
			_k(0.0, Vector3(1.5, 1.78, 45.4), &"witt_chest", 40.0, {"lo": Vector3(0.9, 0.2, 0.0)}),
			_k(1.0, Vector3(1.15, 1.74, 44.7), &"witt_chest", 38.0, {"lo": Vector3(0.7, 0.2, 0.0)}),
		], {"secs": walk_len - 0.6}),
		_shot("reveal_medium", [
			_k(0.0, Vector3(1.75, 1.6, 42.3), &"witt_chest", 34.0, {"lo": Vector3(0.62, 0.22, 0.0)}),
			_k(1.0, Vector3(1.2, 1.62, 41.55), &"witt_chest", 31.0, {"lo": Vector3(0.5, 0.25, 0.0)}),
		], {"dof": 0.05}),
	])
	# 4 — "Here's the lowdown": OTS, Witt with the hologram, then the map insert (dining courts pulse)
	#     while his line keeps running.
	_add_beat(tl, "holo", by_beat.get(4, []), {"tail": 0.1}, [
		_shot("lowdown_ots", [
			_k(0.0, Vector3(1.85, 1.76, 43.55), head, 34.0, {"lo": Vector3(-0.22, -0.1, 0.0)}),
			_k(1.0, Vector3(1.7, 1.75, 43.25), head, 32.0, {"lo": Vector3(-0.2, -0.1, 0.0)}),
		], {"secs": 3.6, "dof": 0.03}),
		_shot("lowdown_holo_two", [
			_k(0.0, Vector3(2.45, 1.52, 41.75), Vector3(0.35, 1.5, 39.3), 36.0),
			_k(1.0, Vector3(2.2, 1.56, 41.4), Vector3(0.3, 1.52, 39.3), 34.0),
		], {"w": 0.4, "dof": 0.04}),
		_shot("holo_insert", [
			_k(0.0, HOLO_POS + Vector3(0.1, 0.88, 1.4), HOLO_POS + Vector3(0.0, 0.02, 0.0), 36.0),
			_k(1.0, HOLO_POS + Vector3(-0.22, 0.74, 1.18), HOLO_POS + Vector3(-0.04, 0.03, 0.0), 33.0),
		], {"w": 0.6, "dof": 0.025, "drift": 0.15}),
	])
	# 5 — Hard cut: delivery bots roll past the closed Chick-fil-A; "Even that one" over the sign.
	var shack_c := Vector3(SHACK_FACE_X, 0.0, (SHACK_Z0 + SHACK_Z1) * 0.5)
	_add_beat(tl, "bots", by_beat.get(5, []), {"lead": 0.45, "tail": -0.5}, [
		_shot("bots_track", [
			_k(0.0, Vector3(14.2, 0.7, 17.2), Vector3(SHACK_FACE_X, 2.2, 20.0), 40.0),
			_k(1.0, Vector3(14.2, 0.78, 22.6), Vector3(SHACK_FACE_X, 2.4, 25.4), 38.0),
		], {"w": 0.55, "ease": &"linear", "drift": 0.3}),
		_shot("shack_sign", [
			_k(0.0, Vector3(14.6, 1.9, shack_c.z - 4.8), Vector3(SHACK_FACE_X, 2.65, shack_c.z - 0.4), 38.0),
			_k(1.0, Vector3(15.2, 1.95, shack_c.z - 4.0), Vector3(SHACK_FACE_X, 2.75, shack_c.z - 0.2), 35.0),
		], {"w": 0.45, "drift": 0.2}),
	])
	# 6 — "Your job": slow arcing two-shot, then low-angle Witt pointing with the tower behind.
	_add_beat(tl, "job", by_beat.get(6, []), {"tail": 0.0}, [
		_shot("job_arc", [
			_k(0.0, Vector3(6.6, 1.7, 42.2), Vector3(-0.9, 1.4, 40.5), 40.0),
			_k(1.0, Vector3(5.8, 1.95, 38.0), Vector3(-0.9, 1.45, 40.2), 36.0),
		], {"w": 0.55}),
		_shot("job_low", [
			_k(0.0, Vector3(1.0, 1.12, 41.1), head, 32.0, {"lo": Vector3(0.35, 0.1, 0.0)}),
			_k(1.0, Vector3(0.85, 1.16, 40.8), head, 31.0, {"lo": Vector3(0.32, 0.12, 0.0)}),
		], {"w": 0.45, "dof": 0.05}),
	])
	# 7 — Grim close-up, then tilt up the tower on "...in this tower"; the bell gongs at the top.
	_add_beat(tl, "grim", by_beat.get(7, []), {"tail": GONG_TAIL}, [
		_shot("grim_cu", [
			_k(0.0, Vector3(0.38, 1.63, 40.65), head, 28.0, {"lo": Vector3(0.14, 0.0, 0.0)}),
			_k(1.0, Vector3(0.26, 1.64, 40.32), head, 27.0, {"lo": Vector3(0.12, 0.0, 0.0)}),
		], {"dof": 0.1, "drift": 0.15}),
		_shot("tower_tilt", [
			_k(0.0, Vector3(0.95, 1.2, 41.2), head, 34.0, {"lo": Vector3(0.0, 0.1, 0.0)}),
			_k(0.3, Vector3(0.9, 1.05, 41.4), Vector3(-0.1, 6.0, 30.0), 38.0),
			_k(1.0, Vector3(0.8, 0.9, 41.7), TOWER_TOP + Vector3(0.0, -2.0, 0.0), 42.0),
		], {"secs": TILT_SEC, "ease": &"inout", "drift": 0.1}),
	])
	# 8 — "Stick together": reverse dolly along the squad over Witt's shoulder (+ solo Pete-Bot line).
	#     Same shot count for every squad size (get_shot_count() is asked before play).
	var b8: Array = by_beat.get(8, [])
	var shots8: Array = [
		_shot("together_reverse", [
			_k(0.0, Vector3(-1.25, 1.78, 37.4), Vector3(1.2, 1.4, 42.0), 38.0),
			_k(1.0, Vector3(0.7, 1.74, 37.3), Vector3(-0.6, 1.4, 42.0), 38.0),
		], {"ease": &"inout", "drift": 0.2}),
	]
	var witt_cu := [
		_k(0.0, Vector3(1.35, 1.6, 41.35), head, 36.0, {"lo": Vector3(-0.3, -0.15, 0.0)}),
		_k(1.0, Vector3(1.25, 1.6, 41.1), head, 35.0, {"lo": Vector3(-0.3, -0.15, 0.0)}),
	]
	if b8.size() > 1:
		shots8.append(_shot("solo_wave", witt_cu, {"secs": float((b8[1] as Dictionary).get("dur", 3.0)) + 0.2}))
	else:
		shots8.append(_shot("together_witt", witt_cu, {"w": 0.4, "dof": 0.05}))
	_add_beat(tl, "together", b8, {"tail": -0.7}, shots8)
	# 9 — Handover insert of the Slide-Rule (gesture runs from the line start).
	_add_beat(tl, "handover", by_beat.get(9, []), {"lead": 0.1, "tail": 0.15, "min_after_line": 3.0}, [
		_shot("handover_side", [
			_k(0.0, Vector3(2.45, 1.5, 41.0), Vector3(-0.05, 1.42, 41.25), 36.0),
			_k(1.0, Vector3(2.2, 1.48, 41.2), Vector3(-0.05, 1.4, 41.35), 34.0),
		], {"dof": 0.07, "hide_tagged": true}),
	])
	# 10a — Drones swing in with spotlights; "Office hours are over."
	_add_beat(tl, "drones", office, {"lead": 0.35, "tail": 0.0}, [
		_shot("drones_low", [
			_k(0.0, Vector3(1.6, 0.55, 46.0), Vector3(0.0, 6.0, 35.5), 52.0),
			_k(1.0, Vector3(1.25, 0.62, 45.3), Vector3(0.0, 4.6, 36.5), 48.0),
		], {"w": 0.45, "ease": &"out", "drift": 0.3}),
		_shot("witt_lookup", [
			_k(0.0, Vector3(0.85, 1.32, 41.45), head, 34.0, {"lo": Vector3(0.25, 0.25, 0.0)}),
			_k(1.0, Vector3(0.75, 1.3, 41.3), head, 33.0, {"lo": Vector3(0.25, 0.28, 0.0)}),
		], {"w": 0.55, "dof": 0.05}),
	])
	# 10b — Witt backs into the steam-tunnel grate by the brass seal and sinks; we cut to the
	#       robots just before the lid clangs shut (sound bridge).
	_add_beat(tl, "grate", seal, {"lead": 0.0, "tail": -99.0, "min_after_line": CLANG_AFTER_LINE - 0.75}, [
		_shot("grate_wide", [
			_k(0.0, Vector3(4.2, 1.7, 39.2), Vector3(-0.3, 1.15, 37.0), 40.0),
			_k(1.0, Vector3(3.9, 1.5, 38.95), Vector3(-0.3, 0.6, 36.9), 38.0),
		], {"drift": 0.2}),
	])
	# 11 — Robots crest the rise (low telephoto) under the AURELIUS PA count; squad reaction.
	_add_beat(tl, "robots", by_beat.get(11, []), {"lead": 0.3, "tail": -1.25}, [
		_shot("robots_low", [
			_k(0.0, Vector3(5.0, 0.6, 44.5), Vector3(19.0, 1.9, 45.0), 32.0),
			_k(1.0, Vector3(5.3, 0.66, 44.3), Vector3(19.0, 2.1, 45.0), 30.0),
		], {"w": 0.62, "ease": &"linear", "drift": 0.25}),
		_shot("squad_react", [
			_k(0.0, Vector3(5.5, 1.0, 41.0), Vector3(0.0, 1.5, 42.2), 42.0),
			_k(1.0, Vector3(5.2, 0.95, 41.3), Vector3(0.0, 1.55, 42.2), 40.0),
		], {"w": 0.38, "drift": 0.3}),
	])
	# 12 — Squad draws as the PA finishes; BOILER DOWN title card.
	var draw_start: float = float(tl["t"])
	_add_beat(tl, "draw", [], {"dur": DRAW_SEC}, [
		_shot("draw_push", [
			_k(0.0, Vector3(-4.5, 1.8, 44.8), Vector3(16.0, 1.3, 41.5), 44.0),
			_k(1.0, Vector3(-3.4, 1.7, 44.4), Vector3(16.0, 1.3, 41.5), 40.0),
		], {"ease": &"out", "drift": 0.15}),
	])
	# 13 — Smooth hand-back to the gameplay camera (title card fades out over its start).
	_add_beat(tl, "handback", [], {"dur": HANDBACK_SEC}, [
		_shot("handback", [
			_k(0.0, Vector3(-3.4, 1.7, 44.4), Vector3(16.0, 1.3, 41.5), 40.0),
			_k(1.0, &"fp_pos", &"fp_look", 0.0, {"fov_target": &"fp_fov"}),
		], {"ease": &"inout", "drift": 0.0, "cut_in": false}),
	])
	tl["total"] = maxf(float(tl["t"]), float(tl["line_end"]) + 0.3)

	# ---------------------------------------------------------- timed actions (non-line events)
	var m: Dictionary = tl["marks"]
	var ev: Array = tl["events"]
	ev.append({"t": 0.0, "kind": "letterbox", "on": true, "dur": 0.8})
	ev.append({"t": 0.0, "kind": "pose", "pose": &"idle"})
	# Glitchy carillon motif (generic bell phrase, not a real song) over the establishing shot.
	var motif: Array = [[0.3, 1.0], [0.75, 1.26], [1.2, 1.5], [1.65, 1.335], [2.2, 1.12], [2.4, 1.06], [2.9, 0.84]]
	for n: Array in motif:
		ev.append({"t": float(n[0]), "kind": "sfx", "sfx": &"bell", "pitch": float(n[1]) * 1.5, "db": -9.0})
	ev.append({"t": maxf(0.0, float(m.get("radio_line0", m["radio"])) - 0.2), "kind": "sfx", "sfx": &"static", "db": -6.0})
	ev.append({"t": float(m["reveal"]) + walk_len + 0.1, "kind": "gesture", "gesture": &"dust_hands"})
	var grim_end: float = float(m["grim_end"])
	ev.append({"t": grim_end - TILT_SEC - 0.2, "kind": "gesture", "gesture": &"look_up"})
	var gong_t: float = grim_end - GONG_TAIL + 0.1
	ev.append({"t": gong_t, "kind": "sfx", "sfx": &"bell", "pitch": 0.5, "db": 0.0})
	(tl["shakes"] as Array).append({"t": gong_t, "amp": 0.45, "dur": 1.6})
	m["gong"] = gong_t
	m["release"] = float(m.get("handover_line0", m["handover"])) + 2.35
	ev.append({"t": float(m["release"]), "kind": "release_rule"})
	ev.append({"t": float(m["drones"]) + 0.1, "kind": "pose", "pose": &"look_up"})
	ev.append({"t": float(m["drones"]) + 0.2, "kind": "sfx", "sfx": &"whoosh", "db": -4.0})
	m["seal_line"] = float(m.get("grate_line0", m["grate"]))
	var clang_t: float = float(m["seal_line"]) + CLANG_AFTER_LINE
	ev.append({"t": clang_t, "kind": "sfx", "sfx": &"clang", "db": -2.0})
	(tl["shakes"] as Array).append({"t": clang_t, "amp": 0.2, "dur": 0.6})
	m["clang"] = clang_t
	ev.append({"t": float(m["robots"]) + 0.4, "kind": "pose", "pose": &"idle"})
	ev.append({"t": draw_start + 0.1, "kind": "pose", "pose": &"draw_weapon"})
	var title_t: float = maxf(draw_start + 0.5, float(m.get("robots_line_end", draw_start)) - 0.2)
	ev.append({"t": title_t, "kind": "title", "dur": TITLE_SEC})
	ev.append({"t": float(m["handback"]) + 0.2, "kind": "letterbox", "on": false, "dur": 1.4})
	ev.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))
	return tl


func _lines_len(lines: Array) -> float:
	var s := 0.0
	for ln: Dictionary in lines:
		s += float(ln.get("dur", 0.0))
	return s + LINE_GAP * maxf(0.0, float(lines.size() - 1))


## Appends a beat at the picture cursor tl.t. Lines go on the dialogue cursor: the first starts at
## max(start + lead, previous line end + LINE_GAP) — a negative lead pre-laps the cut (J-cut).
## The beat ends at last line end + tail (negative = cut away mid-line, L-cut), at least `min`
## seconds / `min_after_line` seconds after its first line; line-less beats last `dur`.
## Shots with "secs" get that many seconds; the rest share what is left by weight "w".
func _add_beat(tl: Dictionary, beat_name: String, lines: Array, o: Dictionary, shots: Array) -> float:
	var start: float = float(tl["t"])
	var marks: Dictionary = tl["marks"]
	marks[beat_name] = start
	var end_t: float = start + float(o.get("dur", 0.0))
	if not lines.is_empty():
		var lt: float = maxf(start + float(o.get("lead", 0.0)), float(tl["line_end"]) + LINE_GAP)
		lt = maxf(lt, 0.0)
		var first: float = lt
		var i := 0
		for ln: Dictionary in lines:
			var d: float = float(ln.get("dur", 2.0))
			(tl["events"] as Array).append({"t": lt, "kind": "line", "line": ln, "dur": d})
			(tl["events"] as Array).append({"t": lt + d, "kind": "line_end", "speaker": ln.get("speaker", &"")})
			marks["%s_line%d" % [beat_name, i]] = lt
			lt += d + LINE_GAP
			i += 1
		var last_end: float = lt - LINE_GAP
		tl["line_end"] = last_end
		marks[beat_name + "_line_end"] = last_end
		end_t = maxf(end_t, last_end + float(o.get("tail", 0.0)))
		end_t = maxf(end_t, first + float(o.get("min_after_line", 0.0)))
	end_t = maxf(end_t, start + float(o.get("min", 0.0)))
	end_t = maxf(end_t, start + MIN_BEAT_SEC)
	var dur: float = end_t - start
	marks[beat_name + "_end"] = end_t
	tl["t"] = end_t
	var fixed := 0.0
	var wsum := 0.0
	for s: Dictionary in shots:
		if s.has("secs"):
			fixed += float(s["secs"])
		else:
			wsum += float(s["w"])
	var free: float = maxf(0.0, dur - fixed)
	var scale: float = 1.0
	if wsum <= 0.0 and fixed > 0.0:
		scale = dur / fixed
	elif fixed > dur * 0.85 and wsum > 0.0:
		scale = dur * 0.6 / fixed
		free = dur - fixed * scale
	var st: float = start
	for s: Dictionary in shots:
		var sd: float = float(s["secs"]) * scale if s.has("secs") else free * float(s["w"]) / maxf(wsum, 0.001)
		var shot: Dictionary = s.duplicate()
		shot["start"] = st
		shot["dur"] = maxf(0.05, sd)
		shot["beat"] = beat_name
		(tl["shots"] as Array).append(shot)
		st += sd
	return end_t


static func _path_length(pts: Array[Vector3]) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l


static func _path_point(pts: Array[Vector3], dist: float) -> Vector3:
	var d: float = maxf(0.0, dist)
	for i in range(1, pts.size()):
		var seg: float = pts[i - 1].distance_to(pts[i])
		if d <= seg:
			return pts[i - 1].lerp(pts[i], d / maxf(seg, 0.0001))
		d -= seg
	return pts[pts.size() - 1]


# ================================================================== camera

func _shot_at(t: float) -> int:
	var shots: Array = _tl["shots"]
	for i in range(shots.size() - 1, -1, -1):
		if t >= float(shots[i]["start"]):
			return i
	return 0


func _resolve_point(v: Variant, offset: Variant) -> Vector3:
	var p := Vector3.ZERO
	if v is Vector3:
		p = v
	else:
		var tv: Variant = _targets.get(v, Vector3.ZERO)
		p = tv if tv is Vector3 else Vector3.ZERO
		if offset is Vector3:
			p += offset
	return p


static func _ease(u: float, kind: StringName) -> float:
	var x: float = clampf(u, 0.0, 1.0)
	match kind:
		&"linear":
			return x
		&"in":
			return x * x
		&"out":
			return 1.0 - (1.0 - x) * (1.0 - x)
		_:
			return x * x * (3.0 - 2.0 * x)


static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 \
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _key_fov(k: Dictionary) -> float:
	if k.has("fov_target"):
		var f: Variant = _targets.get(k["fov_target"], 70.0)
		return float(f)
	return float(k["fov"])


## Evaluates a shot at normalised time u -> {pos, look, fov} in anchor space.
func _eval_shot(shot: Dictionary, u: float) -> Dictionary:
	var keys: Array = shot["keys"]
	var e: float = _ease(u, shot.get("ease", &"inout"))
	var n: int = keys.size()
	if n == 1:
		var k0: Dictionary = keys[0]
		return {"pos": _resolve_point(k0["p"], k0.get("po")), "look": _resolve_point(k0["l"], k0.get("lo")), "fov": _key_fov(k0)}
	var i := 0
	while i < n - 2 and e > float(keys[i + 1]["t"]):
		i += 1
	var ka: Dictionary = keys[i]
	var kb: Dictionary = keys[i + 1]
	var span: float = maxf(0.0001, float(kb["t"]) - float(ka["t"]))
	var lt: float = clampf((e - float(ka["t"])) / span, 0.0, 1.0)
	var kp: Dictionary = keys[maxi(i - 1, 0)]
	var kn: Dictionary = keys[mini(i + 2, n - 1)]
	var pos: Vector3 = _catmull(_resolve_point(kp["p"], kp.get("po")), _resolve_point(ka["p"], ka.get("po")),
			_resolve_point(kb["p"], kb.get("po")), _resolve_point(kn["p"], kn.get("po")), lt)
	var look: Vector3 = _catmull(_resolve_point(kp["l"], kp.get("lo")), _resolve_point(ka["l"], ka.get("lo")),
			_resolve_point(kb["l"], kb.get("lo")), _resolve_point(kn["l"], kn.get("lo")), lt)
	var s: float = lt * lt * (3.0 - 2.0 * lt)
	return {"pos": pos, "look": look, "fov": lerpf(_key_fov(ka), _key_fov(kb), s)}


func _update_camera(t: float) -> void:
	if _camera == null or _tl.is_empty():
		return
	var idx: int = _shot_at(t)
	_shot_index = idx
	_apply_shot_hides(idx)
	if _probe_log and idx != _probe_text_shot:
		_probe_text_shot = idx
		_probe_text_nodes.call_deferred(idx)
	var shot: Dictionary = _tl["shots"][idx]
	var u: float = (t - float(shot["start"])) / maxf(0.001, float(shot["dur"]))
	var cam: Dictionary = _eval_shot(shot, u)
	var sp: Array = _shot_space(shot, u, cam["pos"], cam["look"])
	var pos_l: Vector3 = sp[0]
	var look_l: Vector3 = sp[1]
	var fix: Variant = _cam_fix.get(idx)
	if fix is Vector2:
		pos_l = look_l + (pos_l - look_l) * (fix as Vector2).x + Vector3.UP * (fix as Vector2).y
	var sight: Variant = _cam_sight.get(idx)
	if sight is Vector2:
		pos_l = _sight_offset(pos_l, look_l, sight)
	var gpos: Vector3 = _anchor * pos_l
	var glook: Vector3 = _anchor * look_l
	if gpos.distance_squared_to(glook) < 0.0001:
		glook = gpos + _anchor.basis * Vector3.FORWARD
	var up := Vector3.UP
	if absf((glook - gpos).normalized().dot(up)) > 0.995:
		up = _anchor.basis * Vector3.BACK
	var xf := Transform3D(Basis.IDENTITY, gpos).looking_at(glook, up)
	# Handheld drift: slow layered sines (degrees), plus decaying shake impulses.
	var drift: float = float(shot.get("drift", 0.0))
	var yaw: float = drift * (sin(t * 0.83) * 0.55 + sin(t * 2.11 + 1.3) * 0.2)
	var pitch: float = drift * (sin(t * 0.67 + 0.6) * 0.45 + sin(t * 1.93 + 2.1) * 0.18)
	var roll: float = drift * sin(t * 0.51 + 0.2) * 0.3
	var shake_k: float = _shake_scale()
	for sh: Dictionary in _tl["shakes"]:
		var dt: float = t - float(sh["t"])
		var sd: float = float(sh["dur"])
		if dt >= 0.0 and dt < sd:
			var a: float = float(sh["amp"]) * shake_k * pow(1.0 - dt / sd, 2.0)
			yaw += a * sin(dt * 47.0)
			pitch += a * sin(dt * 61.0 + 1.1)
			roll += a * 0.5 * sin(dt * 39.0 + 0.4)
	xf.basis = xf.basis * Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll)))
	_camera.global_transform = xf
	_camera.fov = clampf(float(cam["fov"]), 10.0, 100.0)
	_apply_dof(float(shot.get("dof", 0.0)), gpos.distance_to(glook))


## Settings accessibility shake scale (Settings.get_camera_shake_scale(); 1.0 if unavailable).
func _shake_scale() -> float:
	var s: Node = get_node_or_null(^"/root/Settings") if is_inside_tree() else null
	if s != null and s.has_method(&"get_camera_shake_scale"):
		return clampf(float(s.call(&"get_camera_shake_scale")), 0.0, 1.0)
	return 1.0


## Moves a shot's camera/look with its relocated prop group (hand-back blends out of it).
func _shot_space(shot: Dictionary, u: float, pos_l: Vector3, look_l: Vector3) -> Array:
	var sname: String = String(shot.get("name", ""))
	if SHOT_GROUP.has(sname):
		var gx: Transform3D = _gx(SHOT_GROUP[sname])
		return [gx * pos_l, gx * look_l]
	if sname == "handback" and _grp_xf.has(&"berm"):
		var bx: Transform3D = _gx(&"berm")
		var w: float = 1.0 - _ease(u, shot.get("ease", &"inout"))
		return [pos_l.lerp(bx * pos_l, w), look_l.lerp(bx * look_l, w)]
	return [pos_l, look_l]


func _space() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree() or get_viewport() == null or get_viewport().world_3d == null:
		return null
	return get_viewport().world_3d.direct_space_state


## Samples every shot and, where the camera would sit inside or right behind world geometry,
## picks the smallest uniform pull-in/raise that clears it (constant per shot: no popping).
func _resolve_camera_fixes() -> void:
	_cam_fix.clear()
	_cam_sight.clear()
	var ss: PhysicsDirectSpaceState3D = _space()
	if ss == null or _tl.is_empty():
		return
	if not _targets.has(&"witt_head"):
		_targets[&"witt_head"] = WITT_MARK + Vector3(0.0, 1.66, 0.0)
		_targets[&"witt_chest"] = WITT_MARK + Vector3(0.0, 1.24, 0.0)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.3
	var shots: Array = _tl["shots"]
	for i in shots.size():
		var shot: Dictionary = shots[i]
		if String(shot.get("name", "")) == "handback":
			continue
		var samples: Array = []
		for s in 9:
			var u: float = float(s) / 8.0
			var c: Dictionary = _eval_shot(shot, u)
			samples.append(_shot_space(shot, u, c["pos"], c["look"]))
		var best := Vector2(1.0, 0.0)
		var best_bad: int = 1 << 30
		for cand: Vector2 in CAM_FIX_CANDIDATES:
			var bad: int = 0
			for smp: Array in samples:
				var l: Vector3 = smp[1]
				var p: Vector3 = l + ((smp[0] as Vector3) - l) * cand.x + Vector3.UP * cand.y
				if _cam_blocked(ss, sphere, p, l):
					bad += 1
			if bad < best_bad:
				best_bad = bad
				best = cand
			if bad == 0:
				break
		if best != Vector2(1.0, 0.0):
			_cam_fix[i] = best
		if best_bad > 0 or best != Vector2(1.0, 0.0):
			_plog("CUTSCENE_PROBE camera shot=%s pull=%.2f lift=%.1f blocked_samples=%d" % [shot["name"], best.x, best.y, best_bad])
	_resolve_sight_lines(ss, sphere)


const SIGHT_SHOTS: Array[String] = ["bots_track", "grate_wide", "robots_low",
	"squad_react", "draw_push"]
const SIGHT_CANDIDATES: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.0, 0.45), Vector2(0.8, 0.0),
	Vector2(-0.8, 0.0), Vector2(0.0, 0.9), Vector2(0.8, 0.45), Vector2(-0.8, 0.45), Vector2(1.6, 0.0),
	Vector2(-1.6, 0.0), Vector2(0.0, 1.5), Vector2(1.6, 0.9), Vector2(-1.6, 0.9), Vector2(0.0, 2.4)]


static func _sight_offset(pos_l: Vector3, look_l: Vector3, sf: Vector2) -> Vector3:
	var d: Vector3 = look_l - pos_l
	var side := Vector3(-d.z, 0.0, d.x)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	return pos_l + side * sf.x + Vector3.UP * sf.y


## Sight-line probe: for wide/low shots, rays from the camera to the subject (look point, a bit below it
## and to either side) must not be cut by world geometry (benches, bins, lamp bodies, walls). Picks the
## smallest side-step/raise that clears them, constant per shot, and never one that puts the camera
## into collision.
func _resolve_sight_lines(ss: PhysicsDirectSpaceState3D, sphere: SphereShape3D) -> void:
	_cam_sight.clear()
	_collect_prop_occluders()
	_plog("CUTSCENE_PROBE occluders=%d" % _occluders.size())
	var shots: Array = _tl["shots"]
	for i in shots.size():
		var shot: Dictionary = shots[i]
		if not SIGHT_SHOTS.has(String(shot.get("name", ""))):
			continue
		var samples: Array = []
		for s in 3:
			var u: float = float(s) * 0.5
			var c: Dictionary = _eval_shot(shot, u)
			var sp: Array = _shot_space(shot, u, c["pos"], c["look"])
			var p: Vector3 = sp[0]
			var l: Vector3 = sp[1]
			var fix: Variant = _cam_fix.get(i)
			if fix is Vector2:
				p = l + (p - l) * (fix as Vector2).x + Vector3.UP * (fix as Vector2).y
			samples.append([p, l])
		var best := Vector2.ZERO
		var best_bad: int = 1 << 30
		var base_bad: int = -1
		for cand: Vector2 in SIGHT_CANDIDATES:
			var bad: int = 0
			var hits_wall: bool = false
			for smp: Array in samples:
				var p2: Vector3 = _sight_offset(smp[0], smp[1], cand)
				if cand != Vector2.ZERO and _cam_blocked(ss, sphere, p2, smp[1]):
					hits_wall = true
					break
				bad += _sight_blocked(ss, p2, smp[1])
			if hits_wall:
				continue
			if cand == Vector2.ZERO:
				base_bad = bad
			if bad < best_bad:
				best_bad = bad
				best = cand
			if bad == 0:
				break
		if best != Vector2.ZERO:
			_cam_sight[i] = best
		_plog("CUTSCENE_PROBE sight shot=%s side=%.1f lift=%.2f blocked_rays=%d->%d" % [shot["name"], best.x, best.y, base_bad, best_bad])
	_resolve_shot_hides()


var _shot_hides: Dictionary = {}    # shot idx -> Array of refs (Node3D prop root, or [MultiMeshInstance3D, idx])
var _shot_hide_cur: int = -1
var _shot_hidden: Array = []        # [ref] for nodes, [ref, original_xform, hidden_xform] for multimesh instances


## Per-shot foreground clean-up: small props (world benches, bins, planters; stage crates) that are on
## screen, in the central part of the frame and clearly nearer than the subject are hidden for that shot
## only (restored on the cut and at the end; buildings, terrain, trees and lamp posts are never touched).
func _resolve_shot_hides() -> void:
	_shot_hides.clear()
	_shot_hide_cur = -1
	var cands: Array = []   # [AABB, ref]
	for j in mini(_occluders.size(), _occluder_refs.size()):
		cands.append([_occluders[j], _occluder_refs[j]])
	if _stage != null and is_instance_valid(_stage):
		for m: Node in _stage.find_children("*", "MeshInstance3D", true, false):
			if m.has_meta(&"cine_occluder"):
				var mi := m as MeshInstance3D
				cands.append([mi.global_transform * mi.get_aabb(), mi])
	if cands.is_empty():
		return
	var aspect: float = 16.0 / 9.0
	if is_inside_tree():
		var vs: Vector2 = get_viewport().get_visible_rect().size
		if vs.y > 1.0:
			aspect = vs.x / vs.y
	var shots: Array = _tl["shots"]
	for i in shots.size():
		var shot: Dictionary = shots[i]
		var refs: Array = []
		if bool(shot.get("hide_tagged", false)):
			# Inserts framed past the set dressing (handover): the stage crates/projector read as clutter.
			for cd: Array in cands:
				if cd[1] is MeshInstance3D and (cd[1] as Node).has_meta(&"cine_occluder"):
					refs.append(cd[1])
		for s in 3:
			var u: float = float(s) * 0.5
			var c: Dictionary = _eval_shot(shot, u)
			var sp: Array = _shot_space(shot, u, c["pos"], c["look"])
			var p: Vector3 = sp[0]
			var l: Vector3 = sp[1]
			var fix: Variant = _cam_fix.get(i)
			if fix is Vector2:
				p = l + (p - l) * (fix as Vector2).x + Vector3.UP * (fix as Vector2).y
			var sight: Variant = _cam_sight.get(i)
			if sight is Vector2:
				p = _sight_offset(p, l, sight)
			var gp: Vector3 = _anchor * p
			var fwd: Vector3 = _anchor * l - gp
			var subj: float = fwd.length()
			if subj < 0.3:
				continue
			fwd /= subj
			var right: Vector3 = fwd.cross(Vector3.UP)
			if right.length_squared() < 0.0001:
				continue
			right = right.normalized()
			var up: Vector3 = right.cross(fwd)
			var ty: float = tan(deg_to_rad(float(c["fov"])) * 0.5)
			var tx: float = ty * aspect
			# Ground-level subjects (robot rows, squad) stand just behind street furniture: allow props up to
			# 1 m short of the look point there; elsewhere only clearly-foreground props.
			var near_lim: float = minf(subj - 1.0, 20.0) if SIGHT_SHOTS.has(String(shot.get("name", ""))) else minf(subj * 0.8, 12.0)
			for cd: Array in cands:
				var ab: AABB = cd[0]
				var rel: Vector3 = ab.get_center() - gp
				var z: float = rel.dot(fwd)
				if z < 0.2 or z > near_lim:
					continue
				var rad: float = ab.size.length() * 0.5
				# Some part of the prop inside the central 65% of the frame width and on screen vertically.
				if absf(rel.dot(right)) - rad < z * tx * 0.65 and absf(rel.dot(up)) - rad < z * ty * 0.95:
					var r: Variant = cd[1]
					if r is MeshInstance3D and not (_stage != null and is_instance_valid(_stage) and _stage.is_ancestor_of(r)):
						r = _prop_root(r)
					if not refs.has(r):
						refs.append(r)
		if not refs.is_empty():
			_shot_hides[i] = refs
			_plog("CUTSCENE_PROBE hide shot=%s props=%d" % [shot["name"], refs.size()])



## Climbs from a prop mesh to the node that holds the whole prop (bench slats + legs, bin + lid), as
## long as that node only holds plain meshes and stays prop-sized.
func _prop_root(mi: Node3D) -> Node3D:
	var best: Node3D = mi
	var stop: Node = _world if _world != null and is_instance_valid(_world) else get_tree().current_scene
	var k: Node = mi.get_parent()
	for depth in 3:
		if k == null or k == stop or k == get_tree().root or not (k is Node3D):
			break
		if k.is_in_group(&"player") or (_stage != null and is_instance_valid(_stage) and k.is_ancestor_of(_stage)):
			break
		var geos: Array[Node] = k.find_children("*", "GeometryInstance3D", true, false)
		if geos.size() > 24:
			break
		var merged := AABB()
		var first := true
		var ok := true
		for g: Node in geos:
			if not (g is MeshInstance3D):
				ok = false
				break
			var gab: AABB = (g as MeshInstance3D).global_transform * (g as MeshInstance3D).get_aabb()
			merged = gab if first else merged.merge(gab)
			first = false
		if not ok or first or merged.size.x > 4.5 or merged.size.z > 4.5 or merged.size.y > 3.5:
			break
		best = k
		k = k.get_parent()
	return best


func _apply_shot_hides(idx: int) -> void:
	if idx == _shot_hide_cur:
		return
	_shot_hide_cur = idx
	# Restore safety: only undo what still holds the value we set.
	for e: Array in _shot_hidden:
		var r: Variant = e[0]
		if e.size() >= 3:
			var mmi: Variant = (r as Array)[0]
			if not is_instance_valid(mmi) or (mmi as MultiMeshInstance3D).multimesh == null:
				continue
			var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
			var ii: int = (r as Array)[1]
			if ii < mm.instance_count and mm.get_instance_transform(ii).is_equal_approx(e[2]):
				mm.set_instance_transform(ii, e[1])
		elif is_instance_valid(r) and (r as Node3D).visible == false:
			(r as Node3D).visible = true
	_shot_hidden.clear()
	if idx < 0 or not _shot_hides.has(idx):
		return
	for r: Variant in _shot_hides[idx]:
		if r is Array:
			var mmi: Variant = (r as Array)[0]
			if not is_instance_valid(mmi) or (mmi as MultiMeshInstance3D).multimesh == null:
				continue
			var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
			var ii: int = (r as Array)[1]
			if ii >= mm.instance_count:
				continue
			var orig: Transform3D = mm.get_instance_transform(ii)
			var hid := Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), orig.origin + Vector3(0.0, -500.0, 0.0))
			mm.set_instance_transform(ii, hid)
			_shot_hidden.append([r, orig, mm.get_instance_transform(ii)])
		elif is_instance_valid(r) and r is Node3D and (r as Node3D).visible:
			(r as Node3D).visible = false
			_shot_hidden.append([r])


func _sight_blocked(ss: PhysicsDirectSpaceState3D, p_l: Vector3, l_l: Vector3) -> int:
	var d: Vector3 = l_l - p_l
	var side := Vector3(-d.z, 0.0, d.x)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var gp: Vector3 = _anchor * p_l
	var n: int = 0
	var offs: Array[Vector3] = [Vector3.ZERO, side * 1.2, side * -1.2]
	if l_l.y > 1.4:
		# Low subjects (robot bodies, squad torsos) sit well below a raised look point.
		var dn := Vector3(0.0, 0.9 - l_l.y, 0.0)
		offs.append_array([dn, dn + side * 1.2, dn - side * 1.2])
	for off: Vector3 in offs:
		var gt: Vector3 = _anchor * (l_l + off)
		var total: float = gp.distance_to(gt)
		var excl: Array[RID] = []
		for attempt in 4:
			var rq := PhysicsRayQueryParameters3D.create(gp, gt, WORLD_MASK, excl)
			var hit: Dictionary = ss.intersect_ray(rq)
			if hit.is_empty():
				break
			var col: Variant = hit.get("collider")
			if _ignore_for_sight(col):
				excl.append(hit["rid"])
				continue
			var dist: float = gp.distance_to(hit["position"])
			if dist > 0.15 and dist < total * 0.92:
				n += 1
			break
		# Benches, bins, planters etc. are often visual-only (no collision): test their bounds too.
		for ab: AABB in _occluders:
			var hp: Variant = ab.intersects_segment(gp, gt)
			if hp is Vector3:
				var hd: float = gp.distance_to(hp)
				if hd > 0.15 and hd < total * 0.92:
					n += 1
					break
	return n


## Placement/camera probe log: off by default (the capture scripts set CINE_PROBE_LOG=1).
static var _probe_log: bool = OS.get_environment("CINE_PROBE_LOG") == "1"


static func _plog(msg: String) -> void:
	if _probe_log:
		print(msg)


var _probe_text_shot: int = -1


## Probe-only (CINE_PROBE_LOG=1): lists visible text nodes that land in the frame at a shot start.
func _probe_text_nodes(idx: int) -> void:
	if not _probe_log or not is_inside_tree() or _camera == null or not is_instance_valid(_camera) \
			or _tl.is_empty() or idx < 0 or idx >= (_tl["shots"] as Array).size():
		return
	var root: Node = get_tree().root
	if root == null:
		return
	var nm: String = str((_tl["shots"][idx] as Dictionary).get("name", idx))
	var vr: Rect2 = _camera.get_viewport().get_visible_rect()
	for n: Node in root.find_children("*", "", true, false):
		var txt: String = ""
		if n is Label3D:
			txt = (n as Label3D).text
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh is TextMesh:
			txt = ((n as MeshInstance3D).mesh as TextMesh).text
		elif n is Sprite3D:
			txt = "<sprite>"
		elif n is Label:
			txt = (n as Label).text
		elif n is RichTextLabel:
			txt = (n as RichTextLabel).get_parsed_text()
		else:
			continue
		if n is Node3D:
			var n3 := n as Node3D
			if not n3.is_visible_in_tree() or _camera.is_position_behind(n3.global_position):
				continue
			var sp: Vector2 = _camera.unproject_position(n3.global_position)
			var near_cam: bool = n3.global_position.distance_to(_camera.global_position) < 80.0
			if not vr.grow(200.0).has_point(sp) and not near_cam and not txt.to_upper().contains("HOLD"):
				continue
			if n is Sprite3D and _stage != null and _stage.is_ancestor_of(n):
				continue
			_plog("CUTSCENE_PROBE text shot=%s %s '%s' path=%s dist=%.1f scr=%s" % [nm, n.get_class(),
				txt.substr(0, 40).replace("\n", "|"), str(n.get_path()), n3.global_position.distance_to(_camera.global_position), str(sp)])
		elif (n as CanvasItem).is_visible_in_tree() and txt.to_upper().contains("HOLD"):
			_plog("CUTSCENE_PROBE text shot=%s %s '%s' path=%s" % [nm, n.get_class(), txt.substr(0, 40).replace("\n", "|"), str(n.get_path())])


var _occluders: Array[AABB] = []
var _occluder_refs: Array = []   # parallel to _occluders: MeshInstance3D, or [MultiMeshInstance3D, instance]


## Global bounds of small world props (benches, bins, planters, bollards) around the stage, from
## MeshInstance3D and MultiMeshInstance3D; buildings, ground, trees and tall lamp posts are skipped.
func _collect_prop_occluders() -> void:
	_occluders.clear()
	_occluder_refs.clear()
	var root: Node = _world if _world != null and is_instance_valid(_world) else get_tree().current_scene
	if root == null:
		return
	var centre: Vector3 = _anchor * SQUAD_PIVOT
	var region := AABB(centre - Vector3(70.0, 12.0, 70.0), Vector3(140.0, 30.0, 140.0))
	for g: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi == null or not gi.is_visible_in_tree() or _ignore_for_sight(gi):
			continue
		if gi is MeshInstance3D:
			var ab: AABB = gi.global_transform * (gi as MeshInstance3D).get_aabb()
			if region.intersects(ab) and _is_small_prop(ab):
				_occluders.append(ab)
				_occluder_refs.append(gi)
		elif gi is MultiMeshInstance3D:
			var mm: MultiMesh = (gi as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
				continue
			if not region.intersects(gi.global_transform * mm.get_aabb()):
				continue
			var mab: AABB = mm.mesh.get_aabb()
			var cnt: int = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			for i in mini(cnt, 20000):
				var ab: AABB = (gi.global_transform * mm.get_instance_transform(i)) * mab
				if region.intersects(ab) and _is_small_prop(ab):
					_occluders.append(ab)
					_occluder_refs.append([gi, i])
		if _occluders.size() > 4000:
			break


static func _is_small_prop(ab: AABB) -> bool:
	return ab.size.x < 4.0 and ab.size.z < 4.0 and ab.size.y > 0.3 and ab.size.y < 3.0


func _ignore_for_sight(col: Variant) -> bool:
	if not (col is Node):
		return false
	var node: Node = col
	if _stage != null and is_instance_valid(_stage) and _stage.is_ancestor_of(node):
		return true
	var k: Node = node
	while k != null:
		if k.is_in_group(&"player"):
			return true
		k = k.get_parent()
	return false


func _cam_blocked(ss: PhysicsDirectSpaceState3D, sphere: SphereShape3D, p_l: Vector3, l_l: Vector3) -> bool:
	var gp: Vector3 = _anchor * p_l
	var gl: Vector3 = _anchor * l_l
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.collision_mask = WORLD_MASK
	q.transform = Transform3D(Basis.IDENTITY, gp)
	if not ss.intersect_shape(q, 1).is_empty():
		return true
	# Concave building shells don't report a probe fully inside them: test for a roof overhead.
	var roof: Dictionary = ss.intersect_ray(PhysicsRayQueryParameters3D.create(gp + Vector3.UP * 60.0, gp, WORLD_MASK))
	if not roof.is_empty() and not _is_street_prop(roof.get("collider")) and (roof["position"] as Vector3).y > gp.y + 0.3:
		return true
	var rq := PhysicsRayQueryParameters3D.create(gp, gl, WORLD_MASK)
	var hit: Dictionary = ss.intersect_ray(rq)
	if hit.is_empty():
		return false
	return gp.distance_to(hit["position"]) < minf(gp.distance_to(gl) * 0.5, 8.0)


func _apply_dof(amount: float, focus: float) -> void:
	if _cam_attrs == null:
		return
	var on: bool = amount > 0.001
	_cam_attrs.dof_blur_far_enabled = on
	_cam_attrs.dof_blur_near_enabled = on and focus > 1.2
	if not on:
		return
	_cam_attrs.dof_blur_amount = amount
	_cam_attrs.dof_blur_far_distance = focus + maxf(0.6, focus * 0.5)
	_cam_attrs.dof_blur_far_transition = maxf(1.0, focus * 1.2)
	_cam_attrs.dof_blur_near_distance = maxf(0.1, focus * 0.45)
	_cam_attrs.dof_blur_near_transition = maxf(0.1, focus * 0.3)


# ================================================================== actor animation (pure f(t))

func _mark(name_: String) -> float:
	return float((_tl["marks"] as Dictionary).get(name_, 0.0))


func _local(global_pos: Vector3) -> Vector3:
	return _anchor.affine_inverse() * global_pos


func _place(n: Node3D, local_pos: Vector3, face_local: Variant = null) -> void:
	if n == null or not n.is_inside_tree():
		return
	n.position = local_pos
	if face_local is Vector3:
		var dir: Vector3 = (face_local as Vector3) - local_pos
		dir.y = 0.0
		if dir.length_squared() > 0.0001:
			n.basis = Basis.looking_at(dir.normalized(), Vector3.UP)


func _witt_local_pos(t: float) -> Vector3:
	var reveal: float = _mark("reveal")
	var walk_t: float = t - (reveal + 0.2)
	var p: Vector3 = _path_point(WITT_PATH, clampf(walk_t, 0.0, 99.0) * WITT_WALK_SPEED)
	# Handover: one step toward the squad lead and back again.
	var h0: float = _mark("handover")
	var h1: float = _mark("handover_end")
	var step: float = _smooth01((t - h0) / 0.9) * (1.0 - _smooth01((t - (h1 - 0.7)) / 0.8))
	p = p.lerp(WITT_HANDOVER_MARK, step)
	# Back away to the grate (back_away gesture adds its own 1.2 m on the visual), then sink.
	var g0: float = _mark("seal_line") + 0.35
	var back: float = _smooth01((t - g0) / 2.2)
	var grate_stand: Vector3 = GRATE_POS + Vector3(0.0, 0.0, 1.2 if _witt_is_actor else 0.0)
	p = p.lerp(Vector3(grate_stand.x, 0.0, grate_stand.z), back)
	var sink: float = _smooth01((t - (g0 + 2.1)) / 0.9)
	p.y -= sink * 2.0
	return p


static func _smooth01(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _update_actors(t: float, dt: float) -> void:
	if _stage == null:
		return
	# --- Witt
	if _witt != null:
		var wp: Vector3 = _witt_local_pos(t)
		var reveal: float = _mark("reveal")
		var walking: bool = t > reveal + 0.2 and t < reveal + 0.2 + _path_length(WITT_PATH) / WITT_WALK_SPEED - 0.15
		_witt.visible = t >= reveal - 0.01 and t < _mark("grate_end") + 0.2 and wp.y > -1.9
		var face: Vector3 = SQUAD_SLOTS[0]
		if walking:
			face = _witt_local_pos(t + 0.35)
			if face.distance_squared_to(wp) < 0.0004:
				face = SQUAD_SLOTS[0]
		if t > _mark("grate"):
			face = Vector3(wp.x, 0.0, 45.0)   # keep facing the squad while backing away
		_place(_witt, wp, face)
		var look_l: Vector3 = SQUAD_EYE
		if t > _mark("holo_line0") + 3.6 and t < _mark("holo_end"):
			look_l = HOLO_POS
		elif t > _mark("grim_end") - 4.4 and t < _mark("grim_end"):
			look_l = TOWER_TOP
		elif t > _mark("drones") and t < _mark("drones_end"):
			look_l = Vector3(0.0, 7.0, 39.0)
		elif t > _mark("bots") and t < _mark("bots_end"):
			look_l = HOLO_POS
		if _witt_is_actor:
			_soften_witt_particles()
			if _witt.has_method(&"set_look_target"):
				_witt.call(&"set_look_target", _anchor * look_l)
			if _witt.has_method(&"advance"):
				_witt.call(&"advance", dt)
	_targets[&"witt_head"] = _witt_head_local()
	_targets[&"witt_chest"] = _witt_head_local() + Vector3(0.0, -0.42, 0.0)
	# --- squad stand-ins face Witt, then the robots
	var robots_on: bool = t >= _mark("robots") - 0.2
	for i in _stand_ins.size():
		var s: Node3D = _stand_ins[i]
		var face_s: Vector3 = _gx(&"berm") * Vector3(18.0, 0.0, 43.0) if robots_on else _witt_local_pos(t)
		if t < _mark("reveal") + 1.0:
			face_s = Vector3(s.position.x * 0.5, 0.0, 30.0)
		_place(s, s.position, face_s)
		if s.has_method(&"advance"):
			s.call(&"advance", dt)
	# --- slide rule handover arc
	_update_slide_rule(t)
	# --- hand-back: hide the local stand-in once the camera is inside it
	if _local_stand_in < _stand_ins.size() and _camera != null:
		var ls: Node3D = _stand_ins[_local_stand_in]
		var head: Vector3 = ls.global_position + Vector3.UP * 1.5
		ls.visible = not (t > _mark("handback") and _camera.global_position.distance_to(head) < 1.6)
	# --- drones: orbit the tower, then swing in over the squad with spotlights
	var swing0: float = _mark("drones") + 0.15
	for i in _drones.size():
		var d: Node3D = _drones[i]
		var ang: float = t * 0.22 + float(i) * TAU / float(DRONE_COUNT)
		var r: float = 15.0 + float(i) * 1.7
		var orbit := Vector3(cos(ang) * r, 31.0 + float(i) * 3.2 + sin(t * 0.9 + float(i)) * 0.6, sin(ang) * r)
		var hover := Vector3(-4.6 + float(i) * 3.1, 6.6 + float(i % 2) * 0.9 + sin(t * 1.3 + float(i)) * 0.15,
				37.6 + float(i % 2) * 0.8)
		var k: float = _smooth01((t - swing0 - float(i) * 0.25) / 2.6)
		var mid: Vector3 = orbit.lerp(hover, k) + Vector3(0.0, sin(k * PI) * 6.0, 0.0)
		var ahead: float = 0.05
		var next_k: float = _smooth01((t + ahead - swing0 - float(i) * 0.25) / 2.6)
		var ang2: float = (t + ahead) * 0.22 + float(i) * TAU / float(DRONE_COUNT)
		var orbit2 := Vector3(cos(ang2) * r, orbit.y, sin(ang2) * r)
		var nxt: Vector3 = orbit2.lerp(hover, next_k) + Vector3(0.0, sin(next_k * PI) * 6.0, 0.0)
		d.position = mid
		var fwd: Vector3 = nxt - mid
		fwd.y = 0.0
		if k > 0.98:
			fwd = Vector3(0.0, 0.0, 1.0)
		if fwd.length_squared() > 0.000001:
			d.basis = Basis.looking_at(fwd.normalized(), Vector3.UP)
		var light: SpotLight3D = _drone_lights[i] if i < _drone_lights.size() else null
		if light != null:
			var on: float = clampf((k - 0.3) / 0.4, 0.0, 1.0)
			light.visible = on > 0.0
			light.light_energy = 9.0 * on
			var aim: Vector3 = SQUAD_SLOTS[i % _stand_ins.size()] if not _stand_ins.is_empty() else SQUAD_SLOTS[0]
			var aim_g: Vector3 = _anchor * (aim + Vector3(0.0, 0.8, 0.0))
			if light.global_position.distance_squared_to(aim_g) > 0.01:
				light.look_at(aim_g, Vector3.UP)
	if _blink_mat != null:
		_blink_mat.emission_energy_multiplier = 4.0 if fmod(t, 0.9) < 0.18 else 0.4
	# --- delivery bots (only during the hard cut)
	var b0: float = _mark("bots")
	var bots_on: bool = t >= b0 - 0.05 and t <= _mark("bots_end") + 0.05
	for i in _bots.size():
		var bot: Node3D = _bots[i]
		bot.visible = bots_on
		var z: float = 20.6 - float(i) * 2.5 + (t - b0) * 1.45
		_place(bot, Vector3(BOT_LANE_X + (0.35 if i % 2 == 1 else 0.0), sin(t * 9.0 + float(i)) * 0.012, z),
				Vector3(BOT_LANE_X, 0.0, z + 5.0))
	# --- robots crest the rise and fan out
	var r0: float = _mark("robots") - 2.6
	for i in _robots.size():
		var rb: Node3D = _robots[i]
		var path: Array = _robot_paths[i]
		var walk: float = clampf((t - r0 - float(path[2])) / 7.0, 0.0, 1.0)
		rb.visible = t >= r0
		var p: Vector3 = (path[0] as Vector3).lerp(path[1], walk)
		p.y = _berm_y(p.x, p.z) + absf(sin((t - r0) * 7.0 + float(i))) * 0.05
		_place(rb, p, Vector3(0.0, p.y, 42.0))
	_targets[&"robots"] = _gx(&"berm") * Vector3(16.0, 1.2, 42.5)
	# --- hologram scale-in, pulse
	if _holo != null:
		var h_on: float = _smooth01((t - _mark("holo") - 0.1) / 0.7) * (1.0 - _smooth01((t - _mark("job_end") + 0.4) / 0.5))
		_holo.visible = h_on > 0.01
		_holo.scale = Vector3(1.0, maxf(0.01, h_on), 1.0) * maxf(0.01, 0.6 + 0.4 * h_on)
		_holo.rotation.y = 0.12 * sin(t * 0.3)
		if _holo_pulse_mat != null:
			_holo_pulse_mat.emission_energy_multiplier = 1.3 + 0.9 * sin(t * 5.5)
	# --- grate lid: open until Witt has sunk, then slams
	if _grate_lid != null:
		var clang: float = _mark("clang")
		var open: float = 1.0 - _smooth01((t - (clang - 0.35)) / 0.35)
		if t < _mark("grate"):
			open = 0.0 if t < _mark("drones") else _smooth01((t - _mark("drones")) / 1.0)
		_grate_lid.rotation.x = -deg_to_rad(100.0) * open
	# --- shadow pass: a big carrier drone crosses between the sun and the plaza during beat 1
	if _shadow_caster != null:
		var u: float = (t - 0.3) / (ESTABLISH_SEC - 0.4)
		_shadow_caster.visible = u > -0.05 and u < 1.05
		var ground := Vector3(lerpf(-45.0, 35.0, u), 0.0, lerpf(70.0, 38.0, u))
		var sun_dir: Vector3 = _local_dir(_sun_basis_dawn * Vector3.FORWARD) if _sun != null else Vector3(-0.85, -0.45, -0.3).normalized()
		var h: float = 26.0
		var back: float = h / maxf(0.1, -sun_dir.y)
		_shadow_caster.position = ground - sun_dir * back
		_shadow_caster.rotation.y = -0.6


## WittActor spawns chalk puffs as small square quads; give them the soft round sprite so they read as
## dust (not blocky white pixels) in close-ups. Cosmetic, applied once per particle node.
func _soften_witt_particles() -> void:
	for c: Node in _witt.get_children():
		var p := c as CPUParticles3D
		if p == null or p.has_meta(&"cs_soft"):
			continue
		p.set_meta(&"cs_soft", true)
		var q := p.mesh as QuadMesh
		if q == null:
			continue
		var q2 := QuadMesh.new()
		q2.size = q.size * 2.8
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_color = Color(0.97, 0.97, 0.95, 0.4)
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _soft_dot_texture()
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		q2.material = m
		p.mesh = q2


func _local_dir(global_dir: Vector3) -> Vector3:
	return (_anchor.basis.inverse() * global_dir).normalized()


func _witt_head_local() -> Vector3:
	if _witt == null or not _witt.is_inside_tree():
		return WITT_MARK + Vector3(0.0, 1.66, 0.0)
	if _witt_is_actor and _witt.has_method(&"get_head_position"):
		return _local(_witt.call(&"get_head_position"))
	return _witt.position + Vector3(0.0, 1.66, 0.0)


func _update_slide_rule(t: float) -> void:
	if _slide_rule_state == 0:
		# Make sure the rule is in Witt's hand for the offer (the gesture also draws it; idempotent).
		if not _rule_in_hand and _witt_is_actor and t >= _mark("handover") + 0.55 and t < _mark("release") \
				and _witt.has_method(&"attach_prop_to_hand"):
			_rule_in_hand = true
			_witt.call(&"attach_prop_to_hand", &"slide_rule", true)
		return
	if _slide_rule == null or not is_instance_valid(_slide_rule):
		return
	_slide_rule.visible = t < _mark("drones_end") + 0.1
	if _slide_rule_state == 2:
		return
	var glove: Node3D = _stand_in_glove()
	var target: Transform3D
	if glove != null:
		target = glove.global_transform.orthonormalized() * _rule_grip()
	else:
		var target_l: Vector3 = SQUAD_SLOTS[0] + Vector3(-0.22, 1.12, -0.38)
		if not _stand_ins.is_empty():
			var s0: Node3D = _stand_ins[0]
			target_l = s0.position + s0.basis * Vector3(0.22, 1.12, -0.36)
		target = Transform3D(_anchor.basis * Basis.from_euler(Vector3(0.0, PI, 0.0)), _anchor * target_l)
	var u: float = _smooth01((t - _mark("release")) / 0.55)
	var xf: Transform3D = _slide_rule_from.interpolate_with(target, u)
	xf.origin += Vector3.UP * sin(u * PI) * 0.03
	_slide_rule.global_transform = xf
	if u >= 1.0:
		_slide_rule_state = 2
		if glove != null:
			_slide_rule.reparent(glove, true)   # now carried by the squad lead's hand


## Right glove of the squad lead stand-in (SquadStandIn: Shoulder_r/Elbow/Glove), or null.
func _stand_in_glove() -> Node3D:
	if _stand_ins.is_empty() or not is_instance_valid(_stand_ins[0]):
		return null
	var sh: Node = _stand_ins[0].find_child("Shoulder_r", true, false)
	return sh.get_node_or_null("Elbow/Glove") as Node3D if sh != null else null


## Slide rule held by the grip in a hand pointing down (same grip WittActor uses).
func _rule_grip() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(-75.0), PI, 0.0)), Vector3(0.0, -0.04, -0.03))


func _release_slide_rule() -> void:
	if _slide_rule_state != 0 or _stage == null:
		return
	var p: Node3D = null
	if _witt_is_actor and _witt.has_method(&"release_prop"):
		var v: Variant = _witt.call(&"release_prop", &"slide_rule", _stage)
		p = v as Node3D
	if p == null:
		p = _make_slide_rule_prop()
		_stage.add_child(p)
		p.global_position = _anchor * (_witt_head_local() + Vector3(0.25, -0.5, 0.45))
	_slide_rule = p
	_slide_rule_from = p.global_transform
	_slide_rule_state = 1


# ================================================================== stage

func _stage_parent() -> Node:
	if _world != null and is_instance_valid(_world) and _world.is_inside_tree():
		return _world
	if get_parent() != null:
		return get_parent()
	return get_tree().current_scene


func _build_stage() -> void:
	_free_stage()
	_stage = Node3D.new()
	_stage.name = "CutsceneStage"
	_stage_parent().add_child(_stage)
	_stage.global_transform = _anchor
	_targets.clear()
	_resolve_groups()
	_build_witt()
	_build_stand_ins()
	_build_set_dressing()
	_build_hologram()
	_build_shack()
	_build_drones()
	_build_bots_and_robots()
	_build_shadow_caster()
	_update_handback_targets()
	_resolve_camera_fixes()


func _gx(g: StringName) -> Transform3D:
	return _grp_xf.get(g, Transform3D.IDENTITY)


func _group_node(g: StringName) -> Node3D:
	var n: Node3D = _stage.get_node_or_null(NodePath(String(g))) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = String(g)
		_stage.add_child(n)
		n.transform = _gx(g)
		n.visible = not _grp_drop.has(g)
	return n


## Probe boxes per group: [centre at ground (anchor space), size, check ground level].
func _group_boxes(g: StringName) -> Array:
	match g:
		&"shack":
			return [[Vector3(SHACK_FACE_X + 3.0, 0.0, 24.0), Vector3(6.4, 5.2, 14.4), true],
				[Vector3(SHACK_FACE_X - 2.5, 0.0, 24.0), Vector3(5.0, 1.6, 16.0), true],
				[Vector3(14.6, 0.0, 20.5), Vector3(1.2, 2.0, 7.0), false]]
		&"berm":
			return [[Vector3(23.0, 0.0, 43.5), Vector3(25.0, 1.8, 14.0), true],
				[Vector3(5.2, 0.0, 44.4), Vector3(1.2, 1.2, 1.2), false],
				[Vector3(-4.0, 0.0, 44.6), Vector3(1.6, 2.0, 1.2), false]]
		&"fence":
			return [[Vector3((FENCE_X0 + FENCE_X1) * 0.5, 0.0, FENCE_Z), Vector3(FENCE_X1 - FENCE_X0 + 0.4, 2.1, 0.5), true]]
		&"grate":
			return [[GRATE_POS, Vector3(1.4, 1.8, 1.4), true], [SEAL_POS, Vector3(2.0, 1.0, 2.0), true]]
		&"crates":
			return [[RADIO_CRATE, Vector3(0.7, 0.7, 0.7), true], [HOLO_CRATE, Vector3(0.7, 0.7, 0.7), true]]
	return []


func _group_candidates(g: StringName) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if g == &"fence":
		for dz: float in [0.0, -0.6, 0.6]:
			for dx: float in [0.0, -1.0, 1.0, -2.0, 2.0, -3.0, 3.0]:
				out.append(Transform3D(Basis.IDENTITY, Vector3(dx, 0.0, dz)))
		return out
	var c: Vector3 = Vector3(SHACK_FACE_X, 0.0, 24.0) if g == &"shack" else BERM_C
	var radial: Vector3 = (c - SQUAD_PIVOT).normalized()
	for yaw_deg: float in [0.0, 20.0, -20.0, 40.0, -40.0, 65.0, -65.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]:
		var rot := Basis(Vector3.UP, deg_to_rad(yaw_deg))
		for push: float in [0.0, 4.0, -4.0, 8.0]:
			out.append(Transform3D(rot, SQUAD_PIVOT - rot * SQUAD_PIVOT + rot * radial * push))
	return out


## Logs what blocks a group at its authored spot (diagnostics for dropped groups).
func _probe_report(ss: PhysicsDirectSpaceState3D, g: StringName) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = WORLD_MASK
	for b: Array in _group_boxes(g):
		var size: Vector3 = b[1]
		var base_g: Vector3 = _anchor * (b[0] as Vector3)
		var rq := PhysicsRayQueryParameters3D.create(base_g + Vector3.UP * 30.0, base_g + Vector3.DOWN * 30.0, WORLD_MASK)
		var hit: Dictionary = ss.intersect_ray(rq)
		var gy: String = "none" if hit.is_empty() else "%.2f (%s)" % [(hit["position"] as Vector3).y - base_g.y, hit["collider"]]
		var shape := BoxShape3D.new()
		shape.size = size
		q.shape = shape
		q.transform = _anchor * Transform3D(Basis.IDENTITY, (b[0] as Vector3) + Vector3(0.0, 0.45 + size.y * 0.5, 0.0))
		var names: Array[String] = []
		for r: Dictionary in ss.intersect_shape(q, 6):
			var col: Object = r.get("collider")
			names.append(str((col as Node).get_path()) if col is Node else str(col))
		_plog("CUTSCENE_PROBE   %s box@%s ground_dy=%s overlaps=%s" % [g, b[0], gy, names])


static func _is_street_prop(col: Variant) -> bool:
	return col is Node and String((col as Node).name).begins_with("StreetProps")


## lenient: ignore small street props (lamps/benches/bins share one body) - buildings still block.
func _group_blocked(ss: PhysicsDirectSpaceState3D, g: StringName, xf: Transform3D, lenient: bool = false) -> bool:
	var shape := BoxShape3D.new()
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = WORLD_MASK
	for b: Array in _group_boxes(g):
		var size: Vector3 = b[1]
		var base_g: Vector3 = _anchor * (xf * (b[0] as Vector3))
		if bool(b[2]):
			var rq := PhysicsRayQueryParameters3D.create(base_g + Vector3.UP * 30.0, base_g + Vector3.DOWN * 30.0, WORLD_MASK)
			var hit: Dictionary = ss.intersect_ray(rq)
			if not hit.is_empty() and absf((hit["position"] as Vector3).y - base_g.y) > 1.2:
				return true
		shape.size = size
		q.shape = shape
		var lxf := Transform3D(xf.basis, xf * ((b[0] as Vector3) + Vector3(0.0, 0.45 + size.y * 0.5, 0.0)))
		q.transform = _anchor * lxf
		for r: Dictionary in ss.intersect_shape(q, 8):
			if not (lenient and _is_street_prop(r.get("collider"))):
				return true
	return false


## Finds a real building facade facing the bot lane (anchor -x side) to dress as the storefront.
## Returns the group transform, or null.
func _find_facade(ss: PhysicsDirectSpaceState3D) -> Variant:
	var zc: float = (SHACK_Z0 + SHACK_Z1) * 0.5
	var hits: Array[Vector3] = []
	var normal := Vector3.ZERO
	for dz: float in [-3.0, 0.0, 3.0]:
		var from_l := Vector3(BOT_LANE_X - 3.0, 2.6, zc + dz)
		var rq := PhysicsRayQueryParameters3D.create(_anchor * from_l, _anchor * (from_l + Vector3(28.0, 0.0, 0.0)), WORLD_MASK)
		var hit: Dictionary = ss.intersect_ray(rq)
		if hit.is_empty() or _is_street_prop(hit.get("collider")):
			_plog("CUTSCENE_PROBE   facade ray dz=%.0f -> %s" % [dz, "miss" if hit.is_empty() else "street prop"])
			return null
		hits.append(_local(hit["position"]))
		normal += _local_dir(hit["normal"])
	normal.y = 0.0
	if normal.length() < 0.1:
		return null
	normal = normal.normalized()
	var xs: Array = hits.map(func(h: Vector3) -> float: return h.x)
	_plog("CUTSCENE_PROBE   facade hits=%s normal=%s" % [hits, normal])
	if (xs.max() as float) - (xs.min() as float) > 2.5 or normal.dot(Vector3.LEFT) < 0.6:
		return null
	# Orientation from the hit line (surface normals on brick/sills are noisy).
	var along: Vector3 = hits[2] - hits[0]
	along.y = 0.0
	if along.length() > 0.5:
		normal = Vector3(-along.z, 0.0, along.x).normalized()
		if normal.dot(Vector3.LEFT) < 0.0:
			normal = -normal
	var h: Vector3 = (hits[0] + hits[1] + hits[2]) / 3.0
	h.x = minf(minf(hits[0].x, hits[1].x), hits[2].x)
	h.y = 0.0
	var yaw: float = atan2(normal.z, -normal.x)
	var pivot := Vector3(SHACK_FACE_X, 0.0, zc)
	var rot := Basis(Vector3.UP, yaw)
	return Transform3D(rot, h + normal * 0.3 - rot * pivot)


## Physics-probes the stage prop groups against WORLD_STATIC collision and moves each to the
## nearest free placement (drops it when none is free). Grate/crates are anchored to Witt's
## blocking, so they are only reported.
func _resolve_groups() -> void:
	_grp_xf.clear()
	_grp_drop.clear()
	var ss: PhysicsDirectSpaceState3D = _space()
	if ss == null:
		return
	for g: StringName in [&"grate", &"crates"]:
		if _group_blocked(ss, g, Transform3D.IDENTITY):
			_plog("CUTSCENE_PROBE group=%s overlaps world geometry (kept: tied to Witt's blocking)" % g)
	_berm_hidden = false
	_shack_facade = false
	for g: StringName in [&"berm", &"shack", &"fence"]:
		var found: bool = false
		var tries: int = 0
		# Pass 0: fully clear (incl. street props). Pass 1 (berm/shack): the storefront facade on a
		# real building (shack) / robots without the berm mound, ignoring small street props.
		for pass_i in 2:
			if found or (pass_i == 1 and g == &"fence"):
				break
			if pass_i == 1 and g == &"shack":
				var fx: Variant = _find_facade(ss)
				if fx is Transform3D:
					_grp_xf[g] = fx
					_shack_facade = true
					found = true
					_plog("CUTSCENE_PROBE group=shack facade on real building at %s" % (fx as Transform3D).origin)
					break
			var cands: Array[Transform3D] = _group_candidates(g)
			if pass_i == 0 and g == &"shack":
				cands = [Transform3D.IDENTITY]   # moving a whole building elsewhere reads wrong
			for xf: Transform3D in cands:
				tries += 1
				if g == &"shack" and _grp_xf.has(&"berm") \
						and (xf * Vector3(SHACK_FACE_X, 0.0, 24.0)).distance_to(_gx(&"berm") * BERM_C) < 14.0:
					continue
				if not _group_blocked(ss, g, xf, pass_i == 1):
					found = true
					if xf != Transform3D.IDENTITY:
						_grp_xf[g] = xf
					if pass_i == 1 and g == &"berm":
						_berm_hidden = true
					_plog("CUTSCENE_PROBE group=%s placed pass=%d yaw=%.0f off=%s tries=%d" % [g, pass_i,
							rad_to_deg(xf.basis.get_euler().y), xf.origin, tries])
					break
		if not found:
			_probe_report(ss, g)
			_grp_drop[g] = true
			_plog("CUTSCENE_PROBE group=%s dropped (no free spot in %d tries)" % [g, tries])


func _free_stage() -> void:
	_apply_shot_hides(-1)
	_shot_hides.clear()
	if _stage != null and is_instance_valid(_stage):
		_stage.queue_free()
	_stage = null
	_witt = null
	_witt_is_actor = false
	_stand_ins.clear()
	_drones.clear()
	_drone_lights.clear()
	_bots.clear()
	_robots.clear()
	_robot_paths.clear()
	_holo = null
	_holo_pulse_mat = null
	_blink_mat = null
	_grate_lid = null
	_shadow_caster = null
	_slide_rule = null
	_slide_rule_state = 0
	_rule_in_hand = false
	_prepared_key = ""


func _update_handback_targets() -> void:
	var cam: Camera3D = _handback_camera()
	var pos_l: Vector3 = SQUAD_EYE
	var look_l: Vector3 = SQUAD_EYE + Vector3(0.0, 0.0, -10.0)
	var fov: float = 75.0
	if cam != null:
		pos_l = _local(cam.global_position)
		look_l = _local(cam.global_position - cam.global_basis.z * 10.0)
		fov = cam.fov
	elif _local_stand_in < _stand_ins.size():
		pos_l = _stand_ins[_local_stand_in].position + Vector3(0.0, 1.62, 0.0)
		look_l = pos_l + Vector3(0.0, 0.0, -10.0)
	_targets[&"fp_pos"] = pos_l
	_targets[&"fp_look"] = look_l
	_targets[&"fp_fov"] = fov


func _build_witt() -> void:
	_witt = null
	_witt_is_actor = false
	if ResourceLoader.exists(WITT_ACTOR_PATH):
		var scr: Script = load(WITT_ACTOR_PATH)
		if scr != null and scr.can_instantiate():
			var w: Variant = scr.new()
			if w is Node3D:
				_witt = w
				_witt.name = "Witt"
				_stage.add_child(_witt)
				if _witt.has_method(&"set_auto_advance"):
					_witt.call(&"set_auto_advance", false)
				if _witt.has_method(&"build"):
					_witt.call(&"build")
				_witt_is_actor = true
			elif w is Node:
				(w as Node).free()
	if _witt == null:
		_witt = _make_fallback_witt()
		_stage.add_child(_witt)
	_witt.position = WITT_PATH[0]
	_witt.visible = false


func _build_stand_ins() -> void:
	var n: int = clampi(_player_count, 1, 5)
	var players: Array[Node] = _all_players()
	var scr: Script = null
	if ResourceLoader.exists(STAND_IN_PATH):
		scr = load(STAND_IN_PATH)
	_local_stand_in = 0
	for i in n:
		var slot: Vector3 = SQUAD_SLOTS[i]
		var color_idx: int = i
		if i < players.size():
			var p: Node3D = players[i] as Node3D
			if p != null and p.is_inside_tree():
				var lp: Vector3 = _local(p.global_position)
				if Vector2(lp.x - slot.x, lp.z - slot.z).length() < 15.0:
					slot = Vector3(lp.x, 0.0, lp.z)
			if p != null and "color_index" in p:
				color_idx = int(p.get("color_index"))
			if p != null and p.has_method(&"is_local") and bool(p.call(&"is_local")):
				_local_stand_in = i
		var s: Node3D = null
		if scr != null and scr.can_instantiate():
			var v: Variant = scr.new()
			if v is Node3D:
				s = v
				_stage.add_child(s)
				if s.has_method(&"build"):
					s.call(&"build", clampi(color_idx, 0, 4))
			elif v is Node:
				(v as Node).free()
		if s == null:
			s = _make_fallback_stand_in(PLAYER_COLORS[clampi(color_idx, 0, 4)])
			_stage.add_child(s)
		s.name = "StandIn%d" % i
		s.position = slot
		_stand_ins.append(s)


func _stand_in_pose(s: Node3D, pose: StringName) -> void:
	if s == null or not is_instance_valid(s):
		return
	if s.has_method(&"play_pose"):
		s.call(&"play_pose", pose)
		return
	var gun: Node3D = s.get_node_or_null("Gun") as Node3D
	var arms: Node3D = s.get_node_or_null("Arms") as Node3D
	var head: Node3D = s.get_node_or_null("Head") as Node3D
	if gun != null:
		gun.visible = pose == &"draw_weapon"
	if arms != null:
		arms.rotation.x = deg_to_rad(70.0) if pose == &"draw_weapon" else 0.0
	if head != null:
		head.rotation.x = deg_to_rad(28.0) if pose == &"look_up" else 0.0


func _build_set_dressing() -> void:
	var root := Node3D.new()
	root.name = "Set"
	_stage.add_child(root)
	# Construction fence Witt appears from behind (posts + orange scrim panels + a sign).
	var post_mat := _mat(Color(0.55, 0.56, 0.58), 0.5, 0.7)
	var scrim_mat := _mat(Color(0.86, 0.38, 0.08), 0.9)
	var fence: Node3D = _group_node(&"fence")
	var x: float = FENCE_X0
	while x <= FENCE_X1 + 0.01:
		_mesh(fence, _cyl(0.035, 2.1), post_mat, Vector3(x, 1.05, FENCE_Z))
		_mesh(fence, _box(Vector3(0.5, 0.06, 0.32)), _mat(Color(0.2, 0.2, 0.2), 0.8), Vector3(x, 0.03, FENCE_Z))
		x += 1.7
	var panel_w: float = FENCE_X1 - FENCE_X0
	_mesh(fence, _box(Vector3(panel_w, 1.8, 0.03)), scrim_mat, Vector3((FENCE_X0 + FENCE_X1) * 0.5, 1.05, FENCE_Z))
	_mesh(fence, _box(Vector3(panel_w, 0.05, 0.05)), post_mat, Vector3((FENCE_X0 + FENCE_X1) * 0.5, 2.0, FENCE_Z))
	var sign_l := _label(fence, "CAMPUS CONSTRUCTION\nAREA CLOSED", Vector3(-4.05, 1.35, FENCE_Z + 0.075), 40, Color(0.08, 0.08, 0.08))
	sign_l.pixel_size = 0.004
	_mesh(fence, _box(Vector3(1.75, 0.6, 0.02)), _mat(Color(0.95, 0.93, 0.85), 0.8), Vector3(-4.05, 1.35, FENCE_Z + 0.05))
	# Barricade + crates.
	var crate_mat := _mat(Color(0.5, 0.36, 0.2), 0.85)
	_mesh(root, _box(Vector3(0.62, 0.62, 0.62)), crate_mat, RADIO_CRATE + Vector3(0.0, 0.31, 0.0)).set_meta(&"cine_occluder", true)
	_mesh(root, _box(Vector3(0.66, 0.6, 0.6)), crate_mat, HOLO_CRATE + Vector3(0.0, 0.3, 0.0)).set_meta(&"cine_occluder", true)
	_mesh(root, _box(Vector3(0.5, 0.45, 0.5)), crate_mat, RADIO_CRATE + Vector3(-0.75, 0.225, -0.2), Vector3(0.0, 0.4, 0.0)).set_meta(&"cine_occluder", true)
	_build_barricade(fence, Vector3(-0.9, 0.0, FENCE_Z + 0.2), 0.25)
	# Squad-side radio (beat 2 close-up).
	root.add_child(_make_radio_prop())
	(root.get_child(root.get_child_count() - 1) as Node3D).position = RADIO_POS + Vector3(0.0, -0.04, 0.0)
	for rm: Node in root.get_child(root.get_child_count() - 1).find_children("*", "MeshInstance3D", true, false):
		rm.set_meta(&"cine_occluder", true)
	# Steam-tunnel grate (lid hinged on its north edge) with a little steam.
	var grate := Node3D.new()
	grate.name = "Grate"
	root.add_child(grate)
	grate.position = GRATE_POS
	var iron := _mat(Color(0.16, 0.16, 0.17), 0.55, 0.8)
	_mesh(grate, _box(Vector3(1.4, 0.04, 1.4)), iron, Vector3(0.0, 0.02, 0.0))
	_mesh(grate, _box(Vector3(1.2, 0.045, 1.2)), _mat(Color(0.01, 0.01, 0.01), 1.0), Vector3(0.0, 0.025, 0.0))
	_grate_lid = Node3D.new()
	_grate_lid.name = "Lid"
	grate.add_child(_grate_lid)
	_grate_lid.position = Vector3(0.0, 0.05, -0.6)
	for i in 7:
		_mesh(_grate_lid, _box(Vector3(0.05, 0.035, 1.2)), iron, Vector3(-0.51 + float(i) * 0.17, 0.0, 0.6))
	for zz: float in [0.05, 0.6, 1.15]:
		_mesh(_grate_lid, _box(Vector3(1.2, 0.035, 0.05)), iron, Vector3(0.0, 0.0, zz))
	var steam := CPUParticles3D.new()
	steam.name = "Steam"
	grate.add_child(steam)
	steam.position = Vector3(0.0, 0.1, 0.0)
	steam.amount = 24
	steam.lifetime = 2.4
	steam.direction = Vector3.UP
	steam.spread = 18.0
	steam.initial_velocity_min = 0.4
	steam.initial_velocity_max = 0.9
	steam.gravity = Vector3(0.0, 0.25, 0.0)
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	steam.emission_box_extents = Vector3(0.5, 0.02, 0.5)
	steam.scale_amount_min = 0.6
	steam.scale_amount_max = 1.4
	var puff := QuadMesh.new()
	puff.size = Vector2(0.7, 0.7)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff_mat.albedo_color = Color(0.92, 0.92, 0.94, 0.16)
	puff_mat.vertex_color_use_as_albedo = true
	puff_mat.albedo_texture = _soft_dot_texture()
	puff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	puff_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	puff.material = puff_mat
	steam.mesh = puff
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.25, Color(1, 1, 1, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	steam.color_ramp = fade
	# Brass seal (generic gear + rings; not a real university seal).
	var seal := Node3D.new()
	seal.name = "BrassSeal"
	root.add_child(seal)
	seal.position = SEAL_POS
	var brass := _mat(Color(0.74, 0.56, 0.26), 0.32, 1.0)
	var brass_dark := _mat(Color(0.45, 0.32, 0.14), 0.5, 1.0)
	_mesh(seal, _cyl(1.1, 0.03), brass_dark, Vector3(0.0, 0.015, 0.0))
	_mesh(seal, _cyl(1.0, 0.04), brass, Vector3(0.0, 0.02, 0.0))
	_mesh(seal, _cyl(0.78, 0.05), brass_dark, Vector3(0.0, 0.025, 0.0))
	_mesh(seal, _cyl(0.5, 0.06), brass, Vector3(0.0, 0.03, 0.0))
	for i in 14:
		var a: float = float(i) * TAU / 14.0
		_mesh(seal, _box(Vector3(0.16, 0.06, 0.14)), brass, Vector3(cos(a) * 0.56, 0.03, sin(a) * 0.56), Vector3(0.0, -a, 0.0))
	_mesh(seal, _cyl(0.16, 0.07), brass_dark, Vector3(0.0, 0.035, 0.0))
	for i in 3:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.86 + float(i) * 0.06
		tor.outer_radius = 0.88 + float(i) * 0.06
		_mesh(seal, tor, brass, Vector3(0.0, 0.045, 0.0))


func _build_barricade(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var b := Node3D.new()
	parent.add_child(b)
	b.position = pos
	b.rotation.y = yaw
	var white := _mat(Color(0.92, 0.92, 0.9), 0.6)
	var orange := _mat(Color(0.95, 0.42, 0.06), 0.6)
	for xx: float in [-0.6, 0.6]:
		_mesh(b, _box(Vector3(0.06, 1.0, 0.06)), white, Vector3(xx, 0.5, 0.0))
	for i in 2:
		_mesh(b, _box(Vector3(1.4, 0.18, 0.04)), orange if i == 0 else white, Vector3(0.0, 0.85 - float(i) * 0.3, 0.0))


func _build_hologram() -> void:
	var root := Node3D.new()
	root.name = "Hologram"
	_stage.add_child(root)
	# Projector on the crate + faint cyan beam (part of the map node so it hides with it).
	_mesh(root, _box(Vector3(0.22, 0.1, 0.22)), _mat(Color(0.7, 0.52, 0.24), 0.35, 1.0), HOLO_CRATE + Vector3(0.0, 0.65, 0.0)).set_meta(&"cine_occluder", true)
	_holo = Node3D.new()
	_holo.name = "Map"
	root.add_child(_holo)
	_holo.position = HOLO_POS
	var beam := CylinderMesh.new()
	beam.top_radius = HOLO_WIDTH * 0.5
	beam.bottom_radius = 0.05
	beam.height = HOLO_POS.y - 0.7
	beam.cap_top = false
	beam.cap_bottom = false
	_mesh(_holo, beam, _holo_mat(Color(0.3, 0.8, 1.0, 0.008)), Vector3(0.0, -beam.height * 0.5, 0.0))
	var disc := CylinderMesh.new()
	disc.top_radius = HOLO_WIDTH * 0.56
	disc.bottom_radius = HOLO_WIDTH * 0.56
	disc.height = 0.004
	_mesh(_holo, disc, _holo_mat(Color(0.2, 0.6, 0.9, 0.045)), Vector3.ZERO)
	# Survey grid so the plate reads as a map, not a pool.
	var grid_mat := _holo_mat(Color(0.5, 0.92, 1.0, 0.22))
	var gr: float = HOLO_WIDTH * 0.55
	for gi in range(-6, 7):
		var o: float = float(gi) / 6.0 * gr * 0.95
		var chord: float = 2.0 * sqrt(maxf(0.0, gr * gr - o * o))
		if chord < 0.02:
			continue
		_mesh(_holo, _box(Vector3(chord, 0.001, 0.0025)), grid_mat, Vector3(0.0, 0.003, o))
		_mesh(_holo, _box(Vector3(0.0025, 0.001, chord)), grid_mat, Vector3(o, 0.003, 0.0))
	var ring := TorusMesh.new()
	ring.inner_radius = HOLO_WIDTH * 0.555
	ring.outer_radius = HOLO_WIDTH * 0.57
	_mesh(_holo, ring, _holo_mat(Color(0.45, 0.9, 1.0, 0.7)), Vector3.ZERO)
	var s: float = HOLO_WIDTH / CAMPUS_SPAN
	var buildings: Array = _campus_buildings()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _box(Vector3.ONE)
	mm.instance_count = buildings.size()
	var dining_codes: Array[String] = []
	for d: Array in DINING_COURTS:
		dining_codes.append(String(d[0]))
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var c: Vector2 = b["c"]
		var sz: Vector2 = b["s"]
		var h: float = maxf(0.004, float(b["h"]) * s * 2.2)
		var p := Vector3((c.x - CAMPUS_CENTER.x) * s, 0.004 + h * 0.5, (c.y - CAMPUS_CENTER.y) * s)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(maxf(0.004, sz.x * s), h, maxf(0.004, sz.y * s))), p))
		var dining: bool = dining_codes.has(String(b["code"]))
		mm.set_instance_color(i, Color(1.0, 0.36, 0.12, 0.95) if dining else Color(0.42, 0.86, 1.0, 0.42))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _holo_mat(Color(1, 1, 1, 1))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo.add_child(mmi)
	# Bright footprint outlines on the plate (slightly oversized flat copies) so buildings pop.
	var fp := MultiMesh.new()
	fp.transform_format = MultiMesh.TRANSFORM_3D
	fp.use_colors = true
	fp.mesh = _box(Vector3.ONE)
	fp.instance_count = buildings.size()
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var c: Vector2 = b["c"]
		var sz: Vector2 = b["s"]
		var p := Vector3((c.x - CAMPUS_CENTER.x) * s, 0.0045, (c.y - CAMPUS_CENTER.y) * s)
		fp.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(maxf(0.006, sz.x * s * 1.18), 0.0012,
				maxf(0.006, sz.y * s * 1.18))), p))
		var dining: bool = dining_codes.has(String(b["code"]))
		fp.set_instance_color(i, Color(1.0, 0.5, 0.2, 0.8) if dining else Color(0.6, 0.95, 1.0, 0.55))
	var fpi := MultiMeshInstance3D.new()
	fpi.multimesh = fp
	fpi.material_override = _holo_mat(Color(1, 1, 1, 1))
	fpi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo.add_child(fpi)
	# Pulsing orange-red columns over the captured dining courts + gold Bell Tower marker.
	_holo_pulse_mat = _glow_mat(Color(1.0, 0.3, 0.1, 0.8), 1.4)
	for d: Array in DINING_COURTS:
		var xz: Vector2 = _building_center(String(d[0]), d[1])
		var col := CylinderMesh.new()
		col.top_radius = 0.004
		col.bottom_radius = 0.012
		col.height = 0.16
		_mesh(_holo, col, _holo_pulse_mat, Vector3((xz.x - CAMPUS_CENTER.x) * s, 0.08, (xz.y - CAMPUS_CENTER.y) * s))
	var tower := CylinderMesh.new()
	tower.top_radius = 0.003
	tower.bottom_radius = 0.008
	tower.height = 0.12
	_mesh(_holo, tower, _glow_mat(Color(1.0, 0.86, 0.45, 0.95), 1.6), Vector3(-CAMPUS_CENTER.x * s, 0.06, -CAMPUS_CENTER.y * s))
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.45, 0.85, 1.0)
	glow.light_energy = 0.35
	glow.omni_range = 1.8
	_holo.add_child(glow)


## Unshaded additive hologram material; per-instance vertex colours tint it.
func _holo_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_receive_shadows = true
	return m


## Soft round sprite for steam puffs (cached).
var _soft_dot: Texture2D = null
func _soft_dot_texture() -> Texture2D:
	if _soft_dot != null:
		return _soft_dot
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.45))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_soft_dot = tex
	return tex


func _campus_buildings() -> Array:
	var out: Array = []
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var scr: Script = load(OSM_LOADER_PATH)
		if scr != null and scr.can_instantiate():
			scr.call(&"ensure_loaded")
			var all: Variant = scr.call(&"get_all_buildings")
			if all is Array:
				for v: Variant in all:
					if not (v is Dictionary):
						continue
					var b: Dictionary = v
					var c: Variant = b.get("center_xz", null)
					var sz: Variant = b.get("size_xz", null)
					if c is Vector2 and sz is Vector2:
						out.append({"c": c, "s": sz, "h": float(b.get("height_m", 12.0)), "code": String(b.get("short_code", ""))})
	if out.is_empty():
		# Coarse stand-in campus grid so the insert still reads as a map.
		var rng := RandomNumberGenerator.new()
		rng.seed = 1869
		for i in 160:
			var c2 := Vector2(rng.randf_range(-950.0, 400.0), rng.randf_range(-800.0, 620.0))
			out.append({"c": c2, "s": Vector2(rng.randf_range(20.0, 80.0), rng.randf_range(20.0, 70.0)), "h": rng.randf_range(8.0, 30.0), "code": ""})
		for d: Array in DINING_COURTS:
			out.append({"c": d[1], "s": Vector2(60.0, 50.0), "h": 14.0, "code": d[0]})
	return out


func _building_center(code: String, fallback: Vector2) -> Vector2:
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var scr: Script = load(OSM_LOADER_PATH)
		if scr != null and scr.can_instantiate():
			var b: Variant = scr.call(&"get_building_by_code", code)
			if b is Dictionary and (b as Dictionary).get("center_xz") is Vector2:
				return (b as Dictionary)["center_xz"]
	return fallback


func _build_shack() -> void:
	var root := Node3D.new()
	root.name = "ChickenShack"
	_group_node(&"shack").add_child(root)
	var zc: float = (SHACK_Z0 + SHACK_Z1) * 0.5
	var zlen: float = SHACK_Z1 - SHACK_Z0
	var fx: float = SHACK_FACE_X
	var brick := _mat(Color(0.52, 0.26, 0.19), 0.9)
	var trim := _mat(Color(0.88, 0.85, 0.78), 0.7)
	var red := _mat(Color(0.72, 0.1, 0.09), 0.6)
	var glass := _mat(Color(0.06, 0.08, 0.1), 0.15, 0.4)
	var shutter := _mat(Color(0.55, 0.57, 0.6), 0.45, 0.8)
	if not _shack_facade:
		_mesh(root, _box(Vector3(6.0, 5.2, zlen)), brick, Vector3(fx + 3.0, 2.6, zc))
		_mesh(root, _box(Vector3(6.4, 0.35, zlen + 0.4)), trim, Vector3(fx + 3.0, 5.35, zc))
		_mesh(root, _box(Vector3(5.0, 0.06, zlen + 2.0)), _mat(Color(0.62, 0.61, 0.58), 0.9), Vector3(fx - 2.5, 0.03, zc))
	# Sign band + lettering (generic name per GDD trademark note; the sign is unlit = closed).
	_mesh(root, _box(Vector3(0.12, 1.1, zlen - 3.0)), red, Vector3(fx - 0.06, 3.95, zc))
	var title := _label(root, "Chick-fil-A", Vector3(fx - 0.13, 3.95, zc), 150, Color(0.98, 0.93, 0.82))
	title.pixel_size = 0.0058
	title.rotation.y = -PI * 0.5
	title.outline_size = 10
	title.outline_modulate = Color(0.35, 0.04, 0.03)
	# Door with CLOSED sign, shuttered windows.
	_mesh(root, _box(Vector3(0.08, 2.4, 1.8)), glass, Vector3(fx - 0.04, 1.2, zc))
	_mesh(root, _box(Vector3(0.1, 0.12, 1.9)), trim, Vector3(fx - 0.05, 2.45, zc))
	_mesh(root, _box(Vector3(0.03, 0.34, 0.8)), _mat(Color(0.95, 0.95, 0.92), 0.6), Vector3(fx - 0.1, 1.55, zc))
	var closed := _label(root, "CLOSED", Vector3(fx - 0.12, 1.55, zc), 64, Color(0.85, 0.08, 0.06))
	closed.pixel_size = 0.0035
	closed.rotation.y = -PI * 0.5
	for side: float in [-1.0, 1.0]:
		var wz: float = zc + side * 3.6
		_mesh(root, _box(Vector3(0.08, 2.0, 3.6)), glass, Vector3(fx - 0.04, 1.6, wz))
		for j in 12:
			_mesh(root, _box(Vector3(0.05, 0.15, 3.7)), shutter, Vector3(fx - 0.1, 0.7 + float(j) * 0.165, wz))
		_mesh(root, _box(Vector3(0.25, 0.3, 3.9)), shutter, Vector3(fx - 0.14, 2.75, wz))
	# Striped awning.
	for j in 9:
		var az: float = SHACK_Z0 + 1.5 + float(j) * (zlen - 3.0) / 9.0 + (zlen - 3.0) / 18.0
		var awn := _mesh(root, _box(Vector3(1.4, 0.04, (zlen - 3.0) / 9.0)), red if j % 2 == 0 else trim,
				Vector3(fx - 0.62, 3.05, az))
		awn.rotation.z = deg_to_rad(-22.0)
	# A cold, unlit menu board inside the glass reads as "closed" too.
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.6)
	lamp.light_energy = 0.0
	root.add_child(lamp)


func _build_drones() -> void:
	_blink_mat = _glow_mat(Color(1.0, 0.1, 0.06, 1.0), 2.0)
	_blink_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	for i in DRONE_COUNT:
		var d := Node3D.new()
		d.name = "Drone%d" % i
		_stage.add_child(d)
		var vis: Node3D = _robot_visual(&"build_valkyrie_drone")
		if vis == null:
			vis = _make_fallback_drone()
		vis.scale = Vector3.ONE * 1.7
		d.add_child(vis)
		_mesh(d, _sphere(0.08), _blink_mat, Vector3(0.0, -0.25, 0.0))
		var spot := SpotLight3D.new()
		spot.name = "Spot"
		spot.light_color = Color(0.86, 0.92, 1.0)
		spot.spot_range = 22.0
		spot.spot_angle = 16.0
		spot.spot_attenuation = 0.6
		spot.shadow_enabled = false
		spot.visible = false
		spot.position = Vector3(0.0, -0.35, 0.0)
		d.add_child(spot)
		_drones.append(d)
		_drone_lights.append(spot)


func _build_bots_and_robots() -> void:
	for i in 3:
		var b := Node3D.new()
		b.name = "DeliveryBot%d" % i
		_group_node(&"shack").add_child(b)
		var vis: Node3D = _robot_visual(&"build_star_stalker")
		if vis == null:
			vis = _make_fallback_robot(0.9, Color(0.85, 0.85, 0.82))
		b.add_child(vis)
		# The orange LIDAR pennant mast reads as glowing blobs at this distance: drop it for the insert.
		var mast: Node = vis.get_node_or_null("LidarMastMesh")
		if mast is Node3D:
			(mast as Node3D).visible = false
		b.visible = false
		_bots.append(b)
	# Walkers up front; the boxy mortars (which read like parked cars) only in the back row.
	var kinds: Array[StringName] = [&"build_boiler_hound", &"build_star_stalker", &"build_boiler_hound",
		&"build_star_stalker", &"build_boiler_hound", &"build_hotbox_mortar",
		&"build_boiler_hound", &"build_star_stalker", &"build_hotbox_mortar"]
	var count: int = 9
	var eye_mat := _glow_mat(Color(1.0, 0.18, 0.1), 6.0)
	var lamp_mat := _glow_mat(Color(1.0, 0.92, 0.75), 5.0)
	for i in count:
		var r := Node3D.new()
		r.name = "Robot%d" % i
		_group_node(&"berm").add_child(r)
		var vis: Node3D = _robot_visual(kinds[i % kinds.size()])
		if vis == null:
			vis = _make_fallback_robot(1.3, Color(0.3, 0.32, 0.36))
		vis.scale = Vector3.ONE * 1.25
		r.add_child(vis)
		# Face-side lights (robot front is -Z): bright red eye + twin headlamps, a forward spot that
		# pools light on the ground ahead, and a small red fill so the faces read against the low sun.
		var eye_l := Vector3(0.0, 1.0, -0.7)
		var sock: Node3D = vis.find_child("Socket_Eye", true, false) as Node3D
		if sock != null:
			eye_l = vis.transform * sock.position
		var orb := SphereMesh.new()
		orb.radius = 0.07
		orb.height = 0.14
		_mesh(r, orb, eye_mat, eye_l + Vector3(0.0, 0.0, -0.05)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lamp := SphereMesh.new()
		lamp.radius = 0.045
		lamp.height = 0.09
		for sx: float in [-0.2, 0.2]:
			_mesh(r, lamp, lamp_mat, eye_l + Vector3(sx, -0.14, -0.04)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var head := SpotLight3D.new()
		head.light_color = Color(1.0, 0.88, 0.7)
		head.light_energy = 4.0
		head.spot_range = 10.0
		head.spot_angle = 28.0
		head.shadow_enabled = false
		head.position = eye_l + Vector3(0.0, -0.1, -0.1)
		head.rotation = Vector3(deg_to_rad(-14.0), 0.0, 0.0)
		r.add_child(head)
		var eye := OmniLight3D.new()
		eye.light_color = Color(1.0, 0.22, 0.12)
		eye.light_energy = 1.2
		eye.omni_range = 1.6
		eye.position = eye_l + Vector3(0.0, 0.0, -0.35)
		r.add_child(eye)
		r.visible = false
		# Staggered rows (row 0 nearest the crest) climbing over the berm east of the squad.
		var row: int = i % 3
		var z0: float = BERM_C.z - 6.0 + float(i) * 1.5
		var start := Vector3(BERM_C.x + 11.0 + float(row) * 2.6, 0.0, z0 + float(row) * 0.8)
		var finish := Vector3(BERM_C.x - 8.0 + float(row) * 2.4, 0.0, lerpf(z0, BERM_C.z, 0.25))
		_robot_paths.append([start, finish, float(row) * 0.55 + float(i % 2) * 0.2])
		_robots.append(r)
	# Low grassy berm the robots crest (cosmetic stage mesh, no collision).
	var berm := MeshInstance3D.new()
	berm.name = "Berm"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 32
	sm.rings = 16
	berm.mesh = sm
	berm.material_override = _mat(Color(0.3, 0.34, 0.2), 0.95)
	berm.scale = BERM_R
	berm.position = Vector3(BERM_C.x, BERM_SINK, BERM_C.z)
	berm.visible = not _berm_hidden
	_group_node(&"berm").add_child(berm)


## Height of the berm surface (anchor space) at x/z; 0 off the mound.
func _berm_y(x: float, z: float) -> float:
	var dx: float = (x - BERM_C.x) / BERM_R.x
	var dz: float = (z - BERM_C.z) / BERM_R.z
	var q: float = 1.0 - dx * dx - dz * dz
	if q <= 0.0 or _berm_hidden:
		return 0.0
	return maxf(0.0, BERM_SINK + BERM_R.y * sqrt(q))


func _build_shadow_caster() -> void:
	# Shadow-only carrier silhouette; its shadow sweeps the plaza in the establishing shot.
	_shadow_caster = Node3D.new()
	_shadow_caster.name = "ShadowCarrier"
	_stage.add_child(_shadow_caster)
	var m := _mat(Color(0.1, 0.1, 0.1), 1.0)
	var parts: Array = [
		[_box(Vector3(5.0, 1.4, 12.0)), Vector3.ZERO, 0.0],
		[_box(Vector3(18.0, 0.5, 1.6)), Vector3(0.0, 0.0, -2.5), 0.0],
		[_box(Vector3(14.0, 0.5, 1.2)), Vector3(0.0, 0.0, 4.0), 0.0],
	]
	for p: Array in parts:
		var mi := _mesh(_shadow_caster, p[0], m, p[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for c: Vector3 in [Vector3(-8.5, 0.3, -2.5), Vector3(8.5, 0.3, -2.5), Vector3(-6.5, 0.3, 4.0), Vector3(6.5, 0.3, 4.0)]:
		var ring := TorusMesh.new()
		ring.inner_radius = 2.0
		ring.outer_radius = 2.4
		var mi2 := _mesh(_shadow_caster, ring, m, c)
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow_caster.visible = false


func _robot_visual(builder: StringName) -> Node3D:
	if not ResourceLoader.exists(ROBOT_BUILDER_PATH):
		return null
	var scr: Script = load(ROBOT_BUILDER_PATH)
	if scr == null or not scr.can_instantiate():
		return null
	var v: Variant = scr.call(builder)
	return v as Node3D


# ================================================================== lighting (dawn preset)

const DAWN_SUN_EULER_DEG := Vector3(-17.0, 64.0, 0.0)   # low sun in the east-south-east
const DAWN := {
	"light_color": Color(1.0, 0.71, 0.46), "light_energy": 1.65, "shadow_enabled": true,
	"ambient_light_color": Color(0.42, 0.5, 0.66), "ambient_light_energy": 0.7,
	"fog_light_color": Color(0.86, 0.66, 0.52), "fog_light_energy": 0.85, "fog_density": 0.0015,
	"fog_sun_scatter": 0.3, "fog_sky_affect": 0.22,
	"sky_top_color": Color(0.24, 0.36, 0.6), "sky_horizon_color": Color(0.96, 0.66, 0.46),
	"ground_horizon_color": Color(0.52, 0.44, 0.4), "sky_energy_multiplier": 1.05,
}
const DAWN_SKY_SHADER := {
	"zenith_color": Color(0.22, 0.34, 0.58), "horizon_color": Color(0.95, 0.64, 0.44),
	"city_glow_color": Color(0.9, 0.6, 0.4), "cloud_lit_color": Color(1.0, 0.78, 0.6),
	"cloud_dark_color": Color(0.36, 0.36, 0.44), "cloud_coverage": 0.42, "sky_energy": 1.15,
	"lightning_flash": 0.0, "heat_crimson_tint": 0.0,
}


func _resolve_env() -> Environment:
	if _world != null and is_instance_valid(_world) and _world.has_method(&"get_world_environment"):
		var we: Variant = _world.call(&"get_world_environment")
		if we is WorldEnvironment and (we as WorldEnvironment).environment != null:
			return (we as WorldEnvironment).environment
	var vp: Viewport = get_viewport()
	if vp != null and vp.world_3d != null and vp.world_3d.environment != null:
		return vp.world_3d.environment
	var root: Node = _stage_parent()
	if root != null:
		for n: Node in root.find_children("*", "WorldEnvironment", true, false):
			if (n as WorldEnvironment).environment != null:
				return (n as WorldEnvironment).environment
	return null


func _resolve_sun() -> DirectionalLight3D:
	if _world != null and is_instance_valid(_world) and _world.has_method(&"get_directional_light"):
		var l: Variant = _world.call(&"get_directional_light")
		if l is DirectionalLight3D:
			return l
	var root: Node = _stage_parent()
	if root != null:
		for n: Node in root.find_children("*", "DirectionalLight3D", true, false):
			if (n as DirectionalLight3D).visible:
				return n
	return null


func _snap(obj: Object, prop: String, dawn_value: Variant) -> void:
	if obj == null or not (prop in obj):
		return
	var cur: Variant = obj.get(prop)
	_light_snap.append([obj, prop, cur, dawn_value, cur])   # [obj, prop, orig, dawn, last_set]


func _apply_lighting_snapshot() -> void:
	_light_snap.clear()
	_sky_snap.clear()
	_light_blend = 1.0
	_weather = null
	_weather_auto_cycle = null
	if _world != null and is_instance_valid(_world) and _world.has_method(&"get_weather_controller"):
		_weather = _world.call(&"get_weather_controller")
	if _weather != null and "auto_cycle_enabled" in _weather:
		_weather_auto_cycle = _weather.get("auto_cycle_enabled")
		_weather.set("auto_cycle_enabled", false)
	_sun = _resolve_sun()
	var dawn_basis := Basis.from_euler(DAWN_SUN_EULER_DEG * (PI / 180.0))
	_sun_basis_dawn = _anchor.basis.orthonormalized() * dawn_basis
	if _sun != null:
		_sun_basis_snap = _sun.global_basis
		_sun_basis_set = _sun_basis_snap
		for p: String in ["light_color", "light_energy", "shadow_enabled"]:
			_snap(_sun, p, DAWN[p])
	var env: Environment = _resolve_env()
	if env == null:
		return
	for p: String in ["ambient_light_color", "ambient_light_energy", "fog_light_color", "fog_light_energy",
			"fog_density", "fog_sun_scatter", "fog_sky_affect"]:
		_snap(env, p, DAWN[p])
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky: ProceduralSkyMaterial = env.sky.sky_material
		for p: String in ["sky_top_color", "sky_horizon_color", "ground_horizon_color", "sky_energy_multiplier"]:
			_snap(sky, p, DAWN[p])
	elif env.sky != null and env.sky.sky_material is ShaderMaterial:
		var smat: ShaderMaterial = env.sky.sky_material
		for p: String in DAWN_SKY_SHADER.keys():
			var cur: Variant = smat.get_shader_parameter(p)
			if cur != null:
				_sky_snap.append([smat, p, cur, DAWN_SKY_SHADER[p], cur])


static func _mix(a: Variant, b: Variant, w: float) -> Variant:
	if a is float and (b is float or b is int):
		return lerpf(a, float(b), w)
	if a is Color and b is Color:
		return (a as Color).lerp(b, w)
	return b if w >= 0.5 else a


func _update_lighting(t: float) -> void:
	if _tl.is_empty():
		return
	var w: float = 1.0 - _smooth01((t - _mark("handback")) / HANDBACK_SEC)
	_light_blend = w
	if _sun != null and is_instance_valid(_sun):
		var qa := Quaternion(_sun_basis_snap.orthonormalized())
		var qb := Quaternion(_sun_basis_dawn.orthonormalized())
		_sun.global_basis = Basis(qa.slerp(qb, w))
		_sun_basis_set = _sun.global_basis
	for s: Array in _light_snap:
		var o: Variant = s[0]
		if is_instance_valid(o):
			(o as Object).set(s[1], _mix(s[2], s[3], w))
			s[4] = (o as Object).get(s[1])
	for s: Array in _sky_snap:
		var m: Variant = s[0]
		if is_instance_valid(m):
			(m as ShaderMaterial).set_shader_parameter(s[1], _mix(s[2], s[3], w))
			s[4] = (m as ShaderMaterial).get_shader_parameter(s[1])


static func _same(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	if a is Color and b is Color:
		return (a as Color).is_equal_approx(b)
	if a is Basis and b is Basis:
		return (a as Basis).is_equal_approx(b)
	if typeof(a) != typeof(b):
		return false
	return a == b


func _restore_lighting() -> void:
	# Only revert values that still equal what the director last wrote (another system may have
	# changed them meanwhile, e.g. the weather controller).
	if _sun != null and is_instance_valid(_sun) and _same(_sun.global_basis, _sun_basis_set):
		_sun.global_basis = _sun_basis_snap
	for s: Array in _light_snap:
		var o: Variant = s[0]
		if is_instance_valid(o) and _same((o as Object).get(s[1]), s[4]):
			(o as Object).set(s[1], s[2])
	for s: Array in _sky_snap:
		var m: Variant = s[0]
		if is_instance_valid(m) and _same((m as ShaderMaterial).get_shader_parameter(s[1]), s[4]):
			(m as ShaderMaterial).set_shader_parameter(s[1], s[2])
	_light_snap.clear()
	_sky_snap.clear()
	if _weather != null and is_instance_valid(_weather) and _weather_auto_cycle != null \
			and _weather.get("auto_cycle_enabled") == false:
		_weather.set("auto_cycle_enabled", _weather_auto_cycle)
	_weather = null
	_sun = null


# ================================================================== audio

func _audio_parent() -> Node:
	if _audio_root == null or not is_instance_valid(_audio_root):
		_audio_root = Node.new()
		_audio_root.name = "CutsceneAudio"
		add_child(_audio_root)
	return _audio_root


static func _bus_or_master(names: Array[String]) -> StringName:
	for n: String in names:
		if AudioServer.get_bus_index(n) >= 0:
			return StringName(n)
	return &"Master"


func _play_voice(line: Dictionary, into: float, _remaining: float) -> void:
	var path: String = String(line.get("stream_path", ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var stream: AudioStream = load(path) as AudioStream
	if stream == null:
		return
	var bus: StringName = _bus_or_master(["Voice_Advisor", "Voice"])
	if line.get("speaker", &"") == &"aurelius":
		bus = _bus_or_master(["Voice_PA", "Voice_Aurelius", "Voice"])
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method(&"play_voice_stream"):
		var v: Variant = ad.call(&"play_voice_stream", stream, bus, into)
		if v is Node:
			_voice_players.append(v)
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	_fallback_audio_parent().add_child(p)
	p.play(into)
	p.finished.connect(p.queue_free)
	_voice_players.append(p)


func _play_sfx(id: StringName, pitch: float, db: float) -> void:
	var stream: AudioStream = _sfx_stream(id)
	if stream == null:
		return
	var bus: StringName = _bus_or_master(["SFX"])
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method(&"play_voice_stream"):
		# AudioDirector's stream-play entry point (play_sfx() only takes registry ids).
		var v: Variant = ad.call(&"play_voice_stream", stream, bus, 0.0)
		if v is AudioStreamPlayer:
			var ap: AudioStreamPlayer = v
			ap.pitch_scale = clampf(pitch, 0.1, 4.0)
			ap.volume_db = db
			_voice_players.append(ap)
			return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.pitch_scale = clampf(pitch, 0.1, 4.0)
	p.volume_db = db
	_fallback_audio_parent().add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	_voice_players.append(p)


## Fallback players live under the stage root so skip/end frees them with the stage.
func _fallback_audio_parent() -> Node:
	if _stage != null and is_instance_valid(_stage):
		return _stage
	return _audio_parent()


func _stop_audio() -> void:
	var ad: Node = get_node_or_null("/root/AudioDirector")
	for o: Variant in _voice_players:
		if is_instance_valid(o):
			var n: Node = o
			if n.has_method(&"stop"):
				n.call(&"stop")
			if ad == null or not ad.is_ancestor_of(n):
				n.queue_free()
	_voice_players.clear()
	if ad != null and ad.has_method(&"stop_voice_streams"):
		ad.call(&"stop_voice_streams")


## Small procedural one-shots (bell, clang, radio static, whoosh) so the intro has texture
## even before real SFX exist. Generated once per director.
func _sfx_stream(id: StringName) -> AudioStreamWAV:
	if _sfx_cache.has(id):
		return _sfx_cache[id]
	var rate := 22050
	var secs := 1.0
	match id:
		&"bell":
			secs = 3.0
		&"static":
			secs = 0.8
		&"whoosh":
			secs = 1.6
	var n: int = int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var lp := 0.0
	var bell_partials: Array = [[0.5, 0.35, 0.9], [1.0, 1.0, 1.3], [1.19, 0.45, 1.8], [1.5, 0.35, 2.2],
			[2.0, 0.5, 2.0], [2.74, 0.25, 3.2], [3.76, 0.15, 4.5]]
	var clang_partials: Array = [[1.0, 1.0, 5.0], [2.76, 0.6, 7.0], [5.4, 0.4, 9.0], [8.93, 0.25, 12.0]]
	for i in n:
		var t: float = float(i) / float(rate)
		var s := 0.0
		match id:
			&"bell":
				for p: Array in bell_partials:
					s += float(p[1]) * exp(-float(p[2]) * t) * sin(TAU * 293.0 * float(p[0]) * t)
				s *= minf(1.0, t * 400.0) * 0.32
			&"clang":
				for p: Array in clang_partials:
					s += float(p[1]) * exp(-float(p[2]) * t) * sin(TAU * 160.0 * float(p[0]) * t)
				s = s * 0.32 + rng.randf_range(-1.0, 1.0) * exp(-t * 30.0) * 0.5
			&"static":
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
				var flutter: float = 0.6 + 0.4 * sin(TAU * 7.0 * t) * sin(TAU * 1.3 * t)
				s = lp * flutter * minf(1.0, (secs - t) * 6.0) * 0.6
			&"whoosh":
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.06 + 0.2 * sin(PI * t / secs))
				s = lp * sin(PI * t / secs) * 1.6
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	_sfx_cache[id] = w
	return w


# ================================================================== procedural fallbacks + helpers

func _make_fallback_witt() -> Node3D:
	var r := Node3D.new()
	r.name = "WittFallback"
	var tweed := _mat(Color(0.42, 0.33, 0.24), 0.9)
	var skin := _mat(Color(0.8, 0.6, 0.5), 0.7)
	_mesh(r, _box(Vector3(0.36, 0.85, 0.22)), _mat(Color(0.18, 0.18, 0.2), 0.8), Vector3(0.0, 0.43, 0.0))
	_mesh(r, _box(Vector3(0.5, 0.62, 0.28)), tweed, Vector3(0.0, 1.17, 0.0))
	_mesh(r, _sphere(0.12), skin, Vector3(0.0, 1.62, 0.0))
	_mesh(r, _sphere(0.125), _mat(Color(0.93, 0.93, 0.92), 0.9), Vector3(0.0, 1.68, 0.03))
	_mesh(r, _box(Vector3(0.2, 0.04, 0.02)), _mat(Color(0.1, 0.1, 0.1), 0.3, 0.6), Vector3(0.0, 1.64, -0.12))
	for x: float in [-0.31, 0.31]:
		_mesh(r, _box(Vector3(0.11, 0.6, 0.12)), tweed, Vector3(x, 1.12, 0.0))
	return r


func _make_fallback_stand_in(c: Color) -> Node3D:
	var r := Node3D.new()
	var hoodie := _mat(c, 0.85)
	_mesh(r, _box(Vector3(0.34, 0.82, 0.22)), _mat(Color(0.14, 0.15, 0.18), 0.8), Vector3(0.0, 0.41, 0.0))
	var torso := CapsuleMesh.new()
	torso.radius = 0.24
	torso.height = 0.78
	_mesh(r, torso, hoodie, Vector3(0.0, 1.18, 0.0))
	var head := Node3D.new()
	head.name = "Head"
	r.add_child(head)
	head.position = Vector3(0.0, 1.58, 0.0)
	_mesh(head, _sphere(0.115), _mat(Color(0.76, 0.58, 0.46), 0.7), Vector3(0.0, 0.04, 0.0))
	_mesh(head, _sphere(0.135), hoodie, Vector3(0.0, 0.06, 0.04))
	_mesh(r, _box(Vector3(0.3, 0.38, 0.16)), _mat(Color(0.2, 0.2, 0.22), 0.8), Vector3(0.0, 1.2, 0.2))
	var arms := Node3D.new()
	arms.name = "Arms"
	r.add_child(arms)
	arms.position = Vector3(0.0, 1.38, 0.0)
	for x: float in [-0.29, 0.29]:
		_mesh(arms, _box(Vector3(0.11, 0.56, 0.12)), hoodie, Vector3(x, -0.26, 0.0))
	var gun := Node3D.new()
	gun.name = "Gun"
	r.add_child(gun)
	gun.position = Vector3(0.12, 1.28, -0.45)
	_mesh(gun, _box(Vector3(0.07, 0.12, 0.42)), _mat(Color(0.12, 0.12, 0.13), 0.4, 0.7), Vector3.ZERO)
	_mesh(gun, _box(Vector3(0.04, 0.03, 0.06)), _mat(Color(0.8, 0.62, 0.25), 0.3, 1.0), Vector3(0.0, 0.08, -0.12))
	gun.visible = false
	return r


func _make_fallback_drone() -> Node3D:
	var r := Node3D.new()
	var dark := _mat(Color(0.2, 0.21, 0.24), 0.4, 0.7)
	_mesh(r, _box(Vector3(0.5, 0.18, 0.6)), dark, Vector3.ZERO)
	for c: Vector3 in [Vector3(-0.42, 0.05, -0.42), Vector3(0.42, 0.05, -0.42), Vector3(-0.42, 0.05, 0.42), Vector3(0.42, 0.05, 0.42)]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.17
		ring.outer_radius = 0.21
		_mesh(r, ring, dark, c)
	return r


func _make_fallback_robot(h: float, c: Color) -> Node3D:
	var r := Node3D.new()
	var m := _mat(c, 0.45, 0.6)
	_mesh(r, _box(Vector3(0.7, h * 0.45, 0.9)), m, Vector3(0.0, h * 0.55, 0.0))
	_mesh(r, _box(Vector3(0.4, 0.22, 0.3)), m, Vector3(0.0, h * 0.86, -0.35))
	_mesh(r, _sphere(0.06), _glow_mat(Color(1.0, 0.15, 0.1, 1.0), 4.0), Vector3(0.0, h * 0.88, -0.51))
	for x: float in [-0.3, 0.3]:
		for z: float in [-0.3, 0.3]:
			_mesh(r, _box(Vector3(0.1, h * 0.36, 0.1)), m, Vector3(x, h * 0.18, z))
	return r


const TABLE_RADIO_SCALE := 1.5


## The table radio is the same red, grilled 103.5 set Witt carries (WittActor.build_radio_1035),
## scaled up a little for the close-up and turned to face +Z (the camera side). Local origin: base
## centre. Falls back to a simple stand-in only when WittActor is unavailable.
func _make_radio_prop() -> Node3D:
	var r := Node3D.new()
	r.name = "Radio"
	var scr: Variant = load(WITT_ACTOR_PATH) if ResourceLoader.exists(WITT_ACTOR_PATH) else null
	if scr is GDScript and (scr as GDScript).get_script_method_list().any(
			func(m: Dictionary) -> bool: return String(m.get("name", "")) == "build_radio_1035"):
		var v: Variant = (scr as GDScript).call(&"build_radio_1035")
		if v is Node3D:
			var set_r := v as Node3D
			set_r.scale = Vector3.ONE * TABLE_RADIO_SCALE
			set_r.rotation = Vector3(0.0, PI, 0.0)
			set_r.position = Vector3(0.0, 0.07 * TABLE_RADIO_SCALE, 0.0)
			r.add_child(set_r)
			return r
	var bakelite := _mat(Color(0.3, 0.17, 0.09), 0.35, 0.1)
	_mesh(r, _box(Vector3(0.34, 0.2, 0.13)), bakelite, Vector3(0.0, 0.1, 0.0))
	_mesh(r, _box(Vector3(0.16, 0.13, 0.01)), _mat(Color(0.12, 0.1, 0.08), 0.9), Vector3(-0.07, 0.1, 0.066))
	var dial := CylinderMesh.new()
	dial.top_radius = 0.045
	dial.bottom_radius = 0.045
	dial.height = 0.012
	var dmi := _mesh(r, dial, _glow_mat(Color(1.0, 0.72, 0.35, 1.0), 1.6), Vector3(0.09, 0.11, 0.07))
	dmi.rotation.x = PI * 0.5
	var ant := _mesh(r, _cyl(0.004, 0.42), _mat(Color(0.75, 0.75, 0.78), 0.2, 1.0), Vector3(0.12, 0.38, -0.02))
	ant.rotation.z = deg_to_rad(-18.0)
	var freq := _label(r, "103.5", Vector3(0.09, 0.17, 0.068), 24, Color(1.0, 0.8, 0.45))
	freq.pixel_size = 0.0018
	return r


func _make_slide_rule_prop() -> Node3D:
	var r := Node3D.new()
	r.name = "SlideRule"
	_mesh(r, _box(Vector3(0.05, 0.02, 0.32)), _mat(Color(0.9, 0.86, 0.74), 0.5), Vector3.ZERO)
	_mesh(r, _box(Vector3(0.056, 0.024, 0.04)), _mat(Color(0.74, 0.56, 0.26), 0.3, 1.0), Vector3(0.0, 0.0, -0.05))
	return r


func _mat(c: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## Additive "light" material (holograms, beams, LEDs). Brightness via emission energy.
func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.0, 0.0, 0.0, c.a)
	m.emission_enabled = true
	m.emission = Color(c.r, c.g, c.b)
	m.emission_energy_multiplier = energy
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cyl(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	return c


static func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _label(parent: Node3D, text: String, pos: Vector3, size: int, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.modulate = c
	l.position = pos
	l.shaded = false
	l.double_sided = false
	l.outline_size = 0
	parent.add_child(l)
	return l
