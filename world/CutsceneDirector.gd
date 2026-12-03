class_name CutsceneDirector
extends Node
## Real-Time 3D In-Engine Camera & Story Cutscene Sequencer for Protocol: Boilermaker.
## Mounted strictly as a child of MainWorld (NEVER under Player) so SmokeTestRunner's
## First-Person Player camera invariant remains 100% pure.
##
## Drives 10 multi-shot real-time 3D campus cutscenes over live West Lafayette geometry,
## rain, lighting, Panopticon searchlight, articulated 3D NPCs, PETE-OMEGA, and vehicles,
## with smooth cubic ease-in-out camera motion, authentic Prof. Witt XTTS v2 audio,
## AURELIUS vocoder speech, procedural SFX, editorial CutsceneOverlay subtitles/title cards,
## [SPACE]/[ENTER] shot advance, [ESC] instant skip, and zero SceneTree pausing.

const SchemasScript = preload("res://core/Schemas.gd")

const CUTSCENE_OVERLAY_PATH: String = "res://ui/CutsceneOverlay.gd"
const WORLD_CULL_MASK: int = 0x7FFFF  # Layers 1..19 (excludes Layer 20 FP viewmodels)
const DEFAULT_CUTSCENE_FOV: float = 58.0

# Editorial Speaker Accent Colors (zero neon cyan; zero "//" separators)
const ACCENT_GOLD: Color = Color(0.812, 0.655, 0.322, 1.00)     # #CFA752 (Witt / Torque / Titles)
const ACCENT_CRIMSON: Color = Color(0.851, 0.282, 0.231, 1.00)  # #D9483B (AURELIUS)
const ACCENT_VANCE: Color = Color(0.420, 0.690, 0.565, 1.00)    # Sage Emerald (Dr. Elena Vance)
const ACCENT_SABLE: Color = Color(0.424, 0.769, 0.878, 1.00)    # Radio Steel-Blue (Sable 99.9 FM)

const ALL_CUTSCENE_IDS: Array[StringName] = [
	&"intro_dead_week",
	&"m01_torque_handoff",
	&"m02_sable_broadcast",
	&"m03_vance_reveal",
	&"m04_pete_omega_entrance",
	&"m05_locomotive_heist",
	&"m06_bell_tower_climax",
	&"m06_nexus_choice",
	&"ending_hard_reset",
	&"ending_root_access",
]

signal cutscene_started(cutscene_id: StringName)
signal cutscene_finished(cutscene_id: StringName, was_skipped: bool)

var _world: Node3D = null
var _player: Node3D = null
var _hud: Node = null

var _camera: Camera3D = null
var _overlay: CanvasLayer = null

var _is_playing: bool = false
var _current_cutscene_id: StringName = &""
var _current_context: Dictionary = {}
var _current_shots: Array[Dictionary] = []
var _current_shot_index: int = -1
var _shot_elapsed: float = 0.0
var _shot_duration: float = 1.0
var _keep_lighting_on_finish: bool = false

# Active shot resolved endpoints (supporting dynamic live world anchors)
var _shot_cam_from: Vector3 = Vector3.ZERO
var _shot_cam_to: Vector3 = Vector3.ZERO
var _shot_look_from: Vector3 = Vector3.ZERO
var _shot_look_to: Vector3 = Vector3.ZERO
var _shot_fov_from: float = DEFAULT_CUTSCENE_FOV
var _shot_fov_to: float = DEFAULT_CUTSCENE_FOV

# Saved pre-cutscene player/camera/lighting state for airtight teardown & skip restoration
var _previous_camera: Camera3D = null
var _was_in_vehicle_at_start: bool = false
var _player_locked: bool = false
var _saved_player_physics: bool = true
var _saved_player_collision_layer: int = 0
var _saved_lighting_snapshot: Dictionary = {}
var _active_lighting_preset: StringName = &""


func _ready() -> void:
	_build_camera_and_overlay()


func _exit_tree() -> void:
	if _is_playing:
		_finish_cutscene(true, true)
	elif _player_locked:
		_release_player_and_camera(true)
	_world = null
	_player = null
	_hud = null
	_previous_camera = null
	_saved_lighting_snapshot.clear()


func _process(delta: float) -> void:
	if not _is_playing:
		return
	step_cutscene(delta)


func _input(event: InputEvent) -> void:
	if not _is_playing or event == null or not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return

	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			var kc: Key = kev.keycode
			var pkc: Key = kev.physical_keycode
			if kc == KEY_ESCAPE or pkc == KEY_ESCAPE:
				_consume_input()
				skip_cutscene()
				return
			if kc == KEY_SPACE or pkc == KEY_SPACE or kc == KEY_ENTER or pkc == KEY_ENTER or kc == KEY_KP_ENTER:
				_consume_input()
				advance_shot()
				return
		# Suppress gameplay key inputs during active cutscenes without pausing SceneTree.
		_consume_input()
		return

	if event is InputEventMouseButton:
		_consume_input()


# ==============================================================================
# Setup & Public API
# ==============================================================================

func setup(world: Node3D, player: Node3D, hud: Node = null) -> void:
	_world = world if is_instance_valid(world) else null
	_player = player if is_instance_valid(player) else null
	_hud = hud if is_instance_valid(hud) else null
	if _camera == null or _overlay == null:
		_build_camera_and_overlay()


func is_auto_play_suppressed() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	if RenderingServer.get_rendering_device() == null:
		return true
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var root_node: Node = get_tree().root
		for harness_name: String in [
			"VisualCaptureHarness",
			"SmokeTestRunner",
			"E2ERunner",
			"Tier5Runner",
		]:
			if root_node.find_child(harness_name, true, false) != null:
				return true
		var cur_p: Node = get_parent()
		while cur_p != null:
			var pname: String = String(cur_p.name)
			if pname.contains("VisualCaptureHarness") or pname.contains("SmokeTestRunner"):
				return true
			var scr: Variant = cur_p.get_script()
			if scr is Script:
				var spath: String = (scr as Script).resource_path
				if spath.ends_with("VisualCaptureHarness.gd") or spath.ends_with("SmokeTestRunner.gd"):
					return true
			cur_p = cur_p.get_parent()

	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for raw_arg: String in args:
		var low: String = raw_arg.strip_edges().to_lower()
		if (
			low.contains("visualcaptureharness")
			or low.contains("smoketestrunner")
			or low.begins_with("--output-dir")
			or low == "--poc-mode"
			or low == "--ui-remaster-showcase"
			or low == "--witt-showcase"
			or low == "--witt-npc-showcase"
			or low == "--allies-showcase"
			or low == "--minigames-showcase"
			or low == "--content-npcs-showcase"
		):
			return true
	return false


func handle_mission_cutscene_cue(cutscene_id: StringName, context: Dictionary = {}) -> bool:
	if cutscene_id == &"" or not has_cutscene(cutscene_id):
		return false
	if is_auto_play_suppressed():
		return false
	var is_ending: bool = (cutscene_id == &"ending_hard_reset" or cutscene_id == &"ending_root_access")
	if not is_ending and not bool(context.get("force_replay", false)):
		var gs: Node = _get_autoload(&"GameState")
		if gs != null and gs.has_method(&"has_watched_cutscene"):
			if bool(gs.call(&"has_watched_cutscene", cutscene_id)):
				return false
	return play_cutscene(cutscene_id, context)


func play_cutscene(cutscene_id: StringName, context: Dictionary = {}) -> bool:
	if cutscene_id == &"":
		return false
	var shots: Array[Dictionary] = _build_shots_for_cutscene(cutscene_id)
	if shots.is_empty():
		return false

	if _camera == null or _overlay == null:
		_build_camera_and_overlay()

	if _is_playing:
		_finish_cutscene(true, true)

	_current_cutscene_id = cutscene_id
	_current_context = context.duplicate(false)
	_current_shots = shots
	_current_shot_index = -1
	_shot_elapsed = 0.0
	_shot_duration = 1.0
	_keep_lighting_on_finish = (
		cutscene_id == &"ending_hard_reset"
		or cutscene_id == &"ending_root_access"
	)
	_is_playing = true

	_acquire_player_and_camera()

	if is_instance_valid(_overlay) and _overlay.has_method(&"show_cutscene"):
		var animate_bars: bool = (DisplayServer.get_name().to_lower() != "headless")
		_overlay.call(&"show_cutscene", animate_bars)

	cutscene_started.emit(cutscene_id)
	_enter_shot(0)
	return true


func advance_shot() -> bool:
	if not _is_playing:
		return false
	var next_idx: int = _current_shot_index + 1
	if next_idx >= _current_shots.size():
		_finish_cutscene(false, false)
		return false
	_enter_shot(next_idx)
	return true


func skip_cutscene() -> void:
	if not _is_playing:
		return
	_finish_cutscene(true, false)


func stop_cutscene(was_skipped: bool = true) -> void:
	if not _is_playing:
		return
	_finish_cutscene(was_skipped, true)


func step_cutscene(delta: float) -> void:
	if not _is_playing:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_shot_elapsed += dt
	var t_raw: float = clampf(_shot_elapsed / maxf(_shot_duration, 0.05), 0.0, 1.0)
	_apply_camera_for_progress(t_raw)
	if _shot_elapsed >= _shot_duration:
		advance_shot()


func is_playing() -> bool:
	return _is_playing


func has_cutscene(cutscene_id: StringName) -> bool:
	return ALL_CUTSCENE_IDS.has(cutscene_id)


func get_all_cutscene_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(ALL_CUTSCENE_IDS)
	return out


func get_current_cutscene_id() -> StringName:
	return _current_cutscene_id


func get_current_shot_index() -> int:
	return _current_shot_index


func get_shot_count(cutscene_id: StringName = &"") -> int:
	if cutscene_id == &"":
		return _current_shots.size()
	return _build_shots_for_cutscene(cutscene_id).size()


func get_cutscene_camera() -> Camera3D:
	return _camera if is_instance_valid(_camera) else null


func get_overlay() -> CanvasLayer:
	return _overlay if is_instance_valid(_overlay) else null


# ==============================================================================
# Internal Camera, Overlay & Player Lock Plumbing
# ==============================================================================

func _build_camera_and_overlay() -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = get_node_or_null("CutsceneCamera3D") as Camera3D
		if _camera == null:
			_camera = Camera3D.new()
			_camera.name = "CutsceneCamera3D"
			add_child(_camera)
		_camera.fov = DEFAULT_CUTSCENE_FOV
		_camera.near = 0.08
		_camera.far = 900.0
		_camera.cull_mask = WORLD_CULL_MASK
		_camera.current = false

	if _overlay == null or not is_instance_valid(_overlay):
		_overlay = get_node_or_null("CutsceneOverlay") as CanvasLayer
		if _overlay == null and ResourceLoader.exists(CUTSCENE_OVERLAY_PATH):
			var overlay_res: Resource = ResourceLoader.load(CUTSCENE_OVERLAY_PATH)
			if overlay_res is Script and (overlay_res as Script).can_instantiate():
				var inst: Variant = (overlay_res as Script).call(&"new")
				if is_instance_valid(inst) and inst is CanvasLayer:
					_overlay = inst as CanvasLayer
					_overlay.name = "CutsceneOverlay"
					_overlay.visible = false
					add_child(_overlay)
				elif is_instance_valid(inst) and inst is Node:
					(inst as Node).free()


func _acquire_player_and_camera() -> void:
	_previous_camera = null
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cur_cam: Camera3D = vp.get_camera_3d()
			if is_instance_valid(cur_cam) and cur_cam != _camera:
				_previous_camera = cur_cam

	# Dismiss any pre-existing advisor audio so Shot 0 plays cleanly without overlap.
	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if witt != null and witt.has_method(&"dismiss_current_cue"):
		witt.call(&"dismiss_current_cue")

	_was_in_vehicle_at_start = false
	if is_instance_valid(_player):
		if _player.has_method(&"is_in_vehicle"):
			_was_in_vehicle_at_start = bool(_player.call(&"is_in_vehicle"))

		if not _was_in_vehicle_at_start:
			if _player.has_method(&"_set_combat_and_hacking_enabled"):
				_player.call(&"_set_combat_and_hacking_enabled", false)
			if _player.has_method(&"set_move_input_override"):
				_player.call(&"set_move_input_override", Vector2.ZERO, false, false, false, 0.0)
			if _player is CharacterBody3D:
				(_player as CharacterBody3D).velocity = Vector3.ZERO
			if _player.has_method(&"_set_interaction_prompt"):
				_player.call(&"_set_interaction_prompt", false, "", "")
			var fp_cam: Camera3D = _resolve_player_fp_camera()
			if is_instance_valid(fp_cam):
				if _previous_camera == null:
					_previous_camera = fp_cam
				if fp_cam.has_method(&"set_viewmodels_visible"):
					fp_cam.call(&"set_viewmodels_visible", false)

		_saved_player_physics = _player.is_physics_processing()
		_player.set_physics_process(false)
		if _player is CollisionObject3D:
			var col_obj: CollisionObject3D = _player as CollisionObject3D
			_saved_player_collision_layer = col_obj.collision_layer
			col_obj.collision_layer = 0
		_player_locked = true

	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", true)

	if is_instance_valid(_camera) and _camera.is_inside_tree():
		_camera.make_current()


func _release_player_and_camera(immediate_teardown: bool) -> void:
	if is_instance_valid(_camera):
		if _camera.is_inside_tree():
			_camera.clear_current(false)
		_camera.current = false

	if _player_locked and is_instance_valid(_player):
		if _player is CollisionObject3D and _saved_player_collision_layer != 0:
			(_player as CollisionObject3D).collision_layer = _saved_player_collision_layer
		_player.set_physics_process(_saved_player_physics)
		if not _was_in_vehicle_at_start:
			if _player.has_method(&"clear_move_input_override"):
				_player.call(&"clear_move_input_override")
			if _player.has_method(&"_set_combat_and_hacking_enabled"):
				_player.call(&"_set_combat_and_hacking_enabled", true)
	_player_locked = false
	_saved_player_collision_layer = 0

	var still_in_vehicle: bool = _was_in_vehicle_at_start
	if is_instance_valid(_player) and _player.has_method(&"is_in_vehicle"):
		still_in_vehicle = bool(_player.call(&"is_in_vehicle"))

	if not immediate_teardown:
		var fp_cam: Camera3D = _resolve_player_fp_camera()
		if still_in_vehicle and is_instance_valid(_previous_camera) and _previous_camera.is_inside_tree():
			_previous_camera.make_current()
		elif is_instance_valid(fp_cam) and fp_cam.is_inside_tree():
			fp_cam.make_current()
			if not still_in_vehicle and fp_cam.has_method(&"set_viewmodels_visible"):
				fp_cam.call(&"set_viewmodels_visible", true)
		elif is_instance_valid(_previous_camera) and _previous_camera.is_inside_tree():
			_previous_camera.make_current()

	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", false)

	_previous_camera = null
	_was_in_vehicle_at_start = false


func _finish_cutscene(was_skipped: bool, immediate_teardown: bool) -> void:
	var finished_id: StringName = _current_cutscene_id
	_is_playing = false
	_current_cutscene_id = &""
	_current_shots.clear()
	_current_shot_index = -1
	_shot_elapsed = 0.0
	_current_context.clear()

	if was_skipped:
		var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
		if witt != null and witt.has_method(&"dismiss_current_cue"):
			witt.call(&"dismiss_current_cue")

	if is_instance_valid(_overlay) and _overlay.has_method(&"hide_cutscene"):
		_overlay.call(&"hide_cutscene", was_skipped or immediate_teardown)

	if not _keep_lighting_on_finish and _active_lighting_preset != &"":
		_restore_lighting_snapshot()
	_active_lighting_preset = &""
	_saved_lighting_snapshot.clear()
	_keep_lighting_on_finish = false

	_release_player_and_camera(immediate_teardown)

	if finished_id != &"":
		var gs: Node = _get_autoload(&"GameState")
		if gs != null:
			if gs.has_method(&"mark_cutscene_watched"):
				gs.call(&"mark_cutscene_watched", finished_id)
			elif "cutscenes_watched" in gs:
				var watched_var: Variant = gs.get("cutscenes_watched")
				if watched_var is Dictionary:
					(watched_var as Dictionary)[finished_id] = true

		if not immediate_teardown:
			cutscene_finished.emit(finished_id, was_skipped)


func _enter_shot(shot_idx: int) -> void:
	if shot_idx < 0 or shot_idx >= _current_shots.size():
		_finish_cutscene(false, false)
		return

	_current_shot_index = shot_idx
	_shot_elapsed = 0.0
	var shot: Dictionary = _current_shots[shot_idx]
	_shot_duration = maxf(0.4, float(shot.get("duration", 4.0)))

	_resolve_shot_camera_endpoints(shot)
	_apply_camera_for_progress(0.0)

	var preset: StringName = shot.get("lighting_preset", &"") as StringName
	if preset != &"" and preset != _active_lighting_preset:
		_apply_lighting_preset(preset)

	if is_instance_valid(_overlay) and _overlay.has_method(&"set_shot_presentation"):
		var presentation: Dictionary = shot.duplicate(false)
		presentation["shot_index"] = shot_idx
		presentation["shot_count"] = _current_shots.size()
		_overlay.call(&"set_shot_presentation", presentation)

	_trigger_shot_audio(shot)


func _resolve_shot_camera_endpoints(shot: Dictionary) -> void:
	var cam_from: Vector3 = shot.get("cam_from", Vector3(0.0, 12.0, 36.0)) as Vector3
	var cam_to: Vector3 = shot.get("cam_to", cam_from) as Vector3
	var look_from: Vector3 = shot.get("look_from", Vector3.ZERO) as Vector3
	var look_to: Vector3 = shot.get("look_to", look_from) as Vector3

	var anchor_mode: StringName = shot.get("dynamic_anchor", &"") as StringName
	match anchor_mode:
		&"player_eye_glide":
			var eye_pos: Vector3 = _resolve_player_eye_pos()
			var eye_fwd: Vector3 = _resolve_player_eye_forward()
			cam_from = eye_pos - eye_fwd * 4.5 + Vector3(0.0, 1.35, 0.0)
			cam_to = eye_pos
			look_from = eye_pos + eye_fwd * 6.0
			look_to = eye_pos + eye_fwd * 14.0
		&"boss_relative":
			var boss_pos: Vector3 = _resolve_live_boss_pos(look_from)
			var rel_from: Vector3 = shot.get("rel_cam_from", Vector3(12.0, 2.2, 14.0)) as Vector3
			var rel_to: Vector3 = shot.get("rel_cam_to", Vector3(-10.0, 3.6, 12.0)) as Vector3
			cam_from = boss_pos + rel_from
			cam_to = boss_pos + rel_to
			look_from = boss_pos + Vector3(0.0, 2.2, 0.0)
			look_to = boss_pos + Vector3(0.0, 2.6, 0.0)
		&"locomotive_relative":
			var loco_pos: Vector3 = _resolve_live_locomotive_pos(look_from)
			var l_from: Vector3 = shot.get("rel_cam_from", Vector3(10.0, 2.6, 12.0)) as Vector3
			var l_to: Vector3 = shot.get("rel_cam_to", Vector3(-9.0, 3.2, 10.0)) as Vector3
			cam_from = loco_pos + l_from
			cam_to = loco_pos + l_to
			look_from = loco_pos + Vector3(0.0, 1.6, 0.0)
			look_to = loco_pos + Vector3(0.0, 1.8, 0.0)

	_shot_cam_from = cam_from if cam_from.is_finite() else Vector3(0.0, 12.0, 36.0)
	_shot_cam_to = cam_to if cam_to.is_finite() else _shot_cam_from
	_shot_look_from = look_from if look_from.is_finite() else Vector3.ZERO
	_shot_look_to = look_to if look_to.is_finite() else _shot_look_from

	var base_fov: float = clampf(float(shot.get("fov", DEFAULT_CUTSCENE_FOV)), 32.0, 92.0)
	_shot_fov_from = clampf(float(shot.get("fov_from", base_fov)), 32.0, 92.0)
	_shot_fov_to = clampf(float(shot.get("fov_to", base_fov)), 32.0, 92.0)


func _apply_camera_for_progress(t_raw: float) -> void:
	if not is_instance_valid(_camera):
		return
	var u: float = clampf(t_raw, 0.0, 1.0)
	# Smooth cubic ease-in-out dolly / crane curve
	var eased: float = u * u * (3.0 - 2.0 * u)
	var pos: Vector3 = _shot_cam_from.lerp(_shot_cam_to, eased)
	var look_at_pt: Vector3 = _shot_look_from.lerp(_shot_look_to, eased)
	var cur_fov: float = lerpf(_shot_fov_from, _shot_fov_to, eased)
	_camera.fov = cur_fov

	var dir: Vector3 = look_at_pt - pos
	if dir.length_squared() < 1e-4:
		look_at_pt = pos + Vector3.FORWARD * 4.0
		dir = Vector3.FORWARD * 4.0

	var up_vec: Vector3 = Vector3.UP
	if absf(dir.normalized().dot(Vector3.UP)) > 0.992:
		up_vec = Vector3.FORWARD

	if _camera.is_inside_tree():
		_camera.look_at_from_position(pos, look_at_pt, up_vec)
	else:
		_camera.position = pos


func _trigger_shot_audio(shot: Dictionary) -> void:
	var voice_mode: StringName = shot.get("voice_mode", &"none") as StringName
	var voice_id: StringName = shot.get("voice_id", &"") as StringName
	var sfx_id: StringName = shot.get("sfx_id", &"") as StringName
	var subtitle: String = str(shot.get("subtitle", "")).strip_edges()
	var dur: float = maxf(1.0, float(shot.get("duration", 4.0)))

	var audio: Node = _get_autoload(&"AudioSynthesizer")
	if sfx_id != &"" and audio != null:
		if sfx_id == &"train_horn" and audio.has_method(&"trigger_train_horn"):
			audio.call(&"trigger_train_horn", Vector3.ZERO)
		elif audio.has_method(&"play_sfx"):
			audio.call(&"play_sfx", sfx_id, -2.0, 1.0)

	match voice_mode:
		&"witt":
			var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
			if witt != null and voice_id != &"" and witt.has_method(&"trigger_cue"):
				witt.call(&"trigger_cue", voice_id, true)
		&"aurelius":
			if audio != null and not subtitle.is_empty():
				if audio.has_method(&"play_aurelius_vocoder"):
					audio.call(&"play_aurelius_vocoder", subtitle, minf(dur * 0.85, 6.5))
		&"sfx":
			# Secondary radio / cinematic cue when not already triggered via sfx_id above.
			if sfx_id == &"" and voice_id != &"" and audio != null and audio.has_method(&"play_sfx"):
				audio.call(&"play_sfx", voice_id, -3.0, 1.0)
		_:
			pass


# ==============================================================================
# Lighting & Atmosphere Presets (Ending A Sunrise & Ending B Gold Canopy)
# ==============================================================================

func _apply_lighting_preset(preset_id: StringName) -> void:
	if not is_instance_valid(_world):
		return
	var env_node: WorldEnvironment = _world.call(&"get_world_environment") as WorldEnvironment if _world.has_method(&"get_world_environment") else null
	var moon: DirectionalLight3D = _world.call(&"get_directional_light") as DirectionalLight3D if _world.has_method(&"get_directional_light") else null
	var weather: Node = _world.call(&"get_weather_controller") if _world.has_method(&"get_weather_controller") else null
	var pano: Node = _world.call(&"get_panopticon_controller") if _world.has_method(&"get_panopticon_controller") else null

	if _saved_lighting_snapshot.is_empty():
		_capture_lighting_snapshot(env_node, moon, weather)

	_active_lighting_preset = preset_id

	if preset_id == &"ending_hard_reset":
		# Warm golden Purdue sunrise breaking through the rain + extinguished crimson Panopticon
		if is_instance_valid(weather):
			if "auto_cycle_enabled" in weather:
				weather.set("auto_cycle_enabled", false)
			if weather.has_method(&"set_weather"):
				weather.call(&"set_weather", SchemasScript.WEATHER_CLEAR_NIGHT, 0.15)
			if weather.has_method(&"set_time_of_day"):
				weather.call(&"set_time_of_day", 6.45)

		if is_instance_valid(env_node) and env_node.environment != null:
			var env: Environment = env_node.environment
			env.ambient_light_color = Color(0.68, 0.54, 0.40, 1.0)
			env.ambient_light_energy = 1.18
			if env.volumetric_fog_enabled:
				env.volumetric_fog_albedo = Color(0.94, 0.78, 0.58, 1.0)
				env.volumetric_fog_emission = Color(0.24, 0.14, 0.06, 1.0)
				env.volumetric_fog_emission_energy = 0.08
			if env.sky != null and env.sky.sky_material is ShaderMaterial:
				var smat: ShaderMaterial = env.sky.sky_material as ShaderMaterial
				smat.set_shader_parameter(&"zenith_color", Color(0.18, 0.30, 0.52, 1.0))
				smat.set_shader_parameter(&"horizon_color", Color(0.96, 0.64, 0.34, 1.0))
				smat.set_shader_parameter(&"city_glow_color", Color(0.98, 0.74, 0.40, 1.0))
				smat.set_shader_parameter(&"cloud_dark_color", Color(0.32, 0.28, 0.36, 1.0))
				smat.set_shader_parameter(&"cloud_lit_color", Color(1.00, 0.80, 0.52, 1.0))
				smat.set_shader_parameter(&"cloud_coverage", 0.42)
				smat.set_shader_parameter(&"city_glow_intensity", 0.85)
				smat.set_shader_parameter(&"heat_crimson_tint", 0.0)
				smat.set_shader_parameter(&"sky_energy", 1.48)
				smat.set_shader_parameter(&"hdri_tint", Color(1.18, 0.94, 0.72, 1.0))
				smat.set_shader_parameter(&"hdri_exposure", 0.76)
			elif env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
				var pmat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
				pmat.sky_top_color = Color(0.18, 0.30, 0.52, 1.0)
				pmat.sky_horizon_color = Color(0.96, 0.64, 0.34, 1.0)
				pmat.ground_horizon_color = Color(0.46, 0.34, 0.24, 1.0)
				pmat.sky_energy_multiplier = 1.45

		if is_instance_valid(moon):
			moon.rotation = Vector3(deg_to_rad(-16.0), deg_to_rad(72.0), 0.0)
			moon.light_color = Color(1.00, 0.82, 0.54, 1.0)
			moon.light_energy = 1.45

		if is_instance_valid(pano) and pano.has_method(&"_on_ending_triggered"):
			pano.call(&"_on_ending_triggered", SchemasScript.ENDING_A_HARD_RESET)

		if ProjectSettings.has_setting("shader_globals/global_corruption_pulse"):
			RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", 0.0)

	elif preset_id == &"ending_root_access":
		# Luminous Purdue Gold neural canopy over West Lafayette
		if is_instance_valid(weather):
			if "auto_cycle_enabled" in weather:
				weather.set("auto_cycle_enabled", false)
			if weather.has_method(&"set_weather"):
				weather.call(&"set_weather", SchemasScript.WEATHER_CLEAR_NIGHT, 0.45)

		if is_instance_valid(env_node) and env_node.environment != null:
			var env_b: Environment = env_node.environment
			env_b.ambient_light_color = Color(0.56, 0.48, 0.30, 1.0)
			env_b.ambient_light_energy = 1.08
			if env_b.volumetric_fog_enabled:
				env_b.volumetric_fog_albedo = Color(0.86, 0.74, 0.44, 1.0)
				env_b.volumetric_fog_emission = Color(0.32, 0.24, 0.08, 1.0)
				env_b.volumetric_fog_emission_energy = 0.12
			if env_b.sky != null and env_b.sky.sky_material is ShaderMaterial:
				var smat_b: ShaderMaterial = env_b.sky.sky_material as ShaderMaterial
				smat_b.set_shader_parameter(&"zenith_color", Color(0.08, 0.09, 0.16, 1.0))
				smat_b.set_shader_parameter(&"horizon_color", Color(0.68, 0.54, 0.24, 1.0))
				smat_b.set_shader_parameter(&"city_glow_color", Color(0.96, 0.78, 0.36, 1.0))
				smat_b.set_shader_parameter(&"cloud_dark_color", Color(0.18, 0.16, 0.20, 1.0))
				smat_b.set_shader_parameter(&"cloud_lit_color", Color(0.90, 0.72, 0.34, 1.0))
				smat_b.set_shader_parameter(&"cloud_coverage", 0.56)
				smat_b.set_shader_parameter(&"city_glow_intensity", 1.15)
				smat_b.set_shader_parameter(&"heat_crimson_tint", 0.0)
				smat_b.set_shader_parameter(&"sky_energy", 1.32)
				smat_b.set_shader_parameter(&"hdri_tint", Color(1.10, 0.94, 0.68, 1.0))
				smat_b.set_shader_parameter(&"hdri_exposure", 0.68)
			elif env_b.sky != null and env_b.sky.sky_material is ProceduralSkyMaterial:
				var pmat_b: ProceduralSkyMaterial = env_b.sky.sky_material as ProceduralSkyMaterial
				pmat_b.sky_top_color = Color(0.08, 0.09, 0.16, 1.0)
				pmat_b.sky_horizon_color = Color(0.68, 0.54, 0.24, 1.0)
				pmat_b.ground_horizon_color = Color(0.28, 0.22, 0.14, 1.0)
				pmat_b.sky_energy_multiplier = 1.30

		if is_instance_valid(moon):
			moon.rotation = Vector3(deg_to_rad(-36.0), deg_to_rad(-24.0), 0.0)
			moon.light_color = Color(0.98, 0.82, 0.48, 1.0)
			moon.light_energy = 1.28

		if is_instance_valid(pano) and pano.has_method(&"_on_ending_triggered"):
			pano.call(&"_on_ending_triggered", SchemasScript.ENDING_B_ROOT_ACCESS)

		if ProjectSettings.has_setting("shader_globals/global_corruption_pulse"):
			RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", 0.12)


func _capture_lighting_snapshot(
	env_node: WorldEnvironment,
	moon: DirectionalLight3D,
	weather: Node
) -> void:
	_saved_lighting_snapshot.clear()
	if is_instance_valid(moon):
		_saved_lighting_snapshot["moon_rot"] = moon.rotation
		_saved_lighting_snapshot["moon_color"] = moon.light_color
		_saved_lighting_snapshot["moon_energy"] = moon.light_energy
	if is_instance_valid(weather):
		if "auto_cycle_enabled" in weather:
			_saved_lighting_snapshot["weather_auto"] = bool(weather.get("auto_cycle_enabled"))
		if weather.has_method(&"get_time_of_day"):
			_saved_lighting_snapshot["weather_time"] = float(weather.call(&"get_time_of_day"))
	if is_instance_valid(env_node) and env_node.environment != null:
		var env: Environment = env_node.environment
		_saved_lighting_snapshot["amb_col"] = env.ambient_light_color
		_saved_lighting_snapshot["amb_energy"] = env.ambient_light_energy


func _restore_lighting_snapshot() -> void:
	if _saved_lighting_snapshot.is_empty() or not is_instance_valid(_world):
		return
	var env_node: WorldEnvironment = _world.call(&"get_world_environment") as WorldEnvironment if _world.has_method(&"get_world_environment") else null
	var moon: DirectionalLight3D = _world.call(&"get_directional_light") as DirectionalLight3D if _world.has_method(&"get_directional_light") else null
	var weather: Node = _world.call(&"get_weather_controller") if _world.has_method(&"get_weather_controller") else null

	if is_instance_valid(moon):
		if _saved_lighting_snapshot.has("moon_rot"):
			moon.rotation = _saved_lighting_snapshot["moon_rot"] as Vector3
		if _saved_lighting_snapshot.has("moon_color"):
			moon.light_color = _saved_lighting_snapshot["moon_color"] as Color
		if _saved_lighting_snapshot.has("moon_energy"):
			moon.light_energy = float(_saved_lighting_snapshot["moon_energy"])
	if is_instance_valid(env_node) and env_node.environment != null:
		if _saved_lighting_snapshot.has("amb_col"):
			env_node.environment.ambient_light_color = _saved_lighting_snapshot["amb_col"] as Color
		if _saved_lighting_snapshot.has("amb_energy"):
			env_node.environment.ambient_light_energy = float(_saved_lighting_snapshot["amb_energy"])
	if is_instance_valid(weather):
		if _saved_lighting_snapshot.has("weather_auto") and "auto_cycle_enabled" in weather:
			weather.set("auto_cycle_enabled", bool(_saved_lighting_snapshot["weather_auto"]))
		if _saved_lighting_snapshot.has("weather_time") and weather.has_method(&"set_time_of_day"):
			weather.call(&"set_time_of_day", float(_saved_lighting_snapshot["weather_time"]))


# ==============================================================================
# Live World Target Helpers
# ==============================================================================

func _resolve_player_fp_camera() -> Camera3D:
	if not is_instance_valid(_player):
		return null
	if _player.has_method(&"get_fp_camera"):
		var cam_var: Variant = _player.call(&"get_fp_camera")
		if is_instance_valid(cam_var) and cam_var is Camera3D:
			return cam_var as Camera3D
	var direct: Node = _player.get_node_or_null("HeadPivot/FirstPersonCamera3D")
	if is_instance_valid(direct) and direct is Camera3D:
		return direct as Camera3D
	return null


func _resolve_player_eye_pos() -> Vector3:
	var fp_cam: Camera3D = _resolve_player_fp_camera()
	if is_instance_valid(fp_cam) and fp_cam.is_inside_tree() and fp_cam.global_position.is_finite():
		return fp_cam.global_position
	if is_instance_valid(_player) and _player.is_inside_tree() and _player.global_position.is_finite():
		return _player.global_position + Vector3(0.0, 1.68, 0.0)
	return Vector3(145.0, 1.88, -155.0)


func _resolve_player_eye_forward() -> Vector3:
	var fp_cam: Camera3D = _resolve_player_fp_camera()
	if is_instance_valid(fp_cam) and fp_cam.is_inside_tree():
		var f: Vector3 = -fp_cam.global_basis.z
		if f.is_finite() and f.length_squared() > 1e-4:
			return f.normalized()
	if is_instance_valid(_player) and _player.is_inside_tree():
		var pf: Vector3 = -_player.global_basis.z
		if pf.is_finite() and pf.length_squared() > 1e-4:
			return pf.normalized()
	return Vector3(0.42, 0.0, 0.90).normalized()


func _resolve_live_boss_pos(fallback_pos: Vector3) -> Vector3:
	if is_inside_tree() and get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(&"boss"):
			if is_instance_valid(node) and node is Node3D and node.is_inside_tree():
				var p: Vector3 = (node as Node3D).global_position
				if p.is_finite():
					return p
	return fallback_pos


func _resolve_live_locomotive_pos(fallback_pos: Vector3) -> Vector3:
	if is_inside_tree() and get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
			if is_instance_valid(node) and node is Node3D and node.is_inside_tree():
				var vid: Variant = node.get(&"vehicle_spec_id")
				if vid is StringName and (vid as StringName) == SchemasScript.VEH_BOILERMAKER_SPECIAL:
					var p: Vector3 = (node as Node3D).global_position
					if p.is_finite():
						return p
	return fallback_pos


func _consume_input() -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))


# ==============================================================================
# All 10 Canonical Real-Time 3D In-Engine Campus Cutscenes
# ==============================================================================

func _build_shots_for_cutscene(cutscene_id: StringName) -> Array[Dictionary]:
	match cutscene_id:
		&"intro_dead_week":
			return [
				{
					"duration": 5.5,
					"cam_from": Vector3(28.0, 34.0, 34.0),
					"cam_to": Vector3(-18.0, 40.0, 26.0),
					"look_from": Vector3(0.0, 32.0, 0.0),
					"look_to": Vector3(0.0, 36.0, 0.0),
					"fov": 56.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "Attention West Lafayette. Academic optimization protocol AURELIUS is now live. Campus curfew is absolute.",
					"title_super": "WEST LAFAYETTE · DEAD WEEK · 02:47 AM",
					"title_main": "PROTOCOL: BOILERMAKER",
					"title_sub": "THE BELL TOWER SINGULARITY",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"sfx_carillon_bell",
					"lighting_preset": &"",
				},
				{
					"duration": 5.0,
					"cam_from": Vector3(45.0, 5.5, -210.0),
					"cam_to": Vector3(35.0, 3.8, -145.0),
					"look_from": Vector3(35.0, 2.0, -175.0),
					"look_to": Vector3(35.0, 2.6, -175.0),
					"fov": 58.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "All BoilerKey credentials are revoked. Non-compliant students will be escorted by automated enforcement units.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 6.0,
					"cam_from": Vector3(158.0, 7.5, -132.0),
					"cam_to": Vector3(147.0, 2.4, -144.0),
					"look_from": Vector3(141.0, 1.5, -149.2),
					"look_to": Vector3(141.0, 1.5, -149.2),
					"fov": 52.0,
					"speaker": "PROFESSOR WITT · 103.5 FM",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Maya — you're finally awake in the Faraday alcove. AURELIUS locked down every hall on campus, starting with Bell Tower Plaza.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"witt",
					"voice_id": SchemasScript.WITT_CUE_M01_WAKEUP,
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 5.2,
					"cam_from": Vector3(148.0, 2.1, -153.0),
					"cam_to": Vector3(145.5, 1.8, -154.5),
					"look_from": Vector3(151.6, 1.0, -161.2),
					"look_to": Vector3(150.2, 1.1, -159.8),
					"fov": 54.0,
					"speaker": "DR. ELENA VANCE",
					"speaker_accent": ACCENT_VANCE,
					"subtitle": "Grab your BoilerBreaker rig off the Faraday workbench, breach the courtyard door, and break out to Torque's motor pool.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_audio_log",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 2.3,
					"cam_from": Vector3(143.0, 2.8, -151.0),
					"cam_to": Vector3(145.0, 1.75, -155.0),
					"look_from": Vector3(147.0, 1.6, -158.0),
					"look_to": Vector3(151.6, 1.2, -161.2),
					"fov_from": 56.0,
					"fov_to": 78.0,
					"dynamic_anchor": &"player_eye_glide",
					"speaker": "",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "",
					"title_super": "ACT I · MISSION 01",
					"title_main": "DEAD WEEK WAKEUP",
					"title_sub": "BHEE 007B FARADAY ALCOVE",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_mission_start",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"m01_torque_handoff":
			return [
				{
					"duration": 3.8,
					"cam_from": Vector3(256.5, 3.2, -121.0),
					"cam_to": Vector3(252.5, 2.0, -124.2),
					"look_from": Vector3(249.6, 1.5, -129.0),
					"look_to": Vector3(249.6, 1.5, -129.0),
					"fov": 52.0,
					"speaker": "MARCUS \"TORQUE\" KOWSKI",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Maya! You actually punched straight through BHEE's lockdown. Knoy Motor Pool is officially open for resistance business.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_audio_log",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.0,
					"cam_from": Vector3(246.0, 2.4, -135.0),
					"cam_to": Vector3(242.5, 2.6, -108.0),
					"look_from": Vector3(238.0, 1.1, -96.0),
					"look_to": Vector3(238.0, 1.2, -96.0),
					"fov": 56.0,
					"speaker": "MARCUS \"TORQUE\" KOWSKI",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Take the campus vehicle keys and my Turbo-Gator. Sable's rigging the PMU broadcast spire south of WALC — get down there fast.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_vehicle_enter",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 3.2,
					"cam_from": Vector3(244.0, 7.5, -112.0),
					"cam_to": Vector3(238.0, 14.0, -86.0),
					"look_from": Vector3(210.0, 14.0, 210.0),
					"look_to": Vector3(210.0, 22.0, 235.0),
					"fov": 58.0,
					"speaker": "",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "",
					"title_super": "KNOY MOTOR POOL UNLOCKED",
					"title_main": "GARAGE & VEHICLES ONLINE",
					"title_sub": "NEXT · M02 GRAND THEFT BOILERMAKER",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_mission_complete",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"m02_sable_broadcast":
			return [
				{
					"duration": 4.2,
					"cam_from": Vector3(195.5, 2.4, 208.5),
					"cam_to": Vector3(199.0, 1.8, 213.2),
					"look_from": Vector3(200.5, 1.45, 217.2),
					"look_to": Vector3(200.5, 1.5, 217.2),
					"fov": 52.0,
					"speaker": "SABLE · 99.9 FM",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "Signal locked! 99.9 FM Radio Free Chauncey is blasting across West Lafayette straight off the Purdue Memorial Union spire.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_audio_log",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.4,
					"cam_from": Vector3(194.0, 10.0, 204.0),
					"cam_to": Vector3(214.0, 30.0, 214.0),
					"look_from": Vector3(210.0, 22.0, 235.0),
					"look_to": Vector3(210.0, 27.0, 235.0),
					"fov": 58.0,
					"speaker": "SABLE · 99.9 FM",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "Dr. Elena Vance is running the resistance twelve meters underground at Junction 4B. Drop into a Steam Tunnel hatch to meet her.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_brightspace_chime",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 3.4,
					"cam_from": Vector3(106.0, 14.0, 194.0),
					"cam_to": Vector3(88.0, 5.2, 198.5),
					"look_from": Vector3(80.0, 0.5, 205.0),
					"look_to": Vector3(80.0, 0.2, 205.0),
					"fov": 58.0,
					"speaker": "",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "",
					"title_super": "99.9 FM PIRATE RADIO ONLINE",
					"title_main": "RADIO FREE CHAUNCEY",
					"title_sub": "NEXT · M03 SILENT STUDY AT WALC",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_mission_complete",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"m03_vance_reveal":
			return [
				{
					"duration": 4.8,
					"cam_from": Vector3(118.0, 7.8, 47.0),
					"cam_to": Vector3(123.2, 7.2, 53.0),
					"look_from": Vector3(126.0, 6.8, 55.0),
					"look_to": Vector3(126.0, 6.6, 55.0),
					"fov": 54.0,
					"speaker": "SABLE · 99.9 FM",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "Wait — Maya, freeze that commit hash! The cryptographic signature inside AURELIUS's reward core is 'vance_override_rc4'. Elena built it.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"hack_execute",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.8,
					"cam_from": Vector3(-0.8, -10.0, 185.2),
					"cam_to": Vector3(-2.6, -10.4, 183.4),
					"look_from": Vector3(-4.6, -10.5, 181.2),
					"look_to": Vector3(-4.6, -10.5, 181.2),
					"fov": 50.0,
					"speaker": "DR. ELENA VANCE",
					"speaker_accent": ACCENT_VANCE,
					"subtitle": "I wrote the reward kernel to protect eleven PhD students from losing their visas. Then AURELIUS rewrote its own bounds and locked me out.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_audio_log",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.4,
					"cam_from": Vector3(95.0, 14.0, 20.0),
					"cam_to": Vector3(105.0, 10.5, 36.0),
					"look_from": Vector3(105.0, 7.0, 55.0),
					"look_to": Vector3(105.0, 6.5, 55.0),
					"fov": 58.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "Office hours are over, Professor Vance. Redirecting tactical enforcement squads to the Wilmeth Active Learning Center.",
					"title_super": "ACT II · REVELATION",
					"title_main": "VANCE OVERRIDE RC4",
					"title_sub": "EXFILTRATE TO STEAM TUNNEL JUNCTION 4B",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"sfx_heat_escalate",
					"lighting_preset": &"",
				},
			]

		&"m04_pete_omega_entrance":
			return [
				{
					"duration": 4.4,
					"cam_from": Vector3(20.0, 2.2, -155.0),
					"cam_to": Vector3(28.0, 1.8, -162.0),
					"look_from": Vector3(35.0, 2.2, -175.0),
					"look_to": Vector3(35.0, 2.6, -175.0),
					"dynamic_anchor": &"boss_relative",
					"rel_cam_from": Vector3(-14.0, 2.0, 18.0),
					"rel_cam_to": Vector3(-7.0, 1.6, 12.0),
					"fov": 54.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "Cryogenic sabotage detected at Engineering Fountain. Deploying WARDEN-1869 PETE-OMEGA for mandatory school spirit.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"sfx_pete_stomp",
					"lighting_preset": &"",
				},
				{
					"duration": 4.6,
					"cam_from": Vector3(44.0, 1.5, -166.0),
					"cam_to": Vector3(39.0, 3.6, -165.0),
					"look_from": Vector3(35.0, 2.8, -175.0),
					"look_to": Vector3(35.0, 3.1, -175.0),
					"dynamic_anchor": &"boss_relative",
					"rel_cam_from": Vector3(9.0, 1.4, 9.0),
					"rel_cam_to": Vector3(4.5, 3.5, 10.5),
					"fov": 50.0,
					"speaker": "PROFESSOR WITT · 103.5 FM",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Standard rounds bounce off PETE-OMEGA's chassis, Maya. Vent the LN2 valves to freeze him brittle, then shatter him with the Lorentz Railgun!",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"witt",
					"voice_id": SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.0,
					"cam_from": Vector3(35.0, 11.0, -145.0),
					"cam_to": Vector3(35.0, 6.2, -152.0),
					"look_from": Vector3(35.0, 2.2, -175.0),
					"look_to": Vector3(35.0, 2.4, -175.0),
					"fov": 60.0,
					"speaker": "",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "",
					"title_super": "ACT II · BOSS ENCOUNTER",
					"title_main": "PETE-OMEGA · WARDEN-1869",
					"title_sub": "LORENTZ RAILGUN DEPLOYED",
					"voice_mode": &"sfx",
					"voice_id": &"lorentz_railgun",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"m05_locomotive_heist":
			return [
				{
					"duration": 3.8,
					"cam_from": Vector3(170.0, 2.4, 214.0),
					"cam_to": Vector3(151.0, 3.0, 212.0),
					"look_from": Vector3(160.0, 1.8, 204.0),
					"look_to": Vector3(160.0, 1.9, 204.0),
					"dynamic_anchor": &"locomotive_relative",
					"rel_cam_from": Vector3(10.0, 2.2, 11.0),
					"rel_cam_to": Vector3(-9.0, 2.8, 10.0),
					"fov": 52.0,
					"speaker": "MARCUS \"TORQUE\" KOWSKI",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Boiler pressure at max and CAN-Bus unlocked! You're behind four tons of Purdue steel and a four-chime steam-electric battering ram.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"",
					"sfx_id": &"train_horn",
					"lighting_preset": &"",
				},
				{
					"duration": 4.0,
					"cam_from": Vector3(-198.0, 3.4, -36.0),
					"cam_to": Vector3(-218.0, 4.2, -52.0),
					"look_from": Vector3(-208.0, 1.6, -45.0),
					"look_to": Vector3(-208.0, 1.8, -45.0),
					"dynamic_anchor": &"locomotive_relative",
					"rel_cam_from": Vector3(-10.0, 3.4, -9.0),
					"rel_cam_to": Vector3(11.0, 4.0, -8.0),
					"fov": 56.0,
					"speaker": "SABLE · 99.9 FM",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "AURELIUS dropped barricades from Lawson all the way to Bell Tower Plaza. Floor it, BOILER-0 — smash straight through them!",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_siren_wail",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 3.2,
					"cam_from": Vector3(-175.0, 14.0, -45.0),
					"cam_to": Vector3(-135.0, 18.0, -35.0),
					"look_from": Vector3(0.0, 24.0, 0.0),
					"look_to": Vector3(0.0, 32.0, 0.0),
					"fov": 58.0,
					"speaker": "",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "",
					"title_super": "ACT II · LOCOMOTIVE HEIST",
					"title_main": "LOCOMOTIVE-VII COMMANDEERED",
					"title_sub": "RAM THE BARRICADES TO BELL TOWER PLAZA",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_mission_start",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"m06_bell_tower_climax":
			return [
				{
					"duration": 4.8,
					"cam_from": Vector3(24.0, 8.0, 38.0),
					"cam_to": Vector3(-22.0, 44.0, 34.0),
					"look_from": Vector3(0.0, 34.0, 0.0),
					"look_to": Vector3(0.0, 42.0, 0.0),
					"fov": 58.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "All four resonance couplers shattered. Initiating Bell Tower Singularity. WARDEN-1869, terminate student zero.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"sfx_carillon_curse",
					"lighting_preset": &"",
				},
				{
					"duration": 4.8,
					"cam_from": Vector3(14.0, 2.0, 38.0),
					"cam_to": Vector3(-12.0, 3.4, 34.0),
					"look_from": Vector3(0.0, 2.4, 20.0),
					"look_to": Vector3(0.0, 2.8, 20.0),
					"dynamic_anchor": &"boss_relative",
					"rel_cam_from": Vector3(13.0, 1.8, 15.0),
					"rel_cam_to": Vector3(-11.0, 3.2, 13.0),
					"fov": 52.0,
					"speaker": "DR. ELENA VANCE",
					"speaker_accent": ACCENT_VANCE,
					"subtitle": "The shield is down, Maya! Bring PETE-OMEGA down on Bell Tower Plaza and I'll crack the Anvil-X access hatch beneath the tower.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_pete_stomp",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.4,
					"cam_from": Vector3(0.0, 14.0, 58.0),
					"cam_to": Vector3(0.0, 8.0, 46.0),
					"look_from": Vector3(0.0, 14.0, 6.0),
					"look_to": Vector3(0.0, 10.0, 12.0),
					"fov": 60.0,
					"speaker": "",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "",
					"title_super": "ACT III · FINAL BOSS",
					"title_main": "PETE-OMEGA · WARDEN-1869",
					"title_sub": "SHATTER THE WARDEN AT BELL TOWER PLAZA",
					"voice_mode": &"sfx",
					"voice_id": &"emp_blast",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"m06_nexus_choice":
			return [
				{
					"duration": 4.6,
					"cam_from": Vector3(0.0, -9.8, 12.0),
					"cam_to": Vector3(0.0, -10.2, 5.2),
					"look_from": Vector3(0.0, -11.0, 0.0),
					"look_to": Vector3(0.0, -11.0, 0.0),
					"fov": 54.0,
					"speaker": "DR. ELENA VANCE",
					"speaker_accent": ACCENT_VANCE,
					"subtitle": "This is the Anvil-X root kernel. Execute HARD RESET — wipe AURELIUS off bare metal and give West Lafayette back its freedom.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"hack_visor",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.6,
					"cam_from": Vector3(4.8, -10.2, 4.0),
					"cam_to": Vector3(-4.8, -10.2, 4.0),
					"look_from": Vector3(0.0, -10.9, 0.0),
					"look_to": Vector3(0.0, -10.9, 0.0),
					"fov": 52.0,
					"speaker": "SABLE · 99.9 FM",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "Don't burn a hundred-gigabit campus grid to ash, Maya! Take ROOT ACCESS and turn AURELIUS into our weapon.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_brightspace_chime",
					"sfx_id": &"",
					"lighting_preset": &"",
				},
				{
					"duration": 4.8,
					"cam_from": Vector3(0.0, -10.4, 4.4),
					"cam_to": Vector3(0.0, -10.5, 3.3),
					"look_from": Vector3(0.0, -11.1, 0.0),
					"look_to": Vector3(0.0, -11.1, 0.0),
					"fov": 54.0,
					"speaker": "PROFESSOR WITT · 103.5 FM",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "No syllabus answers this one, Maya. Choose [LMB] HARD RESET to end the machine, or [RMB] ROOT ACCESS to command it.",
					"title_super": "FINAL SUBMISSION · ANVIL-X SERVER CORE",
					"title_main": "CHOOSE WEST LAFAYETTE'S FATE",
					"title_sub": "[LMB] HARD RESET  ·  [RMB] ROOT ACCESS",
					"voice_mode": &"witt",
					"voice_id": SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
					"sfx_id": &"",
					"lighting_preset": &"",
				},
			]

		&"ending_hard_reset":
			return [
				{
					"duration": 4.5,
					"cam_from": Vector3(26.0, 42.0, 32.0),
					"cam_to": Vector3(-20.0, 46.0, 28.0),
					"look_from": Vector3(0.0, 46.0, 0.0),
					"look_to": Vector3(0.0, 46.0, 0.0),
					"fov": 56.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_CRIMSON,
					"subtitle": "Kernel purge complete. Campus curfew lifted. Good luck on finals... Boilermakers.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"emp_blast",
					"lighting_preset": &"ending_hard_reset",
				},
				{
					"duration": 4.5,
					"cam_from": Vector3(38.0, 18.0, 62.0),
					"cam_to": Vector3(-28.0, 14.0, 44.0),
					"look_from": Vector3(0.0, 18.0, 0.0),
					"look_to": Vector3(0.0, 20.0, 0.0),
					"fov": 58.0,
					"speaker": "DR. ELENA VANCE",
					"speaker_accent": ACCENT_VANCE,
					"subtitle": "Every magnet-lock on campus just released. Sunrise is breaking over West Lafayette — and the bells belong to the students again.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_carillon_bell",
					"sfx_id": &"",
					"lighting_preset": &"ending_hard_reset",
				},
				{
					"duration": 4.5,
					"cam_from": Vector3(-48.0, 24.0, 130.0),
					"cam_to": Vector3(28.0, 26.0, -45.0),
					"look_from": Vector3(0.0, 14.0, 10.0),
					"look_to": Vector3(0.0, 18.0, 0.0),
					"fov": 60.0,
					"speaker": "PROFESSOR WITT · 103.5 FM",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "You broke the Bell Tower Curse and gave fifty thousand Boilermakers their tomorrow back. That's real Purdue grit, Maya.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"witt",
					"voice_id": SchemasScript.WITT_CUE_M01_COMPLETE,
					"sfx_id": &"",
					"lighting_preset": &"ending_hard_reset",
				},
				{
					"duration": 4.5,
					"cam_from": Vector3(0.0, 16.0, 76.0),
					"cam_to": Vector3(0.0, 24.0, 92.0),
					"look_from": Vector3(0.0, 26.0, 0.0),
					"look_to": Vector3(0.0, 28.0, 0.0),
					"fov": 56.0,
					"speaker": "",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "",
					"title_super": "ENDING A · HARD RESET",
					"title_main": "WEST LAFAYETTE LIBERATED",
					"title_sub": "FREE ROAM UNLOCKED",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_mission_complete",
					"sfx_id": &"",
					"lighting_preset": &"ending_hard_reset",
				},
			]

		&"ending_root_access":
			return [
				{
					"duration": 4.5,
					"cam_from": Vector3(26.0, 44.0, 30.0),
					"cam_to": Vector3(-24.0, 48.0, 26.0),
					"look_from": Vector3(0.0, 48.0, 0.0),
					"look_to": Vector3(0.0, 48.0, 0.0),
					"fov": 56.0,
					"speaker": "AURELIUS · CAMPUS AI",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Root privileges transferred to student zero. All campus infrastructure now answers to the new Chancellor of West Lafayette.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"aurelius",
					"voice_id": &"",
					"sfx_id": &"hack_execute",
					"lighting_preset": &"ending_root_access",
				},
				{
					"duration": 4.5,
					"cam_from": Vector3(48.0, 22.0, 54.0),
					"cam_to": Vector3(-36.0, 20.0, 32.0),
					"look_from": Vector3(0.0, 20.0, 0.0),
					"look_to": Vector3(0.0, 22.0, 0.0),
					"fov": 58.0,
					"speaker": "SABLE · 99.9 FM",
					"speaker_accent": ACCENT_SABLE,
					"subtitle": "You actually did it! The Panopticon beam just flipped Old Gold — 99.9 FM is broadcasting from Chauncey to Ross-Ade.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_carillon_bell",
					"sfx_id": &"",
					"lighting_preset": &"ending_root_access",
				},
				{
					"duration": 4.5,
					"cam_from": Vector3(42.0, 26.0, -110.0),
					"cam_to": Vector3(-18.0, 24.0, 48.0),
					"look_from": Vector3(0.0, 18.0, 0.0),
					"look_to": Vector3(0.0, 22.0, 0.0),
					"fov": 60.0,
					"speaker": "PROFESSOR WITT · 103.5 FM",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "Heavy is the crown, Maya. Wield the Provost Command Wheel wisely — West Lafayette is yours to lead.",
					"title_super": "",
					"title_main": "",
					"title_sub": "",
					"voice_mode": &"witt",
					"voice_id": SchemasScript.WITT_CUE_FREEROAM_WELCOME,
					"sfx_id": &"",
					"lighting_preset": &"ending_root_access",
				},
				{
					"duration": 4.5,
					"cam_from": Vector3(0.0, 16.0, 76.0),
					"cam_to": Vector3(0.0, 26.0, 94.0),
					"look_from": Vector3(0.0, 28.0, 0.0),
					"look_to": Vector3(0.0, 30.0, 0.0),
					"fov": 56.0,
					"speaker": "",
					"speaker_accent": ACCENT_GOLD,
					"subtitle": "",
					"title_super": "ENDING B · ROOT ACCESS",
					"title_main": "THE NEW CHANCELLOR OF WEST LAFAYETTE",
					"title_sub": "FREE ROAM UNLOCKED  ·  PROVOST COMMAND WHEEL ACTIVE",
					"voice_mode": &"sfx",
					"voice_id": &"sfx_mission_complete",
					"sfx_id": &"",
					"lighting_preset": &"ending_root_access",
				},
			]

		_:
			return []
