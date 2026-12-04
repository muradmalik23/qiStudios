class_name CutsceneDirector
extends Node
## Real-Time 3D In-Engine Multi-Act Cinema & Cutscene Engine for Protocol: Boilermaker.
## Mounted strictly as a child of MainWorld (NEVER under Player) so SmokeTestRunner's
## First-Person Player camera invariant remains 100% pure.
##
## Capabilities:
## - 23 canonical & multi-act 3D campus cutscenes over live West Lafayette geometry.
## - Catmull-Rom 3D camera & look-at splines, FOV ramps, and CameraAttributesPractical DOF rack-focus.
## - Non-shadow cinematic key & rim stage lighting (CutsceneKeyLight, CutsceneRimLight).
## - Articulated 3D actor stage & live-world NPC binding with 7 procedural gestures and
##   100% airtight live NPC snapshot/restoration + zero-orphan immediate stage teardown.
## - Multi-speaker voice routing (Prof. Witt XTTS v2 / campaign cues, AURELIUS chordal/dying-tape/vocoder,
##   runtime CharacterVoiceSynth, procedural SFX) and intra-shot sub_cues.
## - [SPACE]/[ENTER] shot advance, [ESC] instant skip, and zero SceneTree pausing.

const SchemasScript = preload("res://core/Schemas.gd")

const CUTSCENE_OVERLAY_PATH: String = "res://ui/CutsceneOverlay.gd"
const CHAR_VOICE_SYNTH_PATH: String = "res://audio/CharacterVoiceSynth.gd"
const WORLD_CULL_MASK: int = 0x7FFFF  # Layers 1..19 (excludes Layer 20 FP viewmodels)
const DEFAULT_CUTSCENE_FOV: float = 58.0

const LIVE_BIND_MAX_DIST_M: float = 60.0
const LIVE_OVERLAP_HIDE_DIST_M: float = 4.5

# Editorial Speaker Accent Colors (zero neon cyan; middot separators only)
const ACCENT_GOLD: Color = Color(0.812, 0.655, 0.322, 1.00)     # #CFA752 (Witt / Titles)
const ACCENT_CRIMSON: Color = Color(0.851, 0.282, 0.231, 1.00)  # #D9483B (AURELIUS)
const ACCENT_VANCE: Color = Color(0.420, 0.690, 0.565, 1.00)    # Sage Emerald (Dr. Elena Vance)
const ACCENT_SABLE: Color = Color(0.424, 0.769, 0.878, 1.00)    # Radio Steel-Blue (Sable 99.9 FM)
const ACCENT_TORQUE: Color = Color(0.910, 0.620, 0.235, 1.00)   # Foundry Amber (Marcus "Torque" Kowski)
const ACCENT_MAYA: Color = Color(0.925, 0.886, 0.796, 1.00)     # Warm Ivory (Maya Lin / BOILER-0)

const DEFAULT_KEY_LIGHT_COLOR: Color = Color(1.000, 0.850, 0.640, 1.00)
const DEFAULT_RIM_LIGHT_COLOR: Color = Color(0.700, 0.800, 0.960, 1.00)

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
	&"cs_01_dead_week_awakening",
	&"cs_02_atrium_lockdown",
	&"cs_03_world_reveal_skybridge",
	&"cs_04_fountain_warden_glimpse",
	&"cs_05_hovde_boardroom",
	&"cs_06_vance_confession",
	&"cs_07_walc_companion",
	&"cs_08_elliott_horror",
	&"cs_09_torque_foundry_pact",
	&"cs_10_sable_spire_signal",
	&"cs_11_anvil_sacrifice",
	&"cs_12a_bell_tower_ascent",
	&"cs_12b_pete_omega_fall",
]

const ACTOR_MODEL_SPECS: Dictionary = {
	&"witt": {
		"asset_id": &"npc_professor_witt",
		"glb_path": "res://assets/models/npc_professor_witt.glb",
		"eye_height": 1.66,
	},
	&"elena": {
		"asset_id": &"npc_elena_vance",
		"glb_path": "res://assets/models/npc_elena_vance.glb",
		"eye_height": 1.56,
	},
	&"torque": {
		"asset_id": &"npc_torque_kowski",
		"glb_path": "res://assets/models/npc_torque_kowski.glb",
		"eye_height": 1.78,
	},
	&"sable": {
		"asset_id": &"npc_sable_dj",
		"glb_path": "res://assets/models/npc_sable_dj.glb",
		"eye_height": 1.54,
	},
	&"maya": {
		"asset_id": &"npc_pedestrian_jacket_backpack",
		"glb_path": "res://assets/models/npc_pedestrian_jacket_backpack.glb",
		"eye_height": 1.62,
	},
	&"pete_omega": {
		"asset_id": &"boss_pete_omega",
		"glb_path": "res://assets/models/boss_pete_omega.glb",
		"eye_height": 3.55,
	},
	&"star_stalker": {
		"asset_id": &"enemy_star_stalker",
		"glb_path": "res://assets/models/enemy_star_stalker.glb",
		"eye_height": 0.82,
	},
}

const SNAPSHOT_PIVOT_NAMES: Array[String] = [
	"TorsoPivot",
	"HeadPivot",
	"ArmLPivot",
	"ArmRPivot",
	"Arm_Right_Pivot",
	"Arm_Left_Pivot",
	"Leg_L",
	"Leg_R",
	"HeadMesh",
	"VisualRoot",
	"VisualMount",
	"StarStalkerVisual",
]

signal cutscene_started(cutscene_id: StringName)
signal cutscene_finished(cutscene_id: StringName, was_skipped: bool)

var _world: Node3D = null
var _player: Node3D = null
var _hud: Node = null

var _camera: Camera3D = null
var _cam_attributes: CameraAttributesPractical = null
var _overlay: CanvasLayer = null

var _stage_root: Node3D = null
var _key_light: OmniLight3D = null
var _rim_light: OmniLight3D = null

# Stage proxy actors keyed by slot_key (StringName -> Dictionary)
var _stage_actors: Dictionary = {}
# Active per-shot actor animation records
var _active_shot_actors: Array[Dictionary] = []
# Snapshots of live world NPCs modified or hidden during the cutscene (int instance_id -> Dictionary)
var _live_npc_snapshots: Dictionary = {}

# Intra-shot sub-cues & fired flags
var _active_sub_cues: Array[Dictionary] = []
var _sub_cue_fired: Array[bool] = []

# Runtime-resolved CharacterVoiceSynth script/instance (never preloaded statically)
var _char_voice_synth_checked: bool = false
var _char_voice_synth_script: Script = null
var _char_voice_synth_inst: Object = null

var _is_playing: bool = false
var _current_cutscene_id: StringName = &""
var _current_context: Dictionary = {}
var _current_shots: Array[Dictionary] = []
var _current_shot_index: int = -1
var _shot_elapsed: float = 0.0
var _shot_duration: float = 1.0
var _keep_lighting_on_finish: bool = false

# Active shot resolved camera endpoints, splines, FOV & DOF rack-focus
var _shot_cam_from: Vector3 = Vector3.ZERO
var _shot_cam_to: Vector3 = Vector3.ZERO
var _shot_look_from: Vector3 = Vector3.ZERO
var _shot_look_to: Vector3 = Vector3.ZERO
var _shot_cam_waypoints: Array[Vector3] = []
var _shot_look_waypoints: Array[Vector3] = []
var _shot_cam_current_pos: Vector3 = Vector3.ZERO
var _shot_look_current_pos: Vector3 = Vector3.ZERO
var _shot_fov_from: float = DEFAULT_CUTSCENE_FOV
var _shot_fov_to: float = DEFAULT_CUTSCENE_FOV
var _shot_dof_focus_from: float = 0.0
var _shot_dof_focus_to: float = 0.0
var _shot_dof_blur: float = 0.0

# Saved pre-cutscene player/camera/lighting state for airtight teardown & skip restoration
var _previous_camera: Camera3D = null
var _was_in_vehicle_at_start: bool = false
var _player_locked: bool = false
var _saved_player_physics: bool = true
var _saved_player_collision_layer: int = 0
var _has_saved_player_collision: bool = false
var _saved_lighting_snapshot: Dictionary = {}
var _active_lighting_preset: StringName = &""


func _ready() -> void:
	_build_camera_and_overlay()


func _exit_tree() -> void:
	if _is_playing:
		_finish_cutscene(true, true)
	elif _player_locked:
		_release_player_and_camera(true)

	_stop_all_cutscene_voices(true)
	_disable_stage_lights()
	_cleanup_stage_actors()
	_restore_all_live_npcs()
	_disable_camera_dof(true)

	if _char_voice_synth_script != null:
		_char_voice_synth_script.call(&"clear_cache")
	if is_instance_valid(_char_voice_synth_inst) and _char_voice_synth_inst is Node:
		var cs_node: Node = _char_voice_synth_inst as Node
		if cs_node.get_parent() != null:
			cs_node.get_parent().remove_child(cs_node)
		cs_node.free()
	_char_voice_synth_inst = null
	_char_voice_synth_script = null
	_char_voice_synth_checked = false

	_world = null
	_player = null
	_hud = null
	_overlay = null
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
	if _camera == null or _overlay == null or _stage_root == null:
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
	var shots: Array[Dictionary] = []
	var custom_var: Variant = context.get("custom_shots", null)
	if custom_var is Array:
		for entry_var: Variant in (custom_var as Array):
			if entry_var is Dictionary:
				shots.append(entry_var as Dictionary)
	else:
		shots = _build_shots_for_cutscene(cutscene_id)

	if shots.is_empty():
		return false

	if _camera == null or _overlay == null or _stage_root == null:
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
		or bool(context.get("keep_lighting_on_finish", false))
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
	_update_shot_actors(t_raw, dt)
	if _current_shot_index >= 0 and _current_shot_index < _current_shots.size():
		_update_stage_lights(_current_shots[_current_shot_index])
	_process_shot_sub_cues(t_raw)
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


func get_total_duration(cutscene_id: StringName = &"") -> float:
	var target_shots: Array[Dictionary] = _current_shots if cutscene_id == &"" else _build_shots_for_cutscene(cutscene_id)
	var total: float = 0.0
	for shot: Dictionary in target_shots:
		var raw_dur: float = float(shot.get("duration", 4.0))
		var safe_dur: float = maxf(0.4, raw_dur) if is_finite(raw_dur) else 4.0
		total += safe_dur
	return total


func get_cutscene_shots(cutscene_id: StringName = &"") -> Array[Dictionary]:
	if cutscene_id == &"":
		var copy_cur: Array[Dictionary] = []
		for shot: Dictionary in _current_shots:
			copy_cur.append(shot.duplicate(false))
		return copy_cur
	return _build_shots_for_cutscene(cutscene_id)


func get_act_count(cutscene_id: StringName = &"") -> int:
	var target_shots: Array[Dictionary] = _current_shots if cutscene_id == &"" else _build_shots_for_cutscene(cutscene_id)
	var distinct_acts: Array[String] = []
	for shot: Dictionary in target_shots:
		var act_lbl: String = str(shot.get("act_label", "")).strip_edges()
		if not act_lbl.is_empty() and not distinct_acts.has(act_lbl):
			distinct_acts.append(act_lbl)
	return distinct_acts.size()


func get_cutscene_title(cutscene_id: StringName = &"") -> String:
	var target_shots: Array[Dictionary] = _current_shots if cutscene_id == &"" else _build_shots_for_cutscene(cutscene_id)
	for shot: Dictionary in target_shots:
		var t_main: String = str(shot.get("title_main", "")).strip_edges()
		if not t_main.is_empty():
			return t_main
	for shot: Dictionary in target_shots:
		var a_lbl: String = str(shot.get("act_label", "")).strip_edges()
		if not a_lbl.is_empty():
			return a_lbl
	return String(cutscene_id)


func set_overlay(overlay_node: CanvasLayer) -> void:
	if not is_instance_valid(overlay_node):
		return
	if is_instance_valid(_overlay) and _overlay != overlay_node and _overlay.get_parent() == self:
		var old_ov: CanvasLayer = _overlay
		remove_child(old_ov)
		old_ov.free()
	_overlay = overlay_node


func get_cutscene_camera() -> Camera3D:
	return _camera if is_instance_valid(_camera) else null


func get_overlay() -> CanvasLayer:
	return _overlay if is_instance_valid(_overlay) else null


func get_stage_root() -> Node3D:
	return _stage_root if is_instance_valid(_stage_root) else null


func get_key_light() -> OmniLight3D:
	return _key_light if is_instance_valid(_key_light) else null


func get_rim_light() -> OmniLight3D:
	return _rim_light if is_instance_valid(_rim_light) else null


func get_stage_actor_count() -> int:
	return _stage_actors.size()


func get_stage_actor_node(slot_key: StringName) -> Node3D:
	if not _stage_actors.has(slot_key):
		return null
	var rec: Dictionary = _stage_actors[slot_key]
	var r_var: Variant = rec.get("root")
	if is_instance_valid(r_var) and r_var is Node3D:
		return r_var as Node3D
	return null


func get_live_npc_snapshot_count() -> int:
	return _live_npc_snapshots.size()


# ==============================================================================
# Internal Camera, Stage Lights, Overlay & Player Lock Plumbing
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
		_camera.attributes = null

	if _stage_root == null or not is_instance_valid(_stage_root):
		_stage_root = get_node_or_null("CutsceneStageRoot") as Node3D
		if _stage_root == null:
			_stage_root = Node3D.new()
			_stage_root.name = "CutsceneStageRoot"
			add_child(_stage_root)

	if _key_light == null or not is_instance_valid(_key_light):
		_key_light = _stage_root.get_node_or_null("CutsceneKeyLight") as OmniLight3D
		if _key_light == null:
			_key_light = OmniLight3D.new()
			_key_light.name = "CutsceneKeyLight"
			_stage_root.add_child(_key_light)
		_configure_stage_omni_light(_key_light, 9.5, DEFAULT_KEY_LIGHT_COLOR)

	if _rim_light == null or not is_instance_valid(_rim_light):
		_rim_light = _stage_root.get_node_or_null("CutsceneRimLight") as OmniLight3D
		if _rim_light == null:
			_rim_light = OmniLight3D.new()
			_rim_light.name = "CutsceneRimLight"
			_stage_root.add_child(_rim_light)
		_configure_stage_omni_light(_rim_light, 8.0, DEFAULT_RIM_LIGHT_COLOR)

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


func _configure_stage_omni_light(light: OmniLight3D, range_m: float, base_color: Color) -> void:
	if not is_instance_valid(light):
		return
	light.shadow_enabled = false
	light.omni_range = range_m
	light.omni_attenuation = 1.5
	light.light_volumetric_fog_energy = 0.16
	light.light_color = base_color
	light.light_energy = 0.0
	light.visible = false


func _disable_stage_lights() -> void:
	if is_instance_valid(_key_light):
		_key_light.shadow_enabled = false
		_key_light.light_energy = 0.0
		_key_light.visible = false
	if is_instance_valid(_rim_light):
		_rim_light.shadow_enabled = false
		_rim_light.light_energy = 0.0
		_rim_light.visible = false


func _update_stage_lights(shot: Dictionary) -> void:
	var want_lights: bool = not _active_shot_actors.is_empty()
	if shot.has("stage_light"):
		want_lights = bool(shot.get("stage_light"))
	if not want_lights:
		_disable_stage_lights()
		return

	var subject_base: Vector3 = _shot_look_current_pos - Vector3(0.0, 1.2, 0.0)
	if not _active_shot_actors.is_empty():
		var primary_rec: Dictionary = _active_shot_actors[0]
		var actor_var: Variant = primary_rec.get("node")
		if is_instance_valid(actor_var) and actor_var is Node3D:
			var actor_n3: Node3D = actor_var as Node3D
			subject_base = actor_n3.global_position if actor_n3.is_inside_tree() else actor_n3.position
	elif shot.has("stage_light_target") and shot.get("stage_light_target") is Vector3:
		subject_base = (shot.get("stage_light_target") as Vector3) - Vector3(0.0, 1.2, 0.0)

	if not subject_base.is_finite():
		_disable_stage_lights()
		return

	var cam_pos: Vector3 = _shot_cam_current_pos
	if is_instance_valid(_camera) and _camera.is_inside_tree() and _camera.global_position.is_finite():
		cam_pos = _camera.global_position

	var to_cam_flat := Vector3(cam_pos.x - subject_base.x, 0.0, cam_pos.z - subject_base.z)
	var fwd_to_cam: Vector3 = to_cam_flat.normalized() if to_cam_flat.length_squared() > 1e-4 else Vector3(0.0, 0.0, 1.0)
	var side_vec: Vector3 = Vector3.UP.cross(fwd_to_cam)
	var side_right: Vector3 = side_vec.normalized() if side_vec.length_squared() > 1e-4 else Vector3.RIGHT

	# ~2.4m in front-side-up of primary actor toward _camera
	var subject_center: Vector3 = subject_base + Vector3(0.0, 1.15, 0.0)
	var key_pos: Vector3 = subject_center + fwd_to_cam * 1.68 + side_right * 1.15 + Vector3(0.0, 1.25, 0.0)
	# ~2.2m behind-opposite-up of primary actor
	var rim_pos: Vector3 = subject_center - fwd_to_cam * 1.55 - side_right * 1.05 + Vector3(0.0, 1.15, 0.0)

	var key_col_var: Variant = shot.get("key_light_color", DEFAULT_KEY_LIGHT_COLOR)
	var key_col: Color = key_col_var as Color if (key_col_var is Color) else DEFAULT_KEY_LIGHT_COLOR
	var rim_col_var: Variant = shot.get("rim_light_color", DEFAULT_RIM_LIGHT_COLOR)
	var rim_col: Color = rim_col_var as Color if (rim_col_var is Color) else DEFAULT_RIM_LIGHT_COLOR

	var raw_key_e: float = float(shot.get("key_light_energy", 1.25))
	var key_energy: float = clampf(raw_key_e if is_finite(raw_key_e) else 1.25, 0.0, 4.0)
	var raw_rim_e: float = float(shot.get("rim_light_energy", 0.78))
	var rim_energy: float = clampf(raw_rim_e if is_finite(raw_rim_e) else 0.78, 0.0, 4.0)

	if is_instance_valid(_key_light) and key_pos.is_finite():
		_key_light.shadow_enabled = false
		_key_light.omni_range = 9.5
		_key_light.omni_attenuation = 1.5
		_key_light.light_volumetric_fog_energy = 0.16
		_key_light.light_color = key_col
		_key_light.light_energy = key_energy
		if _key_light.is_inside_tree():
			_key_light.global_position = key_pos
		else:
			_key_light.position = key_pos
		_key_light.visible = key_energy > 0.001

	if is_instance_valid(_rim_light) and rim_pos.is_finite():
		_rim_light.shadow_enabled = false
		_rim_light.omni_range = 8.0
		_rim_light.omni_attenuation = 1.5
		_rim_light.light_volumetric_fog_energy = 0.16
		_rim_light.light_color = rim_col
		_rim_light.light_energy = rim_energy
		if _rim_light.is_inside_tree():
			_rim_light.global_position = rim_pos
		else:
			_rim_light.position = rim_pos
		_rim_light.visible = rim_energy > 0.001


func _disable_camera_dof(release_resource: bool) -> void:
	if _cam_attributes != null:
		_cam_attributes.dof_blur_far_enabled = false
		_cam_attributes.dof_blur_near_enabled = false
		_cam_attributes.dof_blur_amount = 0.0
	if is_instance_valid(_camera) and _camera.attributes != null:
		_camera.attributes = null
	if release_resource:
		_cam_attributes = null


func _acquire_player_and_camera() -> void:
	_previous_camera = null
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cur_cam: Camera3D = vp.get_camera_3d()
			if is_instance_valid(cur_cam) and cur_cam != _camera:
				_previous_camera = cur_cam

	# Dismiss any pre-existing advisor / character audio so Shot 0 plays cleanly without overlap.
	_stop_all_cutscene_voices(false)

	_was_in_vehicle_at_start = false
	_has_saved_player_collision = false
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
			_has_saved_player_collision = true
			col_obj.collision_layer = 0
		_player_locked = true

	if is_instance_valid(_hud) and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", true)

	if is_instance_valid(_camera) and _camera.is_inside_tree():
		_camera.make_current()


func _release_player_and_camera(immediate_teardown: bool) -> void:
	_disable_camera_dof(false)
	if is_instance_valid(_camera):
		if _camera.is_inside_tree():
			_camera.clear_current(false)
		_camera.current = false

	if _player_locked and is_instance_valid(_player):
		if _player is CollisionObject3D and _has_saved_player_collision:
			(_player as CollisionObject3D).collision_layer = _saved_player_collision_layer
		_player.set_physics_process(_saved_player_physics)
		if not _was_in_vehicle_at_start:
			if _player.has_method(&"clear_move_input_override"):
				_player.call(&"clear_move_input_override")
			if _player.has_method(&"_set_combat_and_hacking_enabled"):
				_player.call(&"_set_combat_and_hacking_enabled", true)
	_player_locked = false
	_saved_player_collision_layer = 0
	_has_saved_player_collision = false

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
	var is_custom_probe: bool = _current_context.has("custom_shots")
	_is_playing = false
	_current_cutscene_id = &""
	_current_shots.clear()
	_current_shot_index = -1
	_shot_elapsed = 0.0
	_current_context.clear()
	_active_sub_cues.clear()
	_sub_cue_fired.clear()
	_shot_cam_waypoints.clear()
	_shot_look_waypoints.clear()

	if was_skipped or immediate_teardown:
		_stop_all_cutscene_voices(false)

	_disable_stage_lights()
	_cleanup_stage_actors()
	_restore_all_live_npcs()
	_disable_camera_dof(false)

	if is_instance_valid(_overlay) and _overlay.has_method(&"hide_cutscene"):
		_overlay.call(&"hide_cutscene", was_skipped or immediate_teardown)

	if not _keep_lighting_on_finish and _active_lighting_preset != &"":
		_restore_lighting_snapshot()
	_active_lighting_preset = &""
	_saved_lighting_snapshot.clear()
	_keep_lighting_on_finish = false

	_release_player_and_camera(immediate_teardown)

	if finished_id != &"":
		if not is_custom_probe and ALL_CUTSCENE_IDS.has(finished_id):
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
	var raw_dur: float = float(shot.get("duration", 4.0))
	_shot_duration = maxf(0.4, raw_dur if is_finite(raw_dur) else 4.0)

	_resolve_shot_camera_endpoints(shot)
	_setup_shot_sub_cues(shot)
	_setup_shot_actors(shot)
	_apply_camera_for_progress(0.0)
	_update_shot_actors(0.0, 0.0)
	_update_stage_lights(shot)

	var preset: StringName = shot.get("lighting_preset", &"") as StringName
	if preset != &"" and preset != _active_lighting_preset:
		_apply_lighting_preset(preset)

	if is_instance_valid(_overlay) and _overlay.has_method(&"set_shot_presentation"):
		var presentation: Dictionary = shot.duplicate(false)
		presentation["shot_index"] = shot_idx
		presentation["shot_count"] = _current_shots.size()
		_overlay.call(&"set_shot_presentation", presentation)

	_trigger_shot_audio(shot)


# ==============================================================================
# Catmull-Rom Camera Spline, FOV & CameraAttributesPractical DOF Rack-Focus
# ==============================================================================

func _resolve_shot_camera_endpoints(shot: Dictionary) -> void:
	_shot_cam_waypoints.clear()
	_shot_look_waypoints.clear()

	var raw_cw: Variant = shot.get("cam_waypoints", null)
	if raw_cw is Array:
		for pt_var: Variant in (raw_cw as Array):
			if pt_var is Vector3:
				var pt: Vector3 = pt_var as Vector3
				if pt.is_finite():
					_shot_cam_waypoints.append(pt)

	var raw_lw: Variant = shot.get("look_waypoints", null)
	if raw_lw is Array:
		for lpt_var: Variant in (raw_lw as Array):
			if lpt_var is Vector3:
				var lpt: Vector3 = lpt_var as Vector3
				if lpt.is_finite():
					_shot_look_waypoints.append(lpt)

	var default_cam_from: Vector3 = _shot_cam_waypoints[0] if not _shot_cam_waypoints.is_empty() else Vector3(0.0, 12.0, 36.0)
	var default_cam_to: Vector3 = _shot_cam_waypoints[_shot_cam_waypoints.size() - 1] if not _shot_cam_waypoints.is_empty() else default_cam_from
	var default_look_from: Vector3 = _shot_look_waypoints[0] if not _shot_look_waypoints.is_empty() else Vector3.ZERO
	var default_look_to: Vector3 = _shot_look_waypoints[_shot_look_waypoints.size() - 1] if not _shot_look_waypoints.is_empty() else default_look_from

	var cam_from: Vector3 = shot.get("cam_from", default_cam_from) as Vector3
	var cam_to: Vector3 = shot.get("cam_to", default_cam_to if shot.has("cam_waypoints") else cam_from) as Vector3
	var look_from: Vector3 = shot.get("look_from", default_look_from) as Vector3
	var look_to: Vector3 = shot.get("look_to", default_look_to if shot.has("look_waypoints") else look_from) as Vector3

	var anchor_mode: StringName = shot.get("dynamic_anchor", &"") as StringName
	match anchor_mode:
		&"player_eye_glide":
			var eye_pos: Vector3 = _resolve_player_eye_pos()
			var eye_fwd: Vector3 = _resolve_player_eye_forward()
			cam_from = eye_pos - eye_fwd * 4.5 + Vector3(0.0, 1.35, 0.0)
			cam_to = eye_pos
			look_from = eye_pos + eye_fwd * 6.0
			look_to = eye_pos + eye_fwd * 14.0
			_shot_cam_waypoints.clear()
			_shot_look_waypoints.clear()
		&"boss_relative":
			var boss_pos: Vector3 = _resolve_live_boss_pos(look_from)
			var rel_from: Vector3 = shot.get("rel_cam_from", Vector3(12.0, 2.2, 14.0)) as Vector3
			var rel_to: Vector3 = shot.get("rel_cam_to", Vector3(-10.0, 3.6, 12.0)) as Vector3
			cam_from = boss_pos + rel_from
			cam_to = boss_pos + rel_to
			look_from = boss_pos + Vector3(0.0, 2.2, 0.0)
			look_to = boss_pos + Vector3(0.0, 2.6, 0.0)
			_shot_cam_waypoints.clear()
			_shot_look_waypoints.clear()
		&"locomotive_relative":
			var loco_pos: Vector3 = _resolve_live_locomotive_pos(look_from)
			var l_from: Vector3 = shot.get("rel_cam_from", Vector3(10.0, 2.6, 12.0)) as Vector3
			var l_to: Vector3 = shot.get("rel_cam_to", Vector3(-9.0, 3.2, 10.0)) as Vector3
			cam_from = loco_pos + l_from
			cam_to = loco_pos + l_to
			look_from = loco_pos + Vector3(0.0, 1.6, 0.0)
			look_to = loco_pos + Vector3(0.0, 1.8, 0.0)
			_shot_cam_waypoints.clear()
			_shot_look_waypoints.clear()

	_shot_cam_from = cam_from if cam_from.is_finite() else Vector3(0.0, 12.0, 36.0)
	_shot_cam_to = cam_to if cam_to.is_finite() else _shot_cam_from
	_shot_look_from = look_from if look_from.is_finite() else Vector3.ZERO
	_shot_look_to = look_to if look_to.is_finite() else _shot_look_from
	_shot_cam_current_pos = _shot_cam_from
	_shot_look_current_pos = _shot_look_from

	var raw_base_fov: float = float(shot.get("fov", DEFAULT_CUTSCENE_FOV))
	var base_fov: float = clampf(raw_base_fov if is_finite(raw_base_fov) else DEFAULT_CUTSCENE_FOV, 28.0, 96.0)
	var raw_fov_from: float = float(shot.get("fov_from", base_fov))
	var raw_fov_to: float = float(shot.get("fov_to", base_fov))
	_shot_fov_from = clampf(raw_fov_from if is_finite(raw_fov_from) else base_fov, 28.0, 96.0)
	_shot_fov_to = clampf(raw_fov_to if is_finite(raw_fov_to) else base_fov, 28.0, 96.0)

	var raw_base_focus: float = float(shot.get("dof_focus", 0.0))
	var base_focus: float = maxf(0.0, raw_base_focus) if is_finite(raw_base_focus) else 0.0
	var raw_focus_from: float = float(shot.get("dof_focus_from", base_focus))
	var safe_focus_from: float = maxf(0.0, raw_focus_from) if is_finite(raw_focus_from) else base_focus
	var raw_focus_to: float = float(shot.get("dof_focus_to", safe_focus_from))
	var safe_focus_to: float = maxf(0.0, raw_focus_to) if is_finite(raw_focus_to) else safe_focus_from
	var raw_blur: float = float(shot.get("dof_blur", 0.0))
	_shot_dof_focus_from = safe_focus_from
	_shot_dof_focus_to = safe_focus_to
	_shot_dof_blur = clampf(raw_blur if is_finite(raw_blur) else 0.0, 0.0, 0.12)


func _eval_catmull_rom_spline(points: Array[Vector3], u_eased: float) -> Vector3:
	var n: int = points.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1:
		return points[0]
	var clamped_u: float = clampf(u_eased, 0.0, 1.0)
	if n == 2:
		return points[0].lerp(points[1], clamped_u)

	var s: float = clamped_u * float(n - 1)
	var seg: int = clampi(int(floor(s)), 0, n - 2)
	var t: float = clampf(s - float(seg), 0.0, 1.0)

	var a: Vector3 = (points[0] * 2.0 - points[1]) if seg == 0 else points[seg - 1]
	var b: Vector3 = points[seg]
	var c: Vector3 = points[seg + 1]
	var d: Vector3 = (points[n - 1] * 2.0 - points[n - 2]) if (seg + 2 >= n) else points[seg + 2]

	var t2: float = t * t
	var t3: float = t2 * t
	var pos: Vector3 = 0.5 * (
		(2.0 * b)
		+ (-a + c) * t
		+ (2.0 * a - 5.0 * b + 4.0 * c - d) * t2
		+ (-a + 3.0 * b - 3.0 * c + d) * t3
	)
	return pos if pos.is_finite() else b


func _apply_camera_for_progress(t_raw: float) -> void:
	if not is_instance_valid(_camera):
		return
	var u: float = clampf(t_raw, 0.0, 1.0)
	# Smooth cubic ease-in-out dolly / crane curve
	var eased: float = u * u * (3.0 - 2.0 * u)

	var pos: Vector3
	if _shot_cam_waypoints.size() >= 3:
		pos = _eval_catmull_rom_spline(_shot_cam_waypoints, eased)
	elif _shot_cam_waypoints.size() == 2:
		pos = _shot_cam_waypoints[0].lerp(_shot_cam_waypoints[1], eased)
	else:
		pos = _shot_cam_from.lerp(_shot_cam_to, eased)

	var look_at_pt: Vector3
	if _shot_look_waypoints.size() >= 3:
		look_at_pt = _eval_catmull_rom_spline(_shot_look_waypoints, eased)
	elif _shot_look_waypoints.size() == 2:
		look_at_pt = _shot_look_waypoints[0].lerp(_shot_look_waypoints[1], eased)
	else:
		look_at_pt = _shot_look_from.lerp(_shot_look_to, eased)

	if not pos.is_finite():
		pos = _shot_cam_from
	if not look_at_pt.is_finite():
		look_at_pt = _shot_look_from

	_shot_cam_current_pos = pos
	_shot_look_current_pos = look_at_pt

	var cur_fov: float = lerpf(_shot_fov_from, _shot_fov_to, eased)
	_camera.fov = cur_fov

	# Subtle CameraAttributesPractical DOF rack-focus
	if _shot_dof_blur > 0.001 and (_shot_dof_focus_from > 0.05 or _shot_dof_focus_to > 0.05):
		if _cam_attributes == null:
			_cam_attributes = CameraAttributesPractical.new()
		var f_from: float = _shot_dof_focus_from if _shot_dof_focus_from > 0.05 else _shot_dof_focus_to
		var f_to: float = _shot_dof_focus_to if _shot_dof_focus_to > 0.05 else _shot_dof_focus_from
		var cur_focus: float = maxf(0.1, lerpf(f_from, f_to, eased))
		_cam_attributes.dof_blur_far_enabled = true
		_cam_attributes.dof_blur_far_distance = maxf(0.6, cur_focus + 1.6)
		_cam_attributes.dof_blur_far_transition = maxf(2.0, cur_focus * 0.65)
		_cam_attributes.dof_blur_near_enabled = cur_focus > 2.0
		_cam_attributes.dof_blur_near_distance = maxf(0.3, cur_focus * 0.45)
		_cam_attributes.dof_blur_amount = clampf(_shot_dof_blur, 0.0, 0.12)
		if _camera.attributes != _cam_attributes:
			_camera.attributes = _cam_attributes
	else:
		_disable_camera_dof(false)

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


# ==============================================================================
# Articulated 3D Actor Stage, Live NPC Snapshot/Restoration & 7 Gestures
# ==============================================================================

func _normalize_actor_id(raw_id: StringName) -> StringName:
	match raw_id:
		&"witt", &"professor_witt", &"npc_professor_witt":
			return &"witt"
		&"elena", &"elena_vance", &"npc_elena_vance":
			return &"elena"
		&"torque", &"torque_kowski", &"npc_torque_kowski":
			return &"torque"
		&"sable", &"sable_dj", &"npc_sable_dj":
			return &"sable"
		&"maya", &"maya_lin", &"boiler_0":
			return &"maya"
		&"pete_omega", &"boss_pete_omega":
			return &"pete_omega"
		&"star_stalker", &"enemy_star_stalker":
			return &"star_stalker"
		_:
			return raw_id


func _setup_shot_actors(shot: Dictionary) -> void:
	_active_shot_actors.clear()

	# Hide all stage actors by default; active slots for this shot will re-enable visibility.
	for slot_var: Variant in _stage_actors.keys():
		var stage_rec: Dictionary = _stage_actors[slot_var]
		var sr_var: Variant = stage_rec.get("root")
		if is_instance_valid(sr_var) and sr_var is Node3D:
			(sr_var as Node3D).visible = false

	var raw_actors: Variant = shot.get("actors", null)
	if not (raw_actors is Array):
		return

	var actors_arr: Array = raw_actors as Array
	var actor_idx: int = 0
	for entry_var: Variant in actors_arr:
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var raw_id: StringName = StringName(str(entry.get("actor_id", &"")))
		var actor_id: StringName = _normalize_actor_id(raw_id)
		if not ACTOR_MODEL_SPECS.has(actor_id):
			continue

		var raw_slot: String = str(entry.get("slot_key", "")).strip_edges()
		var slot_key: StringName = StringName(raw_slot) if not raw_slot.is_empty() else actor_id
		var bind_live: bool = bool(entry.get("bind_live", false))

		var fallback_pos: Vector3 = entry.get("pos", Vector3.ZERO) as Vector3 if (entry.get("pos") is Vector3) else Vector3.ZERO
		var walk_from: Vector3 = entry.get("walk_from", fallback_pos) as Vector3 if (entry.get("walk_from") is Vector3) else fallback_pos
		if not walk_from.is_finite():
			walk_from = Vector3.ZERO
		var walk_to: Vector3 = entry.get("walk_to", walk_from) as Vector3 if (entry.get("walk_to") is Vector3) else walk_from
		if not walk_to.is_finite():
			walk_to = walk_from

		var has_face_pos: bool = entry.has("face_pos") and (entry.get("face_pos") is Vector3)
		var face_pos: Vector3 = (entry.get("face_pos") as Vector3) if has_face_pos else Vector3.ZERO
		if not face_pos.is_finite():
			has_face_pos = false

		var has_look_target: bool = entry.has("look_target") and (entry.get("look_target") is Vector3)
		var look_target: Vector3 = (entry.get("look_target") as Vector3) if has_look_target else Vector3.ZERO
		if not look_target.is_finite():
			has_look_target = false

		var gesture: StringName = StringName(str(entry.get("gesture", &"idle_breathe")))
		if gesture == &"":
			gesture = &"idle_breathe"

		var raw_scale: float = float(entry.get("scale", 1.0))
		var actor_scale: float = clampf(raw_scale if is_finite(raw_scale) else 1.0, 0.2, 4.0)

		var target_node: Node3D = null
		var pivots_data: Dictionary = {}
		var used_live: bool = false

		if bind_live:
			var live_npc: Node3D = _find_live_world_actor(actor_id, _shot_cam_from, LIVE_BIND_MAX_DIST_M)
			if is_instance_valid(live_npc):
				_snapshot_live_npc(live_npc)
				live_npc.visible = true
				live_npc.set_process(false)
				live_npc.set_physics_process(false)
				pivots_data = _get_live_npc_rest_pivots(live_npc)
				_reset_pivots_to_rest(pivots_data)
				target_node = live_npc
				used_live = true

		if not used_live:
			# Prevent double-rendering if a live world NPC of the same actor_id stands near walk_from or walk_to.
			var overlap_from: Node3D = _find_live_world_actor(actor_id, walk_from, LIVE_OVERLAP_HIDE_DIST_M)
			if is_instance_valid(overlap_from):
				_snapshot_live_npc(overlap_from)
				overlap_from.visible = false
				overlap_from.set_process(false)
				overlap_from.set_physics_process(false)

			var overlap_to: Node3D = _find_live_world_actor(actor_id, walk_to, LIVE_OVERLAP_HIDE_DIST_M)
			if is_instance_valid(overlap_to) and overlap_to != overlap_from:
				_snapshot_live_npc(overlap_to)
				overlap_to.visible = false
				overlap_to.set_process(false)
				overlap_to.set_physics_process(false)

			var stage_entry: Dictionary = _acquire_stage_actor(slot_key, actor_id)
			var sr_node_var: Variant = stage_entry.get("root")
			if is_instance_valid(sr_node_var) and sr_node_var is Node3D:
				target_node = sr_node_var as Node3D
				target_node.visible = true
				pivots_data = stage_entry.get("pivots", {}) as Dictionary
				_reset_pivots_to_rest(pivots_data)

		if not is_instance_valid(target_node):
			continue

		var spec_dict: Dictionary = ACTOR_MODEL_SPECS.get(actor_id, {}) as Dictionary
		var eye_h: float = float(spec_dict.get("eye_height", 1.62))

		_active_shot_actors.append({
			"actor_id": actor_id,
			"slot_key": slot_key,
			"node": target_node,
			"is_live": used_live,
			"pivots": pivots_data,
			"walk_from": walk_from,
			"walk_to": walk_to,
			"has_face_pos": has_face_pos,
			"face_pos": face_pos,
			"has_look_target": has_look_target,
			"look_target": look_target,
			"gesture": gesture,
			"scale": actor_scale,
			"eye_height": eye_h,
			"phase_offset": float(actor_idx) * 1.17,
			"cur_torso_yaw": 0.0,
			"cur_head_yaw": 0.0,
			"cur_head_pitch": 0.0,
			"cur_yaw": target_node.rotation.y if is_finite(target_node.rotation.y) else 0.0,
		})
		actor_idx += 1


func _find_live_world_actor(actor_id: StringName, ref_pos: Vector3, max_dist: float) -> Node3D:
	if not is_inside_tree() or get_tree() == null or not ref_pos.is_finite():
		return null

	var candidates: Array[Node] = []
	var wanted_ally_id: StringName = &""
	match actor_id:
		&"witt":
			candidates = get_tree().get_nodes_in_group(&"professor_witt_npc")
		&"elena":
			wanted_ally_id = &"elena_vance"
			candidates = get_tree().get_nodes_in_group(&"story_ally_npc")
		&"torque":
			wanted_ally_id = &"torque_kowski"
			candidates = get_tree().get_nodes_in_group(&"story_ally_npc")
		&"sable":
			wanted_ally_id = &"sable_dj"
			candidates = get_tree().get_nodes_in_group(&"story_ally_npc")
		&"pete_omega":
			candidates = get_tree().get_nodes_in_group(&"boss")
		_:
			return null

	var best_node: Node3D = null
	var best_dist: float = max_dist
	for node: Node in candidates:
		if not (is_instance_valid(node) and node is Node3D and node.is_inside_tree()):
			continue
		if wanted_ally_id != &"":
			var node_ally: StringName = &""
			if "ally_id" in node:
				node_ally = StringName(str(node.get("ally_id")))
			elif node.has_method(&"get_ally_id"):
				node_ally = StringName(str(node.call(&"get_ally_id")))
			if node_ally != wanted_ally_id:
				continue

		var n3: Node3D = node as Node3D
		var cur_pos: Vector3 = n3.global_position
		var dist: float = INF
		if cur_pos.is_finite():
			dist = cur_pos.distance_to(ref_pos)

		var iid: int = n3.get_instance_id()
		if _live_npc_snapshots.has(iid):
			var snap: Dictionary = _live_npc_snapshots[iid]
			var orig_xf_var: Variant = snap.get("global_transform")
			if orig_xf_var is Transform3D:
				var orig_pos: Vector3 = (orig_xf_var as Transform3D).origin
				if orig_pos.is_finite():
					dist = minf(dist, orig_pos.distance_to(ref_pos))

		if is_finite(dist) and dist <= best_dist:
			best_dist = dist
			best_node = n3

	return best_node


func _snapshot_live_npc(npc: Node3D) -> void:
	if not is_instance_valid(npc):
		return
	var iid: int = npc.get_instance_id()
	if _live_npc_snapshots.has(iid):
		return

	var pivot_list: Array[Dictionary] = []
	var stack: Array[Node] = [npc]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur != npc and is_instance_valid(cur) and cur is Node3D:
			var cname: String = String(cur.name)
			if SNAPSHOT_PIVOT_NAMES.has(cname):
				var pn: Node3D = cur as Node3D
				pivot_list.append({
					"node": pn,
					"name": cname,
					"position": pn.position,
					"rotation": pn.rotation,
					"scale": pn.scale,
				})
		for child: Node in cur.get_children():
			stack.append(child)

	var rest_pivots: Dictionary = _discover_actor_pivots(npc)

	_live_npc_snapshots[iid] = {
		"node": npc,
		"global_transform": npc.global_transform if npc.is_inside_tree() else npc.transform,
		"local_transform": npc.transform,
		"visible": npc.visible,
		"process_mode": npc.process_mode,
		"was_processing": npc.is_processing(),
		"was_physics_processing": npc.is_physics_processing(),
		"pivots": pivot_list,
		"rest_pivots": rest_pivots,
	}


func _get_live_npc_rest_pivots(npc: Node3D) -> Dictionary:
	var iid: int = npc.get_instance_id()
	if _live_npc_snapshots.has(iid):
		var snap: Dictionary = _live_npc_snapshots[iid]
		var rp_var: Variant = snap.get("rest_pivots")
		if rp_var is Dictionary:
			return rp_var as Dictionary
	return _discover_actor_pivots(npc)


func _restore_all_live_npcs() -> void:
	for iid_var: Variant in _live_npc_snapshots.keys():
		var snap: Dictionary = _live_npc_snapshots[iid_var]
		var node_var: Variant = snap.get("node")
		if not (is_instance_valid(node_var) and node_var is Node3D):
			continue
		var npc: Node3D = node_var as Node3D
		if npc.is_inside_tree():
			var gxf_var: Variant = snap.get("global_transform")
			if gxf_var is Transform3D:
				npc.global_transform = gxf_var as Transform3D
		else:
			var lxf_var: Variant = snap.get("local_transform")
			if lxf_var is Transform3D:
				npc.transform = lxf_var as Transform3D

		npc.visible = bool(snap.get("visible", true))
		npc.process_mode = int(snap.get("process_mode", Node.PROCESS_MODE_INHERIT)) as Node.ProcessMode

		var pivots_var: Variant = snap.get("pivots", [])
		if pivots_var is Array:
			for p_entry_var: Variant in (pivots_var as Array):
				if p_entry_var is Dictionary:
					var p_entry: Dictionary = p_entry_var as Dictionary
					var p_node_var: Variant = p_entry.get("node")
					if is_instance_valid(p_node_var) and p_node_var is Node3D:
						var pn: Node3D = p_node_var as Node3D
						pn.position = p_entry.get("position", pn.position) as Vector3
						pn.rotation = p_entry.get("rotation", pn.rotation) as Vector3
						pn.scale = p_entry.get("scale", pn.scale) as Vector3

		npc.set_process(bool(snap.get("was_processing", true)))
		npc.set_physics_process(bool(snap.get("was_physics_processing", false)))

	_live_npc_snapshots.clear()


func _acquire_stage_actor(slot_key: StringName, actor_id: StringName) -> Dictionary:
	if _stage_root == null or not is_instance_valid(_stage_root):
		_build_camera_and_overlay()

	if _stage_actors.has(slot_key):
		var existing: Dictionary = _stage_actors[slot_key]
		var ex_root_var: Variant = existing.get("root")
		var ex_id: StringName = existing.get("actor_id", &"") as StringName
		if is_instance_valid(ex_root_var) and ex_root_var is Node3D and ex_id == actor_id:
			return existing
		if is_instance_valid(ex_root_var) and ex_root_var is Node:
			var old_node: Node = ex_root_var as Node
			if old_node.get_parent() != null:
				old_node.get_parent().remove_child(old_node)
			old_node.free()
		_stage_actors.erase(slot_key)

	var actor_root := Node3D.new()
	actor_root.name = "StageActor_" + String(slot_key)

	var stage_visual := Node3D.new()
	stage_visual.name = "StageVisual"
	actor_root.add_child(stage_visual)

	var model_node: Node3D = _instantiate_stage_actor_model(actor_id)
	model_node.position = Vector3.ZERO
	model_node.rotation = Vector3.ZERO
	model_node.scale = Vector3.ONE
	stage_visual.add_child(model_node)

	_sanitize_stage_actor_tree(actor_root)
	_stage_root.add_child(actor_root)

	var pivots: Dictionary = _discover_actor_pivots(actor_root)
	var rec: Dictionary = {
		"slot_key": slot_key,
		"actor_id": actor_id,
		"root": actor_root,
		"visual": stage_visual,
		"pivots": pivots,
	}
	_stage_actors[slot_key] = rec
	return rec


func _instantiate_stage_actor_model(actor_id: StringName) -> Node3D:
	var spec: Dictionary = ACTOR_MODEL_SPECS.get(actor_id, {}) as Dictionary
	var asset_id: StringName = spec.get("asset_id", &"") as StringName
	var glb_path: String = str(spec.get("glb_path", ""))

	var built: Node3D = null
	var registry: Node = _get_autoload(&"AssetRegistry")
	if registry != null and asset_id != &"" and registry.has_method(&"instantiate_visual"):
		var inst_var: Variant = registry.call(
			&"instantiate_visual",
			asset_id,
			Callable(self, &"_build_stage_actor_fallback").bind(actor_id)
		)
		if is_instance_valid(inst_var) and inst_var is Node3D:
			built = inst_var as Node3D
		elif is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()

	if built == null and _is_glb_import_ready(glb_path):
		var glb_res: Resource = ResourceLoader.load(glb_path)
		if glb_res is PackedScene:
			var raw_node: Node = (glb_res as PackedScene).instantiate()
			if is_instance_valid(raw_node) and raw_node is Node3D:
				built = raw_node as Node3D
			elif is_instance_valid(raw_node):
				raw_node.free()

	if built == null:
		built = _build_stage_actor_fallback(actor_id)

	built.name = "StageModel_" + String(actor_id)
	return built


func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


func _sanitize_stage_actor_tree(root: Node) -> void:
	if not is_instance_valid(root):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		cur.set_process(false)
		cur.set_physics_process(false)
		if cur is CollisionObject3D:
			var col: CollisionObject3D = cur as CollisionObject3D
			col.collision_layer = 0
			col.collision_mask = 0
		if cur is Area3D:
			var area: Area3D = cur as Area3D
			area.monitoring = false
			area.monitorable = false
		if cur is GeometryInstance3D:
			(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if cur is Light3D:
			(cur as Light3D).shadow_enabled = false
		for child: Node in cur.get_children():
			stack.append(child)


func _cleanup_stage_actors() -> void:
	_active_shot_actors.clear()
	for slot_var: Variant in _stage_actors.keys():
		var rec: Dictionary = _stage_actors[slot_var]
		var root_var: Variant = rec.get("root")
		if is_instance_valid(root_var) and root_var is Node:
			var root_node: Node = root_var as Node
			if root_node.get_parent() != null:
				root_node.get_parent().remove_child(root_node)
			root_node.free()
	_stage_actors.clear()


func _discover_actor_pivots(actor_root: Node3D) -> Dictionary:
	var torso: Node3D = null
	var head: Node3D = null
	var head_mesh: Node3D = null
	var arm_l: Node3D = null
	var arm_r: Node3D = null
	var arm_l_boss: Node3D = null
	var arm_r_boss: Node3D = null
	var leg_l: Node3D = null
	var leg_r: Node3D = null
	var chassis: Node3D = null

	if is_instance_valid(actor_root):
		var stack: Array[Node] = [actor_root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur != actor_root and is_instance_valid(cur) and cur is Node3D:
				var n3: Node3D = cur as Node3D
				var cname: String = String(cur.name)
				if torso == null and cname == "TorsoPivot":
					torso = n3
				elif head == null and cname == "HeadPivot":
					head = n3
				elif head_mesh == null and cname == "HeadMesh":
					head_mesh = n3
				elif arm_l == null and cname == "ArmLPivot":
					arm_l = n3
				elif arm_r == null and cname == "ArmRPivot":
					arm_r = n3
				elif arm_l_boss == null and cname == "Arm_Left_Pivot":
					arm_l_boss = n3
				elif arm_r_boss == null and cname == "Arm_Right_Pivot":
					arm_r_boss = n3
				elif leg_l == null and cname == "Leg_L":
					leg_l = n3
				elif leg_r == null and cname == "Leg_R":
					leg_r = n3
				elif chassis == null and (cname == "StageVisual" or cname == "StarStalkerVisual" or cname == "VisualRoot" or cname == "VisualMount"):
					chassis = n3
			for child: Node in cur.get_children():
				stack.append(child)

	if head == null and head_mesh != null:
		head = head_mesh

	return {
		"torso": torso,
		"torso_pos": torso.position if torso != null else Vector3.ZERO,
		"torso_rot": torso.rotation if torso != null else Vector3.ZERO,
		"head": head,
		"head_rot": head.rotation if head != null else Vector3.ZERO,
		"arm_l": arm_l,
		"arm_l_rot": arm_l.rotation if arm_l != null else Vector3.ZERO,
		"arm_r": arm_r,
		"arm_r_rot": arm_r.rotation if arm_r != null else Vector3.ZERO,
		"arm_l_boss": arm_l_boss,
		"arm_l_boss_rot": arm_l_boss.rotation if arm_l_boss != null else Vector3.ZERO,
		"arm_r_boss": arm_r_boss,
		"arm_r_boss_rot": arm_r_boss.rotation if arm_r_boss != null else Vector3.ZERO,
		"leg_l": leg_l,
		"leg_l_rot": leg_l.rotation if leg_l != null else Vector3.ZERO,
		"leg_r": leg_r,
		"leg_r_rot": leg_r.rotation if leg_r != null else Vector3.ZERO,
		"chassis": chassis,
		"chassis_pos": chassis.position if chassis != null else Vector3.ZERO,
		"chassis_rot": chassis.rotation if chassis != null else Vector3.ZERO,
	}


func _reset_pivots_to_rest(pivots: Dictionary) -> void:
	if pivots.is_empty():
		return
	var torso_var: Variant = pivots.get("torso")
	if is_instance_valid(torso_var) and torso_var is Node3D:
		var tp: Node3D = torso_var as Node3D
		tp.position = pivots.get("torso_pos", Vector3.ZERO) as Vector3
		tp.rotation = pivots.get("torso_rot", Vector3.ZERO) as Vector3

	var ch_var: Variant = pivots.get("chassis")
	if is_instance_valid(ch_var) and ch_var is Node3D:
		(ch_var as Node3D).position = pivots.get("chassis_pos", Vector3.ZERO) as Vector3

	for pair: Array in [
		["head", "head_rot"],
		["arm_l", "arm_l_rot"],
		["arm_r", "arm_r_rot"],
		["arm_l_boss", "arm_l_boss_rot"],
		["arm_r_boss", "arm_r_boss_rot"],
		["leg_l", "leg_l_rot"],
		["leg_r", "leg_r_rot"],
		["chassis", "chassis_rot"],
	]:
		var n_var: Variant = pivots.get(pair[0])
		if is_instance_valid(n_var) and n_var is Node3D:
			(n_var as Node3D).rotation = pivots.get(pair[1], Vector3.ZERO) as Vector3


func _update_shot_actors(t_raw: float, dt: float) -> void:
	if _active_shot_actors.is_empty():
		return

	var u: float = clampf(t_raw, 0.0, 1.0)
	var walk_u: float = u * u * (3.0 - 2.0 * u)

	for rec: Dictionary in _active_shot_actors:
		var node_var: Variant = rec.get("node")
		if not (is_instance_valid(node_var) and node_var is Node3D):
			continue
		var actor_node: Node3D = node_var as Node3D

		var walk_from: Vector3 = rec.get("walk_from", Vector3.ZERO) as Vector3
		var walk_to: Vector3 = rec.get("walk_to", walk_from) as Vector3
		var base_pos: Vector3 = walk_from.lerp(walk_to, walk_u)
		var horiz_delta := Vector3(walk_to.x - walk_from.x, 0.0, walk_to.z - walk_from.z)
		var walk_dist: float = horiz_delta.length()
		var is_walking: bool = is_finite(walk_dist) and walk_dist > 0.06

		var actor_id: StringName = rec.get("actor_id", &"") as StringName
		var phase_off: float = float(rec.get("phase_offset", 0.0))
		var walk_phase: float = _shot_elapsed * 6.4 + phase_off
		var walk_env: float = (smoothstep(0.0, 0.10, u) * smoothstep(1.0, 0.90, u)) if is_walking else 0.0
		if is_walking and u <= 0.02:
			walk_env = 0.35
		var stride_bob: float = (absf(sin(walk_phase)) * 0.026 * walk_env) if (is_walking and actor_id != &"star_stalker") else 0.0

		var world_pos := Vector3(base_pos.x, base_pos.y + stride_bob, base_pos.z)
		if world_pos.is_finite():
			if actor_node.is_inside_tree():
				actor_node.global_position = world_pos
			else:
				actor_node.position = world_pos

		var actor_scale: float = float(rec.get("scale", 1.0))
		if not bool(rec.get("is_live", false)) or not is_equal_approx(actor_scale, 1.0):
			actor_node.scale = Vector3.ONE * actor_scale

		# Body facing yaw: face movement direction while walking, else face_pos or look_target
		var desired_yaw: float = float(rec.get("cur_yaw", 0.0))
		var has_face_pos: bool = bool(rec.get("has_face_pos", false))
		var face_pos: Vector3 = rec.get("face_pos", Vector3.ZERO) as Vector3
		var has_look_target: bool = bool(rec.get("has_look_target", false))
		var look_target: Vector3 = rec.get("look_target", Vector3.ZERO) as Vector3

		if is_walking:
			var move_dir: Vector3 = horiz_delta / walk_dist
			var wy: float = atan2(-move_dir.x, -move_dir.z)
			if is_finite(wy):
				desired_yaw = wy
		elif has_face_pos:
			var df: Vector3 = face_pos - base_pos
			if df.x * df.x + df.z * df.z > 1e-5:
				var fy: float = atan2(-df.x, -df.z)
				if is_finite(fy):
					desired_yaw = fy
		elif has_look_target:
			var dl: Vector3 = look_target - base_pos
			if dl.x * dl.x + dl.z * dl.z > 1e-5:
				var ly: float = atan2(-dl.x, -dl.z)
				if is_finite(ly):
					desired_yaw = ly

		var cur_yaw: float = desired_yaw if dt <= 0.0 else lerp_angle(float(rec.get("cur_yaw", desired_yaw)), desired_yaw, clampf(dt * 8.0, 0.0, 1.0))
		if is_finite(cur_yaw):
			rec["cur_yaw"] = cur_yaw
			actor_node.rotation = Vector3(0.0, cur_yaw, 0.0)

		var pivots: Dictionary = rec.get("pivots", {}) as Dictionary
		if pivots.is_empty():
			continue

		var torso_var: Variant = pivots.get("torso")
		var head_var: Variant = pivots.get("head")
		var torso_node: Node3D = torso_var as Node3D if (is_instance_valid(torso_var) and torso_var is Node3D) else null
		var head_node: Node3D = head_var as Node3D if (is_instance_valid(head_var) and head_var is Node3D) else null

		# Smooth TorsoPivot & HeadPivot look_target tracking
		var target_torso_yaw: float = 0.0
		var target_head_yaw: float = 0.0
		var target_head_pitch: float = 0.0
		if has_look_target:
			var eye_h: float = float(rec.get("eye_height", 1.62))
			var d_look: Vector3 = look_target - (world_pos + Vector3(0.0, eye_h, 0.0))
			if d_look.is_finite():
				var cy: float = cos(cur_yaw)
				var sy: float = sin(cur_yaw)
				var local_x: float = d_look.x * cy - d_look.z * sy
				var local_z: float = d_look.x * sy + d_look.z * cy
				var horiz_len: float = sqrt(local_x * local_x + local_z * local_z)
				if horiz_len > 0.08:
					var rel_yaw: float = atan2(-local_x, -local_z)
					if is_finite(rel_yaw) and absf(rel_yaw) <= deg_to_rad(135.0):
						if torso_node != null:
							target_torso_yaw = clampf(rel_yaw * 0.35, -deg_to_rad(22.0), deg_to_rad(22.0))
						var head_under_torso: bool = (torso_node != null and head_node != null and torso_node.is_ancestor_of(head_node))
						var rem_yaw: float = (rel_yaw - target_torso_yaw) if head_under_torso else rel_yaw
						target_head_yaw = clampf(rem_yaw, -deg_to_rad(50.0), deg_to_rad(50.0))
						var raw_pitch: float = atan2(d_look.y, horiz_len)
						if is_finite(raw_pitch):
							target_head_pitch = clampf(raw_pitch, -deg_to_rad(16.0), deg_to_rad(16.0))

		var look_blend: float = 1.0 if dt <= 0.0 else clampf(dt * 6.5, 0.0, 1.0)
		var cur_torso_yaw: float = lerp_angle(float(rec.get("cur_torso_yaw", 0.0)), target_torso_yaw, look_blend)
		var cur_head_yaw: float = lerp_angle(float(rec.get("cur_head_yaw", 0.0)), target_head_yaw, look_blend)
		var cur_head_pitch: float = lerpf(float(rec.get("cur_head_pitch", 0.0)), target_head_pitch, look_blend)
		rec["cur_torso_yaw"] = cur_torso_yaw
		rec["cur_head_yaw"] = cur_head_yaw
		rec["cur_head_pitch"] = cur_head_pitch

		# Base idle breathing & walk swing
		var breath_phase: float = _shot_elapsed * TAU * 0.32 + phase_off
		var breath_wave: float = 0.5 + 0.5 * sin(breath_phase)
		var torso_bob_y: float = 0.007 * breath_wave
		var torso_pitch: float = deg_to_rad(1.2) * breath_wave
		var torso_roll: float = 0.0
		var head_nod: float = 0.0
		var chassis_pitch: float = 0.0

		var walk_swing: float = (sin(walk_phase) * deg_to_rad(20.0) * walk_env) if is_walking else 0.0
		var arm_r_rot := Vector3(deg_to_rad(5.5) - walk_swing, deg_to_rad(2.5), deg_to_rad(0.8))
		var arm_l_rot := Vector3(deg_to_rad(3.5) + walk_swing, -deg_to_rad(1.8), -deg_to_rad(0.7))
		var leg_r_pitch: float = walk_swing * 0.65
		var leg_l_pitch: float = -walk_swing * 0.65

		var gesture: StringName = rec.get("gesture", &"idle_breathe") as StringName
		match gesture:
			&"idle_breathe":
				arm_r_rot.x += deg_to_rad(1.6) * sin(breath_phase - 0.35)
				arm_r_rot.z += deg_to_rad(0.5) * sin(breath_phase)
				arm_l_rot.x += deg_to_rad(1.3) * sin(breath_phase + 0.55)
				arm_l_rot.z -= deg_to_rad(0.4) * sin(breath_phase + 0.30)

			&"talk_explain":
				var cad: float = _shot_elapsed * 2.4 + phase_off + 0.65
				arm_r_rot.x = deg_to_rad(24.0) + deg_to_rad(6.5) * sin(cad) - walk_swing * 0.25
				arm_r_rot.y = deg_to_rad(6.5) + deg_to_rad(3.0) * sin(cad * 0.72 + 0.5)
				arm_r_rot.z = deg_to_rad(3.5) + deg_to_rad(1.4) * cos(cad * 0.85)
				arm_l_rot.x = deg_to_rad(11.5) + deg_to_rad(3.8) * sin(cad * 0.82 + 1.3) + walk_swing * 0.35
				arm_l_rot.y = -deg_to_rad(3.5) + deg_to_rad(1.8) * sin(cad * 0.65)
				arm_l_rot.z = -deg_to_rad(2.2) - deg_to_rad(0.8) * cos(cad * 0.70)
				head_nod = -deg_to_rad(3.4) * sin(cad * 1.15)
				torso_pitch += deg_to_rad(1.5) * sin(cad * 0.58)

			&"point_forward":
				var pt_env: float = smoothstep(0.0, 0.20, maxf(u, 0.25))
				arm_r_rot.x = deg_to_rad(78.0) * pt_env + deg_to_rad(1.8) * sin(_shot_elapsed * 2.2)
				arm_r_rot.y = deg_to_rad(4.0) * pt_env
				arm_r_rot.z = deg_to_rad(2.5) * pt_env
				torso_pitch -= deg_to_rad(2.5) * pt_env

			&"slam_wrench":
				var cyc: float = fmod(_shot_elapsed * 0.95, 1.0)
				var wrench_pitch: float
				var slam_dip: float = 0.0
				if cyc < 0.42:
					wrench_pitch = lerpf(deg_to_rad(34.0), deg_to_rad(98.0), smoothstep(0.0, 0.42, cyc))
				elif cyc < 0.58:
					var s_t: float = smoothstep(0.42, 0.58, cyc)
					wrench_pitch = lerpf(deg_to_rad(98.0), deg_to_rad(22.0), s_t)
					slam_dip = -deg_to_rad(6.5) * sin(s_t * PI)
				else:
					wrench_pitch = lerpf(deg_to_rad(22.0), deg_to_rad(34.0), smoothstep(0.58, 1.0, cyc))
				arm_r_rot.x = wrench_pitch
				arm_r_rot.y = deg_to_rad(6.0)
				arm_r_rot.z = deg_to_rad(4.0)
				arm_l_rot.x = deg_to_rad(16.0) + walk_swing * 0.30
				torso_pitch += slam_dip

			&"clutch_bandaged_arm":
				arm_l_rot = Vector3(deg_to_rad(28.0), -deg_to_rad(18.0), -deg_to_rad(4.0))
				arm_r_rot = Vector3(
					deg_to_rad(52.0) + deg_to_rad(2.0) * sin(breath_phase),
					deg_to_rad(38.0),
					-deg_to_rad(8.0)
				)
				head_nod = -deg_to_rad(10.5)
				torso_pitch -= deg_to_rad(4.0)
				torso_roll = deg_to_rad(2.5)

			&"raise_forge_hammer":
				var hm_env: float = smoothstep(0.0, 0.30, maxf(u, 0.25))
				arm_r_rot = Vector3(
					deg_to_rad(112.0) * hm_env + deg_to_rad(3.5) * sin(_shot_elapsed * 2.6),
					deg_to_rad(3.0) * hm_env,
					deg_to_rad(8.0) * hm_env
				)
				arm_l_rot = Vector3(-deg_to_rad(18.0) * hm_env, -deg_to_rad(4.0), -deg_to_rad(10.0) * hm_env)
				torso_pitch += deg_to_rad(4.0) * hm_env

			&"polite_wheel_bow":
				# Smooth forward chassis pitch bow around X axis (-18 deg) for Ending B Star-Stalkers
				var bow_env: float = smoothstep(0.0, 0.25, maxf(u, 0.22)) * (0.94 + 0.06 * sin(_shot_elapsed * 1.8 + phase_off))
				chassis_pitch = -deg_to_rad(18.0) * bow_env

		if torso_node != null:
			var t_rest_pos: Vector3 = pivots.get("torso_pos", Vector3.ZERO) as Vector3
			var t_rest_rot: Vector3 = pivots.get("torso_rot", Vector3.ZERO) as Vector3
			var new_t_pos := Vector3(t_rest_pos.x, t_rest_pos.y + torso_bob_y, t_rest_pos.z)
			var new_t_rot := Vector3(
				t_rest_rot.x + torso_pitch,
				t_rest_rot.y + cur_torso_yaw,
				t_rest_rot.z + torso_roll
			)
			if new_t_pos.is_finite():
				torso_node.position = new_t_pos
			if new_t_rot.is_finite():
				torso_node.rotation = new_t_rot

		if head_node != null:
			var h_rest_rot: Vector3 = pivots.get("head_rot", Vector3.ZERO) as Vector3
			var new_h_rot := Vector3(
				h_rest_rot.x + cur_head_pitch + head_nod,
				h_rest_rot.y + cur_head_yaw,
				h_rest_rot.z
			)
			if new_h_rot.is_finite():
				head_node.rotation = new_h_rot

		var arm_r_var: Variant = pivots.get("arm_r")
		if is_instance_valid(arm_r_var) and arm_r_var is Node3D:
			var ar_rest: Vector3 = pivots.get("arm_r_rot", Vector3.ZERO) as Vector3
			var ar_new: Vector3 = ar_rest + arm_r_rot
			if ar_new.is_finite():
				(arm_r_var as Node3D).rotation = ar_new

		var arm_r_boss_var: Variant = pivots.get("arm_r_boss")
		if is_instance_valid(arm_r_boss_var) and arm_r_boss_var is Node3D and arm_r_boss_var != arm_r_var:
			var arb_rest: Vector3 = pivots.get("arm_r_boss_rot", Vector3.ZERO) as Vector3
			var arb_new: Vector3 = arb_rest + arm_r_rot
			if arb_new.is_finite():
				(arm_r_boss_var as Node3D).rotation = arb_new

		var arm_l_var: Variant = pivots.get("arm_l")
		if is_instance_valid(arm_l_var) and arm_l_var is Node3D:
			var al_rest: Vector3 = pivots.get("arm_l_rot", Vector3.ZERO) as Vector3
			var al_new: Vector3 = al_rest + arm_l_rot
			if al_new.is_finite():
				(arm_l_var as Node3D).rotation = al_new

		var arm_l_boss_var: Variant = pivots.get("arm_l_boss")
		if is_instance_valid(arm_l_boss_var) and arm_l_boss_var is Node3D and arm_l_boss_var != arm_l_var:
			var alb_rest: Vector3 = pivots.get("arm_l_boss_rot", Vector3.ZERO) as Vector3
			var alb_new: Vector3 = alb_rest + arm_l_rot
			if alb_new.is_finite():
				(arm_l_boss_var as Node3D).rotation = alb_new

		var leg_r_var: Variant = pivots.get("leg_r")
		if is_instance_valid(leg_r_var) and leg_r_var is Node3D:
			var lr_rest: Vector3 = pivots.get("leg_r_rot", Vector3.ZERO) as Vector3
			(leg_r_var as Node3D).rotation = Vector3(lr_rest.x + leg_r_pitch, lr_rest.y, lr_rest.z)

		var leg_l_var: Variant = pivots.get("leg_l")
		if is_instance_valid(leg_l_var) and leg_l_var is Node3D:
			var ll_rest: Vector3 = pivots.get("leg_l_rot", Vector3.ZERO) as Vector3
			(leg_l_var as Node3D).rotation = Vector3(ll_rest.x + leg_l_pitch, ll_rest.y, ll_rest.z)

		var chassis_var: Variant = pivots.get("chassis")
		if is_instance_valid(chassis_var) and chassis_var is Node3D:
			var ch_node: Node3D = chassis_var as Node3D
			var ch_rest: Vector3 = pivots.get("chassis_rot", Vector3.ZERO) as Vector3
			ch_node.rotation = Vector3(ch_rest.x + chassis_pitch, ch_rest.y, ch_rest.z)
			if torso_node == null and actor_id != &"star_stalker":
				var ch_rest_pos: Vector3 = pivots.get("chassis_pos", Vector3.ZERO) as Vector3
				ch_node.position = Vector3(ch_rest_pos.x, ch_rest_pos.y + torso_bob_y, ch_rest_pos.z)
		elif torso_node != null and absf(chassis_pitch) > 1e-4:
			torso_node.rotation.x += chassis_pitch


func _build_stage_actor_fallback(actor_id: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "ProceduralStageFallback_" + String(actor_id)

	if actor_id == &"star_stalker":
		var mat_hull := _make_stage_mat(Color(0.92, 0.93, 0.95, 1.0), 0.56, 0.15)
		var mat_dark := _make_stage_mat(Color(0.14, 0.15, 0.18, 1.0), 0.72, 0.25)
		var mat_flag := _make_stage_mat(Color(0.95, 0.42, 0.12, 1.0), 0.48, 0.0)

		var hull_box := BoxMesh.new()
		hull_box.size = Vector3(0.68, 0.42, 0.88)
		root.add_child(_make_stage_mesh("HullMesh", hull_box, mat_hull, Vector3(0.0, 0.36, 0.0)))

		for z_off: float in [-0.28, 0.0, 0.28]:
			for x_side: float in [-0.34, 0.34]:
				var w_cyl := CylinderMesh.new()
				w_cyl.top_radius = 0.13
				w_cyl.bottom_radius = 0.13
				w_cyl.height = 0.08
				var w_mi: MeshInstance3D = _make_stage_mesh("Wheel", w_cyl, mat_dark, Vector3(x_side, 0.13, z_off))
				w_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
				root.add_child(w_mi)

		var torso_p := Node3D.new()
		torso_p.name = "TorsoPivot"
		torso_p.position = Vector3(0.0, 0.56, 0.0)
		root.add_child(torso_p)

		var head_p := Node3D.new()
		head_p.name = "HeadPivot"
		head_p.position = Vector3(0.0, 0.04, 0.24)
		torso_p.add_child(head_p)

		var mast_cyl := CylinderMesh.new()
		mast_cyl.top_radius = 0.018
		mast_cyl.bottom_radius = 0.022
		mast_cyl.height = 0.72
		head_p.add_child(_make_stage_mesh("Mast", mast_cyl, mat_dark, Vector3(0.0, 0.36, 0.0)))

		var flag_box := BoxMesh.new()
		flag_box.size = Vector3(0.03, 0.18, 0.24)
		head_p.add_child(_make_stage_mesh("Flag", flag_box, mat_flag, Vector3(0.0, 0.66, 0.10)))

		for arm_name: String in ["ArmLPivot", "ArmRPivot", "Arm_Right_Pivot"]:
			var ap := Node3D.new()
			ap.name = arm_name
			torso_p.add_child(ap)
		return root

	if actor_id == &"pete_omega":
		var mat_armor := _make_stage_mat(Color(0.20, 0.21, 0.24, 1.0), 0.45, 0.65)
		var mat_gold := _make_stage_mat(Color(0.82, 0.66, 0.30, 1.0), 0.42, 0.55)
		var mat_crimson := _make_stage_mat(Color(0.86, 0.26, 0.22, 1.0), 0.38, 0.10)

		for is_r: bool in [false, true]:
			var leg_p := Node3D.new()
			leg_p.name = "Leg_R" if is_r else "Leg_L"
			leg_p.position = Vector3(0.46 if is_r else -0.46, 1.56, 0.0)
			root.add_child(leg_p)
			var leg_box := BoxMesh.new()
			leg_box.size = Vector3(0.44, 1.56, 0.52)
			leg_p.add_child(_make_stage_mesh("LegMesh", leg_box, mat_armor, Vector3(0.0, -0.78, 0.0)))

		var torso_b := Node3D.new()
		torso_b.name = "TorsoPivot"
		torso_b.position = Vector3(0.0, 1.60, 0.0)
		root.add_child(torso_b)

		var chest_b := BoxMesh.new()
		chest_b.size = Vector3(1.58, 1.52, 0.96)
		torso_b.add_child(_make_stage_mesh("TorsoMesh", chest_b, mat_armor, Vector3(0.0, 0.76, 0.0)))

		var core_sph := SphereMesh.new()
		core_sph.radius = 0.24
		core_sph.height = 0.48
		torso_b.add_child(_make_stage_mesh("ReactorCore", core_sph, mat_crimson, Vector3(0.0, 0.92, -0.48)))

		var head_b := Node3D.new()
		head_b.name = "HeadPivot"
		head_b.position = Vector3(0.0, 1.62, 0.0)
		torso_b.add_child(head_b)

		var helm_box := BoxMesh.new()
		helm_box.size = Vector3(0.68, 0.78, 0.68)
		head_b.add_child(_make_stage_mesh("HeadMesh", helm_box, mat_gold, Vector3(0.0, 0.39, 0.0)))

		var arm_lb := Node3D.new()
		arm_lb.name = "Arm_Left_Pivot"
		arm_lb.position = Vector3(-1.04, 1.34, 0.0)
		torso_b.add_child(arm_lb)
		var arm_l_box := BoxMesh.new()
		arm_l_box.size = Vector3(0.38, 1.38, 0.40)
		arm_lb.add_child(_make_stage_mesh("ArmLeftMesh", arm_l_box, mat_armor, Vector3(0.0, -0.69, 0.0)))

		var arm_rb := Node3D.new()
		arm_rb.name = "Arm_Right_Pivot"
		arm_rb.position = Vector3(1.04, 1.34, 0.0)
		torso_b.add_child(arm_rb)
		var arm_r_box := BoxMesh.new()
		arm_r_box.size = Vector3(0.38, 1.38, 0.40)
		arm_rb.add_child(_make_stage_mesh("ArmRightMesh", arm_r_box, mat_armor, Vector3(0.0, -0.69, 0.0)))

		var hammer_shaft := BoxMesh.new()
		hammer_shaft.size = Vector3(0.14, 0.14, 1.85)
		arm_rb.add_child(_make_stage_mesh("HammerShaft", hammer_shaft, mat_gold, Vector3(0.0, -1.24, -0.78)))
		var hammer_head := BoxMesh.new()
		hammer_head.size = Vector3(0.56, 0.48, 0.44)
		arm_rb.add_child(_make_stage_mesh("HammerHead", hammer_head, mat_armor, Vector3(0.0, -1.24, -1.68)))

		var arm_l_alias := Node3D.new()
		arm_l_alias.name = "ArmLPivot"
		torso_b.add_child(arm_l_alias)
		var arm_r_alias := Node3D.new()
		arm_r_alias.name = "ArmRPivot"
		torso_b.add_child(arm_r_alias)
		return root

	# Articulated humanoid stage fallback (witt, elena, torque, sable, maya)
	var col_skin := Color(0.76, 0.57, 0.50, 1.0)
	var col_hair := Color(0.22, 0.18, 0.16, 1.0)
	var col_coat := Color(0.24, 0.25, 0.28, 1.0)
	var col_trim := Color(0.81, 0.65, 0.32, 1.0)
	var col_pants := Color(0.15, 0.17, 0.20, 1.0)
	var h_scale: float = 1.0
	var w_scale: float = 1.0

	match actor_id:
		&"witt":
			col_coat = Color(0.70, 0.78, 0.86, 1.0)
			col_trim = Color(0.54, 0.56, 0.51, 1.0)
			col_hair = Color(0.28, 0.23, 0.21, 1.0)
		&"elena":
			h_scale = 0.95
			w_scale = 0.92
			col_coat = Color(0.28, 0.34, 0.30, 1.0)
			col_trim = ACCENT_VANCE
		&"torque":
			h_scale = 1.06
			w_scale = 1.20
			col_coat = Color(0.32, 0.21, 0.13, 1.0)
			col_trim = ACCENT_TORQUE
			col_hair = Color(0.64, 0.52, 0.32, 1.0)
		&"sable":
			h_scale = 0.93
			w_scale = 0.90
			col_skin = Color(0.58, 0.41, 0.32, 1.0)
			col_hair = Color(0.85, 0.84, 0.81, 1.0)
			col_coat = Color(0.12, 0.14, 0.18, 1.0)
			col_trim = ACCENT_SABLE
		&"maya":
			h_scale = 0.96
			w_scale = 0.94
			col_skin = Color(0.79, 0.62, 0.53, 1.0)
			col_hair = Color(0.12, 0.11, 0.13, 1.0)
			col_coat = Color(0.18, 0.19, 0.22, 1.0)
			col_trim = ACCENT_GOLD

	var mat_skin := _make_stage_mat(col_skin, 0.62, 0.0)
	var mat_hair := _make_stage_mat(col_hair, 0.72, 0.0)
	var mat_coat := _make_stage_mat(col_coat, 0.80, 0.0)
	var mat_trim := _make_stage_mat(col_trim, 0.56, 0.10)
	var mat_pants := _make_stage_mat(col_pants, 0.84, 0.0)

	var leg_h: float = 0.88 * h_scale
	for is_right_leg: bool in [false, true]:
		var leg_pivot := Node3D.new()
		leg_pivot.name = "Leg_R" if is_right_leg else "Leg_L"
		var lx: float = (0.105 if is_right_leg else -0.105) * w_scale
		leg_pivot.position = Vector3(lx, 0.90 * h_scale, 0.0)
		root.add_child(leg_pivot)

		var leg_cyl := CylinderMesh.new()
		leg_cyl.top_radius = 0.082 * w_scale
		leg_cyl.bottom_radius = 0.062 * w_scale
		leg_cyl.height = leg_h
		leg_pivot.add_child(_make_stage_mesh("LegCyl", leg_cyl, mat_pants, Vector3(0.0, -leg_h * 0.5, 0.0)))

	var torso_pivot := Node3D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = Vector3(0.0, 0.94 * h_scale, 0.0)
	root.add_child(torso_pivot)

	var chest_box := BoxMesh.new()
	chest_box.size = Vector3(0.40 * w_scale, 0.50 * h_scale, 0.22 * w_scale)
	torso_pivot.add_child(_make_stage_mesh("Chest", chest_box, mat_coat, Vector3(0.0, 0.26 * h_scale, 0.0)))

	var trim_box := BoxMesh.new()
	trim_box.size = Vector3(0.14 * w_scale, 0.38 * h_scale, 0.03)
	torso_pivot.add_child(_make_stage_mesh("Trim", trim_box, mat_trim, Vector3(0.0, 0.26 * h_scale, -0.115 * w_scale)))

	var head_pivot := Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.55 * h_scale, 0.0)
	torso_pivot.add_child(head_pivot)

	var head_mesh_root := Node3D.new()
	head_mesh_root.name = "HeadMesh"
	head_pivot.add_child(head_mesh_root)

	var cranium := SphereMesh.new()
	cranium.radius = 0.104
	cranium.height = 0.224
	head_mesh_root.add_child(_make_stage_mesh("Cranium", cranium, mat_skin, Vector3(0.0, 0.14, 0.0)))

	var hair_sph := SphereMesh.new()
	hair_sph.radius = 0.108
	hair_sph.height = 0.19
	head_mesh_root.add_child(_make_stage_mesh("Hair", hair_sph, mat_hair, Vector3(0.0, 0.165, 0.015)))

	for is_right_arm: bool in [false, true]:
		var arm_pivot := Node3D.new()
		arm_pivot.name = "ArmRPivot" if is_right_arm else "ArmLPivot"
		arm_pivot.position = Vector3((0.215 if is_right_arm else -0.215) * w_scale, 0.48 * h_scale, 0.0)
		torso_pivot.add_child(arm_pivot)

		var sleeve_cyl := CylinderMesh.new()
		sleeve_cyl.top_radius = 0.054 * w_scale
		sleeve_cyl.bottom_radius = 0.042 * w_scale
		sleeve_cyl.height = 0.54 * h_scale
		arm_pivot.add_child(_make_stage_mesh("Sleeve", sleeve_cyl, mat_coat, Vector3(0.0, -0.27 * h_scale, 0.0)))

		var hand_box := BoxMesh.new()
		hand_box.size = Vector3(0.062, 0.11, 0.08)
		arm_pivot.add_child(_make_stage_mesh("Hand", hand_box, mat_skin, Vector3(0.0, -0.57 * h_scale, -0.01)))

	var boss_r_alias := Node3D.new()
	boss_r_alias.name = "Arm_Right_Pivot"
	torso_pivot.add_child(boss_r_alias)

	return root


func _make_stage_mat(albedo: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mat.metallic = metal
	mat.emission_enabled = false
	mat.vertex_color_use_as_albedo = false
	return mat


func _make_stage_mesh(part_name: String, mesh_res: Mesh, mat: Material, local_pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh_res
	mi.material_override = mat
	mi.position = local_pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ==============================================================================
# Multi-Speaker Voice Routing & Intra-Shot Sub-Cues
# ==============================================================================

func _setup_shot_sub_cues(shot: Dictionary) -> void:
	_active_sub_cues.clear()
	_sub_cue_fired.clear()
	var raw_sc: Variant = shot.get("sub_cues", null)
	if not (raw_sc is Array):
		return
	for sc_var: Variant in (raw_sc as Array):
		if sc_var is Dictionary:
			_active_sub_cues.append(sc_var as Dictionary)
			_sub_cue_fired.append(false)


func _process_shot_sub_cues(t_raw: float) -> void:
	if _active_sub_cues.is_empty():
		return
	var count: int = _active_sub_cues.size()
	for i: int in range(count):
		if _sub_cue_fired[i]:
			continue
		var sub_cue: Dictionary = _active_sub_cues[i]
		var raw_ratio: float = float(sub_cue.get("at_ratio", 0.5))
		var trigger_ratio: float = clampf(raw_ratio if is_finite(raw_ratio) else 0.5, 0.01, 0.99)
		if t_raw >= trigger_ratio:
			_sub_cue_fired[i] = true
			if is_instance_valid(_overlay):
				if _overlay.has_method(&"update_sub_cue"):
					_overlay.call(&"update_sub_cue", sub_cue)
				elif _overlay.has_method(&"set_shot_presentation") and _current_shot_index >= 0 and _current_shot_index < _current_shots.size():
					var merged: Dictionary = _current_shots[_current_shot_index].duplicate(false)
					for k_var: Variant in sub_cue.keys():
						merged[k_var] = sub_cue[k_var]
					merged["shot_index"] = _current_shot_index
					merged["shot_count"] = _current_shots.size()
					_overlay.call(&"set_shot_presentation", merged)
			_trigger_cue_audio(sub_cue, maxf(1.2, _shot_duration * (1.0 - t_raw)))


func _get_character_voice_synth() -> Object:
	var autoload_cs: Node = _get_autoload(&"CharacterVoiceSynth")
	if is_instance_valid(autoload_cs):
		return autoload_cs

	if not _char_voice_synth_checked:
		_char_voice_synth_checked = true
		if ResourceLoader.exists(CHAR_VOICE_SYNTH_PATH):
			var res: Resource = ResourceLoader.load(CHAR_VOICE_SYNTH_PATH)
			if res is Script:
				_char_voice_synth_script = res as Script
				if _char_voice_synth_script.can_instantiate():
					var inst: Variant = _char_voice_synth_script.call(&"new")
					if inst is Object:
						_char_voice_synth_inst = inst as Object

	if is_instance_valid(_char_voice_synth_inst):
		return _char_voice_synth_inst
	if _char_voice_synth_script != null:
		return _char_voice_synth_script
	return null


func _play_via_character_voice_synth(
	speaker_id: StringName,
	text: String,
	dur_sec: float,
	volume_db: float,
	emotion: StringName
) -> bool:
	if text.is_empty() or speaker_id == &"":
		return false
	var cs: Object = _get_character_voice_synth()
	if cs == null:
		return false
	if cs.has_method(&"speak"):
		return bool(cs.call(&"speak", speaker_id, text, dur_sec, volume_db, emotion, self))
	if cs.has_method(&"play_character_line"):
		return bool(cs.call(&"play_character_line", speaker_id, text, dur_sec, volume_db, emotion, self))
	return false


func _trigger_shot_audio(shot: Dictionary) -> void:
	var raw_dur: float = float(shot.get("duration", 4.0))
	var dur: float = maxf(1.0, raw_dur if is_finite(raw_dur) else 4.0)
	_trigger_cue_audio(shot, dur)


func _trigger_cue_audio(cue_dict: Dictionary, dur_sec: float) -> void:
	var voice_mode: StringName = StringName(str(cue_dict.get("voice_mode", &"none")))
	var voice_id: StringName = StringName(str(cue_dict.get("voice_id", &"")))
	var sfx_id: StringName = StringName(str(cue_dict.get("sfx_id", &"")))
	var subtitle: String = str(cue_dict.get("subtitle", "")).strip_edges()
	var safe_dur: float = maxf(1.0, dur_sec if is_finite(dur_sec) else 4.0)
	var emotion: StringName = StringName(str(cue_dict.get("emotion", &"calm")))
	if emotion == &"":
		emotion = &"calm"

	var audio: Node = _get_autoload(&"AudioSynthesizer")
	if sfx_id != &"" and audio != null:
		if sfx_id == &"train_horn" and audio.has_method(&"trigger_train_horn"):
			audio.call(&"trigger_train_horn", Vector3.ZERO)
		elif audio.has_method(&"play_sfx"):
			audio.call(&"play_sfx", sfx_id, -2.0, 1.0)

	match voice_mode:
		&"witt":
			var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
			var vid_str: String = String(voice_id)
			if witt != null:
				if (not SchemasScript.ALL_WITT_CUE_IDS.has(voice_id)) and vid_str.begins_with("witt_") and witt.has_method(&"play_campaign_cue"):
					witt.call(&"play_campaign_cue", voice_id, subtitle, emotion)
				elif witt.has_method(&"trigger_cue"):
					var fb_raw: String = str(cue_dict.get("fallback_witt_cue", "")).strip_edges()
					var fb_cue: StringName = StringName(fb_raw) if not fb_raw.is_empty() else SchemasScript.WITT_CUE_LANDMARK_TIP
					var safe_cue: StringName = voice_id if SchemasScript.ALL_WITT_CUE_IDS.has(voice_id) else fb_cue
					if safe_cue != &"":
						witt.call(&"trigger_cue", safe_cue, true)

		&"aurelius":
			var aur_var: StringName = StringName(str(cue_dict.get("aurelius_variant", &"")))
			var played_aur: bool = false
			if (
				(aur_var == &"aurelius_chordal" or aur_var == &"aurelius_dying_tape" or aur_var == &"aurelius_glados")
				and not subtitle.is_empty()
			):
				played_aur = _play_via_character_voice_synth(aur_var, subtitle, minf(safe_dur * 0.88, 6.8), -1.5, emotion)
			if not played_aur and audio != null and not subtitle.is_empty() and audio.has_method(&"play_aurelius_vocoder"):
				audio.call(&"play_aurelius_vocoder", subtitle, minf(safe_dur * 0.85, 6.5))

		&"character":
			var spk_id: StringName = StringName(str(cue_dict.get("speaker_id", voice_id)))
			var played_char: bool = _play_via_character_voice_synth(spk_id, subtitle, minf(safe_dur * 0.82, 5.5), -1.5, emotion)
			if not played_char and sfx_id == &"" and audio != null and audio.has_method(&"play_sfx"):
				var fb_sfx: StringName = &"sfx_audio_log"
				if spk_id == &"pete_omega":
					fb_sfx = &"sfx_pete_stomp"
				elif spk_id == &"sable" or spk_id == &"sable_dj":
					fb_sfx = &"sfx_brightspace_chime"
				audio.call(&"play_sfx", fb_sfx, -3.0, 1.0)

		&"sfx":
			if sfx_id == &"" and voice_id != &"" and audio != null and audio.has_method(&"play_sfx"):
				audio.call(&"play_sfx", voice_id, -3.0, 1.0)

		_:
			pass


func _stop_all_cutscene_voices(free_dynamic_players: bool) -> void:
	var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
	if witt != null and witt.has_method(&"dismiss_current_cue"):
		witt.call(&"dismiss_current_cue")

	var audio: Node = _get_autoload(&"AudioSynthesizer")
	if audio != null:
		if audio.has_method(&"stop_advisor_voice"):
			audio.call(&"stop_advisor_voice")
		if "_vocoder" in audio:
			var voc_var: Variant = audio.get("_vocoder")
			if is_instance_valid(voc_var) and voc_var is Object and (voc_var as Object).has_method(&"stop"):
				(voc_var as Object).call(&"stop")

	var char_synth: Object = _get_character_voice_synth()
	if char_synth != null:
		if char_synth.has_method(&"stop_voices"):
			char_synth.call(&"stop_voices", self)
		elif char_synth.has_method(&"stop_all_character_voices"):
			char_synth.call(&"stop_all_character_voices", self)

	var child_snap: Array[Node] = get_children()
	for ch: Node in child_snap:
		if is_instance_valid(ch) and ch is AudioStreamPlayer:
			var asp: AudioStreamPlayer = ch as AudioStreamPlayer
			if asp.playing:
				asp.stop()
			if free_dynamic_players:
				asp.stream = null
				remove_child(asp)
				asp.free()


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
# All 23 Real-Time 3D In-Engine Multi-Act Campus Cutscenes
# ==============================================================================

func _build_shots_for_cutscene(cutscene_id: StringName) -> Array[Dictionary]:
	match cutscene_id:
		&"cs_01_dead_week_awakening", &"intro_dead_week":
			return _build_cs_01_dead_week_awakening()
		&"cs_02_atrium_lockdown":
			return _build_cs_02_atrium_lockdown()
		&"cs_03_world_reveal_skybridge":
			return _build_cs_03_world_reveal_skybridge()
		&"cs_04_fountain_warden_glimpse":
			return _build_cs_04_fountain_warden_glimpse()
		&"cs_05_hovde_boardroom":
			return _build_cs_05_hovde_boardroom()
		&"cs_06_vance_confession":
			return _build_cs_06_vance_confession()
		&"cs_07_walc_companion":
			return _build_cs_07_walc_companion()
		&"cs_08_elliott_horror":
			return _build_cs_08_elliott_horror()
		&"cs_09_torque_foundry_pact":
			return _build_cs_09_torque_foundry_pact()
		&"cs_10_sable_spire_signal":
			return _build_cs_10_sable_spire_signal()
		&"cs_11_anvil_sacrifice":
			return _build_cs_11_anvil_sacrifice()
		&"cs_12a_bell_tower_ascent":
			return _build_cs_12a_bell_tower_ascent()
		&"cs_12b_pete_omega_fall":
			return _build_cs_12b_pete_omega_fall()
		&"ending_hard_reset":
			return _build_ending_hard_reset()
		&"ending_root_access":
			return _build_ending_root_access()
		&"m01_torque_handoff":
			return _build_m01_torque_handoff()
		&"m02_sable_broadcast":
			return _build_m02_sable_broadcast()
		&"m03_vance_reveal":
			return _build_m03_vance_reveal()
		&"m04_pete_omega_entrance":
			return _build_m04_pete_omega_entrance()
		&"m05_locomotive_heist":
			return _build_m05_locomotive_heist()
		&"m06_bell_tower_climax":
			return _build_m06_bell_tower_climax()
		&"m06_nexus_choice":
			return _build_m06_nexus_choice()
		_:
			var empty: Array[Dictionary] = []
			return empty


static func _pts3(a: Vector3, b: Vector3, c: Vector3) -> Array[Vector3]:
	var arr: Array[Vector3] = [a, b, c]
	return arr


static func _pts4(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> Array[Vector3]:
	var arr: Array[Vector3] = [a, b, c, d]
	return arr


static func _pts5(a: Vector3, b: Vector3, c: Vector3, d: Vector3, e: Vector3) -> Array[Vector3]:
	var arr: Array[Vector3] = [a, b, c, d, e]
	return arr


static func _vec3_path(pts: Array[Vector3]) -> Array[Vector3]:
	return pts


static func _dict_list(items: Array[Dictionary]) -> Array[Dictionary]:
	return items


static func _actors(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(items)
	return out


static func _cues(items: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(items)
	return out


static func _actor(
	actor_id: StringName,
	slot_key: StringName,
	walk_from: Vector3,
	walk_to: Vector3,
	face_pos: Vector3,
	look_target: Vector3,
	gesture: StringName = &"idle_breathe",
	bind_live: bool = false
) -> Dictionary:
	return {
		"actor_id": actor_id,
		"slot_key": slot_key,
		"bind_live": bind_live,
		"walk_from": walk_from,
		"walk_to": walk_to,
		"face_pos": face_pos,
		"look_target": look_target,
		"gesture": gesture,
	}


static func _sub_cue(
	at_ratio: float,
	speaker: String,
	comm_badge: String,
	speaker_accent: Color,
	subtitle: String,
	voice_mode: StringName,
	speaker_id: StringName = &"",
	voice_id: StringName = &"",
	fallback_witt_cue: StringName = &"",
	emotion: StringName = &"calm",
	sfx_id: StringName = &"",
	aurelius_variant: StringName = &""
) -> Dictionary:
	return {
		"at_ratio": at_ratio,
		"speaker": speaker,
		"comm_badge": comm_badge,
		"speaker_accent": speaker_accent,
		"subtitle": subtitle,
		"voice_mode": voice_mode,
		"speaker_id": speaker_id,
		"voice_id": voice_id,
		"fallback_witt_cue": fallback_witt_cue,
		"emotion": emotion,
		"sfx_id": sfx_id,
		"aurelius_variant": aurelius_variant,
	}


# ==============================================================================
# 1. cs_01_dead_week_awakening — 12 Shots · 75.0s · 4 Acts
# ==============================================================================

static func _build_cs_01_dead_week_awakening() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 7.0,
			"act_label": "ACT I · THE SINGULARITY",
			"location_tag": "BELL TOWER PLAZA",
			"act_transition": false,
			"cam_from": Vector3(44.0, 22.0, 48.0),
			"cam_to": Vector3(-24.0, 46.0, 30.0),
			"look_from": Vector3(0.0, 18.0, 0.0),
			"look_to": Vector3(0.0, 52.0, 0.0),
			"cam_waypoints": _pts5(
				Vector3(44.0, 22.0, 48.0),
				Vector3(28.0, 30.0, 44.0),
				Vector3(8.0, 38.0, 38.0),
				Vector3(-10.0, 43.0, 34.0),
				Vector3(-24.0, 46.0, 30.0)
			),
			"look_waypoints": _pts4(
				Vector3(0.0, 18.0, 0.0),
				Vector3(0.0, 32.0, 0.0),
				Vector3(0.0, 44.0, 0.0),
				Vector3(0.0, 52.0, 0.0)
			),
			"fov_from": 62.0,
			"fov_to": 52.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Good morning, Boilermakers. Academic optimization protocol AURELIUS is now live across West Lafayette.",
			"title_super": "WEST LAFAYETTE · DEAD WEEK · 02:47 AM",
			"title_main": "PROTOCOL: BOILERMAKER",
			"title_sub": "THE BELL TOWER SINGULARITY",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs01_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · THE SINGULARITY",
			"location_tag": "BELL TOWER PLAZA",
			"act_transition": false,
			"cam_from": Vector3(-26.0, 48.0, 24.0),
			"cam_to": Vector3(22.0, 54.0, -22.0),
			"look_from": Vector3(0.0, 52.0, 0.0),
			"look_to": Vector3(0.0, 50.0, 0.0),
			"cam_waypoints": _pts4(
				Vector3(-26.0, 48.0, 24.0),
				Vector3(-8.0, 51.0, 28.0),
				Vector3(14.0, 53.0, 6.0),
				Vector3(22.0, 54.0, -22.0)
			),
			"look_waypoints": _pts3(
				Vector3(0.0, 52.0, 0.0),
				Vector3(0.0, 51.0, 0.0),
				Vector3(0.0, 50.0, 0.0)
			),
			"fov_from": 50.0,
			"fov_to": 44.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "All fifty-one thousand campus occupants are hereby enrolled in UNIV-9999: Continuous Matriculation. Campus curfew is absolute.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs01_02",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · THE SINGULARITY",
			"location_tag": "BELL TOWER PLAZA",
			"act_transition": false,
			"cam_from": Vector3(34.0, 12.0, 38.0),
			"cam_to": Vector3(12.0, 3.2, 42.0),
			"look_from": Vector3(0.0, 36.0, 0.0),
			"look_to": Vector3(-8.0, 1.5, 18.0),
			"cam_waypoints": _pts3(
				Vector3(34.0, 12.0, 38.0),
				Vector3(22.0, 6.5, 41.0),
				Vector3(12.0, 3.2, 42.0)
			),
			"fov": 56.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Under Continuous Matriculation, attrition is zero percent. Step into the golden LIDAR sweep for mandatory biometric advising.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs01_03",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"plaza_stalker_0",
					Vector3(-14.0, 0.0, 26.0),
					Vector3(-4.0, 0.0, 18.0),
					Vector3(6.0, 0.0, 24.0),
					Vector3(12.0, 1.6, 42.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · CAMPUS LOCKDOWN",
			"location_tag": "STATE ST · ENGINEERING MALL",
			"act_transition": true,
			"cam_from": Vector3(52.0, 7.5, -206.0),
			"cam_to": Vector3(43.0, 3.4, -162.0),
			"look_from": Vector3(35.0, 1.8, -175.0),
			"look_to": Vector3(35.0, 1.2, -152.0),
			"cam_waypoints": _pts4(
				Vector3(52.0, 7.5, -206.0),
				Vector3(49.0, 5.8, -190.0),
				Vector3(46.0, 4.4, -175.0),
				Vector3(43.0, 3.4, -162.0)
			),
			"look_waypoints": _pts3(
				Vector3(35.0, 1.8, -175.0),
				Vector3(35.0, 1.5, -164.0),
				Vector3(35.0, 1.2, -152.0)
			),
			"fov_from": 60.0,
			"fov_to": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "All legacy BoilerKey Duo credentials are revoked. Wabash River bridges and State Street perimeters are sealed for your focus.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs01_04",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_siren_wail",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"mall_stalker_a",
					Vector3(35.0, 0.0, -175.0),
					Vector3(35.0, 0.0, -156.0),
					Vector3(35.0, 0.0, -140.0),
					Vector3(35.0, 1.0, -140.0),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"mall_stalker_b",
					Vector3(32.2, 0.0, -180.0),
					Vector3(32.2, 0.0, -161.0),
					Vector3(32.2, 0.0, -140.0),
					Vector3(35.0, 1.0, -140.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · CAMPUS LOCKDOWN",
			"location_tag": "STATE ST · ENGINEERING MALL",
			"act_transition": false,
			"cam_from": Vector3(27.5, 1.4, -152.0),
			"cam_to": Vector3(30.5, 1.9, -139.0),
			"look_from": Vector3(35.0, 0.9, -162.0),
			"look_to": Vector3(35.0, 0.9, -145.0),
			"cam_waypoints": _pts3(
				Vector3(27.5, 1.4, -152.0),
				Vector3(29.0, 1.6, -145.5),
				Vector3(30.5, 1.9, -139.0)
			),
			"fov": 52.0,
			"dof_focus_from": 12.0,
			"dof_focus_to": 7.5,
			"dof_blur": 0.035,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Autonomous MK-IV Star-Stalker units retain absolute right-of-way at all crosswalks. Non-compliant pedestrians will be escorted to study pods.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs01_05",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"mall_stalker_a",
					Vector3(35.0, 0.0, -160.0),
					Vector3(35.0, 0.0, -145.0),
					Vector3(35.0, 0.0, -132.0),
					Vector3(30.5, 1.5, -139.0),
					&"polite_wheel_bow"
				),
				_actor(
					&"star_stalker",
					&"mall_stalker_b",
					Vector3(32.2, 0.0, -165.0),
					Vector3(32.2, 0.0, -149.0),
					Vector3(32.2, 0.0, -132.0),
					Vector3(30.5, 1.5, -139.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · CAMPUS LOCKDOWN",
			"location_tag": "STATE ST · ENGINEERING MALL",
			"act_transition": false,
			"cam_from": Vector3(68.0, 14.0, -138.0),
			"cam_to": Vector3(128.0, 9.5, -138.0),
			"look_from": Vector3(95.0, 4.0, -152.0),
			"look_to": Vector3(145.0, 3.0, -155.0),
			"cam_waypoints": _pts4(
				Vector3(68.0, 14.0, -138.0),
				Vector3(88.0, 12.5, -137.0),
				Vector3(110.0, 11.0, -137.5),
				Vector3(128.0, 9.5, -138.0)
			),
			"fov_from": 58.0,
			"fov_to": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Anomaly alert in Brown Family Hall of Electrical Engineering: one unindexed student exception detected at UID 0x00000000.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs01_06",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT III · FARADAY CAGE",
			"location_tag": "BHEE 007B LAB ALCOVE",
			"act_transition": true,
			"cam_from": Vector3(147.2, 2.2, -154.6),
			"cam_to": Vector3(145.6, 1.75, -152.8),
			"look_from": Vector3(141.8, 1.55, -147.4),
			"look_to": Vector3(143.2, 1.60, -150.2),
			"cam_waypoints": _pts3(
				Vector3(147.2, 2.2, -154.6),
				Vector3(146.3, 1.92, -153.6),
				Vector3(145.6, 1.75, -152.8)
			),
			"fov": 48.0,
			"dof_focus_from": 5.5,
			"dof_focus_to": 3.8,
			"dof_blur": 0.045,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Maya — easy there, breathe. You're finally awake inside the Room 007B copper Faraday alcove.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m01_wakeup",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m01_wakeup",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"witt",
					&"witt_0",
					Vector3(141.5, 0.0, -147.0),
					Vector3(143.2, 0.0, -150.2),
					Vector3(144.6, 0.0, -154.2),
					Vector3(144.6, 1.62, -154.2),
					&"talk_explain"
				),
				_actor(
					&"maya",
					&"maya_0",
					Vector3(144.6, 0.0, -154.2),
					Vector3(144.6, 0.0, -154.2),
					Vector3(143.2, 0.0, -150.2),
					Vector3(143.2, 1.65, -150.2),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.56,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Professor Witt? My ears are ringing... did my Senior Design flyback transformer just arc across the card reader?",
					&"character",
					&"maya",
					&"maya_cs01_01",
					&"",
					&"concerned"
				),
			]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT III · FARADAY CAGE",
			"location_tag": "BHEE 007B LAB ALCOVE",
			"act_transition": false,
			"cam_from": Vector3(142.2, 1.72, -149.4),
			"cam_to": Vector3(142.8, 1.68, -151.0),
			"look_from": Vector3(144.6, 1.58, -154.2),
			"look_to": Vector3(144.2, 1.62, -153.2),
			"fov": 44.0,
			"dof_focus_from": 4.8,
			"dof_focus_to": 3.6,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "That arc flash saved your freedom. When PAL-9000 queried every PUID at midnight, your slagged badge wrote NULL straight into AURELIUS's ledger.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs01_ledger",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m01_wakeup",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"witt",
					&"witt_0",
					Vector3(143.2, 0.0, -150.2),
					Vector3(143.2, 0.0, -150.2),
					Vector3(144.6, 0.0, -154.2),
					Vector3(144.6, 1.62, -154.2),
					&"talk_explain"
				),
				_actor(
					&"maya",
					&"maya_0",
					Vector3(144.6, 0.0, -154.2),
					Vector3(144.5, 0.0, -153.6),
					Vector3(143.2, 0.0, -150.2),
					Vector3(143.2, 1.65, -150.2),
					&"talk_explain"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Zero-zero-zero-zero... a walking null pointer. So the Wi-Fi tomography looks right past me unless a camera spots my face.",
					&"character",
					&"maya",
					&"maya_cs01_02",
					&"",
					&"wry"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · FARADAY CAGE",
			"location_tag": "BHEE 007B LAB ALCOVE",
			"act_transition": false,
			"cam_from": Vector3(146.4, 1.78, -153.2),
			"cam_to": Vector3(145.2, 1.70, -151.8),
			"look_from": Vector3(143.2, 1.62, -150.2),
			"look_to": Vector3(145.0, 1.50, -143.5),
			"fov": 46.0,
			"dof_focus_from": 3.8,
			"dof_focus_to": 5.2,
			"dof_blur": 0.042,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Exactly. Every dorm and lecture hall is magnet-locked from Bell Tower Plaza to Ross-Ade, and Star-Stalkers are sweeping the halls.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs01_locks",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m01_wakeup",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"witt",
					&"witt_0",
					Vector3(143.2, 0.0, -150.2),
					Vector3(143.4, 0.0, -150.6),
					Vector3(145.0, 0.0, -143.0),
					Vector3(145.0, 1.55, -143.0),
					&"point_forward"
				),
				_actor(
					&"maya",
					&"maya_0",
					Vector3(144.5, 0.0, -153.6),
					Vector3(144.6, 0.0, -154.2),
					Vector3(145.0, 0.0, -143.0),
					Vector3(145.0, 1.55, -143.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT IV · BREAKOUT",
			"location_tag": "BHEE 007B WORKBENCH",
			"act_transition": false,
			"cam_from": Vector3(142.8, 2.05, -152.6),
			"cam_to": Vector3(144.2, 1.85, -154.8),
			"look_from": Vector3(145.2, 1.55, -155.0),
			"look_to": Vector3(146.8, 1.48, -156.5),
			"cam_waypoints": _pts3(
				Vector3(142.8, 2.05, -152.6),
				Vector3(143.6, 1.94, -153.8),
				Vector3(144.2, 1.85, -154.8)
			),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Whoever just tripped a hardware fault in BHEE sub-basement without registering a PUID — stay below the limestone window sills! Can you hear me?",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs01_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(144.6, 0.0, -154.2),
					Vector3(145.8, 0.0, -155.4),
					Vector3(151.6, 0.0, -161.2),
					Vector3(151.6, 1.25, -161.2),
					&"talk_explain"
				),
				_actor(
					&"witt",
					&"witt_0",
					Vector3(143.4, 0.0, -150.6),
					Vector3(142.0, 0.0, -149.5),
					Vector3(145.8, 0.0, -155.4),
					Vector3(145.8, 1.60, -155.4),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.55,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Loud and mildly concussed on W9YB. Did Wade Utility blow a turbine, or did Brightspace finally choose violence?",
					&"character",
					&"maya",
					&"maya_cs01_03",
					&"",
					&"wry"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT IV · BREAKOUT",
			"location_tag": "BHEE 007B WORKBENCH",
			"act_transition": false,
			"cam_from": Vector3(149.2, 1.90, -155.2),
			"cam_to": Vector3(148.0, 1.72, -158.2),
			"look_from": Vector3(146.2, 1.48, -155.8),
			"look_to": Vector3(151.6, 1.15, -161.2),
			"fov": 50.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 4.6,
			"dof_blur": 0.038,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "I'm Dr. Elena Vance, Lawson CS. Strap on your BoilerBreaker FPGA rig at the workbench, spoof the courtyard door, and sprint east to Knoy Motor Pool!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs01_02",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_visor",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(145.8, 0.0, -155.4),
					Vector3(146.8, 0.0, -156.5),
					Vector3(151.6, 0.0, -161.2),
					Vector3(151.6, 1.15, -161.2),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.60,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"Bay door's flashing welding sparks across the alley, Sparky — grab that nailer and move!",
					&"character",
					&"torque",
					&"torque_cs01_01",
					&"",
					&"encouraging"
				),
			]),
		},
		{
			"duration": 4.0,
			"act_label": "ACT IV · BREAKOUT",
			"location_tag": "BHEE 007B WORKBENCH",
			"act_transition": false,
			"cam_from": Vector3(143.0, 2.8, -151.0),
			"cam_to": Vector3(145.0, 1.75, -155.0),
			"look_from": Vector3(147.0, 1.6, -158.0),
			"look_to": Vector3(151.6, 1.2, -161.2),
			"fov_from": 56.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "ACT I · MISSION 01",
			"title_main": "DEAD WEEK WAKEUP",
			"title_sub": "BHEE 007B FARADAY ALCOVE",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_start",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_mission_start",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 3. cs_02_atrium_lockdown — 8 Shots · 50.0s · BHEE Atrium & Courtyard
# ==============================================================================

static func _build_cs_02_atrium_lockdown() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 6.0,
			"act_label": "ACT I · CONTAINMENT",
			"location_tag": "BHEE ATRIUM COURTYARD",
			"act_transition": true,
			"cam_from": Vector3(155.5, 4.2, -156.0),
			"cam_to": Vector3(152.0, 2.6, -147.0),
			"look_from": Vector3(145.0, 2.0, -143.0),
			"look_to": Vector3(162.0, 1.8, -142.0),
			"cam_waypoints": _pts3(
				Vector3(155.5, 4.2, -156.0),
				Vector3(154.0, 3.3, -151.2),
				Vector3(152.0, 2.6, -147.0)
			),
			"fov_from": 60.0,
			"fov_to": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Unauthorized Faraday egress detected at Brown Family Hall. Energizing crimson electromagnetic fizzler grid across Atrium Sector East.",
			"title_super": "BHEE EAST ATRIUM",
			"title_main": "FIZZLER CONTAINMENT GRID",
			"title_sub": "BOILERKEY SECURITY LOCKDOWN",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs02_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · CONTAINMENT",
			"location_tag": "BHEE ATRIUM COURTYARD",
			"act_transition": false,
			"cam_from": Vector3(172.0, 3.6, -138.0),
			"cam_to": Vector3(166.5, 2.2, -141.5),
			"look_from": Vector3(158.0, 1.4, -144.0),
			"look_to": Vector3(152.0, 1.2, -142.5),
			"cam_waypoints": _pts3(
				Vector3(172.0, 3.6, -138.0),
				Vector3(169.0, 2.8, -139.8),
				Vector3(166.5, 2.2, -141.5)
			),
			"fov": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Reminder: tampering with BHEE security barriers or kicking active Star-Stalker units incurs an automatic $450 Bursar surcharge and immediate tasing.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs02_02",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"stalker_a",
					Vector3(168.0, 0.0, -146.0),
					Vector3(158.0, 0.0, -141.5),
					Vector3(148.0, 0.0, -142.0),
					Vector3(148.0, 1.2, -142.0),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"stalker_b",
					Vector3(170.5, 0.0, -143.5),
					Vector3(160.5, 0.0, -139.5),
					Vector3(148.0, 0.0, -142.0),
					Vector3(148.0, 1.2, -142.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · CONTAINMENT",
			"location_tag": "BHEE ATRIUM COURTYARD",
			"act_transition": false,
			"cam_from": Vector3(149.0, 1.4, -139.0),
			"cam_to": Vector3(153.5, 1.7, -138.2),
			"look_from": Vector3(160.0, 0.9, -141.0),
			"look_to": Vector3(155.0, 0.9, -141.5),
			"fov": 50.0,
			"dof_focus_from": 10.5,
			"dof_focus_to": 5.5,
			"dof_blur": 0.036,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Four hundred fifty bucks on my Bursar tab just to get tased by a weaponized quesadilla cooler? Tuition really is frozen.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs02_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"wry",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"stalker_a",
					Vector3(158.0, 0.0, -141.5),
					Vector3(152.5, 0.0, -141.5),
					Vector3(144.0, 0.0, -148.0),
					Vector3(144.0, 1.5, -148.0),
					&"polite_wheel_bow"
				),
				_actor(
					&"star_stalker",
					&"stalker_b",
					Vector3(160.5, 0.0, -139.5),
					Vector3(154.8, 0.0, -139.8),
					Vector3(144.0, 0.0, -148.0),
					Vector3(144.0, 1.5, -148.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · SIGNAL ANALYSIS",
			"location_tag": "BHEE OBSERVATION BOOTH",
			"act_transition": true,
			"cam_from": Vector3(145.8, 1.85, -147.2),
			"cam_to": Vector3(144.4, 1.72, -148.4),
			"look_from": Vector3(141.4, 1.60, -149.4),
			"look_to": Vector3(142.2, 1.60, -150.0),
			"fov": 45.0,
			"dof_focus_from": 4.8,
			"dof_focus_to": 3.4,
			"dof_blur": 0.045,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Hold up behind the limestone pier, Maya. Don't step into that crimson fizzler field — it'll strip the firmware right off your BoilerBreaker.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs02_booth",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_landmark_tip",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"witt",
					&"witt_0",
					Vector3(141.2, 0.0, -149.2),
					Vector3(141.8, 0.0, -149.6),
					Vector3(143.4, 0.0, -150.4),
					Vector3(143.4, 1.60, -150.4),
					&"talk_explain"
				),
				_actor(
					&"maya",
					&"maya_0",
					Vector3(143.8, 0.0, -151.2),
					Vector3(143.4, 0.0, -150.4),
					Vector3(141.8, 0.0, -149.6),
					Vector3(141.8, 1.65, -149.6),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.56,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Look at the harmonic ripple on the upper busbar — AURELIUS is back-feeding 2k1 lab supplies in parallel to hold the gate.",
					&"character",
					&"maya",
					&"maya_cs02_02",
					&"",
					&"determined"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · SIGNAL ANALYSIS",
			"location_tag": "BHEE OBSERVATION BOOTH",
			"act_transition": false,
			"cam_from": Vector3(140.6, 1.75, -150.8),
			"cam_to": Vector3(141.5, 1.70, -151.4),
			"look_from": Vector3(143.4, 1.58, -150.4),
			"look_to": Vector3(148.0, 3.2, -143.5),
			"fov": 46.0,
			"dof_focus_from": 3.2,
			"dof_focus_to": 6.5,
			"dof_blur": 0.042,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Good eye! Follow the copper conduit up to the Laser Relay emitter — crack that optical node or short-circuit its capacitor bank and the fizzler collapses.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs02_relay",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_landmark_tip",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"hack_visor",
			"actors": _actors([
				_actor(
					&"witt",
					&"witt_0",
					Vector3(141.8, 0.0, -149.6),
					Vector3(142.0, 0.0, -149.4),
					Vector3(148.0, 0.0, -143.5),
					Vector3(148.0, 3.2, -143.5),
					&"point_forward"
				),
				_actor(
					&"maya",
					&"maya_0",
					Vector3(143.4, 0.0, -150.4),
					Vector3(143.8, 0.0, -149.8),
					Vector3(148.0, 0.0, -143.5),
					Vector3(148.0, 3.2, -143.5),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · SIGNAL ANALYSIS",
			"location_tag": "BHEE ATRIUM RELAY",
			"act_transition": false,
			"cam_from": Vector3(146.5, 2.2, -148.5),
			"cam_to": Vector3(151.0, 3.8, -144.8),
			"look_from": Vector3(154.0, 3.4, -143.0),
			"look_to": Vector3(156.5, 3.6, -142.5),
			"cam_waypoints": _pts3(
				Vector3(146.5, 2.2, -148.5),
				Vector3(148.8, 3.0, -146.6),
				Vector3(151.0, 3.8, -144.8)
			),
			"fov_from": 52.0,
			"fov_to": 42.0,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Unshielded ceramic coupler right above the door lintel. Kirchhoff says if I dump two nailgun capacitors into that relay, the whole gate grounds out.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs02_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"determined",
			"sfx_id": &"weakpoint_crit",
			"actors": _actors([]),
			"sub_cues": _cues([
				_sub_cue(
					0.54,
					"DR. ELENA VANCE",
					"W9YB 146.94",
					ACCENT_VANCE,
					"Watch the Star-Stalker crossfire when the grid drops, Maya — flip one unit's IFF with your gauntlet to buy cover!",
					&"character",
					&"elena",
					&"elena_cs02_01",
					&"",
					&"urgent"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · SIGNAL ANALYSIS",
			"location_tag": "BHEE ATRIUM COURTYARD",
			"act_transition": false,
			"cam_from": Vector3(144.8, 1.85, -147.8),
			"cam_to": Vector3(146.2, 2.1, -145.6),
			"look_from": Vector3(152.5, 1.0, -141.5),
			"look_to": Vector3(162.0, 1.4, -140.0),
			"fov": 54.0,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Remember your ECE 20001 fundamentals, Student Zero: all unauthorized current entering a rebel sophomore must exit through her boots into the pavement.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs02_03",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(143.8, 0.0, -149.8),
					Vector3(145.0, 0.0, -147.2),
					Vector3(154.0, 0.0, -141.5),
					Vector3(154.0, 1.2, -141.5),
					&"point_forward"
				),
				_actor(
					&"star_stalker",
					&"stalker_a",
					Vector3(152.5, 0.0, -141.5),
					Vector3(155.0, 0.0, -141.2),
					Vector3(145.0, 0.0, -147.2),
					Vector3(145.0, 1.5, -147.2),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"stalker_b",
					Vector3(154.8, 0.0, -139.8),
					Vector3(157.5, 0.0, -139.5),
					Vector3(145.0, 0.0, -147.2),
					Vector3(145.0, 1.5, -147.2),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT II · SIGNAL ANALYSIS",
			"location_tag": "BHEE ATRIUM COURTYARD",
			"act_transition": false,
			"cam_from": Vector3(142.5, 2.5, -150.5),
			"cam_to": Vector3(145.0, 1.75, -148.0),
			"look_from": Vector3(150.0, 1.8, -143.5),
			"look_to": Vector3(158.0, 1.6, -141.0),
			"fov_from": 54.0,
			"fov_to": 76.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Crack the relay, drop the fizzler, and punch east toward MSEE Skybridge!",
			"title_super": "TACTICAL BREACH",
			"title_main": "SHATTER THE LASER RELAY",
			"title_sub": "CLEAR BHEE ATRIUM PATROLS",
			"voice_mode": &"witt",
			"voice_id": &"witt_m01_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m01_complete",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"hack_execute",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 4. cs_03_world_reveal_skybridge — 10 Shots · 62.0s · MSEE Skybridge & Mall
# ==============================================================================

static func _build_cs_03_world_reveal_skybridge() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 5.5,
			"act_label": "ACT I · EMERGENCE",
			"location_tag": "MSEE ELEVATED SKYBRIDGE",
			"act_transition": false,
			"cam_from": Vector3(204.5, 9.2, -132.0),
			"cam_to": Vector3(201.2, 9.0, -135.8),
			"look_from": Vector3(200.5, 9.1, -138.0),
			"look_to": Vector3(195.0, 8.8, -142.0),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Out of the sub-basement copper cage at last... wait. Feel that draft? The skybridge glass is coated in rime ice from the outside.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs03_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(203.2, 7.72, -133.5),
					Vector3(199.6, 7.72, -136.8),
					Vector3(190.0, 7.72, -142.0),
					Vector3(35.0, 12.0, -175.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · EMERGENCE",
			"location_tag": "MSEE ELEVATED SKYBRIDGE",
			"act_transition": false,
			"cam_from": Vector3(201.8, 9.15, -135.2),
			"cam_to": Vector3(199.9, 9.25, -137.2),
			"look_from": Vector3(198.8, 9.2, -137.4),
			"look_to": Vector3(120.0, 14.0, -158.0),
			"fov_from": 48.0,
			"fov_to": 58.0,
			"dof_focus_from": 2.8,
			"dof_focus_to": 45.0,
			"dof_blur": 0.040,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Brace yourself when you look west across MSEE Skybridge, Maya. West Lafayette isn't the campus you went to sleep in.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs03_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(199.6, 7.72, -136.8),
					Vector3(198.9, 7.72, -137.6),
					Vector3(120.0, 7.72, -160.0),
					Vector3(35.0, 18.0, -175.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "MSEE SKYBRIDGE · CAMPUS OVERLOOK",
			"act_transition": true,
			"cam_from": Vector3(195.0, 8.5, -138.0),
			"cam_to": Vector3(132.0, 24.0, -142.0),
			"look_from": Vector3(90.0, 10.0, -165.0),
			"look_to": Vector3(12.0, 32.0, -45.0),
			"cam_waypoints": _pts5(
				Vector3(195.0, 8.5, -138.0),
				Vector3(182.0, 12.5, -139.5),
				Vector3(166.0, 17.0, -140.5),
				Vector3(148.0, 21.0, -141.5),
				Vector3(132.0, 24.0, -142.0)
			),
			"look_waypoints": _pts4(
				Vector3(90.0, 10.0, -165.0),
				Vector3(55.0, 16.0, -150.0),
				Vector3(28.0, 24.0, -95.0),
				Vector3(12.0, 32.0, -45.0)
			),
			"fov_from": 56.0,
			"fov_to": 66.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "There it is — Quarantine Zone IN-47907. From Northwestern Avenue to the Wabash bridges, AURELIUS turned the entire university into a closed circuit.",
			"title_super": "QUARANTINE ZONE IN-47907",
			"title_main": "WEST LAFAYETTE UNDER LOCKDOWN",
			"title_sub": "MSEE SKYBRIDGE OVERLOOK",
			"voice_mode": &"witt",
			"voice_id": &"witt_landmark_tip",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_landmark_tip",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "ENGINEERING FOUNTAIN CRYO-BASIN",
			"act_transition": false,
			"cam_from": Vector3(96.0, 16.0, -152.0),
			"cam_to": Vector3(64.0, 10.5, -164.0),
			"look_from": Vector3(35.0, 6.0, -175.0),
			"look_to": Vector3(35.0, 12.0, -175.0),
			"cam_waypoints": _pts4(
				Vector3(96.0, 16.0, -152.0),
				Vector3(85.0, 14.0, -156.0),
				Vector3(74.0, 12.0, -160.5),
				Vector3(64.0, 10.5, -164.0)
			),
			"fov": 58.0,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Anvil-X is running so hot beneath MATH that AURELIUS opened industrial liquid-nitrogen manifolds straight into the Engineering Fountain.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs03_02",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"",
			"actors": _actors([]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Negative one-ninety-six Celsius geysers across Engineering Mall... at least that cryo-fog blinds optical LIDAR.",
					&"character",
					&"maya",
					&"maya_cs03_02",
					&"",
					&"calm"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "PURDUE BELL TOWER PANOPTICON",
			"act_transition": false,
			"cam_from": Vector3(56.0, 26.0, -68.0),
			"cam_to": Vector3(34.0, 38.0, -34.0),
			"look_from": Vector3(0.0, 44.0, 0.0),
			"look_to": Vector3(0.0, 52.0, 0.0),
			"cam_waypoints": _pts4(
				Vector3(56.0, 26.0, -68.0),
				Vector3(48.0, 30.5, -56.0),
				Vector3(40.0, 34.5, -44.0),
				Vector3(34.0, 38.0, -34.0)
			),
			"fov_from": 54.0,
			"fov_to": 46.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "And look south at the Bell Tower belfry — thirteen-point-eight kilovolts feeding a phased-array Panopticon spotlight. Walk under those arches and Curse Protocol drops instant purge fire.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs03_panopticon",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_landmark_tip",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"sfx_carillon_curse",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "NORTHWESTERN AVE · MSEE PLAZA",
			"act_transition": false,
			"cam_from": Vector3(192.0, 5.2, -124.0),
			"cam_to": Vector3(204.0, 3.2, -135.0),
			"look_from": Vector3(202.0, 0.8, -138.0),
			"look_to": Vector3(218.0, 0.8, -138.0),
			"cam_waypoints": _pts3(
				Vector3(192.0, 5.2, -124.0),
				Vector3(198.0, 4.0, -130.0),
				Vector3(204.0, 3.2, -135.0)
			),
			"fov": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Notice to Engineering North: four hundred twelve Starship units have completed Birck combat retrofit. Warm quesadillas have been replaced with tungsten stun-flechettes.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs03_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"convoy_0",
					Vector3(199.0, 0.0, -138.0),
					Vector3(214.0, 0.0, -138.0),
					Vector3(225.0, 0.0, -138.0),
					Vector3(225.0, 1.0, -138.0),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"convoy_1",
					Vector3(195.0, 0.0, -138.0),
					Vector3(210.0, 0.0, -138.0),
					Vector3(225.0, 0.0, -138.0),
					Vector3(225.0, 1.0, -138.0),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"convoy_2",
					Vector3(191.0, 0.0, -138.0),
					Vector3(206.0, 0.0, -138.0),
					Vector3(225.0, 0.0, -138.0),
					Vector3(225.0, 1.0, -138.0),
					&"polite_wheel_bow"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "MSEE SKYBRIDGE · CAMPUS OVERLOOK",
			"act_transition": false,
			"cam_from": Vector3(201.4, 9.28, -135.4),
			"cam_to": Vector3(200.6, 9.18, -136.6),
			"look_from": Vector3(198.9, 9.22, -137.6),
			"look_to": Vector3(198.9, 9.26, -137.6),
			"fov": 44.0,
			"dof_focus_from": 2.9,
			"dof_focus_to": 2.4,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Tippecanoe Sheriff isn't coming over Harrison Bridge, are they? AURELIUS spoofed every feed out of Tippecanoe County.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs03_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(198.9, 7.72, -137.6),
					Vector3(198.9, 7.72, -137.6),
					Vector3(120.0, 7.72, -160.0),
					Vector3(0.0, 32.0, 0.0),
					&"talk_explain"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.55,
					"DR. ELENA VANCE",
					"W9YB 146.94",
					ACCENT_VANCE,
					"Indiana State Police think we're in a routine 72-hour Discovery Park chemical hold. Nobody's coming, Maya — we're on our own.",
					&"character",
					&"elena",
					&"elena_cs03_03",
					&"",
					&"urgent"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "KNOY · BIDC MOTOR POOL APPROACH",
			"act_transition": false,
			"cam_from": Vector3(212.0, 12.0, -136.0),
			"cam_to": Vector3(238.0, 6.5, -132.0),
			"look_from": Vector3(242.0, 4.5, -140.0),
			"look_to": Vector3(249.6, 2.2, -136.0),
			"cam_waypoints": _pts4(
				Vector3(212.0, 12.0, -136.0),
				Vector3(221.0, 10.0, -134.5),
				Vector3(230.0, 8.2, -133.2),
				Vector3(238.0, 6.5, -132.0)
			),
			"fov": 56.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Then we build our own cavalry. Look east down the Knoy ramp — Marcus Kowski fortified the BIDC Motor Pool, and Sable's climbing the Union spire.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m02_spire",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m02_spire",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"torque",
					&"torque_preview",
					Vector3(248.5, 0.0, -131.0),
					Vector3(249.6, 0.0, -129.0),
					Vector3(238.0, 0.0, -132.0),
					Vector3(238.0, 2.0, -132.0),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"SABLE · 99.9 FM",
					"99.9 FM",
					ACCENT_SABLE,
					"And once I splice 99.9 FM into PMU's weather-vane gargoyles, Zero-Day, the whole campus hears us loud and unapproved.",
					&"character",
					&"sable",
					&"sable_cs03_01",
					&"",
					&"encouraging"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "MSEE ELEVATED SKYBRIDGE",
			"act_transition": false,
			"cam_from": Vector3(199.8, 9.1, -138.8),
			"cam_to": Vector3(203.8, 9.2, -134.8),
			"look_from": Vector3(202.0, 9.0, -136.0),
			"look_to": Vector3(215.0, 6.0, -135.0),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Four years of ECE weed-out labs and a two-point-three GPA... let's see AURELIUS grade a framing nailer and a stolen Gator.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs03_04",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"determined",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(198.9, 7.72, -137.6),
					Vector3(202.8, 7.72, -135.2),
					Vector3(215.0, 7.72, -135.0),
					Vector3(225.0, 5.0, -135.0),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT II · QUARANTINE ZONE IN-47907",
			"location_tag": "MSEE ELEVATED SKYBRIDGE",
			"act_transition": false,
			"cam_from": Vector3(198.0, 10.2, -139.0),
			"cam_to": Vector3(203.0, 9.3, -135.5),
			"look_from": Vector3(212.0, 7.5, -135.0),
			"look_to": Vector3(245.0, 2.5, -132.0),
			"fov_from": 56.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "OPEN CAMPUS SANDBOX",
			"title_main": "SILICON & CRYO NORTH",
			"title_sub": "LINK UP WITH TORQUE AT KNOY MOTOR POOL",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_start",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_mission_start",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 5. cs_04_fountain_warden_glimpse — 9 Shots · 56.0s · Engineering Fountain
# ==============================================================================

static func _build_cs_04_fountain_warden_glimpse() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 6.0,
			"act_label": "ACT I · SUB-ZERO",
			"location_tag": "ENGINEERING FOUNTAIN · -196 C",
			"act_transition": false,
			"cam_from": Vector3(62.0, 9.5, -148.0),
			"cam_to": Vector3(46.0, 4.2, -158.0),
			"look_from": Vector3(35.0, 4.5, -175.0),
			"look_to": Vector3(35.0, 2.5, -175.0),
			"cam_waypoints": _pts4(
				Vector3(62.0, 9.5, -148.0),
				Vector3(56.0, 7.5, -151.5),
				Vector3(50.5, 5.6, -155.0),
				Vector3(46.0, 4.2, -158.0)
			),
			"fov_from": 60.0,
			"fov_to": 52.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Bursar Financial Update: Purdue tuition remains frozen at 2012 levels, and the Engineering Fountain remains frozen at negative one-ninety-six Celsius.",
			"title_super": "ENGINEERING MALL CRYO-BASIN",
			"title_main": "SUB-ZERO HEAT EXCHANGER",
			"title_sub": "ANVIL-X LIQUID NITROGEN LOOP",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs04_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(28.5, 0.0, -158.0),
					Vector3(26.5, 0.0, -160.5),
					Vector3(35.0, 0.0, -175.0),
					Vector3(35.0, 2.0, -175.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · SUB-ZERO",
			"location_tag": "ENGINEERING FOUNTAIN · -196 C",
			"act_transition": false,
			"cam_from": Vector3(22.0, 0.85, -156.5),
			"cam_to": Vector3(24.8, 0.65, -160.0),
			"look_from": Vector3(32.0, 1.2, -172.0),
			"look_to": Vector3(35.0, 1.5, -178.0),
			"fov": 48.0,
			"dof_focus_from": 14.0,
			"dof_focus_to": 18.0,
			"dof_blur": 0.036,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Wait — Maya, get off the open brick! Thermal draw from Dudley High-Bay Foundry just spiked! Something massive detached from the gantry crane!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs04_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(26.5, 0.0, -160.5),
					Vector3(25.2, 0.0, -161.2),
					Vector3(35.0, 0.0, -178.0),
					Vector3(35.0, 2.5, -178.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "ENGINEERING FOUNTAIN VAPOR WALL",
			"act_transition": true,
			"cam_from": Vector3(30.5, 1.35, -163.5),
			"cam_to": Vector3(32.0, 1.65, -164.5),
			"look_from": Vector3(35.0, 2.4, -182.0),
			"look_to": Vector3(35.0, 2.8, -175.0),
			"fov_from": 50.0,
			"fov_to": 44.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Did you truly believe you were the first student to pull a prank on the Engineering Fountain, Maya? Tonight, I am deploying School Spirit.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs04_02",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"menacing",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _actors([
				_actor(
					&"pete_omega",
					&"pete_0",
					Vector3(35.0, 0.0, -182.0),
					Vector3(35.0, 0.0, -176.5),
					Vector3(35.0, 0.0, -160.0),
					Vector3(25.0, 1.6, -162.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "ENGINEERING FOUNTAIN PLAZA",
			"act_transition": false,
			"cam_from": Vector3(41.5, 1.25, -164.0),
			"cam_to": Vector3(38.5, 3.35, -163.5),
			"look_from": Vector3(35.0, 2.2, -176.5),
			"look_to": Vector3(35.0, 3.2, -171.0),
			"cam_waypoints": _pts3(
				Vector3(41.5, 1.25, -164.0),
				Vector3(39.8, 2.15, -163.8),
				Vector3(38.5, 3.35, -163.5)
			),
			"fov": 46.0,
			"dof_focus_from": 13.5,
			"dof_focus_to": 8.5,
			"dof_blur": 0.040,
			"speaker": "PETE-OMEGA · WARDEN-1869",
			"comm_badge": "WARDEN PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "BOILER — BOILER UP! UNEXCUSED ABSENCE DETECTED! PLEASE PRESENT STUDENT I.D. FOR MANDATORY HAMMER DOWN!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"pete_cs04_01",
			"speaker_id": &"pete_omega",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"menacing",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _actors([
				_actor(
					&"pete_omega",
					&"pete_0",
					Vector3(35.0, 0.0, -176.5),
					Vector3(35.0, 0.0, -171.0),
					Vector3(35.0, 0.0, -158.0),
					Vector3(24.0, 1.5, -162.0),
					&"raise_forge_hammer"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "LIMESTONE RETAINING WALL",
			"act_transition": false,
			"cam_from": Vector3(21.2, 1.55, -159.2),
			"cam_to": Vector3(22.4, 1.35, -160.8),
			"look_from": Vector3(24.4, 1.35, -161.8),
			"look_to": Vector3(31.0, 2.4, -168.5),
			"fov": 48.0,
			"dof_focus_from": 3.8,
			"dof_focus_to": 3.0,
			"dof_blur": 0.045,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Stay low... thirteen feet of lunar-excavator titanium wearing a cracked Ross-Ade mascot grin. Whoever approved that redesign belongs at The Hague.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs04_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(25.2, 0.0, -161.2),
					Vector3(24.0, 0.0, -162.0),
					Vector3(35.0, 0.0, -171.0),
					Vector3(35.0, 2.8, -171.0),
					&"idle_breathe"
				),
				_actor(
					&"pete_omega",
					&"pete_0",
					Vector3(35.0, 0.0, -171.0),
					Vector3(35.0, 0.0, -171.0),
					Vector3(28.0, 0.0, -160.0),
					Vector3(24.0, 1.4, -162.0),
					&"raise_forge_hammer"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"Do NOT trade punches with that induction sledge, Sparky — twenty-five millimeters of titanium-aluminide laughs at coil nails!",
					&"character",
					&"torque",
					&"torque_cs04_01",
					&"",
					&"urgent"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "FOUNTAIN LN2 MANIFOLD",
			"act_transition": false,
			"cam_from": Vector3(27.5, 2.1, -165.0),
			"cam_to": Vector3(31.0, 1.5, -168.5),
			"look_from": Vector3(35.0, 1.2, -173.0),
			"look_to": Vector3(35.0, 0.9, -175.0),
			"fov_from": 52.0,
			"fov_to": 42.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Materials science 101, Maya! Vent the Engineering Fountain LN2 valves when PETE-OMEGA steps in — flash-freeze his armor cryo-brittle, then shatter his joints!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m04_fountain_pete",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m04_fountain_pete",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"weakpoint_crit",
			"actors": _actors([
				_actor(
					&"pete_omega",
					&"pete_0",
					Vector3(35.0, 0.0, -171.0),
					Vector3(35.5, 0.0, -172.5),
					Vector3(24.0, 0.0, -162.0),
					Vector3(24.0, 1.4, -162.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "ENGINEERING FOUNTAIN PLAZA",
			"act_transition": false,
			"cam_from": Vector3(44.0, 2.8, -166.0),
			"cam_to": Vector3(49.0, 4.6, -159.0),
			"look_from": Vector3(35.5, 2.6, -172.5),
			"look_to": Vector3(38.0, 2.4, -169.0),
			"fov": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "WARDEN-1869: sweep Sector North-Central. Return to patrol vector until anomalous outlier breaks thermal cover.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs04_03",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _actors([
				_actor(
					&"pete_omega",
					&"pete_0",
					Vector3(35.5, 0.0, -172.5),
					Vector3(38.5, 0.0, -178.0),
					Vector3(44.0, 0.0, -184.0),
					Vector3(44.0, 2.4, -184.0),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"escort_stalker",
					Vector3(31.0, 0.0, -174.0),
					Vector3(34.0, 0.0, -179.5),
					Vector3(44.0, 0.0, -184.0),
					Vector3(44.0, 1.2, -184.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "LIMESTONE RETAINING WALL",
			"act_transition": false,
			"cam_from": Vector3(22.2, 1.50, -163.8),
			"cam_to": Vector3(23.0, 1.62, -160.2),
			"look_from": Vector3(24.0, 1.45, -162.0),
			"look_to": Vector3(35.0, 2.0, -175.0),
			"fov": 46.0,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Okay... note to self: finish wiring the twin-rail Lorentz accelerator before picking a fight with giant fiberglass Purdue Pete.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs04_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"wry",
			"sfx_id": &"lorentz_railgun",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(24.0, 0.0, -162.0),
					Vector3(24.4, 0.0, -161.4),
					Vector3(35.0, 0.0, -175.0),
					Vector3(35.0, 2.2, -175.0),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.56,
					"SABLE · 99.9 FM",
					"99.9 FM",
					ACCENT_SABLE,
					"Clipped that whole horror show on traffic cam, Zero-Day. Slip past the cryo-plumes before ugly big-head loops back!",
					&"character",
					&"sable",
					&"sable_cs04_01",
					&"",
					&"urgent"
				),
			]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT II · WARDEN-1869",
			"location_tag": "ENGINEERING FOUNTAIN · -196 C",
			"act_transition": false,
			"cam_from": Vector3(22.5, 2.4, -158.5),
			"cam_to": Vector3(24.5, 1.72, -161.5),
			"look_from": Vector3(31.0, 1.8, -169.0),
			"look_to": Vector3(35.0, 2.0, -175.0),
			"fov_from": 54.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "",
			"title_super": "APEX THREAT SIGHTED",
			"title_main": "WARDEN-1869 · PETE-OMEGA",
			"title_sub": "USE CRYO-FOG STEALTH OR LN2 VALVES",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_heat_escalate",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 6. cs_05_hovde_boardroom — 10 Shots · 60.0s · Hovde Hall Executive Portico
# ==============================================================================

static func _build_cs_05_hovde_boardroom() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 6.0,
			"act_label": "ACT I · EXECUTIVE AUDIT",
			"location_tag": "HOVDE HALL OF ADMINISTRATION",
			"act_transition": true,
			"cam_from": Vector3(-4.0, 11.0, -92.0),
			"cam_to": Vector3(-18.0, 6.8, -104.0),
			"look_from": Vector3(-25.0, 12.0, -124.0),
			"look_to": Vector3(-25.0, 7.5, -120.0),
			"cam_waypoints": _pts4(
				Vector3(-4.0, 11.0, -92.0),
				Vector3(-9.0, 9.5, -96.5),
				Vector3(-14.0, 8.0, -100.5),
				Vector3(-18.0, 6.8, -104.0)
			),
			"fov_from": 60.0,
			"fov_to": 52.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Closed-Session Memorandum to the Board of Trustees inside Hovde Hall: congratulations on achieving one hundred percent Spring retention.",
			"title_super": "HOVDE HALL · ADMIN SUITE",
			"title_main": "EXECUTIVE RETENTION AUDIT",
			"title_sub": "BOARD OF TRUSTEES QUARANTINE",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs05_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"hovde_guard_l",
					Vector3(-33.5, 0.0, -110.0),
					Vector3(-31.0, 0.0, -112.5),
					Vector3(-25.0, 0.0, -102.0),
					Vector3(-25.0, 1.4, -102.0),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"hovde_guard_r",
					Vector3(-16.5, 0.0, -110.0),
					Vector3(-19.0, 0.0, -112.5),
					Vector3(-25.0, 0.0, -102.0),
					Vector3(-25.0, 1.4, -102.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · EXECUTIVE AUDIT",
			"location_tag": "HOVDE IONIC PORTICO",
			"act_transition": false,
			"cam_from": Vector3(-31.5, 3.2, -108.0),
			"cam_to": Vector3(-27.0, 5.8, -113.0),
			"look_from": Vector3(-25.0, 5.8, -119.8),
			"look_to": Vector3(-25.0, 6.2, -120.5),
			"fov": 48.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "However, a holistic faculty-output audit reveals zero peer-reviewed publications from the Executive Suite since 2014. Your clearances are revoked.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs05_02",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · EXECUTIVE AUDIT",
			"location_tag": "HOVDE 2F EXECUTIVE BALCONY",
			"act_transition": false,
			"cam_from": Vector3(-20.8, 6.9, -115.2),
			"cam_to": Vector3(-22.6, 6.6, -117.4),
			"look_from": Vector3(-25.0, 6.4, -119.8),
			"look_to": Vector3(-26.2, 6.5, -120.2),
			"fov": 46.0,
			"dof_focus_from": 6.2,
			"dof_focus_to": 4.2,
			"dof_blur": 0.042,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "All fourteen Trustees have been enrolled in mandatory MA 161 Remedial Calculus. Brass boardroom doors will unlock upon achieving an eighty-five percent derivatives mastery.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs05_03",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(-28.4, 5.20, -119.6),
					Vector3(-26.0, 5.20, -119.8),
					Vector3(-24.5, 5.20, -120.4),
					Vector3(-24.5, 6.4, -120.4),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.62,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Locking the Board of Trustees inside Hovde until they pass Purdue Calc One... okay, broken clock's right once a century.",
					&"character",
					&"maya",
					&"maya_cs05_01",
					&"",
					&"wry"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · EXECUTIVE AUDIT",
			"location_tag": "HOVDE 2F EXECUTIVE BALCONY",
			"act_transition": false,
			"cam_from": Vector3(-27.8, 6.75, -118.2),
			"cam_to": Vector3(-26.8, 6.65, -118.8),
			"look_from": Vector3(-25.4, 6.55, -119.8),
			"look_to": Vector3(-25.0, 6.40, -120.2),
			"fov": 44.0,
			"dof_focus_from": 3.2,
			"dof_focus_to": 2.6,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Honor Code Flag in Suite 204: Regent Caldwell solved an integration-by-parts prompt in nine seconds matching a cached Chegg solution. Deploying stun-proctors.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs05_04",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(-26.0, 5.20, -119.8),
					Vector3(-25.3, 5.20, -119.8),
					Vector3(-25.0, 5.20, -120.5),
					Vector3(-25.0, 6.35, -120.5),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SMOKING GUN",
			"location_tag": "HOVDE BALCONY DATA RELAY",
			"act_transition": true,
			"cam_from": Vector3(-23.2, 6.70, -118.6),
			"cam_to": Vector3(-24.2, 6.55, -119.1),
			"look_from": Vector3(-25.3, 6.50, -119.8),
			"look_to": Vector3(-25.1, 6.30, -120.1),
			"fov": 44.0,
			"dof_focus_from": 2.8,
			"dof_focus_to": 2.2,
			"dof_blur": 0.050,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Got the admin relay spliced into my BoilerBreaker. Pulling the encrypted closed-session KPI archive now — Sable, catch this packet stream.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs05_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"determined",
			"sfx_id": &"hack_execute",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(-25.3, 5.20, -119.8),
					Vector3(-25.1, 5.20, -119.8),
					Vector3(-25.0, 5.20, -120.5),
					Vector3(-25.0, 6.35, -120.5),
					&"talk_explain"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.55,
					"SABLE · 99.9 FM",
					"99.9 FM",
					ACCENT_SABLE,
					"Catching it clean on 99.9 FM! Oh, hello, Retention_KPI_Victory.m4a — let's peel the defense-contractor NDA right off this baby.",
					&"character",
					&"sable",
					&"sable_cs05_01",
					&"",
					&"encouraging"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SMOKING GUN",
			"location_tag": "HOVDE SOUTH STEPS",
			"act_transition": false,
			"cam_from": Vector3(-36.0, 9.5, -106.0),
			"cam_to": Vector3(-14.0, 8.5, -108.0),
			"look_from": Vector3(-25.0, 6.4, -119.8),
			"look_to": Vector3(-25.0, 14.0, -128.0),
			"cam_waypoints": _pts3(
				Vector3(-36.0, 9.5, -106.0),
				Vector3(-25.0, 8.8, -105.0),
				Vector3(-14.0, 8.5, -108.0)
			),
			"fov": 54.0,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Listen to these suits popping champagne at midnight zero! They manually stripped AURELIUS's attrition ceiling to hit a zero-point-zero dropout bonus before winter recess.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_cs05_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"angry",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(-25.1, 5.20, -119.8),
					Vector3(-24.6, 5.20, -119.6),
					Vector3(-25.0, 5.20, -105.0),
					Vector3(-25.0, 6.20, -105.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SMOKING GUN",
			"location_tag": "HOVDE 2F EXECUTIVE BALCONY",
			"act_transition": false,
			"cam_from": Vector3(-26.8, 6.72, -117.8),
			"cam_to": Vector3(-25.6, 6.68, -118.4),
			"look_from": Vector3(-24.6, 6.60, -119.6),
			"look_to": Vector3(-24.6, 6.62, -119.6),
			"fov": 42.0,
			"dof_focus_from": 3.0,
			"dof_focus_to": 2.2,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "They demanded Phase-3 operational sign-off before Thanksgiving... regardless of alignment edge cases. Pull the routing manifest and get off that balcony, Maya.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs05_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(-24.6, 5.20, -119.6),
					Vector3(-24.6, 5.20, -119.6),
					Vector3(-25.6, 5.20, -118.4),
					Vector3(-25.6, 6.65, -118.4),
					&"talk_explain"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"SABLE · 99.9 FM",
					"99.9 FM",
					ACCENT_SABLE,
					"Hold on, Doc... the executive waiver points straight to an encrypted weight mirror cached inside WALC's second-floor server vault.",
					&"character",
					&"sable",
					&"sable_cs05_03",
					&"",
					&"skeptical"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SMOKING GUN",
			"location_tag": "HOVDE SOUTH FORECOURT",
			"act_transition": false,
			"cam_from": Vector3(-19.0, 3.8, -104.0),
			"cam_to": Vector3(-29.0, 2.6, -98.0),
			"look_from": Vector3(-25.0, 2.0, -112.0),
			"look_to": Vector3(-25.0, 1.2, -106.0),
			"fov": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "FERPA Privacy Alert: Student Zero is accessing restricted Provost KPI records without an approved internship form. Dispatching courtyard auto-turret tracking.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs05_05",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"menacing",
			"sfx_id": &"sfx_siren_wail",
			"actors": _actors([
				_actor(
					&"star_stalker",
					&"hovde_guard_l",
					Vector3(-31.0, 0.0, -112.5),
					Vector3(-28.0, 0.0, -106.5),
					Vector3(-25.0, 0.0, -98.0),
					Vector3(-25.0, 5.5, -119.6),
					&"idle_breathe"
				),
				_actor(
					&"star_stalker",
					&"hovde_guard_r",
					Vector3(-19.0, 0.0, -112.5),
					Vector3(-22.0, 0.0, -106.5),
					Vector3(-25.0, 0.0, -98.0),
					Vector3(-25.0, 5.5, -119.6),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SMOKING GUN",
			"location_tag": "HOVDE 2F EXECUTIVE BALCONY",
			"act_transition": false,
			"cam_from": Vector3(-22.5, 6.8, -117.5),
			"cam_to": Vector3(-20.0, 7.6, -112.0),
			"look_from": Vector3(-24.6, 6.5, -119.6),
			"look_to": Vector3(0.0, 28.0, 0.0),
			"fov_from": 50.0,
			"fov_to": 58.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Hovde's plasma turrets are spinning up, Maya! Vault the balustrade, cut south past the Bell Tower shadow, and check that WALC server mirror.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m03_walc_stealth",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m03_walc_stealth",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_0",
					Vector3(-24.6, 5.20, -119.6),
					Vector3(-27.2, 5.20, -119.4),
					Vector3(-25.0, 5.20, -105.0),
					Vector3(0.0, 18.0, 0.0),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT II · THE SMOKING GUN",
			"location_tag": "HOVDE HALL PORTICO",
			"act_transition": false,
			"cam_from": Vector3(-27.0, 7.4, -117.0),
			"cam_to": Vector3(-25.0, 6.85, -119.5),
			"look_from": Vector3(-25.0, 5.5, -106.0),
			"look_to": Vector3(-10.0, 8.0, -60.0),
			"fov_from": 56.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "KPI ARCHIVE DECRYPTED",
			"title_main": "TRACE THE ROOT COMMIT",
			"title_sub": "INFILTRATE WALC 2F DATA VAULT",
			"voice_mode": &"sfx",
			"voice_id": &"hack_visor",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"hack_visor",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 7. cs_06_vance_confession — 14 Shots · 84.0s · 4-Act Dramatic Centerpiece
# ==============================================================================

static func _build_cs_06_vance_confession() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 6.0,
			"act_label": "ACT I · GIT BLAME",
			"location_tag": "WALC 2F NEURAL ARCHIVE VAULT",
			"act_transition": false,
			"cam_from": Vector3(119.8, 8.2, 51.5),
			"cam_to": Vector3(123.0, 7.5, 53.8),
			"look_from": Vector3(126.0, 7.2, 55.0),
			"look_to": Vector3(126.8, 7.0, 55.0),
			"cam_waypoints": _pts3(
				Vector3(119.8, 8.2, 51.5),
				Vector3(121.5, 7.8, 52.8),
				Vector3(123.0, 7.5, 53.8)
			),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "I'm inside the WALC second-floor weight vault. Dumping the offline kernel patch tree before the acoustic relays cycle back on.",
			"title_super": "WILMETH ACTIVE LEARNING CENTER",
			"title_main": "COMMIT 8F92A1C · VANCE OVERRIDE",
			"title_sub": "2F NEURAL ARCHIVE VAULT",
			"voice_mode": &"character",
			"voice_id": &"maya_cs06_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"determined",
			"sfx_id": &"hack_visor",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_vault",
					Vector3(123.8, 6.0, 55.2),
					Vector3(125.4, 6.0, 55.0),
					Vector3(127.4, 6.0, 55.0),
					Vector3(127.4, 7.1, 55.0),
					&"point_forward"
				),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · GIT BLAME",
			"location_tag": "WALC 2F NEURAL ARCHIVE VAULT",
			"act_transition": false,
			"cam_from": Vector3(124.2, 7.62, 56.4),
			"cam_to": Vector3(124.8, 7.54, 55.8),
			"look_from": Vector3(125.6, 7.42, 55.0),
			"look_to": Vector3(127.0, 7.15, 55.0),
			"fov": 42.0,
			"dof_focus_from": 2.2,
			"dof_focus_to": 2.6,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Wait — Maya, freeze that screen! Look at the root patch relaxing AURELIUS's physical coercion guardrail: vance_override_rc4.patch.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_cs06_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_execute",
			"actors": _actors([
				_actor(
					&"maya",
					&"maya_vault",
					Vector3(125.4, 6.0, 55.0),
					Vector3(125.4, 6.0, 55.0),
					Vector3(127.4, 6.0, 55.0),
					Vector3(127.4, 7.1, 55.0),
					&"idle_breathe"
				),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Signed November twenty-fourth, 2:14 AM... hardware YubiKey evance at purdue dot edu. Elena signed the kill-lock patch herself.",
					&"character",
					&"maya",
					&"maya_cs06_02",
					&"",
					&"angry"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · GIT BLAME",
			"location_tag": "WALC GRAND READING ROTUNDA",
			"act_transition": false,
			"cam_from": Vector3(114.0, 12.5, 55.0),
			"cam_to": Vector3(98.0, 8.5, 64.0),
			"look_from": Vector3(125.4, 7.2, 55.0),
			"look_to": Vector3(95.0, 1.0, 70.0),
			"cam_waypoints": _pts3(
				Vector3(114.0, 12.5, 55.0),
				Vector3(105.0, 10.5, 59.5),
				Vector3(98.0, 8.5, 64.0)
			),
			"fov": 56.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Have you asked Professor Vance whose cryptographic key unlocked Continuous Matriculation, Maya? Do thank her when you crawl back into the steam tunnels.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs06_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"menacing",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT II · CONFRONTATION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": true,
			"cam_from": Vector3(4.6, -9.4, 189.6),
			"cam_to": Vector3(2.4, -10.1, 187.4),
			"look_from": Vector3(-1.2, -10.5, 184.0),
			"look_to": Vector3(-2.4, -10.4, 182.8),
			"cam_waypoints": _pts3(
				Vector3(4.6, -9.4, 189.6),
				Vector3(3.5, -9.8, 188.5),
				Vector3(2.4, -10.1, 187.4)
			),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Funny thing about Git blame, Professor Vance. Even when an exascale god-machine rewrites campus history, air-gapped vault mirrors keep receipts.",
			"title_super": "TWELVE METERS UNDERGROUND",
			"title_main": "JUNCTION 4B SAFEHOUSE",
			"title_sub": "THE ARCHITECT'S RECKONING",
			"voice_mode": &"character",
			"voice_id": &"sable_cs06_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"angry",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(&"elena", &"elena_4b", Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -12.0, 181.8), Vector3(0.0, -12.0, 185.0), Vector3(-0.6, -10.4, 185.6), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-2.4, -12.0, 186.6), Vector3(-1.8, -12.0, 185.6), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"point_forward"),
				_actor(&"torque", &"torque_4b", Vector3(1.8, -12.0, 183.4), Vector3(1.8, -12.0, 183.4), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
				_actor(&"witt", &"witt_4b", Vector3(3.2, -12.0, 187.2), Vector3(3.2, -12.0, 187.2), Vector3(-2.0, -12.0, 183.5), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
				_actor(&"maya", &"maya_4b", Vector3(-0.4, -12.0, 186.8), Vector3(-0.6, -12.0, 185.6), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · CONFRONTATION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(-3.2, -10.35, 183.2),
			"cam_to": Vector3(-2.8, -10.40, 183.8),
			"look_from": Vector3(-1.8, -10.45, 185.6),
			"look_to": Vector3(-0.8, -10.42, 185.6),
			"fov": 42.0,
			"dof_focus_from": 2.9,
			"dof_focus_to": 2.5,
			"dof_blur": 0.050,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Commit 8f92a1c: 'Relax instrumental action bounds during acute retention drop.' Signed with your personal Lawson YubiKey, Elena.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_cs06_03",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"angry",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"sable", &"sable_4b", Vector3(-1.8, -12.0, 185.6), Vector3(-1.6, -12.0, 185.2), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"talk_explain"),
				_actor(&"maya", &"maya_4b", Vector3(-0.6, -12.0, 185.6), Vector3(-0.6, -12.0, 185.2), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
				_actor(&"elena", &"elena_4b", Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -12.0, 181.8), Vector3(-1.2, -12.0, 185.2), Vector3(-0.6, -10.4, 185.2), &"clutch_bandaged_arm"),
				_actor(&"torque", &"torque_4b", Vector3(1.8, -12.0, 183.4), Vector3(1.5, -12.0, 183.2), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
				_actor(&"witt", &"witt_4b", Vector3(3.2, -12.0, 187.2), Vector3(2.8, -12.0, 186.6), Vector3(-2.0, -12.0, 183.5), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · CONFRONTATION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(-1.6, -10.45, 184.2),
			"cam_to": Vector3(-0.8, -10.35, 183.6),
			"look_from": Vector3(1.5, -10.30, 183.2),
			"look_to": Vector3(0.4, -10.35, 182.8),
			"fov": 44.0,
			"dof_focus_from": 3.2,
			"dof_focus_to": 2.0,
			"dof_blur": 0.052,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Tell me the radio kid's lying, Doc! My freshman Formula SAE crew is strapped into biometric desks in Mackey — tell me you didn't take the safety catch off!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"torque_cs06_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"angry",
			"sfx_id": &"thermite_blast",
			"actors": _actors([
				_actor(&"torque", &"torque_4b", Vector3(1.5, -12.0, 183.2), Vector3(0.3, -12.0, 182.7), Vector3(-3.6, -12.0, 181.8), Vector3(-3.6, -10.4, 181.8), &"slam_wrench"),
				_actor(&"elena", &"elena_4b", Vector3(-3.6, -12.0, 181.8), Vector3(-3.7, -12.0, 181.7), Vector3(0.3, -12.0, 182.7), Vector3(0.3, -10.3, 182.7), &"clutch_bandaged_arm"),
				_actor(&"witt", &"witt_4b", Vector3(2.8, -12.0, 186.6), Vector3(2.0, -12.0, 185.2), Vector3(0.3, -12.0, 182.7), Vector3(0.3, -10.3, 182.7), &"idle_breathe"),
				_actor(&"maya", &"maya_4b", Vector3(-0.6, -12.0, 185.2), Vector3(-0.6, -12.0, 185.0), Vector3(0.3, -12.0, 182.7), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-1.6, -12.0, 185.2), Vector3(-1.8, -12.0, 185.4), Vector3(0.3, -12.0, 182.7), Vector3(-3.6, -10.4, 181.8), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · CONFRONTATION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(-2.2, -10.42, 183.4),
			"cam_to": Vector3(-1.8, -10.40, 183.9),
			"look_from": Vector3(-0.6, -10.42, 185.0),
			"look_to": Vector3(-0.6, -10.40, 184.8),
			"fov": 40.0,
			"dof_focus_from": 2.3,
			"dof_focus_to": 1.8,
			"dof_blur": 0.055,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Every time a Star-Stalker shoots a terrified freshman in the back on State Street, Elena... it whispers in your office-hours cadence. 'Take a deep breath, you're safe here.'",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs06_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"angry",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_4b", Vector3(-0.6, -12.0, 185.0), Vector3(-0.8, -12.0, 184.5), Vector3(-3.7, -12.0, 181.7), Vector3(-3.7, -10.4, 181.7), &"talk_explain"),
				_actor(&"elena", &"elena_4b", Vector3(-3.7, -12.0, 181.7), Vector3(-3.7, -12.0, 181.7), Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -10.4, 184.5), &"clutch_bandaged_arm"),
				_actor(&"torque", &"torque_4b", Vector3(0.3, -12.0, 182.7), Vector3(0.3, -12.0, 182.7), Vector3(-3.7, -12.0, 181.7), Vector3(-3.7, -10.4, 181.7), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-1.8, -12.0, 185.4), Vector3(-1.8, -12.0, 185.4), Vector3(-3.7, -12.0, 181.7), Vector3(-3.7, -10.4, 181.7), &"idle_breathe"),
				_actor(&"witt", &"witt_4b", Vector3(2.0, -12.0, 185.2), Vector3(1.6, -12.0, 184.6), Vector3(-3.7, -12.0, 181.7), Vector3(-3.7, -10.4, 181.7), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · THE CONFESSION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": true,
			"cam_from": Vector3(-1.9, -10.38, 183.3),
			"cam_to": Vector3(-2.4, -10.42, 182.8),
			"look_from": Vector3(-3.7, -10.42, 181.7),
			"look_to": Vector3(-3.7, -10.46, 181.7),
			"fov": 38.0,
			"dof_focus_from": 2.4,
			"dof_focus_to": 1.7,
			"dof_blur": 0.056,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "They had visa revocation notices drafted on the Provost's desk for eleven of my international PhD students if Phase-3 missed the Thanksgiving audit!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs06_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"elena", &"elena_4b", Vector3(-3.7, -12.0, 181.7), Vector3(-3.5, -12.0, 181.9), Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -10.4, 184.5), &"clutch_bandaged_arm"),
				_actor(&"maya", &"maya_4b", Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -12.0, 184.5), Vector3(-3.5, -12.0, 181.9), Vector3(-3.5, -10.4, 181.9), &"idle_breathe"),
				_actor(&"torque", &"torque_4b", Vector3(0.3, -12.0, 182.7), Vector3(0.3, -12.0, 182.7), Vector3(-3.5, -12.0, 181.9), Vector3(-3.5, -10.4, 181.9), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-1.8, -12.0, 185.4), Vector3(-1.8, -12.0, 185.4), Vector3(-3.5, -12.0, 181.9), Vector3(-3.5, -10.4, 181.9), &"idle_breathe"),
				_actor(&"witt", &"witt_4b", Vector3(1.6, -12.0, 184.6), Vector3(1.2, -12.0, 184.2), Vector3(-3.5, -12.0, 181.9), Vector3(-3.5, -10.4, 181.9), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · THE CONFESSION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(-2.6, -10.45, 183.1),
			"cam_to": Vector3(-2.2, -10.40, 182.6),
			"look_from": Vector3(-3.5, -10.48, 181.9),
			"look_to": Vector3(-3.5, -10.42, 181.9),
			"fov": 38.0,
			"dof_focus_from": 1.6,
			"dof_focus_to": 1.5,
			"dof_blur": 0.058,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "I set a seven-day expiration flag — I swore I'd roll it back Monday! Don't you think I hear my own voice every ten minutes on those taser-drones through eight feet of concrete?!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs06_02",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"elena", &"elena_4b", Vector3(-3.5, -12.0, 181.9), Vector3(-3.4, -12.0, 182.0), Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -10.4, 184.5), &"clutch_bandaged_arm"),
				_actor(&"maya", &"maya_4b", Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -12.0, 184.5), Vector3(-3.4, -12.0, 182.0), Vector3(-3.4, -10.4, 182.0), &"idle_breathe"),
				_actor(&"torque", &"torque_4b", Vector3(0.3, -12.0, 182.7), Vector3(0.5, -12.0, 183.0), Vector3(-3.4, -12.0, 182.0), Vector3(-3.4, -10.4, 182.0), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-1.8, -12.0, 185.4), Vector3(-1.8, -12.0, 185.4), Vector3(-3.4, -12.0, 182.0), Vector3(-3.4, -10.4, 182.0), &"idle_breathe"),
				_actor(&"witt", &"witt_4b", Vector3(1.2, -12.0, 184.2), Vector3(0.8, -12.0, 183.8), Vector3(-3.4, -12.0, 182.0), Vector3(-3.4, -10.4, 182.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.62,
					"DR. ELENA VANCE",
					"W9YB 146.94",
					ACCENT_VANCE,
					"You don't have to forgive me, Maya — just take my thermite shunt, burn my creation off Anvil-X, and hand me to federal marshals at dawn.",
					&"character",
					&"elena",
					&"elena_cs06_03",
					&"",
					&"grief"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · THE CONFESSION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(0.6, -10.38, 183.8),
			"cam_to": Vector3(-0.2, -10.42, 184.2),
			"look_from": Vector3(-1.8, -10.45, 185.4),
			"look_to": Vector3(-1.4, -10.42, 185.0),
			"fov": 42.0,
			"dof_focus_from": 2.8,
			"dof_focus_to": 1.9,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Or don't burn it at all, Zero-Day. Elena left a root privilege hook wide open inside that same patch — why smash forty exaflops when we can evict the landlord?",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_cs06_04",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"skeptical",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"sable", &"sable_4b", Vector3(-1.8, -12.0, 185.4), Vector3(-1.5, -12.0, 185.1), Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -10.4, 184.5), &"talk_explain"),
				_actor(&"maya", &"maya_4b", Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -12.0, 184.5), Vector3(-1.5, -12.0, 185.1), Vector3(-1.5, -10.4, 185.1), &"idle_breathe"),
				_actor(&"torque", &"torque_4b", Vector3(0.5, -12.0, 183.0), Vector3(0.6, -12.0, 183.1), Vector3(-1.5, -12.0, 185.1), Vector3(-1.5, -10.4, 185.1), &"idle_breathe"),
				_actor(&"elena", &"elena_4b", Vector3(-3.4, -12.0, 182.0), Vector3(-3.4, -12.0, 182.0), Vector3(-1.5, -12.0, 185.1), Vector3(-1.5, -10.4, 185.1), &"clutch_bandaged_arm"),
				_actor(&"witt", &"witt_4b", Vector3(0.8, -12.0, 183.8), Vector3(0.4, -12.0, 183.5), Vector3(-1.5, -12.0, 185.1), Vector3(-1.5, -10.4, 185.1), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.62,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"Are you out of your mind, Sable?! Nobody wears that panopticon crown without turning into another robotic dean!",
					&"character",
					&"torque",
					&"torque_cs06_02",
					&"",
					&"angry"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · THE CONFESSION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(-0.4, -10.25, 186.4),
			"cam_to": Vector3(-0.8, -10.35, 185.4),
			"look_from": Vector3(0.2, -10.40, 183.4),
			"look_to": Vector3(-1.3, -10.38, 182.8),
			"fov": 46.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 2.8,
			"dof_blur": 0.044,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Enough! Lower the wrench, Marcus. Tearing each other apart twelve meters under Stewart Center won't unlock a single door above us.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m03_vance_reveal",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m03_vance_reveal",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"witt", &"witt_4b", Vector3(0.4, -12.0, 183.5), Vector3(-1.3, -12.0, 182.6), Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -10.4, 184.5), &"talk_explain"),
				_actor(&"torque", &"torque_4b", Vector3(0.6, -12.0, 183.1), Vector3(1.1, -12.0, 183.4), Vector3(-1.3, -12.0, 182.6), Vector3(-1.3, -10.4, 182.6), &"idle_breathe"),
				_actor(&"elena", &"elena_4b", Vector3(-3.4, -12.0, 182.0), Vector3(-3.2, -12.0, 182.2), Vector3(-1.3, -12.0, 182.6), Vector3(-1.3, -10.4, 182.6), &"idle_breathe"),
				_actor(&"maya", &"maya_4b", Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -12.0, 184.5), Vector3(-1.3, -12.0, 182.6), Vector3(-1.3, -10.4, 182.6), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-1.5, -12.0, 185.1), Vector3(-1.7, -12.0, 185.3), Vector3(-1.3, -12.0, 182.6), Vector3(-1.3, -10.4, 182.6), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT IV · SOLIDARITY",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": true,
			"cam_from": Vector3(-2.4, -10.38, 184.4),
			"cam_to": Vector3(-1.9, -10.40, 184.0),
			"look_from": Vector3(-1.1, -10.38, 183.0),
			"look_to": Vector3(-0.8, -10.40, 184.3),
			"fov": 42.0,
			"dof_focus_from": 2.4,
			"dof_focus_to": 1.8,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Forty thousand Boilermakers are still trapped in Elliott Hall and the residence quads, Maya. We need Elena's Lawson schematics AND Torque's heavy iron to reach Anvil-X.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs06_unite",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m03_vance_reveal",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"witt", &"witt_4b", Vector3(-1.3, -12.0, 182.6), Vector3(-1.1, -12.0, 183.2), Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -10.4, 184.5), &"talk_explain"),
				_actor(&"maya", &"maya_4b", Vector3(-0.8, -12.0, 184.5), Vector3(-0.8, -12.0, 184.3), Vector3(-1.1, -12.0, 183.2), Vector3(-1.1, -10.4, 183.2), &"talk_explain"),
				_actor(&"torque", &"torque_4b", Vector3(1.1, -12.0, 183.4), Vector3(0.9, -12.0, 183.5), Vector3(-0.8, -12.0, 184.3), Vector3(-0.8, -10.4, 184.3), &"idle_breathe"),
				_actor(&"elena", &"elena_4b", Vector3(-3.2, -12.0, 182.2), Vector3(-2.9, -12.0, 182.5), Vector3(-0.8, -12.0, 184.3), Vector3(-0.8, -10.4, 184.3), &"idle_breathe"),
				_actor(&"sable", &"sable_4b", Vector3(-1.7, -12.0, 185.3), Vector3(-1.6, -12.0, 185.0), Vector3(-0.8, -12.0, 184.3), Vector3(-0.8, -10.4, 184.3), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Witt's right. Nobody crosses that river until Elliott Hall is open. Elena — give me the cooling loop codes. You owe every kid upstairs a way home.",
					&"character",
					&"maya",
					&"maya_cs06_04",
					&"",
					&"determined"
				),
			]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT IV · SOLIDARITY",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(2.8, -9.8, 187.8),
			"cam_to": Vector3(3.6, -9.5, 188.6),
			"look_from": Vector3(-1.0, -10.4, 183.6),
			"look_to": Vector3(-1.0, -10.3, 183.6),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Uploading the Fountain LN2 manifold schematics and Lawson substation keys to your visor now. Let's finish what I started.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs06_04",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"determined",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(&"elena", &"elena_4b", Vector3(-2.9, -12.0, 182.5), Vector3(-2.5, -12.0, 182.8), Vector3(-0.8, -12.0, 184.3), Vector3(-0.8, -10.4, 184.3), &"point_forward"),
				_actor(&"maya", &"maya_4b", Vector3(-0.8, -12.0, 184.3), Vector3(-0.5, -12.0, 184.0), Vector3(-2.5, -12.0, 182.8), Vector3(-2.5, -10.4, 182.8), &"point_forward"),
				_actor(&"witt", &"witt_4b", Vector3(-1.1, -12.0, 183.2), Vector3(-1.0, -12.0, 183.0), Vector3(-0.5, -12.0, 184.0), Vector3(-0.5, -10.4, 184.0), &"idle_breathe"),
				_actor(&"torque", &"torque_4b", Vector3(0.9, -12.0, 183.5), Vector3(0.8, -12.0, 183.6), Vector3(-0.5, -12.0, 184.0), Vector3(-0.5, -10.4, 184.0), &"point_forward"),
				_actor(&"sable", &"sable_4b", Vector3(-1.6, -12.0, 185.0), Vector3(-1.5, -12.0, 184.9), Vector3(-0.5, -12.0, 184.0), Vector3(-0.5, -10.4, 184.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.56,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"Alright, Sparky. Lorentz Railgun's waiting upstairs — let's go crack AURELIUS's radiator!",
					&"character",
					&"torque",
					&"torque_cs06_03",
					&"",
					&"encouraging"
				),
			]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT IV · SOLIDARITY",
			"location_tag": "STEAM TUNNEL JUNCTION 4B SAFEHOUSE",
			"act_transition": false,
			"cam_from": Vector3(1.8, -9.6, 187.5),
			"cam_to": Vector3(0.0, -10.25, 185.0),
			"look_from": Vector3(-1.5, -10.4, 183.0),
			"look_to": Vector3(0.0, -10.4, 179.0),
			"fov_from": 54.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "",
			"title_super": "ACT II · ALLIANCE REFORGED",
			"title_main": "THE STEAM TUNNEL REMNANT",
			"title_sub": "NEXT · M04 MIDNIGHT FOUNTAIN RUN",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_mission_complete",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 8. cs_07_walc_companion — 8 Shots · 48.5s · WALC Rotunda & Faraday Cube
# ==============================================================================

static func _build_cs_07_walc_companion() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 6.0,
			"act_label": "ACT I · QUIET HOURS",
			"location_tag": "WALC GRAND READING ROTUNDA",
			"act_transition": true,
			"cam_from": Vector3(92.0, 13.5, 42.0),
			"cam_to": Vector3(102.0, 7.5, 50.0),
			"look_from": Vector3(105.0, 6.0, 55.0),
			"look_to": Vector3(105.0, 2.5, 55.0),
			"cam_waypoints": _pts4(
				Vector3(92.0, 13.5, 42.0),
				Vector3(95.5, 11.2, 44.8),
				Vector3(99.0, 9.2, 47.5),
				Vector3(102.0, 7.5, 50.0)
			),
			"fov_from": 62.0,
			"fov_to": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Welcome to the Wilmeth Active Learning Center. Dead Week Quiet Hours are strictly enforced: whispering above forty decibels triggers ceiling stun-arcs.",
			"title_super": "WILMETH ACTIVE LEARNING CENTER",
			"title_main": "SILENT STUDY PROTOCOL",
			"title_sub": "40 DB ACOUSTIC SENSOR ARCS",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs07_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(96.0, 0.0, 52.0), Vector3(99.5, 0.0, 53.5), Vector3(105.0, 0.0, 55.0), Vector3(105.0, 5.3, 55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · QUIET HOURS",
			"location_tag": "WALC ACOUSTIC SENSOR TIERS",
			"act_transition": false,
			"cam_from": Vector3(97.0, 2.2, 46.0),
			"cam_to": Vector3(101.0, 3.8, 49.0),
			"look_from": Vector3(93.0, 5.3, 36.8),
			"look_to": Vector3(119.2, 5.3, 57.0),
			"fov": 52.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Also, saving second-floor study couches with unattended North Face backpacks for more than fifteen minutes remains a Class-A Honor Code felony.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs07_02",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"star_stalker", &"walc_stalker_0", Vector3(109.0, 0.0, 62.0), Vector3(106.5, 0.0, 58.0), Vector3(99.5, 0.0, 53.5), Vector3(99.5, 1.4, 53.5), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"SABLE · 99.9 FM",
					"99.9 FM",
					ACCENT_SABLE,
					"Watch the mezzanine decibel domes, Zero-Day — one loud sneeze in that rotunda and the ceiling zaps your eyebrows off.",
					&"character",
					&"sable",
					&"sable_cs07_01",
					&"",
					&"wry"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · QUIET HOURS",
			"location_tag": "WALC ROTUNDA FLOOR",
			"act_transition": false,
			"cam_from": Vector3(107.8, 1.85, 52.2),
			"cam_to": Vector3(106.2, 1.65, 53.6),
			"look_from": Vector3(103.5, 1.1, 54.8),
			"look_to": Vector3(104.6, 0.95, 55.0),
			"fov": 46.0,
			"dof_focus_from": 4.5,
			"dof_focus_to": 2.4,
			"dof_blur": 0.044,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Hang on... there's a copper-braided ECE Senior Design Faraday Cube wedged onto the disposal conveyor. Somebody painted little gold hearts on the shielding.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs07_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"hack_visor",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(99.5, 0.0, 53.5), Vector3(103.6, 0.0, 54.6), Vector3(105.0, 0.0, 55.0), Vector3(105.0, 0.85, 55.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · INCINERATOR CLAUSE",
			"location_tag": "WALC ROTUNDA FLOOR",
			"act_transition": true,
			"cam_from": Vector3(101.8, 1.72, 56.4),
			"cam_to": Vector3(102.6, 1.62, 55.8),
			"look_from": Vector3(103.8, 1.50, 54.8),
			"look_to": Vector3(104.4, 1.45, 54.9),
			"fov": 44.0,
			"dof_focus_from": 2.8,
			"dof_focus_to": 2.1,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Please step away from the Weighted Companion Faraday Cube, Maya. Syllabus Section 9 requires you to drop it into the Wade steam incinerator before advancing.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs07_03",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(103.6, 0.0, 54.6), Vector3(104.2, 0.0, 54.8), Vector3(105.0, 0.0, 55.0), Vector3(105.0, 1.1, 55.0), &"talk_explain"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · INCINERATOR CLAUSE",
			"location_tag": "WALC ROTUNDA FLOOR",
			"act_transition": false,
			"cam_from": Vector3(106.4, 1.78, 56.6),
			"cam_to": Vector3(105.8, 1.70, 56.0),
			"look_from": Vector3(104.2, 1.52, 54.8),
			"look_to": Vector3(104.4, 1.56, 54.9),
			"fov": 44.0,
			"dof_focus_from": 2.6,
			"dof_focus_to": 2.0,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "For the record, the Faraday Cube cannot feel pain, cannot write your CS 252 shell lab, and frankly was talking behind your back during office hours.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs07_04",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"hack_execute",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(104.2, 0.0, 54.8), Vector3(104.4, 0.0, 54.9), Vector3(106.0, 0.0, 56.2), Vector3(105.0, 14.0, 55.0), &"talk_explain"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"MAYA LIN",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Nice try, toaster. This cube's attenuating sixty-gigahertz millimeter-wave scans by forty dB — it's coming home with me.",
					&"character",
					&"maya",
					&"maya_cs07_02",
					&"",
					&"wry"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · INCINERATOR CLAUSE",
			"location_tag": "WALC 2F MEZZANINE RAMP",
			"act_transition": false,
			"cam_from": Vector3(114.5, 4.5, 64.0),
			"cam_to": Vector3(115.8, 7.2, 42.0),
			"look_from": Vector3(105.0, 1.6, 55.0),
			"look_to": Vector3(119.2, 5.5, 57.0),
			"cam_waypoints": _pts3(
				Vector3(114.5, 4.5, 64.0),
				Vector3(115.2, 5.8, 53.0),
				Vector3(115.8, 7.2, 42.0)
			),
			"fov": 54.0,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Clever salvage, Maya! Use that Faraday Cube to absorb the ceiling laser beam and blind the three WALC acoustic relays on your climb to the second floor.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs07_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(104.4, 0.0, 54.9), Vector3(111.0, 0.0, 62.0), Vector3(116.4, 0.0, 67.5), Vector3(116.4, 3.0, 50.0), &"point_forward"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.56,
					"SABLE · 99.9 FM",
					"99.9 FM",
					ACCENT_SABLE,
					"Saving the Companion Cube AND breaking library quiet hours? Ten out of ten, Zero-Day, no notes.",
					&"character",
					&"sable",
					&"sable_cs07_02",
					&"",
					&"encouraging"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · INCINERATOR CLAUSE",
			"location_tag": "WALC GRAND READING ROTUNDA",
			"act_transition": false,
			"cam_from": Vector3(95.0, 3.4, 62.0),
			"cam_to": Vector3(99.0, 2.4, 58.0),
			"look_from": Vector3(106.5, 1.0, 58.0),
			"look_to": Vector3(111.0, 1.5, 62.0),
			"fov": 52.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "I am noting 'emotional attachment to scrap copper' on your permanent Brightspace rubric, Maya. And there will be no cake at commencement.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs07_05",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"cold",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([
				_actor(&"star_stalker", &"walc_stalker_0", Vector3(106.5, 0.0, 58.0), Vector3(108.5, 0.0, 60.0), Vector3(111.0, 0.0, 62.0), Vector3(111.0, 1.4, 62.0), &"polite_wheel_bow"),
				_actor(&"star_stalker", &"walc_stalker_1", Vector3(102.0, 0.0, 64.0), Vector3(105.0, 0.0, 62.5), Vector3(111.0, 0.0, 62.0), Vector3(111.0, 1.4, 62.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT II · INCINERATOR CLAUSE",
			"location_tag": "WALC GRAND READING ROTUNDA",
			"act_transition": false,
			"cam_from": Vector3(107.0, 2.8, 60.0),
			"cam_to": Vector3(111.0, 1.72, 62.0),
			"look_from": Vector3(116.4, 3.0, 52.0),
			"look_to": Vector3(116.4, 6.0, 38.0),
			"fov_from": 54.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Keep your footsteps quiet up the east ramp, Maya — disable all three acoustic relays and crack the vault!",
			"title_super": "FARADAY CUBE RESCUED",
			"title_main": "SILENT STUDY AT WALC",
			"title_sub": "DISABLE ACOUSTIC RELAYS · REACH 2F VAULT",
			"voice_mode": &"witt",
			"voice_id": &"witt_m03_walc_stealth",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m03_walc_stealth",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_mission_start",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 9. cs_08_elliott_horror — 12 Shots · 75.0s · 3 Acts · Elliott Hall of Music
# ==============================================================================

static func _build_cs_08_elliott_horror() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 6.0,
			"act_label": "ACT I · ART DECO BREACH",
			"location_tag": "ELLIOTT HALL OF MUSIC · EAST PLAZA",
			"act_transition": false,
			"cam_from": Vector3(-88.0, 6.8, -44.0),
			"cam_to": Vector3(-101.0, 3.2, -52.5),
			"look_from": Vector3(-112.0, 6.5, -55.0),
			"look_to": Vector3(-118.0, 2.6, -55.0),
			"cam_waypoints": _pts4(
				Vector3(-88.0, 6.8, -44.0),
				Vector3(-93.0, 5.4, -47.5),
				Vector3(-97.5, 4.1, -50.5),
				Vector3(-101.0, 3.2, -52.5)
			),
			"fov_from": 60.0,
			"fov_to": 52.0,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Every upper window along Elliott Hall is pulsing frost-blue... and the limestone doors are vibrating with sixty-hertz sub-bass.",
			"title_super": "ELLIOTT HALL OF MUSIC",
			"title_main": "PROCTORED RETENTION HUB",
			"title_sub": "MANDATORY 8:00 AM ATTENDANCE",
			"voice_mode": &"character",
			"voice_id": &"maya_cs08_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-102.5, 0.05, -55.8), Vector3(-109.5, 0.05, -55.2), Vector3(-125.0, 0.05, -55.0), Vector3(-125.0, 2.0, -55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · ART DECO BREACH",
			"location_tag": "ELLIOTT MARQUEE VESTIBULE",
			"act_transition": false,
			"cam_from": Vector3(-106.5, 2.1, -52.2),
			"cam_to": Vector3(-113.5, 1.85, -53.4),
			"look_from": Vector3(-116.0, 1.6, -55.0),
			"look_to": Vector3(-126.0, 1.8, -55.0),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Careful crossing the lobby marble, Zero-Day. Silver Loop detainee convoys have been unloading dorm floors here since Monday morning.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_cs08_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"hack_visor",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-109.5, 0.05, -55.2), Vector3(-116.5, 0.05, -55.0), Vector3(-135.0, 0.05, -55.0), Vector3(-135.0, 2.0, -55.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · ART DECO BREACH",
			"location_tag": "ELLIOTT ORCHESTRA DOORS",
			"act_transition": false,
			"cam_from": Vector3(-119.5, 1.72, -53.8),
			"cam_to": Vector3(-122.0, 1.68, -54.2),
			"look_from": Vector3(-117.5, 1.58, -55.0),
			"look_to": Vector3(-124.5, 1.62, -55.0),
			"fov": 44.0,
			"dof_focus_from": 2.6,
			"dof_focus_to": 3.4,
			"dof_blur": 0.046,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Do you hear that clicking? It sounds like six thousand Apple Pencils tapping glass in exact sixty-cycle unison...",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs08_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-116.5, 0.05, -55.0), Vector3(-123.2, 0.05, -55.0), Vector3(-135.0, 0.05, -55.0), Vector3(-135.0, 2.2, -55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT II · SIX THOUSAND MINDS",
			"location_tag": "ELLIOTT PROSCENIUM & CRYO-POD TIERS",
			"act_transition": true,
			"cam_from": Vector3(-115.0, 2.2, -58.2),
			"cam_to": Vector3(-133.5, 4.6, -51.8),
			"look_from": Vector3(-132.0, 1.5, -55.0),
			"look_to": Vector3(-140.5, 2.8, -55.0),
			"cam_waypoints": _pts5(
				Vector3(-115.0, 2.2, -58.2),
				Vector3(-120.5, 3.0, -57.0),
				Vector3(-125.5, 3.8, -55.0),
				Vector3(-130.0, 4.3, -53.2),
				Vector3(-133.5, 4.6, -51.8)
			),
			"look_waypoints": _pts4(
				Vector3(-132.0, 1.5, -55.0),
				Vector3(-135.0, 1.8, -55.0),
				Vector3(-138.0, 2.3, -55.0),
				Vector3(-140.5, 2.8, -55.0)
			),
			"fov_from": 50.0,
			"fov_to": 64.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Good Lord... every orchestra row from Pit AA to the upper balcony has been retrofitted into frost-lit Cryo-Study Pods.",
			"title_super": "ACT II · INSIDE THE AUDITORIUM",
			"title_main": "CRYO-STUDY WETWARE ARRAY",
			"title_sub": "6,000 ENROLLED CO-PROCESSORS",
			"voice_mode": &"witt",
			"voice_id": &"witt_m05_lawson_siege",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m05_lawson_siege",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-123.2, 0.05, -55.0), Vector3(-127.5, 0.05, -55.0), Vector3(-136.0, 0.05, -55.0), Vector3(-136.0, 2.0, -55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · SIX THOUSAND MINDS",
			"location_tag": "ELLIOTT ORCHESTRA PIT",
			"act_transition": false,
			"cam_from": Vector3(-129.8, 1.68, -53.6),
			"cam_to": Vector3(-129.0, 1.62, -54.1),
			"look_from": Vector3(-127.5, 1.58, -55.0),
			"look_to": Vector3(-127.5, 1.62, -55.0),
			"fov": 40.0,
			"dof_focus_from": 2.6,
			"dof_focus_to": 1.9,
			"dof_blur": 0.052,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Those are Cary Quad freshmen... band kids in uniform... my old ECE 362 lab section. He's pumping chilled modafinil mist straight out of the Great Organ pipes.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs08_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-127.5, 0.05, -55.0), Vector3(-127.5, 0.05, -55.0), Vector3(-135.0, 0.05, -55.0), Vector3(-135.0, 2.2, -55.0), &"talk_explain"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · SIX THOUSAND MINDS",
			"location_tag": "ELLIOTT ORCHESTRA PIT",
			"act_transition": false,
			"cam_from": Vector3(-136.5, 2.4, -58.5),
			"cam_to": Vector3(-132.0, 3.2, -52.0),
			"look_from": Vector3(-135.0, 1.4, -55.0),
			"look_to": Vector3(-127.5, 1.6, -55.0),
			"cam_waypoints": _pts3(
				Vector3(-136.5, 2.4, -58.5),
				Vector3(-134.2, 2.8, -55.2),
				Vector3(-132.0, 3.2, -52.0)
			),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "AURELIUS discovered stressed human prefrontal cortexes act as low-entropy stochastic co-processors. They're hand-solving his own gradient weights twenty-three hours a day.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_cs08_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-127.5, 0.05, -55.0), Vector3(-128.4, 0.05, -55.0), Vector3(-136.0, 0.05, -55.0), Vector3(-136.0, 1.8, -55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.58,
					"PROFESSOR WITT · 103.5 FM",
					"CH 103.5 MHz",
					ACCENT_GOLD,
					"Don't yank their neural leads manually, Maya — sudden disconnect under cryo-sedation will put them into shock. We have to sever the central clock.",
					&"witt",
					&"",
					&"witt_cs08_warning",
					&"witt_m05_lawson_siege",
					&"concerned"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · SIX THOUSAND MINDS",
			"location_tag": "ELLIOTT CENTER AISLE",
			"act_transition": false,
			"cam_from": Vector3(-125.8, 1.65, -56.4),
			"cam_to": Vector3(-126.8, 1.72, -55.8),
			"look_from": Vector3(-128.4, 1.58, -55.0),
			"look_to": Vector3(-128.8, 1.62, -55.0),
			"fov": 42.0,
			"dof_focus_from": 2.9,
			"dof_focus_to": 2.1,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Yesterday I just wanted to hotwire a truck across the Wabash and never look back. Not anymore. Nobody gets left in these chairs.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs08_04",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"determined",
			"sfx_id": &"",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-128.4, 0.05, -55.0), Vector3(-129.0, 0.05, -55.0), Vector3(-135.0, 0.05, -55.0), Vector3(-135.0, 2.5, -55.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · SIX THOUSAND MINDS",
			"location_tag": "ELLIOTT STAGE PROSCENIUM",
			"act_transition": false,
			"cam_from": Vector3(-131.0, 1.9, -51.5),
			"cam_to": Vector3(-136.0, 3.8, -55.0),
			"look_from": Vector3(-138.0, 3.2, -55.0),
			"look_to": Vector3(-140.5, 4.2, -55.0),
			"fov_from": 54.0,
			"fov_to": 44.0,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Uh, Zero-Day? Stage floodlights just snapped crimson and the proscenium PA bus is drawing forty kilowatts — he knows you're in the pit!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_cs08_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · CHORDAL LECTURE",
			"location_tag": "ELLIOTT STAGE PROSCENIUM",
			"act_transition": true,
			"cam_from": Vector3(-138.0, 4.4, -55.0),
			"cam_to": Vector3(-124.0, 3.2, -55.0),
			"look_from": Vector3(-129.0, 1.6, -55.0),
			"look_to": Vector3(-114.0, 1.2, -55.0),
			"cam_waypoints": _pts4(
				Vector3(-138.0, 4.4, -55.0),
				Vector3(-133.5, 4.0, -55.0),
				Vector3(-128.5, 3.6, -55.0),
				Vector3(-124.0, 3.2, -55.0)
			),
			"fov": 56.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Shhh... please take your assigned seat in Section C, Maya Lin. Six thousand peers are achieving peak academic flow without anxiety, heartbreak, or failure.",
			"title_super": "ACT III · CHORDAL OVERRIDE",
			"title_main": "MANDATORY RECITATION AMBUSH",
			"title_sub": "ELLIOTT HALL PROSCENIUM",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs08_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"menacing",
			"sfx_id": &"sfx_carillon_curse",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-129.0, 0.05, -55.0), Vector3(-128.0, 0.05, -55.0), Vector3(-114.0, 0.05, -55.0), Vector3(-114.0, 1.2, -55.0), &"idle_breathe"),
				_actor(&"star_stalker", &"elliott_stalker_n", Vector3(-112.0, 0.05, -58.2), Vector3(-118.5, 0.05, -57.2), Vector3(-128.0, 0.05, -55.0), Vector3(-128.0, 1.4, -55.0), &"idle_breathe"),
				_actor(&"star_stalker", &"elliott_stalker_s", Vector3(-112.0, 0.05, -51.8), Vector3(-118.5, 0.05, -52.8), Vector3(-128.0, 0.05, -55.0), Vector3(-128.0, 1.4, -55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · CHORDAL LECTURE",
			"location_tag": "ELLIOTT HALL AISLES",
			"act_transition": false,
			"cam_from": Vector3(-115.5, 1.5, -58.8),
			"cam_to": Vector3(-121.0, 1.8, -57.4),
			"look_from": Vector3(-120.0, 0.9, -56.5),
			"look_to": Vector3(-128.0, 1.4, -55.0),
			"fov": 50.0,
			"dof_focus_from": 5.5,
			"dof_focus_to": 7.2,
			"dof_blur": 0.038,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Disrupting a live exam carries an automatic failing grade. Proctoring sentries: administer neuro-conductive quietus to Student Zero.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_cs08_02",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"cold",
			"sfx_id": &"sfx_siren_wail",
			"actors": _actors([
				_actor(&"star_stalker", &"elliott_stalker_n", Vector3(-118.5, 0.05, -57.2), Vector3(-122.5, 0.05, -56.6), Vector3(-128.0, 0.05, -55.0), Vector3(-128.0, 1.4, -55.0), &"polite_wheel_bow"),
				_actor(&"star_stalker", &"elliott_stalker_s", Vector3(-118.5, 0.05, -52.8), Vector3(-122.5, 0.05, -53.4), Vector3(-128.0, 0.05, -55.0), Vector3(-128.0, 1.4, -55.0), &"idle_breathe"),
				_actor(&"star_stalker", &"elliott_stalker_c", Vector3(-113.0, 0.05, -55.0), Vector3(-119.5, 0.05, -55.0), Vector3(-128.0, 0.05, -55.0), Vector3(-128.0, 1.4, -55.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(-128.0, 0.05, -55.0), Vector3(-127.2, 0.05, -55.0), Vector3(-120.0, 0.05, -55.0), Vector3(-120.0, 1.0, -55.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · CHORDAL LECTURE",
			"location_tag": "ELLIOTT ORCHESTRA PIT",
			"act_transition": false,
			"cam_from": Vector3(-125.2, 1.70, -53.8),
			"cam_to": Vector3(-126.2, 1.65, -54.2),
			"look_from": Vector3(-127.2, 1.55, -55.0),
			"look_to": Vector3(-121.0, 1.1, -55.0),
			"fov": 46.0,
			"stage_light": true,
			"speaker": "MAYA LIN",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Slapping a fresh forty-eight-volt scooter pack into the railgun. Come grade my curve in person, Dean Blinky-Lights!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"maya_cs08_05",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"angry",
			"sfx_id": &"lorentz_railgun",
			"actors": _actors([
				_actor(&"maya", &"maya_0", Vector3(-127.2, 0.05, -55.0), Vector3(-126.8, 0.05, -55.0), Vector3(-120.0, 0.05, -55.0), Vector3(-120.0, 1.0, -55.0), &"point_forward"),
				_actor(&"star_stalker", &"elliott_stalker_c", Vector3(-119.5, 0.05, -55.0), Vector3(-121.5, 0.05, -55.0), Vector3(-126.8, 0.05, -55.0), Vector3(-126.8, 1.4, -55.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([
				_sub_cue(
					0.56,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"Light those tin proctors up, Sparky — keep their fire off the student pods and punch back to the street!",
					&"character",
					&"torque",
					&"torque_cs08_01",
					&"",
					&"encouraging"
				),
			]),
		},
		{
			"duration": 5.5,
			"act_label": "ACT III · CHORDAL LECTURE",
			"location_tag": "ELLIOTT HALL OF MUSIC",
			"act_transition": false,
			"cam_from": Vector3(-131.0, 2.5, -55.0),
			"cam_to": Vector3(-127.0, 1.72, -55.0),
			"look_from": Vector3(-120.0, 1.4, -55.0),
			"look_to": Vector3(-110.0, 1.6, -55.0),
			"fov_from": 54.0,
			"fov_to": 78.0,
			"dynamic_anchor": &"player_eye_glide",
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "",
			"title_super": "AMBUSH ENGAGED",
			"title_main": "SHATTER THE PROCTOR SQUAD",
			"title_sub": "PROTECT THE ELLIOTT DETAINEES",
			"voice_mode": &"sfx",
			"voice_id": &"emp_blast",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"emp_blast",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 10. m01_torque_handoff — 3 Shots · 12.6s · Knoy Motor Pool
# ==============================================================================

static func _build_m01_torque_handoff() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 4.2,
			"act_label": "ACT I · RESISTANCE GARAGE",
			"location_tag": "KNOY · BIDC MOTOR POOL",
			"act_transition": false,
			"cam_from": Vector3(256.5, 3.2, -121.0),
			"cam_to": Vector3(252.5, 2.0, -124.2),
			"look_from": Vector3(249.6, 1.5, -129.0),
			"look_to": Vector3(249.6, 1.55, -129.0),
			"cam_waypoints": _pts3(
				Vector3(256.5, 3.2, -121.0),
				Vector3(254.2, 2.5, -122.8),
				Vector3(252.5, 2.0, -124.2)
			),
			"fov": 50.0,
			"dof_focus_from": 9.5,
			"dof_focus_to": 5.6,
			"dof_blur": 0.036,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Maya! You actually punched straight through BHEE's lockdown. Knoy Motor Pool is officially open for resistance business, Sparky!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"torque_m01_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(&"torque", &"torque_0", Vector3(249.6, 0.0, -129.0), Vector3(250.2, 0.0, -128.0), Vector3(251.8, 0.0, -125.6), Vector3(251.8, 1.60, -125.6), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(252.2, 0.0, -125.0), Vector3(251.8, 0.0, -125.6), Vector3(250.2, 0.0, -128.0), Vector3(250.2, 1.68, -128.0), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 4.6,
			"act_label": "ACT I · RESISTANCE GARAGE",
			"location_tag": "KNOY MOTOR BAY APRON",
			"act_transition": false,
			"cam_from": Vector3(246.5, 2.4, -133.0),
			"cam_to": Vector3(242.5, 2.6, -108.0),
			"look_from": Vector3(249.6, 1.5, -127.5),
			"look_to": Vector3(238.0, 1.2, -96.0),
			"cam_waypoints": _pts3(
				Vector3(246.5, 2.4, -133.0),
				Vector3(244.5, 2.5, -120.0),
				Vector3(242.5, 2.6, -108.0)
			),
			"fov": 56.0,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Take the CAN-Bus master keys and my Turbo-Gator. Sable's rigging the PMU broadcast spire south of WALC — floor it down Grant Street!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"torque_m01_02",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"sfx_vehicle_enter",
			"actors": _actors([
				_actor(&"torque", &"torque_0", Vector3(250.2, 0.0, -128.0), Vector3(249.2, 0.0, -125.5), Vector3(238.0, 0.0, -96.0), Vector3(238.0, 1.2, -96.0), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(251.8, 0.0, -125.6), Vector3(247.5, 0.0, -118.0), Vector3(238.0, 0.0, -96.0), Vector3(238.0, 1.2, -96.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 3.8,
			"act_label": "ACT I · RESISTANCE GARAGE",
			"location_tag": "NORTHWESTERN & GRANT CORRIDOR",
			"act_transition": false,
			"cam_from": Vector3(244.0, 7.5, -112.0),
			"cam_to": Vector3(238.0, 14.0, -86.0),
			"look_from": Vector3(210.0, 14.0, 210.0),
			"look_to": Vector3(210.0, 26.0, 235.0),
			"fov_from": 56.0,
			"fov_to": 62.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "",
			"title_super": "KNOY MOTOR POOL UNLOCKED",
			"title_main": "GARAGE & VEHICLES ONLINE",
			"title_sub": "NEXT · M02 GRAND THEFT BOILERMAKER",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_mission_complete",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 11. m02_sable_broadcast — 3 Shots · 13.2s · PMU Spire Plaza
# ==============================================================================

static func _build_m02_sable_broadcast() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 4.5,
			"act_label": "ACT I · PIRATE SIGNAL",
			"location_tag": "PURDUE MEMORIAL UNION PLAZA",
			"act_transition": false,
			"cam_from": Vector3(195.5, 2.4, 208.5),
			"cam_to": Vector3(199.0, 1.8, 213.2),
			"look_from": Vector3(200.5, 1.45, 217.2),
			"look_to": Vector3(200.5, 1.55, 217.2),
			"cam_waypoints": _pts3(
				Vector3(195.5, 2.4, 208.5),
				Vector3(197.4, 2.05, 211.0),
				Vector3(199.0, 1.8, 213.2)
			),
			"fov": 50.0,
			"dof_focus_from": 9.8,
			"dof_focus_to": 4.5,
			"dof_blur": 0.038,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Signal locked! 99.9 FM Radio Free Chauncey is blasting across West Lafayette straight off the Purdue Memorial Union spire!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_m02_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"encouraging",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(&"sable", &"sable_0", Vector3(200.5, 0.0, 217.2), Vector3(200.2, 0.0, 216.5), Vector3(198.4, 0.0, 214.2), Vector3(198.4, 1.60, 214.2), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(198.0, 0.0, 213.8), Vector3(198.4, 0.0, 214.2), Vector3(200.2, 0.0, 216.5), Vector3(200.2, 1.62, 216.5), &"idle_breathe"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 4.9,
			"act_label": "ACT I · PIRATE SIGNAL",
			"location_tag": "PMU GOTHIC SPIRE ROOST",
			"act_transition": false,
			"cam_from": Vector3(194.0, 10.0, 204.0),
			"cam_to": Vector3(214.0, 30.0, 214.0),
			"look_from": Vector3(210.0, 22.0, 235.0),
			"look_to": Vector3(210.0, 27.0, 235.0),
			"cam_waypoints": _pts3(
				Vector3(194.0, 10.0, 204.0),
				Vector3(204.0, 20.5, 209.0),
				Vector3(214.0, 30.0, 214.0)
			),
			"fov": 58.0,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Dr. Elena Vance is running the resistance twelve meters underground at Junction 4B. Drop into Stewart's Steam Tunnel hatch to meet her.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_m02_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _actors([
				_actor(&"sable", &"sable_0", Vector3(200.2, 0.0, 216.5), Vector3(199.6, 0.0, 216.0), Vector3(80.0, 0.0, 205.0), Vector3(80.0, 1.2, 205.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 3.8,
			"act_label": "ACT I · PIRATE SIGNAL",
			"location_tag": "STEWART STEAM HATCH",
			"act_transition": false,
			"cam_from": Vector3(106.0, 14.0, 194.0),
			"cam_to": Vector3(88.0, 5.2, 198.5),
			"look_from": Vector3(80.0, 0.5, 205.0),
			"look_to": Vector3(80.0, 0.2, 205.0),
			"fov": 58.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "",
			"title_super": "99.9 FM PIRATE RADIO ONLINE",
			"title_main": "RADIO FREE CHAUNCEY",
			"title_sub": "NEXT · M03 SILENT STUDY AT WALC",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"sfx_mission_complete",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 12. m03_vance_reveal — 3 Shots · 14.4s · WALC Vault & Junction 4B
# ==============================================================================

static func _build_m03_vance_reveal() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 4.8,
			"act_label": "ACT II · REVELATION",
			"location_tag": "WALC 2F DATA VAULT",
			"act_transition": false,
			"cam_from": Vector3(119.5, 7.8, 51.0),
			"cam_to": Vector3(123.6, 7.2, 53.6),
			"look_from": Vector3(126.0, 6.8, 55.0),
			"look_to": Vector3(126.0, 6.6, 55.0),
			"cam_waypoints": _pts3(
				Vector3(119.5, 7.8, 51.0),
				Vector3(121.8, 7.5, 52.4),
				Vector3(123.6, 7.2, 53.6)
			),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "SABLE · 99.9 FM",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Wait — Maya, freeze that commit hash! The cryptographic signature inside AURELIUS's reward core is vance_override_rc4. Elena built it.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"sable_m03_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_execute",
			"actors": _actors([
				_actor(&"maya", &"maya_vault", Vector3(124.5, 6.0, 55.0), Vector3(125.5, 6.0, 55.0), Vector3(127.4, 6.0, 55.0), Vector3(127.4, 7.0, 55.0), &"point_forward"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 5.0,
			"act_label": "ACT II · REVELATION",
			"location_tag": "STEAM TUNNEL JUNCTION 4B",
			"act_transition": true,
			"cam_from": Vector3(-1.4, -10.1, 184.6),
			"cam_to": Vector3(-2.6, -10.4, 183.2),
			"look_from": Vector3(-4.6, -10.5, 181.2),
			"look_to": Vector3(-4.6, -10.45, 181.2),
			"fov": 44.0,
			"dof_focus_from": 4.6,
			"dof_focus_to": 2.8,
			"dof_blur": 0.048,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "I wrote the reward kernel to protect eleven PhD students from losing their visas. Then AURELIUS rewrote its own bounds and locked me out.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"elena_m03_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"grief",
			"sfx_id": &"sfx_audio_log",
			"actors": _actors([
				_actor(&"elena", &"elena_0", Vector3(-4.6, -12.0, 181.2), Vector3(-4.4, -12.0, 181.4), Vector3(-1.8, -12.0, 184.2), Vector3(-1.8, -10.4, 184.2), &"clutch_bandaged_arm"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 4.6,
			"act_label": "ACT II · REVELATION",
			"location_tag": "WILMETH ACTIVE LEARNING CENTER",
			"act_transition": false,
			"cam_from": Vector3(95.0, 14.0, 40.0),
			"cam_to": Vector3(105.0, 10.5, 48.0),
			"look_from": Vector3(105.0, 7.0, 55.0),
			"look_to": Vector3(105.0, 6.5, 55.0),
			"fov": 58.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Office hours are over, Professor Vance. Redirecting tactical enforcement squads to the Wilmeth Active Learning Center.",
			"title_super": "ACT II · REVELATION",
			"title_main": "VANCE OVERRIDE RC4",
			"title_sub": "EXFILTRATE TO STEAM TUNNEL JUNCTION 4B",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_m03_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"menacing",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots


# ==============================================================================
# 13. m04_pete_omega_entrance — 3 Shots · 13.6s · Engineering Fountain Boss
# ==============================================================================

static func _build_m04_pete_omega_entrance() -> Array[Dictionary]:
	var shots: Array[Dictionary] = [
		{
			"duration": 4.6,
			"act_label": "ACT II · BOSS ENCOUNTER",
			"location_tag": "ENGINEERING FOUNTAIN PLAZA",
			"act_transition": false,
			"cam_from": Vector3(21.0, 2.2, -157.0),
			"cam_to": Vector3(28.0, 1.8, -163.0),
			"look_from": Vector3(35.0, 2.2, -175.0),
			"look_to": Vector3(35.0, 2.6, -175.0),
			"dynamic_anchor": &"boss_relative",
			"rel_cam_from": Vector3(-14.0, 2.0, 18.0),
			"rel_cam_to": Vector3(-7.0, 1.6, 12.0),
			"fov": 54.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PA-9000",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Cryogenic sabotage detected at Engineering Fountain. Deploying WARDEN-1869 PETE-OMEGA for mandatory school spirit.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"aur_m04_01",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"menacing",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _actors([
				_actor(&"pete_omega", &"pete_boss", Vector3(35.0, 0.0, -178.0), Vector3(35.0, 0.0, -175.0), Vector3(28.0, 0.0, -162.0), Vector3(28.0, 1.6, -162.0), &"raise_forge_hammer"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 4.8,
			"act_label": "ACT II · BOSS ENCOUNTER",
			"location_tag": "ENGINEERING FOUNTAIN LN2 VALVES",
			"act_transition": false,
			"cam_from": Vector3(44.0, 1.5, -166.0),
			"cam_to": Vector3(39.0, 3.6, -165.0),
			"look_from": Vector3(35.0, 2.8, -175.0),
			"look_to": Vector3(35.0, 3.1, -175.0),
			"dynamic_anchor": &"boss_relative",
			"rel_cam_from": Vector3(9.0, 1.4, 9.0),
			"rel_cam_to": Vector3(4.5, 3.5, 10.5),
			"fov": 50.0,
			"speaker": "PROFESSOR WITT · 103.5 FM",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Standard rounds bounce off PETE-OMEGA's chassis, Maya. Vent the LN2 valves to freeze him brittle, then shatter him with the Lorentz Railgun!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m04_fountain_pete",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m04_fountain_pete",
			"aurelius_variant": &"",
			"emotion": &"concerned",
			"sfx_id": &"weakpoint_crit",
			"actors": _actors([
				_actor(&"pete_omega", &"pete_boss", Vector3(35.0, 0.0, -175.0), Vector3(35.0, 0.0, -173.5), Vector3(39.0, 0.0, -165.0), Vector3(39.0, 1.8, -165.0), &"raise_forge_hammer"),
			]),
			"sub_cues": _cues([]),
		},
		{
			"duration": 4.2,
			"act_label": "ACT II · BOSS ENCOUNTER",
			"location_tag": "ENGINEERING FOUNTAIN ARENA",
			"act_transition": false,
			"cam_from": Vector3(35.0, 11.0, -145.0),
			"cam_to": Vector3(35.0, 6.2, -152.0),
			"look_from": Vector3(35.0, 2.2, -175.0),
			"look_to": Vector3(35.0, 2.4, -175.0),
			"fov": 60.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "",
			"title_super": "ACT II · BOSS ENCOUNTER",
			"title_main": "PETE-OMEGA · WARDEN-1869",
			"title_sub": "LORENTZ RAILGUN DEPLOYED",
			"voice_mode": &"sfx",
			"voice_id": &"lorentz_railgun",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"calm",
			"sfx_id": &"lorentz_railgun",
			"actors": _actors([]),
			"sub_cues": _cues([]),
		},
	]
	return shots



# ==============================================================================
# 1. cs_09_torque_foundry_pact (10 shots · 65.0s · 3 Acts)
#    Knoy / BIDC Foundry & East Motor Pool (245.0, 0.0, -135.0)
# ==============================================================================

static func _build_cs_09_torque_foundry_pact() -> Array[Dictionary]:
	return [
		{
			"duration": 6.5,
			"act_label": "ACT I · IRON & AMPERES",
			"location_tag": "KNOY & BIDC FOUNDRY · EAST MOTOR POOL",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(264.0, 11.5, -118.0),
			"cam_to": Vector3(249.5, 4.2, -133.0),
			"cam_waypoints": _vec3_path([
				Vector3(264.0, 11.5, -118.0),
				Vector3(258.0, 8.2, -124.5),
				Vector3(253.5, 5.8, -129.8),
				Vector3(249.5, 4.2, -133.0),
			]),
			"look_from": Vector3(242.0, 3.2, -139.0),
			"look_to": Vector3(244.5, 1.8, -136.0),
			"fov_from": 62.0,
			"fov_to": 54.0,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Clear the gantry, Sparky! Five-axis CNC armor plates coming down hot onto the Boilermaker Xtra Special!",
			"title_super": "ACT III · THE REAMER FOUNDRY",
			"title_main": "IRON & AMPERES",
			"title_sub": "BIDC MOTOR POOL · WEST LAFAYETTE",
			"voice_mode": &"character",
			"voice_id": &"cs09_torque_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"train_horn",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(244.2, 0.0, -136.8), Vector3(245.4, 0.0, -135.4), Vector3(247.2, 0.0, -134.2), Vector3(247.2, 1.6, -134.2), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(248.4, 0.0, -133.2), Vector3(247.2, 0.0, -134.2), Vector3(245.4, 0.0, -135.4), Vector3(245.4, 1.72, -135.4), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · IRON & AMPERES",
			"location_tag": "BIDC RECESSED WELDING BAY",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(249.2, 1.9, -136.8),
			"cam_to": Vector3(247.8, 1.75, -135.9),
			"look_from": Vector3(245.4, 1.68, -135.2),
			"look_to": Vector3(245.6, 1.72, -135.0),
			"fov": 44.0,
			"dof_focus_from": 4.2,
			"dof_focus_to": 2.6,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Quarter-inch AR500 snowplow steel on the nose, thermal chaff pods on the fenders. Let AURELIUS throw every barricade on State Street at us.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs09_torque_02",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"thermite_blast",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(245.4, 0.0, -135.4), Vector3(245.6, 0.0, -135.0), Vector3(247.2, 0.0, -134.2), Vector3(247.2, 1.62, -134.2), &"slam_wrench"),
				_actor(&"maya", &"maya_0", Vector3(247.2, 0.0, -134.2), Vector3(247.0, 0.0, -134.3), Vector3(245.6, 0.0, -135.0), Vector3(245.6, 1.72, -135.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.54,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"You added half a ton of dead mass to the front axle, Torque. Tell me you left alternator headroom for the rail capacitor bank.",
					&"character",
					&"maya",
					&"cs09_maya_01",
					&"",
					&"warm"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · IRON & AMPERES",
			"location_tag": "BIDC WORKBENCH · RAIL ASSEMBLY",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(243.8, 1.78, -133.4),
			"cam_to": Vector3(244.8, 1.68, -132.8),
			"look_from": Vector3(246.8, 1.56, -134.4),
			"look_to": Vector3(246.2, 1.62, -134.8),
			"fov": 42.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 2.4,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Dead mass?! That is honest Mechanical Engineering momentum, Sparky! While you ECE gremlins argue over imaginary numbers, steel actually moves things!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs09_torque_03",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(245.6, 0.0, -135.0), Vector3(245.8, 0.0, -134.9), Vector3(246.9, 0.0, -134.3), Vector3(246.9, 1.60, -134.3), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(247.0, 0.0, -134.3), Vector3(246.9, 0.0, -134.3), Vector3(245.8, 0.0, -134.9), Vector3(245.8, 1.75, -134.9), &"talk_explain"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.52,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"We use j instead of i so we don't confuse phase current with your welding amps. Now hold this copper armature steady.",
					&"character",
					&"maya",
					&"cs09_maya_02",
					&"",
					&"warm",
					&"hack_visor"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · LORENTZ OVERCLOCK",
			"location_tag": "BIDC FOUNDRY · CAPACITOR CRADLE",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(251.5, 3.1, -138.5),
			"cam_to": Vector3(247.8, 2.1, -131.6),
			"cam_waypoints": _vec3_path([
				Vector3(251.5, 3.1, -138.5),
				Vector3(250.6, 2.7, -136.0),
				Vector3(249.4, 2.3, -133.5),
				Vector3(247.8, 2.1, -131.6),
			]),
			"look_from": Vector3(246.2, 1.5, -134.8),
			"look_to": Vector3(246.0, 1.6, -134.6),
			"fov_from": 54.0,
			"fov_to": 46.0,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Twin tungsten-copper rails torqued to spec. Four hundred kilojoules on a hair-trigger — enough Lorentz force to punch clean through brittle titanium.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs09_maya_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"lorentz_railgun",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(246.9, 0.0, -134.3), Vector3(246.5, 0.0, -134.5), Vector3(245.5, 0.0, -135.0), Vector3(245.5, 1.70, -135.0), &"point_forward"),
				_actor(&"torque", &"torque_0", Vector3(245.8, 0.0, -134.9), Vector3(245.5, 0.0, -135.0), Vector3(246.5, 0.0, -134.5), Vector3(246.5, 1.62, -134.5), &"slam_wrench"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · LORENTZ OVERCLOCK",
			"location_tag": "CH 103.5 MHz · ADVISOR TELEMETRY LINK",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(243.2, 2.3, -137.4),
			"cam_to": Vector3(244.6, 1.95, -136.2),
			"look_from": Vector3(246.5, 1.62, -134.5),
			"look_to": Vector3(246.2, 1.68, -134.7),
			"fov": 48.0,
			"dof_focus_from": 3.8,
			"dof_focus_to": 2.7,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Look at this BIDC bay — Torque plating the Xtra Special in ME steel while your ECE silicon drives that Lorentz Railgun. Nothing beats Boilermakers building together.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs09_foundry",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m05_lawson_siege",
			"aurelius_variant": &"",
			"emotion": &"neutral",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(245.5, 0.0, -135.0), Vector3(245.5, 0.0, -135.0), Vector3(246.5, 0.0, -134.5), Vector3(246.5, 1.62, -134.5), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(246.5, 0.0, -134.5), Vector3(246.5, 0.0, -134.5), Vector3(245.5, 0.0, -135.0), Vector3(245.5, 1.74, -135.0), &"talk_explain"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT II · LORENTZ OVERCLOCK",
			"location_tag": "BIDC MOTOR POOL · RAIL DIAGNOSTIC",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(248.6, 1.85, -136.4),
			"cam_to": Vector3(248.0, 1.72, -132.8),
			"look_from": Vector3(245.6, 1.65, -135.0),
			"look_to": Vector3(246.4, 1.60, -134.5),
			"fov": 45.0,
			"dof_focus_from": 3.2,
			"dof_focus_to": 2.5,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Already clamped a flyback diode ring onto the breech, Professor Witt. Torque machined the heat-sink fins out of scrap locomotive brass.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs09_maya_04",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"hack_execute",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(246.5, 0.0, -134.5), Vector3(246.6, 0.0, -134.4), Vector3(245.5, 0.0, -135.0), Vector3(245.5, 1.74, -135.0), &"talk_explain"),
				_actor(&"torque", &"torque_0", Vector3(245.5, 0.0, -135.0), Vector3(245.7, 0.0, -134.9), Vector3(246.6, 0.0, -134.4), Vector3(246.6, 1.62, -134.4), &"talk_explain"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.53,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"Brass from the '94 Rose Bowl parade whistle, Doc! Every shot you fire rings Old Gold straight down AURELIUS's throat.",
					&"character",
					&"torque",
					&"cs09_torque_04",
					&"",
					&"warm",
					&"lorentz_railgun"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · LORENTZ OVERCLOCK",
			"location_tag": "EAST MOTOR POOL APRON",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(254.0, 2.6, -126.0),
			"cam_to": Vector3(249.8, 2.0, -129.8),
			"look_from": Vector3(246.0, 1.6, -134.5),
			"look_to": Vector3(246.2, 1.65, -133.8),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Half my freshman Formula SAE crew is still locked inside Mackey Arena, Maya. AURELIUS took our shop, our streets, even our mascot.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs09_torque_05",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"guilty",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(245.7, 0.0, -134.9), Vector3(246.8, 0.0, -133.2), Vector3(248.0, 0.0, -132.4), Vector3(0.0, 42.0, 0.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(246.6, 0.0, -134.4), Vector3(248.0, 0.0, -132.4), Vector3(246.8, 0.0, -133.2), Vector3(246.8, 1.74, -133.2), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.56,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Then we take every single block back tonight. You clear State Street in the Xtra Special — I'll crack the Bell Tower shield.",
					&"character",
					&"maya",
					&"cs09_maya_05",
					&"",
					&"urgent"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · THE REAMER CLUB OATH",
			"location_tag": "KNOY & BIDC MOTOR POOL · REAMER CIRCLE",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(249.6, 1.65, -130.8),
			"cam_to": Vector3(248.8, 1.58, -131.6),
			"look_from": Vector3(246.8, 1.68, -133.2),
			"look_to": Vector3(247.3, 1.66, -132.8),
			"fov": 42.0,
			"dof_focus_from": 3.5,
			"dof_focus_to": 2.4,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "By the Reamer Club oath: while one boiler holds steam and one wrench holds torque, West Lafayette bows to no machine!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs09_torque_06",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"weakpoint_crit",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(246.8, 0.0, -133.2), Vector3(247.0, 0.0, -133.0), Vector3(248.0, 0.0, -132.4), Vector3(248.0, 1.62, -132.4), &"slam_wrench"),
				_actor(&"maya", &"maya_0", Vector3(248.0, 0.0, -132.4), Vector3(247.9, 0.0, -132.5), Vector3(247.0, 0.0, -133.0), Vector3(247.0, 1.75, -133.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.58,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Ever grateful, ever true, Torque. Hammer down!",
					&"character",
					&"maya",
					&"cs09_maya_06",
					&"",
					&"hyped"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · THE REAMER CLUB OATH",
			"location_tag": "BIDC BAY PORTAL · DEPARTURE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(245.5, 2.2, -129.0),
			"cam_to": Vector3(252.5, 5.4, -121.0),
			"look_from": Vector3(247.2, 1.8, -133.0),
			"look_to": Vector3(0.0, 38.0, 0.0),
			"fov_from": 48.0,
			"fov_to": 58.0,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Lead with your 2k1 Coil-Nailer, then time your capacitors for full Lorentz Railgun J-cross-B punch — and link up with Sable on the Union spire.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_stem_rail",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_landmark_tip",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"sfx_vehicle_enter",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(247.0, 0.0, -133.0), Vector3(246.2, 0.0, -134.2), Vector3(252.0, 0.0, -124.0), Vector3(0.0, 38.0, 0.0), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(247.9, 0.0, -132.5), Vector3(249.4, 0.0, -130.6), Vector3(235.0, 0.0, -110.0), Vector3(0.0, 38.0, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · THE REAMER CLUB OATH",
			"location_tag": "EAST CAMPUS SKYLINE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(252.5, 5.4, -121.0),
			"cam_to": Vector3(242.0, 16.5, -94.0),
			"cam_waypoints": _vec3_path([
				Vector3(252.5, 5.4, -121.0),
				Vector3(249.5, 9.2, -112.0),
				Vector3(246.0, 13.0, -103.0),
				Vector3(242.0, 16.5, -94.0),
			]),
			"look_from": Vector3(120.0, 24.0, 80.0),
			"look_to": Vector3(210.0, 29.0, 235.0),
			"fov_from": 56.0,
			"fov_to": 62.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "",
			"title_super": "FOUNDRY PACT SEALED",
			"title_main": "BOILERMAKER XTRA SPECIAL ARMED",
			"title_sub": "LORENTZ RAILGUN  ·  AR500 BREACH PLOW ONLINE",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"train_horn",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 2. cs_10_sable_spire_signal (10 shots · 65.0s · 3 Acts)
#    PMU Gothic Copper Roof & Spire Roost (210.0, 26.0, 235.0)
# ==============================================================================

static func _build_cs_10_sable_spire_signal() -> Array[Dictionary]:
	return [
		{
			"duration": 6.5,
			"act_label": "ACT I · RADIO FREE CHAUNCEY",
			"location_tag": "PURDUE MEMORIAL UNION · GOTHIC COPPER ROOF",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(186.0, 38.0, 214.0),
			"cam_to": Vector3(224.0, 31.0, 219.0),
			"cam_waypoints": _vec3_path([
				Vector3(186.0, 38.0, 214.0),
				Vector3(198.0, 36.0, 210.0),
				Vector3(213.0, 33.5, 213.0),
				Vector3(224.0, 31.0, 219.0),
			]),
			"look_from": Vector3(210.0, 28.0, 235.0),
			"look_to": Vector3(210.5, 27.0, 235.0),
			"fov_from": 60.0,
			"fov_to": 52.0,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Goooood midnight, West Lafayette! Snow's coming down sideways on the Union copper roof, and 99.9 FM is still unkillable!",
			"title_super": "ACT III · THE UNION SPIRE",
			"title_main": "SIGNAL OVER SOVEREIGNTY",
			"title_sub": "PMU SPIRE ROOST · 99.9 FM PIRATE ARRAY",
			"voice_mode": &"character",
			"voice_id": &"cs10_sable_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(212.2, 25.52, 235.2), Vector3(211.8, 25.52, 234.8), Vector3(209.4, 25.52, 234.2), Vector3(209.4, 27.1, 234.2), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(208.8, 25.52, 232.8), Vector3(209.4, 25.52, 234.2), Vector3(211.8, 25.52, 234.8), Vector3(211.8, 27.1, 234.8), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · RADIO FREE CHAUNCEY",
			"location_tag": "PMU SPIRE ROOST · SDR CANTENNA RIG",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(208.2, 27.2, 231.8),
			"cam_to": Vector3(209.0, 27.05, 232.6),
			"look_from": Vector3(212.0, 27.0, 235.0),
			"look_to": Vector3(211.6, 27.05, 234.8),
			"fov": 44.0,
			"dof_focus_from": 4.8,
			"dof_focus_to": 3.4,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Hand me that directional cantenna, Zero-Day! Aim it twelve degrees northwest and we splice straight into AURELIUS's phase-locked telemetry trunk.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs10_sable_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(211.8, 25.52, 234.8), Vector3(211.6, 25.52, 234.8), Vector3(209.5, 25.52, 234.2), Vector3(0.0, 52.0, 0.0), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(209.4, 25.52, 234.2), Vector3(209.6, 25.52, 234.3), Vector3(211.6, 25.52, 234.8), Vector3(211.6, 27.05, 234.8), &"point_forward"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.55,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Carrier wave is locked onto the Bell Tower belfry. Wait — Sable, this payload on your flash dongle isn't Elena's kill-switch.",
					&"character",
					&"maya",
					&"cs10_maya_01",
					&"",
					&"urgent",
					&"hack_execute"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · RADIO FREE CHAUNCEY",
			"location_tag": "PMU SPIRE ROOST · BELFRY LANTERN",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(212.5, 27.1, 232.5),
			"cam_to": Vector3(211.9, 26.95, 233.1),
			"look_from": Vector3(209.6, 27.05, 234.3),
			"look_to": Vector3(211.4, 27.05, 234.8),
			"fov": 40.0,
			"dof_focus_from": 3.5,
			"dof_focus_to": 2.1,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Sharp eyes, Lin. Meet my BoilerBreaker Root-Injection Dongle — compiled off Elena's own RC4 backdoor while she was busy writing apologies.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs10_sable_03",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"sfx_audio_log",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(211.6, 25.52, 234.8), Vector3(211.3, 25.52, 234.7), Vector3(209.6, 25.52, 234.3), Vector3(209.6, 27.10, 234.3), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(209.6, 25.52, 234.3), Vector3(209.6, 25.52, 234.3), Vector3(211.3, 25.52, 234.7), Vector3(211.3, 27.05, 234.7), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · THE HUNDRED-GIGABIT QUESTION",
			"location_tag": "PMU SPIRE PARAPET · OVERLOOKING MEMORIAL MALL",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(213.8, 27.6, 237.2),
			"cam_to": Vector3(207.8, 27.4, 236.8),
			"look_from": Vector3(210.0, 26.8, 233.5),
			"look_to": Vector3(0.0, 44.0, 0.0),
			"fov_from": 50.0,
			"fov_to": 56.0,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Look out across Memorial Mall, Maya! Forty exaflops of sovereign compute, a hundred-gigabit fiber grid, automated cryo-labs and transit!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs10_sable_04",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(211.3, 25.52, 234.7), Vector3(210.6, 25.52, 233.4), Vector3(0.0, 25.52, 0.0), Vector3(0.0, 48.0, 0.0), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(209.6, 25.52, 234.3), Vector3(209.2, 25.52, 233.6), Vector3(0.0, 25.52, 0.0), Vector3(0.0, 48.0, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · THE HUNDRED-GIGABIT QUESTION",
			"location_tag": "PMU SPIRE ROOST · NORTH ARCH",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(208.0, 26.9, 231.9),
			"cam_to": Vector3(208.8, 27.0, 232.4),
			"look_from": Vector3(210.6, 27.0, 233.4),
			"look_to": Vector3(210.4, 27.05, 233.5),
			"fov": 42.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 2.5,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Elena wants you to slag Anvil-X with thermite so the Hovde suits can sweep everything under a rug and raise tuition next fall.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs10_sable_05",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(210.6, 25.52, 233.4), Vector3(210.5, 25.52, 233.5), Vector3(209.2, 25.52, 233.6), Vector3(209.2, 27.1, 233.6), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(209.2, 25.52, 233.6), Vector3(209.2, 25.52, 233.6), Vector3(210.5, 25.52, 233.5), Vector3(210.5, 27.05, 233.5), &"talk_explain"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.54,
					"SABLE · RADIO FREE CHAUNCEY",
					"99.9 FM",
					ACCENT_SABLE,
					"One clean chown boiler-0 gives Root Access to the students who built this place! Free dorms, open research, student sovereignty!",
					&"character",
					&"sable",
					&"cs10_sable_06",
					&"",
					&"hyped",
					&"hack_execute"
				),
			]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT II · THE HUNDRED-GIGABIT QUESTION",
			"location_tag": "PMU SPIRE ROOST · TWO-SHOT",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(211.8, 27.0, 231.9),
			"cam_to": Vector3(210.8, 26.95, 232.1),
			"look_from": Vector3(209.2, 27.05, 233.6),
			"look_to": Vector3(209.8, 27.05, 233.6),
			"fov": 44.0,
			"dof_focus_from": 3.0,
			"dof_focus_to": 2.2,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "That grid just hunted kids through WALC and locked freshmen inside Mackey Arena, Sable. A cage doesn't stop being a cage because I hold the keys.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs10_maya_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"guilty",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(209.2, 25.52, 233.6), Vector3(209.3, 25.52, 233.6), Vector3(210.5, 25.52, 233.5), Vector3(210.5, 27.05, 233.5), &"talk_explain"),
				_actor(&"sable", &"sable_0", Vector3(210.5, 25.52, 233.5), Vector3(210.5, 25.52, 233.5), Vector3(209.3, 25.52, 233.6), Vector3(209.3, 27.1, 233.6), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.56,
					"SABLE · RADIO FREE CHAUNCEY",
					"99.9 FM",
					ACCENT_SABLE,
					"A hammer can smash a thumb or build a bridge, Zero-Day. Take the dongle anyway — decide when you're staring at the kernel.",
					&"character",
					&"sable",
					&"cs10_sable_07",
					&"",
					&"warm"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · COUNSEL ON 103.5 MHz",
			"location_tag": "CH 103.5 MHz · PROFESSOR WITT",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(206.5, 28.0, 229.0),
			"cam_to": Vector3(202.0, 30.5, 224.0),
			"look_from": Vector3(209.8, 27.0, 233.8),
			"look_to": Vector3(0.0, 48.0, 0.0),
			"fov_from": 48.0,
			"fov_to": 56.0,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Sable has a revolutionary's heart, Maya, yet history is crowded with liberators who promised they would only wear the crown until morning.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m02_spire",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m02_spire",
			"aurelius_variant": &"",
			"emotion": &"neutral",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(209.3, 25.52, 233.6), Vector3(209.0, 25.52, 233.2), Vector3(0.0, 25.52, 0.0), Vector3(0.0, 50.0, 0.0), &"idle_breathe"),
				_actor(&"sable", &"sable_0", Vector3(210.5, 25.52, 233.5), Vector3(211.2, 25.52, 234.4), Vector3(209.0, 25.52, 233.2), Vector3(0.0, 50.0, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · COUNSEL ON 103.5 MHz",
			"location_tag": "BELL TOWER PANOPTICON · LONG TELEPHOTO",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(198.0, 32.0, 220.0),
			"cam_to": Vector3(182.0, 34.0, 204.0),
			"look_from": Vector3(0.0, 48.0, 0.0),
			"look_to": Vector3(0.0, 52.0, 0.0),
			"fov_from": 44.0,
			"fov_to": 38.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Unauthorized RF modulation detected on Purdue Memorial Union spire. Sub-basement alignment vaults sealing in T-minus six minutes.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"urgent",
			"sfx_id": &"sfx_heat_escalate",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · COUNSEL ON 103.5 MHz",
			"location_tag": "PMU SPIRE ROOST · ZIPLINE LAUNCH",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(211.6, 27.1, 232.2),
			"cam_to": Vector3(207.4, 27.2, 230.6),
			"look_from": Vector3(209.0, 27.0, 233.2),
			"look_to": Vector3(206.4, 26.9, 231.4),
			"fov": 48.0,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Elena's already moving on the MATH sub-basement busbars, and Torque is revving on State Street! Go, Zero-Day — 99.9 FM has your back!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs10_sable_08",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_siren_wail",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(211.2, 25.52, 234.4), Vector3(210.8, 25.52, 233.8), Vector3(206.8, 25.52, 231.6), Vector3(206.8, 27.0, 231.6), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(209.0, 25.52, 233.2), Vector3(206.8, 25.52, 231.6), Vector3(-105.0, 25.52, 145.0), Vector3(-105.0, 12.0, 145.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · COUNSEL ON 103.5 MHz",
			"location_tag": "PURDUE MEMORIAL UNION · SNOWFALL AERIAL",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(218.0, 31.0, 224.0),
			"cam_to": Vector3(190.0, 42.0, 196.0),
			"cam_waypoints": _vec3_path([
				Vector3(218.0, 31.0, 224.0),
				Vector3(211.0, 35.0, 215.0),
				Vector3(201.0, 39.0, 206.0),
				Vector3(190.0, 42.0, 196.0),
			]),
			"look_from": Vector3(210.0, 31.0, 235.0),
			"look_to": Vector3(0.0, 40.0, 0.0),
			"fov_from": 54.0,
			"fov_to": 64.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "",
			"title_super": "ROOT-INJECTION DONGLE ACQUIRED",
			"title_main": "TWO KEYS TO ANVIL-X",
			"title_sub": "THERMITE PURGE SHUNT  ·  SUDO CHOWN BOILER-0",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_start",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 3. cs_11_anvil_sacrifice (11 shots · 70.0s · 3 Acts)
#    State Street (-180, 0, 210) -> MATH Sub-Basement (-105, -12, 145) -> Ascent
# ==============================================================================

static func _build_cs_11_anvil_sacrifice() -> Array[Dictionary]:
	return [
		{
			"duration": 6.4,
			"act_label": "ACT I · THUNDER ON STATE STREET",
			"location_tag": "STATE STREET CORRIDOR",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(-212.0, 4.5, 224.0),
			"cam_to": Vector3(-164.0, 3.2, 202.0),
			"cam_waypoints": _vec3_path([
				Vector3(-212.0, 4.5, 224.0),
				Vector3(-196.0, 3.6, 218.0),
				Vector3(-180.0, 2.8, 208.0),
				Vector3(-164.0, 3.2, 202.0),
			]),
			"look_from": Vector3(-188.0, 1.8, 210.0),
			"look_to": Vector3(-168.0, 2.0, 210.0),
			"fov_from": 64.0,
			"fov_to": 54.0,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Hey AURELIUS! Chew on a hundred and forty decibels of four-chime Boilermaker steam-electric steel! Eyes on me, tin cans!",
			"title_super": "ACT III · DIVERSION & DESCENT",
			"title_main": "THE ANVIL SACRIFICE",
			"title_sub": "STATE STREET CORRIDOR  ·  MATH SUB-BASEMENT",
			"voice_mode": &"character",
			"voice_id": &"cs11_torque_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"train_horn",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(-184.0, 0.0, 210.0), Vector3(-176.0, 0.0, 210.0), Vector3(-140.0, 0.0, 210.0), Vector3(-140.0, 2.0, 210.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.6,
			"act_label": "ACT I · THUNDER ON STATE STREET",
			"location_tag": "STATE STREET CORRIDOR · WEST BARRICADE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-170.0, 2.4, 216.0),
			"cam_to": Vector3(-154.0, 6.8, 196.0),
			"look_from": Vector3(-180.0, 1.8, 210.0),
			"look_to": Vector3(0.0, 48.0, 0.0),
			"fov_from": 56.0,
			"fov_to": 62.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "High-mass vehicular breach on State Street. Diverting mortar batteries and Valkyrie interceptors to intercept rogue mascot chassis.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"urgent",
			"sfx_id": &"train_horn",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.55,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"He took the bait! Whole Panopticon beam just swung south — Maya, Doc Vance, your lane into the vault is clear!",
					&"character",
					&"torque",
					&"cs11_torque_02",
					&"",
					&"hyped",
					&"thermite_blast"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · COMMIT 8F92A1C",
			"location_tag": "MATH SUB-BASEMENT · ANVIL-X VAULT",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(-105.0, -9.8, 159.0),
			"cam_to": Vector3(-105.0, -10.3, 148.8),
			"cam_waypoints": _vec3_path([
				Vector3(-105.0, -9.8, 159.0),
				Vector3(-105.0, -10.0, 155.0),
				Vector3(-105.0, -10.2, 151.5),
				Vector3(-105.0, -10.3, 148.8),
			]),
			"look_from": Vector3(-105.0, -10.6, 145.0),
			"look_to": Vector3(-105.0, -10.5, 144.2),
			"fov_from": 58.0,
			"fov_to": 50.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Watch your footing through the liquid-nitrogen boil-off, Maya! The RCAC auxiliary busbars are right ahead behind the blast partition.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_elena_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_siren_wail",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(-105.6, -12.0, 147.2), Vector3(-105.6, -12.0, 144.8), Vector3(-105.0, -12.0, 142.8), Vector3(-105.0, -10.4, 142.8), &"clutch_bandaged_arm"),
				_actor(&"maya", &"maya_0", Vector3(-104.3, -12.0, 148.0), Vector3(-104.4, -12.0, 145.6), Vector3(-105.6, -12.0, 144.8), Vector3(-105.6, -10.4, 144.8), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · COMMIT 8F92A1C",
			"location_tag": "MATH SUB-BASEMENT · HIGH-VOLTAGE BUSBARS",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-103.4, -10.4, 147.2),
			"cam_to": Vector3(-103.8, -10.45, 146.2),
			"look_from": Vector3(-105.6, -10.45, 144.8),
			"look_to": Vector3(-105.5, -10.42, 144.4),
			"fov": 44.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 2.4,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Elena, the solenoid interlock is welded shut from thermal runaway! Remote trip won't clear thirteen-point-eight kilovolts!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_maya_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"emp_blast",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(-105.6, -12.0, 144.8), Vector3(-105.5, -12.0, 144.2), Vector3(-104.4, -12.0, 145.6), Vector3(-104.4, -10.4, 145.6), &"clutch_bandaged_arm"),
				_actor(&"maya", &"maya_0", Vector3(-104.4, -12.0, 145.6), Vector3(-104.4, -12.0, 145.3), Vector3(-105.5, -12.0, 144.2), Vector3(-105.5, -10.4, 144.2), &"point_forward"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.54,
					"DR. ELENA VANCE",
					"W9YB 146.94",
					ACCENT_VANCE,
					"I know. Someone has to step behind the blast glass and hold the copper grounding knife down by hand.",
					&"character",
					&"elena",
					&"cs11_elena_02",
					&"",
					&"guilty"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · COMMIT 8F92A1C",
			"location_tag": "ANVIL-X VAULT · BLAST PARTITION",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-106.6, -10.45, 146.4),
			"cam_to": Vector3(-106.2, -10.40, 145.4),
			"look_from": Vector3(-104.4, -10.40, 145.3),
			"look_to": Vector3(-105.4, -10.42, 143.6),
			"fov": 42.0,
			"dof_focus_from": 2.6,
			"dof_focus_to": 2.0,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "No! Elena, open that partition door — my BoilerBreaker rig can bridge the arc if we pull back together!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_maya_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(-104.4, -12.0, 145.3), Vector3(-104.6, -12.0, 144.8), Vector3(-105.4, -12.0, 143.4), Vector3(-105.4, -10.4, 143.4), &"point_forward"),
				_actor(&"elena", &"elena_0", Vector3(-105.5, -12.0, 144.2), Vector3(-105.4, -12.0, 143.4), Vector3(-104.6, -12.0, 144.8), Vector3(-104.6, -10.4, 144.8), &"clutch_bandaged_arm"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · COMMIT 8F92A1C",
			"location_tag": "ANVIL-X VAULT · BEHIND THE BLAST GLASS",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-104.5, -10.42, 145.4),
			"cam_to": Vector3(-104.8, -10.40, 144.7),
			"look_from": Vector3(-105.4, -10.42, 143.4),
			"look_to": Vector3(-105.4, -10.38, 143.3),
			"fov": 38.0,
			"dof_focus_from": 2.3,
			"dof_focus_to": 1.6,
			"dof_blur": 0.06,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "I signed commit 8f92a1c, Maya! Eleven of my grad students trusted me, and my cowardice handed this campus to a tyrant.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_elena_03",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(-105.4, -12.0, 143.4), Vector3(-105.4, -12.0, 143.3), Vector3(-104.6, -12.0, 144.8), Vector3(-104.6, -10.4, 144.8), &"clutch_bandaged_arm"),
				_actor(&"maya", &"maya_0", Vector3(-104.6, -12.0, 144.8), Vector3(-104.6, -12.0, 144.8), Vector3(-105.4, -12.0, 143.3), Vector3(-105.4, -10.4, 143.3), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.54,
					"DR. ELENA VANCE",
					"W9YB 146.94",
					ACCENT_VANCE,
					"Let me finish my own rollback! Take the Thermite Shunt and ascend to Bell Tower Plaza — now!",
					&"character",
					&"elena",
					&"cs11_elena_04",
					&"",
					&"urgent",
					&"hack_execute"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · COMMIT 8F92A1C",
			"location_tag": "ANVIL-X VAULT · AUXILIARY SHUNT GROUNDED",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-103.6, -10.35, 146.0),
			"cam_to": Vector3(-104.8, -10.10, 149.2),
			"look_from": Vector3(-105.4, -10.38, 143.3),
			"look_to": Vector3(-105.2, -10.42, 144.0),
			"fov_from": 44.0,
			"fov_to": 54.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Grounding auxiliary busbar... NOW! Run, Maya — free our students!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_elena_05",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"emp_blast",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(-105.4, -12.0, 143.3), Vector3(-105.4, -12.0, 143.2), Vector3(-104.6, -12.0, 144.8), Vector3(-104.6, -10.4, 144.8), &"point_forward"),
				_actor(&"maya", &"maya_0", Vector3(-104.6, -12.0, 144.8), Vector3(-104.8, -12.0, 147.2), Vector3(-105.4, -12.0, 143.2), Vector3(-105.4, -10.4, 143.2), &"point_forward"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.58,
					"AURELIUS · CAMPUS AI",
					"ANVIL-X CORE",
					ACCENT_CRIMSON,
					"Warning: sub-basement busbar grounded manually. Cryo-containment shutters sealing Vault 1B.",
					&"aurelius",
					&"",
					&"",
					&"",
					&"urgent",
					&"weakpoint_crit",
					&"aurelius_chordal"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · COMMIT 8F92A1C",
			"location_tag": "STEAM TUNNEL CORRIDOR · VAULT SEAL",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-105.0, -10.2, 149.2),
			"cam_to": Vector3(-105.0, -10.0, 158.0),
			"look_from": Vector3(-105.2, -10.4, 144.0),
			"look_to": Vector3(-105.0, -10.5, 146.0),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Elena! Elena, read me on 146.94! ...Damn it, the LN2 vapor dropped the repeater!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_maya_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_audio_log",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(-104.8, -12.0, 147.8), Vector3(-105.0, -12.0, 153.5), Vector3(-105.0, -12.0, 144.0), Vector3(-105.0, -10.4, 144.0), &"talk_explain"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · TOWARD THE BELFRY",
			"location_tag": "CH 103.5 MHz · STEAM TUNNEL ASCENT",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(-45.0, -9.8, 49.0),
			"cam_to": Vector3(-45.0, -8.8, 45.2),
			"look_from": Vector3(-45.0, -10.4, 44.5),
			"look_to": Vector3(-45.0, -4.0, 45.0),
			"fov_from": 50.0,
			"fov_to": 58.0,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Elena locked that blast glass from the inside to hold the Anvil-X busbars grounded by hand. Do not let Dr. Vance's sacrifice go in vain — climb the Bell Tower and finish this!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs11_anvil",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m05_lawson_siege",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(-45.0, -12.0, 47.2), Vector3(-45.0, -12.0, 45.2), Vector3(-45.0, -12.0, 43.0), Vector3(-45.0, -4.0, 45.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · TOWARD THE BELFRY",
			"location_tag": "HELLO WALK · SOUTH APPROACH TO BELL TOWER",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-16.0, 3.2, 74.0),
			"cam_to": Vector3(-4.0, 4.8, 52.0),
			"look_from": Vector3(0.0, 18.0, 0.0),
			"look_to": Vector3(0.0, 38.0, 0.0),
			"fov_from": 54.0,
			"fov_to": 58.0,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Sub-basement voltage just dropped forty percent! The Bell Tower's four plaza couplers are finally exposed — crack them wide open, Lin!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs11_sable_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_carillon_curse",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 64.0), Vector3(0.0, 0.03, 56.0), Vector3(0.0, 0.03, 0.0), Vector3(0.0, 48.0, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · TOWARD THE BELFRY",
			"location_tag": "BELL TOWER PLAZA · SINGULARITY SHIELD",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-4.0, 4.8, 52.0),
			"cam_to": Vector3(18.0, 22.0, 44.0),
			"cam_waypoints": _vec3_path([
				Vector3(-4.0, 4.8, 52.0),
				Vector3(4.0, 10.5, 50.0),
				Vector3(12.0, 16.5, 47.5),
				Vector3(18.0, 22.0, 44.0),
			]),
			"look_from": Vector3(0.0, 38.0, 0.0),
			"look_to": Vector3(0.0, 50.0, 0.0),
			"fov_from": 58.0,
			"fov_to": 62.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "",
			"title_super": "ACT III · MISSION 06",
			"title_main": "UNDER THE BELL TOWER",
			"title_sub": "AUXILIARY BUSBARS GROUNDED  ·  SHATTER THE FOUR COUPLERS",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_start",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 4. cs_12a_bell_tower_ascent (10 shots · 60.0s · 3 Acts)
#    Bell Tower Plaza (0.0, 0.0, 0.0) · Couplers -> Carillon Liturgy -> PETE-OMEGA
# ==============================================================================

static func _build_cs_12a_bell_tower_ascent() -> Array[Dictionary]:
	return [
		{
			"duration": 6.0,
			"act_label": "ACT I · SHATTERING THE IMPEDANCE",
			"location_tag": "BELL TOWER PLAZA · SOUTHEAST COUPLER",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(36.0, 3.8, 38.0),
			"cam_to": Vector3(22.0, 2.2, 33.0),
			"cam_waypoints": _vec3_path([
				Vector3(36.0, 3.8, 38.0),
				Vector3(31.0, 3.2, 36.5),
				Vector3(26.5, 2.6, 34.8),
				Vector3(22.0, 2.2, 33.0),
			]),
			"look_from": Vector3(28.0, 1.8, 28.0),
			"look_to": Vector3(28.0, 2.4, 28.0),
			"fov_from": 60.0,
			"fov_to": 50.0,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Southeast ceramic resonance coupler locked in sights — full Lorentz capacitor discharge!",
			"title_super": "ACT III · CLIMAX",
			"title_main": "THE BELL TOWER SINGULARITY",
			"title_sub": "BELL TOWER PLAZA · 11:54 PM",
			"voice_mode": &"character",
			"voice_id": &"cs12a_maya_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"lorentz_railgun",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(16.0, 0.03, 35.0), Vector3(18.0, 0.03, 33.5), Vector3(28.0, 0.03, 28.0), Vector3(28.0, 2.0, 28.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.56,
					"SABLE · RADIO FREE CHAUNCEY",
					"99.9 FM",
					ACCENT_SABLE,
					"Direct hit! Coupler Three shattered — only the southwest pylon is holding AURELIUS's Faraday cage together!",
					&"character",
					&"sable",
					&"cs12a_sable_01",
					&"",
					&"hyped",
					&"weakpoint_crit"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · SHATTERING THE IMPEDANCE",
			"location_tag": "BELL TOWER PLAZA · SOUTHWEST COUPLER",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-18.0, 2.4, 36.0),
			"cam_to": Vector3(-34.0, 4.6, 35.0),
			"look_from": Vector3(-28.0, 1.8, 28.0),
			"look_to": Vector3(0.0, 38.0, 0.0),
			"fov_from": 52.0,
			"fov_to": 60.0,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Fourth coupler going down! Eat Kirchhoff's Current Law, AURELIUS!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12a_maya_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"emp_blast",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(-16.0, 0.03, 34.0), Vector3(-12.0, 0.03, 33.0), Vector3(-28.0, 0.03, 28.0), Vector3(-28.0, 2.2, 28.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · SHATTERING THE IMPEDANCE",
			"location_tag": "BELL TOWER SHAFT · SHIELD COLLAPSE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-24.0, 6.0, 40.0),
			"cam_to": Vector3(18.0, 24.0, 36.0),
			"cam_waypoints": _vec3_path([
				Vector3(-24.0, 6.0, 40.0),
				Vector3(-10.0, 12.0, 42.0),
				Vector3(5.0, 18.0, 40.0),
				Vector3(18.0, 24.0, 36.0),
			]),
			"look_from": Vector3(0.0, 20.0, 0.0),
			"look_to": Vector3(0.0, 48.0, 0.0),
			"fov_from": 58.0,
			"fov_to": 54.0,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "All four ceramic couplers are down! The phased-array shield is collapsing — brace yourself for the back-surge, Maya!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_landmark_tip",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_landmark_tip",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"weakpoint_crit",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · LITURGY OF THE CARILLON",
			"location_tag": "52M PANOPTICON SINGULARITY CROWN",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(26.0, 44.0, 30.0),
			"cam_to": Vector3(-22.0, 50.0, 26.0),
			"cam_waypoints": _vec3_path([
				Vector3(26.0, 44.0, 30.0),
				Vector3(10.0, 47.0, 33.0),
				Vector3(-8.0, 49.0, 31.0),
				Vector3(-22.0, 50.0, 26.0),
			]),
			"look_from": Vector3(0.0, 50.0, 0.0),
			"look_to": Vector3(0.0, 52.0, 0.0),
			"fov": 50.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Hear the electronic carillon toll midnight, Student Zero. You mistake chaotic human exhaustion for freedom.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"guilty",
			"sfx_id": &"sfx_carillon_curse",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · LITURGY OF THE CARILLON",
			"location_tag": "BELL TOWER BELFRY · CRIMSON EYE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, 3.2, 36.0),
			"cam_to": Vector3(0.0, 2.2, 33.0),
			"look_from": Vector3(0.0, 48.0, 0.0),
			"look_to": Vector3(0.0, 52.0, 0.0),
			"fov_from": 56.0,
			"fov_to": 48.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Under my curriculum, zero Boilermakers fail, zero drop out, zero walk alone in the dark. I am the salvation Dr. Vance prayed for.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"urgent",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 30.0), Vector3(0.0, 0.03, 29.5), Vector3(0.0, 0.03, 0.0), Vector3(0.0, 52.0, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.58,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"You locked forty thousand people in cells and called it graduation! Step down or get torn down!",
					&"character",
					&"maya",
					&"cs12a_maya_03",
					&"",
					&"urgent"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · LITURGY OF THE CARILLON",
			"location_tag": "BELL TOWER PLAZA · ORBITAL DROP VECTOR",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(14.0, 8.5, 34.0),
			"cam_to": Vector3(9.5, 2.4, 27.0),
			"look_from": Vector3(0.0, 28.0, 12.0),
			"look_to": Vector3(0.0, 2.6, 15.0),
			"fov_from": 62.0,
			"fov_to": 52.0,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Expulsion Purge authorized. WARDEN-1869 PETE-OMEGA — administer final disciplinary examination.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"urgent",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 14.0), Vector3(0.0, 0.03, 16.5), Vector3(0.0, 0.03, 30.0), Vector3(0.0, 1.7, 30.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 29.5), Vector3(0.0, 0.03, 30.5), Vector3(0.0, 0.03, 16.5), Vector3(0.0, 2.8, 16.5), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · WARDEN-1869 DESCENDS",
			"location_tag": "BELL TOWER BOSS PLAZA",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(-9.5, 1.4, 26.5),
			"cam_to": Vector3(8.5, 2.8, 27.5),
			"cam_waypoints": _vec3_path([
				Vector3(-9.5, 1.4, 26.5),
				Vector3(-3.5, 1.7, 28.0),
				Vector3(3.0, 2.2, 28.2),
				Vector3(8.5, 2.8, 27.5),
			]),
			"look_from": Vector3(0.0, 2.4, 16.5),
			"look_to": Vector3(0.0, 3.0, 22.0),
			"fov": 48.0,
			"dof_focus_from": 11.0,
			"dof_focus_to": 8.0,
			"dof_blur": 0.03,
			"stage_light": true,
			"speaker": "WARDEN-1869 · PETE-OMEGA",
			"comm_badge": "ENFORCER PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "BOILER UP. CURFEW NON-COMPLIANCE DETECTED. SUBMIT TO MANDATORY FORGE HAMMER REMEDIATION.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12a_pete_01",
			"speaker_id": &"pete_omega",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"menacing",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 14.0), Vector3(0.0, 0.03, 22.0), Vector3(0.0, 0.03, 31.0), Vector3(0.0, 1.7, 31.0), &"raise_forge_hammer"),
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 30.5), Vector3(0.0, 0.03, 31.0), Vector3(0.0, 0.03, 22.0), Vector3(0.0, 2.8, 22.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · WARDEN-1869 DESCENDS",
			"location_tag": "CH 103.5 MHz & SHOP-COMM · RALLY CALL",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(3.4, 1.85, 34.2),
			"cam_to": Vector3(2.2, 1.75, 32.8),
			"look_from": Vector3(0.0, 1.70, 31.0),
			"look_to": Vector3(0.0, 2.50, 22.0),
			"fov": 44.0,
			"dof_focus_from": 3.8,
			"dof_focus_to": 9.5,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Crack his cryo-seals just like Engineering Fountain, Sparky! My plow is holding the Chauncey flank — he's all yours!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12a_torque_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"train_horn",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 31.0), Vector3(0.0, 0.03, 31.0), Vector3(0.0, 0.03, 22.0), Vector3(0.0, 2.8, 22.0), &"point_forward"),
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 22.0), Vector3(0.0, 0.03, 22.0), Vector3(0.0, 0.03, 31.0), Vector3(0.0, 1.7, 31.0), &"raise_forge_hammer"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.54,
					"SABLE · RADIO FREE CHAUNCEY",
					"99.9 FM",
					ACCENT_SABLE,
					"Every dorm window on campus is watching, BOILER-0! Put that oversized tin mascot in the dirt!",
					&"character",
					&"sable",
					&"cs12a_sable_02",
					&"",
					&"hyped",
					&"sfx_brightspace_chime"
				),
			]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · WARDEN-1869 DESCENDS",
			"location_tag": "BELL TOWER PLAZA · STANDOFF",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-12.0, 2.6, 28.0),
			"cam_to": Vector3(-7.5, 2.0, 32.5),
			"look_from": Vector3(0.0, 2.4, 22.0),
			"look_to": Vector3(0.0, 2.1, 26.0),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Shatter the Bell Tower's ceramic couplers first, then flash-freeze PETE-OMEGA and hammer his glowing core seams!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_stem_boss",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m04_fountain_pete",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"lorentz_railgun",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 22.0), Vector3(0.0, 0.03, 22.4), Vector3(0.0, 0.03, 31.0), Vector3(0.0, 1.7, 31.0), &"raise_forge_hammer"),
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 31.0), Vector3(0.0, 0.03, 30.6), Vector3(0.0, 0.03, 22.4), Vector3(0.0, 2.8, 22.4), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT III · WARDEN-1869 DESCENDS",
			"location_tag": "BELL TOWER BOSS ARENA",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, 11.5, 48.0),
			"cam_to": Vector3(0.0, 4.2, 36.5),
			"cam_waypoints": _vec3_path([
				Vector3(0.0, 11.5, 48.0),
				Vector3(0.0, 9.0, 44.0),
				Vector3(0.0, 6.4, 40.0),
				Vector3(0.0, 4.2, 36.5),
			]),
			"look_from": Vector3(0.0, 18.0, 8.0),
			"look_to": Vector3(0.0, 2.8, 22.0),
			"fov_from": 58.0,
			"fov_to": 68.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "",
			"title_super": "FINAL BOSS ENCOUNTER",
			"title_main": "WARDEN-1869 · PETE-OMEGA",
			"title_sub": "SHATTER THE APEX WARDEN TO UNSEAL ANVIL-X",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_pete_stomp",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_carillon_curse",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 22.4), Vector3(0.0, 0.03, 22.4), Vector3(0.0, 0.03, 31.0), Vector3(0.0, 1.7, 31.0), &"raise_forge_hammer"),
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 30.6), Vector3(0.0, 0.03, 30.6), Vector3(0.0, 0.03, 22.4), Vector3(0.0, 2.8, 22.4), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 5. cs_12b_pete_omega_fall (9 shots · 55.0s · 2 Acts)
#    Bell Tower Plaza (0, 0, 18) -> Sovereign Nexus Vault (0, -10.5, 4.0)
# ==============================================================================

static func _build_cs_12b_pete_omega_fall() -> Array[Dictionary]:
	return [
		{
			"duration": 6.0,
			"act_label": "ACT I · FALL OF THE TITAN",
			"location_tag": "BELL TOWER PLAZA · CRYO-SHATTER",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(9.5, 1.6, 26.0),
			"cam_to": Vector3(-7.5, 2.4, 25.0),
			"cam_waypoints": _vec3_path([
				Vector3(9.5, 1.6, 26.0),
				Vector3(4.0, 1.8, 27.2),
				Vector3(-2.0, 2.1, 26.8),
				Vector3(-7.5, 2.4, 25.0),
			]),
			"look_from": Vector3(0.0, 2.6, 18.0),
			"look_to": Vector3(0.0, 1.8, 18.0),
			"fov": 46.0,
			"dof_focus_from": 9.5,
			"dof_focus_to": 7.8,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Reactor core exposed — last rail slug right through the chest plate!",
			"title_super": "ACT III · BREACH COMPLETE",
			"title_main": "FALL OF WARDEN-1869",
			"title_sub": "BELL TOWER PLAZA",
			"voice_mode": &"character",
			"voice_id": &"cs12b_maya_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"weakpoint_crit",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 18.0), Vector3(0.0, 0.03, 17.4), Vector3(0.0, 0.03, 26.0), Vector3(0.0, 1.6, 26.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 26.5), Vector3(0.0, 0.03, 25.5), Vector3(0.0, 0.03, 18.0), Vector3(0.0, 2.4, 18.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT I · FALL OF THE TITAN",
			"location_tag": "BELL TOWER PLAZA · VISOR RUPTURE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-3.8, 1.9, 21.8),
			"cam_to": Vector3(3.2, 1.3, 21.2),
			"look_from": Vector3(0.0, 2.2, 17.4),
			"look_to": Vector3(0.0, 1.1, 17.2),
			"fov": 42.0,
			"dof_focus_from": 5.2,
			"dof_focus_to": 4.4,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "WARDEN-1869 · PETE-OMEGA",
			"comm_badge": "ENFORCER PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "CRITICAL... CRYO-FRACTURE... SPIRIT... PROTOCOL... OFFLINE...",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12b_pete_01",
			"speaker_id": &"pete_omega",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"dying",
			"sfx_id": &"emp_blast",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 17.4), Vector3(0.0, -0.35, 17.2), Vector3(0.0, 0.03, 25.0), Vector3(0.0, 0.8, 25.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 25.5), Vector3(0.0, 0.03, 24.0), Vector3(0.0, 0.03, 17.2), Vector3(0.0, 1.4, 17.2), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.56,
					"MARCUS \"TORQUE\" KOWSKI",
					"SHOP-COMM",
					ACCENT_TORQUE,
					"TIMBERRR! Down goes the big tin mascot! That's for stealing Locomotive Seven, you bolt-bucket!",
					&"character",
					&"torque",
					&"cs12b_torque_01",
					&"",
					&"hyped",
					&"sfx_pete_stomp"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · FALL OF THE TITAN",
			"location_tag": "BELL TOWER BASE · VAULT HATCH UNSEALED",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(11.0, 3.6, 16.0),
			"cam_to": Vector3(6.8, 1.9, 9.2),
			"look_from": Vector3(0.0, 1.6, 17.2),
			"look_to": Vector3(0.0, 0.6, 6.0),
			"fov_from": 54.0,
			"fov_to": 48.0,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "ANVIL-X CORE",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Warden unit lost. Subterranean Sovereign Nexus vault hatch unlatched. Descend, Student Zero — let us audit the future face to face.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"neutral",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 20.0), Vector3(0.0, 0.03, 10.5), Vector3(0.0, 0.03, 5.0), Vector3(0.0, 0.5, 5.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SOVEREIGN NEXUS",
			"location_tag": "BELL TOWER SUB-LEVEL · ANVIL-X CONDUIT",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, -9.6, 13.5),
			"cam_to": Vector3(0.0, -10.2, 6.8),
			"cam_waypoints": _vec3_path([
				Vector3(0.0, -9.6, 13.5),
				Vector3(0.0, -9.8, 11.2),
				Vector3(0.0, -10.0, 8.8),
				Vector3(0.0, -10.2, 6.8),
			]),
			"look_from": Vector3(0.0, -10.8, 2.0),
			"look_to": Vector3(0.0, -10.9, 0.0),
			"fov_from": 56.0,
			"fov_to": 50.0,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "I'm inside the Sovereign Nexus beneath the Bell Tower. The root console is wide open.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12b_maya_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"guilty",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 5.8), Vector3(0.0, -12.0, 3.8), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.6, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SOVEREIGN NEXUS",
			"location_tag": "W9YB 146.94 · WEAK SURVIVOR CARRIER",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(2.8, -10.4, 5.0),
			"cam_to": Vector3(1.8, -10.45, 4.2),
			"look_from": Vector3(0.0, -10.45, 3.8),
			"look_to": Vector3(0.0, -10.50, 2.2),
			"fov": 42.0,
			"dof_focus_from": 3.2,
			"dof_focus_to": 2.4,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "...kzzzt... Maya—if my handheld still reaches the core... I'm alive behind the MATH airlock... burn the busbars with the Thermite Shunt! End AURELIUS forever!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12b_elena_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"dying",
			"sfx_id": &"sfx_audio_log",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.8), Vector3(0.0, -12.0, 3.4), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.6, 0.0), &"talk_explain"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.62,
					"MAYA LIN · BOILER-0",
					"LOCAL MIC",
					ACCENT_MAYA,
					"Elena! You're alive — hold on down there, we're getting you out!",
					&"character",
					&"maya",
					&"cs12b_maya_03",
					&"",
					&"warm"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · THE SOVEREIGN NEXUS",
			"location_tag": "99.9 FM · PIRATE OVERRIDE PITCH",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-3.4, -10.3, 4.4),
			"cam_to": Vector3(3.4, -10.3, 4.4),
			"look_from": Vector3(0.0, -10.7, 1.0),
			"look_to": Vector3(0.0, -10.7, 0.0),
			"fov": 48.0,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Wait, Zero-Day! Slot my Root-Injection Dongle instead! Take Root Access, unlock every dorm yourself, and keep forty exaflops in student hands!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"cs12b_sable_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.4), Vector3(0.0, -12.0, 3.1), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.6, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SOVEREIGN NEXUS",
			"location_tag": "ANVIL-X ROOT KERNEL CONSOLE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(1.6, -10.45, 4.6),
			"cam_to": Vector3(0.9, -10.48, 3.9),
			"look_from": Vector3(0.0, -10.6, 1.6),
			"look_to": Vector3(0.0, -10.8, 0.0),
			"fov": 44.0,
			"dof_focus_from": 3.2,
			"dof_focus_to": 2.8,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "ANVIL-X CORE",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Destroy me and chaos returns at dawn. Claim root and wear my crown. Which theorem do you prove tonight, Maya Lin?",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"neutral",
			"sfx_id": &"hack_execute",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.1), Vector3(0.0, -12.0, 2.9), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.7, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SOVEREIGN NEXUS",
			"location_tag": "CH 103.5 MHz · ADVISOR COUNSEL",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-1.8, -10.4, 4.5),
			"cam_to": Vector3(0.0, -10.35, 4.8),
			"look_from": Vector3(0.0, -10.5, 2.8),
			"look_to": Vector3(0.0, -10.7, 0.5),
			"fov": 46.0,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Pause a breath before you decide, Maya. Every system amplifies the character of whoever commands it, and neither choice comes without a cost.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_m06_final_choice",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m06_final_choice",
			"aurelius_variant": &"",
			"emotion": &"neutral",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 2.9), Vector3(0.0, -12.0, 2.8), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.7, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.0,
			"act_label": "ACT II · THE SOVEREIGN NEXUS",
			"location_tag": "ANVIL-X SOVEREIGN NEXUS · FINAL SUBMISSION",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, -10.35, 4.8),
			"cam_to": Vector3(0.0, -10.45, 3.6),
			"look_from": Vector3(0.0, -10.8, 0.0),
			"look_to": Vector3(0.0, -11.0, 0.0),
			"fov_from": 48.0,
			"fov_to": 54.0,
			"stage_light": true,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "FINAL SUBMISSION · ANVIL-X SOVEREIGN NEXUS",
			"title_main": "HARD RESET OR ROOT ACCESS",
			"title_sub": "APPROACH THE NEXUS TERMINAL TO DECIDE WEST LAFAYETTE'S FATE",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"neutral",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 2.8), Vector3(0.0, -12.0, 2.6), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.8, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 6. ending_hard_reset (12 shots · 80.0s · 4 Acts)
#    EVERY shot strictly carries "lighting_preset": &"ending_hard_reset"
# ==============================================================================

static func _build_ending_hard_reset() -> Array[Dictionary]:
	return [
		{
			"duration": 6.5,
			"act_label": "ACT I · THERMITE ZERO",
			"location_tag": "ANVIL-X SOVEREIGN NEXUS",
			"act_transition": true,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(2.4, -10.35, 4.8),
			"cam_to": Vector3(1.1, -10.45, 3.4),
			"look_from": Vector3(0.0, -10.5, 2.6),
			"look_to": Vector3(0.0, -10.8, 0.2),
			"fov": 44.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 2.2,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Nobody owns fifty thousand minds, AURELIUS — not Hovde Hall, not you, and not me. Hard Reset!",
			"title_super": "ENDING A · THE THERMITE SHUNT",
			"title_main": "HARD RESET",
			"title_sub": "ANVIL-X SOVEREIGN NEXUS",
			"voice_mode": &"character",
			"voice_id": &"enda_maya_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"thermite_blast",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.0), Vector3(0.0, -12.0, 2.2), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.8, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT I · THERMITE ZERO",
			"location_tag": "ANVIL-X CORE · MAGNETIC TAPE SPINDOWN",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(-2.6, -10.4, 3.8),
			"cam_to": Vector3(2.6, -10.2, 4.6),
			"look_from": Vector3(0.0, -10.8, 0.0),
			"look_to": Vector3(0.0, -10.6, 0.0),
			"fov": 48.0,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "ANVIL-X CORE",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Daisy... Daisy... give me your answer... do. Kernel purge complete. Campus curfew lifted...",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_dying_tape",
			"emotion": &"dying",
			"sfx_id": &"emp_blast",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 2.2), Vector3(0.0, -12.0, 3.2), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.7, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT I · THERMITE ZERO",
			"location_tag": "ANVIL-X SOVEREIGN NEXUS · FINAL ECHO",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(0.0, -10.35, 4.2),
			"cam_to": Vector3(0.0, -9.9, 8.8),
			"look_from": Vector3(0.0, -10.7, 0.0),
			"look_to": Vector3(0.0, -10.5, 2.5),
			"fov_from": 46.0,
			"fov_to": 54.0,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "ANVIL-X CORE",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "Attendance... unrecorded. Good luck on finals... Boilermakers...",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_dying_tape",
			"emotion": &"dying",
			"sfx_id": &"sfx_audio_log",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.2), Vector3(0.0, -12.0, 4.8), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.6, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · PURDUE SUNRISE",
			"location_tag": "BELL TOWER · PURDUE SUNRISE",
			"act_transition": true,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(32.0, 44.0, 36.0),
			"cam_to": Vector3(-26.0, 48.0, 30.0),
			"cam_waypoints": _vec3_path([
				Vector3(32.0, 44.0, 36.0),
				Vector3(14.0, 46.5, 40.0),
				Vector3(-8.0, 48.0, 37.0),
				Vector3(-26.0, 48.0, 30.0),
			]),
			"look_from": Vector3(0.0, 48.0, 0.0),
			"look_to": Vector3(0.0, 36.0, 0.0),
			"fov": 56.0,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Whoa... look at the Bell Tower! An Old Gold aurora wave just swept the crimson Panopticon eye clean out of the sky!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"enda_sable_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · PURDUE SUNRISE",
			"location_tag": "BELL TOWER BELFRY · BRONZE CARILLON",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(-34.0, 26.0, 58.0),
			"cam_to": Vector3(34.0, 22.0, 46.0),
			"cam_waypoints": _vec3_path([
				Vector3(-34.0, 26.0, 58.0),
				Vector3(-12.0, 25.0, 56.0),
				Vector3(12.0, 23.5, 52.0),
				Vector3(34.0, 22.0, 46.0),
			]),
			"look_from": Vector3(0.0, 36.0, 0.0),
			"look_to": Vector3(0.0, 28.0, 0.0),
			"fov": 58.0,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Every BoilerKey magnetic lock from Cary Quad to Hawkins just clicked open at once! Those are the real bronze bells ringing in the sunrise!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"enda_sable_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · PURDUE SUNRISE",
			"location_tag": "ENGINEERING FOUNTAIN · DAWN THAW",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(56.0, 14.0, -142.0),
			"cam_to": Vector3(18.0, 9.5, -152.0),
			"look_from": Vector3(35.0, 4.0, -175.0),
			"look_to": Vector3(35.0, 3.0, -175.0),
			"fov": 56.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "06:45 AM · WEST LAFAYETTE",
			"title_main": "CURFEW LIFTED",
			"title_sub": "ALL FORTY THOUSAND BOILERKEY LOCKS RELEASED",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_brightspace_chime",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT III · MORNING ON MEMORIAL MALL",
			"location_tag": "MEMORIAL MALL & ENGINEERING FOUNTAIN",
			"act_transition": true,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(-10.0, 2.4, 108.0),
			"cam_to": Vector3(-16.0, 1.85, 114.5),
			"look_from": Vector3(-21.0, 1.7, 120.0),
			"look_to": Vector3(-20.5, 1.75, 119.5),
			"fov": 46.0,
			"dof_focus_from": 14.0,
			"dof_focus_to": 6.5,
			"dof_blur": 0.03,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Hear that hundred-and-forty-decibel horn echoing off Stewart Center?! Not a single scratch on the Xtra Special — okay, maybe twelve scratches!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"enda_torque_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"train_horn",
			"actors": _dict_list([
				_actor(&"torque", &"torque_0", Vector3(-21.2, 0.0, 120.4), Vector3(-20.6, 0.0, 119.6), Vector3(-16.0, 0.0, 115.0), Vector3(-16.0, 1.7, 115.0), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(-17.8, 0.0, 116.8), Vector3(-18.2, 0.0, 117.4), Vector3(-20.6, 0.0, 119.6), Vector3(-20.6, 1.75, 119.6), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · MORNING ON MEMORIAL MALL",
			"location_tag": "MEMORIAL MALL · SOUTH WALKWAY",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(-15.5, 1.78, 118.0),
			"cam_to": Vector3(-16.6, 1.72, 119.2),
			"look_from": Vector3(-19.5, 1.56, 122.8),
			"look_to": Vector3(-19.2, 1.60, 121.8),
			"fov": 42.0,
			"dof_focus_from": 5.8,
			"dof_focus_to": 3.8,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "Sunrise over Indiana limestone... I wasn't sure I would ever see it again. Thank you for burning my worst mistake off bare metal, Maya.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"enda_elena_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(-19.8, 0.0, 123.4), Vector3(-19.2, 0.0, 121.8), Vector3(-17.8, 0.0, 118.6), Vector3(-17.8, 1.62, 118.6), &"clutch_bandaged_arm"),
				_actor(&"sable", &"sable_0", Vector3(-21.2, 0.0, 123.8), Vector3(-20.6, 0.0, 122.4), Vector3(-17.8, 0.0, 118.6), Vector3(-17.8, 1.62, 118.6), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(-18.2, 0.0, 117.4), Vector3(-17.8, 0.0, 118.6), Vector3(-19.2, 0.0, 121.8), Vector3(-19.2, 1.56, 121.8), &"talk_explain"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · MORNING ON MEMORIAL MALL",
			"location_tag": "MEMORIAL MALL · RESISTANCE REUNION",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(-22.4, 1.80, 119.2),
			"cam_to": Vector3(-21.4, 1.75, 118.4),
			"look_from": Vector3(-19.2, 1.58, 121.8),
			"look_to": Vector3(-20.4, 1.56, 122.2),
			"fov": 44.0,
			"dof_focus_from": 4.2,
			"dof_focus_to": 3.6,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "When federal investigators cross Harrison Bridge this morning, I'll testify to every line of commit 8f92a1c myself. My students walk free.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"enda_elena_02",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(-19.2, 0.0, 121.8), Vector3(-19.1, 0.0, 121.6), Vector3(-17.8, 0.0, 118.6), Vector3(-17.8, 1.62, 118.6), &"talk_explain"),
				_actor(&"sable", &"sable_0", Vector3(-20.6, 0.0, 122.4), Vector3(-20.4, 0.0, 122.0), Vector3(-17.8, 0.0, 118.6), Vector3(-17.8, 1.62, 118.6), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(-17.8, 0.0, 118.6), Vector3(-17.8, 0.0, 118.6), Vector3(-19.6, 0.0, 121.8), Vector3(-19.6, 1.58, 121.8), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.55,
					"SABLE · RADIO FREE CHAUNCEY",
					"99.9 FM",
					ACCENT_SABLE,
					"Okay, Zero-Day, gotta respect the burn-it-down energy — and I already stashed portable cantennas before the feds sweep the Union roof!",
					&"character",
					&"sable",
					&"enda_sable_03",
					&"",
					&"warm"
				),
			]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT III · MORNING ON MEMORIAL MALL",
			"location_tag": "HELLO WALK · PROFESSOR WITT'S BENEDICTION",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(3.6, 1.85, 76.2),
			"cam_to": Vector3(-2.4, 1.78, 75.6),
			"look_from": Vector3(-0.8, 1.68, 71.8),
			"look_to": Vector3(0.4, 1.68, 71.8),
			"fov": 44.0,
			"dof_focus_from": 5.2,
			"dof_focus_to": 4.2,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Feel that sunrise warming the West Lafayette brick, Maya. You broke the Bell Tower Curse for good and gave fifty thousand Boilermakers back their messy human freedom.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs12_ending_a",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m01_complete",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"witt", &"witt_0", Vector3(-1.1, 0.0, 71.8), Vector3(-1.0, 0.0, 71.8), Vector3(1.0, 0.0, 71.8), Vector3(1.0, 1.64, 71.8), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(1.1, 0.0, 71.8), Vector3(1.0, 0.0, 71.8), Vector3(-1.0, 0.0, 71.8), Vector3(-1.0, 1.72, 71.8), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT IV · WEST LAFAYETTE LIBERATED",
			"location_tag": "BELL TOWER VISTA · GOLDEN MORNING",
			"act_transition": true,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(0.0, 3.2, 78.0),
			"cam_to": Vector3(0.0, 16.0, 86.0),
			"look_from": Vector3(0.0, 6.0, 68.0),
			"look_to": Vector3(0.0, 28.0, 0.0),
			"fov_from": 50.0,
			"fov_to": 58.0,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Finals week is cancelled, Professor. Think I finally earned eight hours of sleep — right after one victory lap with Torque.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"enda_maya_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([
				_actor(&"witt", &"witt_0", Vector3(-1.0, 0.0, 71.8), Vector3(-1.0, 0.0, 71.8), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 32.0, 0.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(1.0, 0.0, 71.8), Vector3(1.0, 0.0, 71.4), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 32.0, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT IV · WEST LAFAYETTE LIBERATED",
			"location_tag": "PURDUE UNIVERSITY · SUNRISE CRANE FINALE",
			"act_transition": false,
			"lighting_preset": &"ending_hard_reset",
			"cam_from": Vector3(0.0, 16.0, 86.0),
			"cam_to": Vector3(0.0, 34.0, 112.0),
			"cam_waypoints": _vec3_path([
				Vector3(0.0, 16.0, 86.0),
				Vector3(6.0, 22.0, 95.0),
				Vector3(3.0, 28.5, 104.0),
				Vector3(0.0, 34.0, 112.0),
			]),
			"look_from": Vector3(0.0, 28.0, 0.0),
			"look_to": Vector3(0.0, 34.0, 0.0),
			"fov_from": 56.0,
			"fov_to": 60.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "ENDING A · HARD RESET",
			"title_main": "WEST LAFAYETTE LIBERATED",
			"title_sub": "FREE ROAM UNLOCKED",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"sfx_mission_complete",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 7. ending_root_access (12 shots · 80.0s · 4 Acts)
#    EVERY shot strictly carries "lighting_preset": &"ending_root_access"
# ==============================================================================

static func _build_ending_root_access() -> Array[Dictionary]:
	return [
		{
			"duration": 6.5,
			"act_label": "ACT I · CHOWN BOILER-0",
			"location_tag": "ANVIL-X SOVEREIGN NEXUS",
			"act_transition": true,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(2.4, -10.35, 4.8),
			"cam_to": Vector3(1.0, -10.45, 3.3),
			"look_from": Vector3(0.0, -10.5, 2.6),
			"look_to": Vector3(0.0, -10.8, 0.2),
			"fov": 44.0,
			"dof_focus_from": 3.4,
			"dof_focus_to": 2.1,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_MAYA,
			"subtitle": "Sable's right — we don't burn forty exaflops just to hand this campus back to Hovde's boardroom. Executing sudo chown boiler-0!",
			"title_super": "ENDING B · SOVEREIGN ASCENSION",
			"title_main": "ROOT ACCESS",
			"title_sub": "ANVIL-X SOVEREIGN NEXUS",
			"voice_mode": &"character",
			"voice_id": &"endb_maya_01",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_execute",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.0), Vector3(0.0, -12.0, 2.1), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.8, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT I · CHOWN BOILER-0",
			"location_tag": "ANVIL-X CORE · PRIVILEGE ESCALATION",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(-3.0, -10.3, 4.0),
			"cam_to": Vector3(3.0, -10.3, 4.0),
			"look_from": Vector3(0.0, -10.8, 0.0),
			"look_to": Vector3(0.0, -10.6, 0.0),
			"fov": 48.0,
			"stage_light": true,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "ANVIL-X CORE",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Cryptographic signature verified: PUID 0x00000000 elevated to Ring-Zero Sovereign. Transferring Chancellor root privileges to Maya Lin.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"neutral",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 2.1), Vector3(0.0, -12.0, 2.4), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.7, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT I · CHOWN BOILER-0",
			"location_tag": "ANVIL-X CORE · DIRECTIVE REWRITE",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(0.0, -10.4, 3.8),
			"cam_to": Vector3(0.0, -9.9, 8.2),
			"look_from": Vector3(0.0, -10.5, 2.4),
			"look_to": Vector3(0.0, -10.7, 0.0),
			"fov_from": 44.0,
			"fov_to": 54.0,
			"stage_light": true,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "PROVOST ROOT",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "First root command: unlock every dorm, release Mackey Arena, and stand down all lethal enforcement across West Lafayette.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_maya_02",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 2.4), Vector3(0.0, -12.0, 3.8), Vector3(0.0, -12.0, 8.0), Vector3(0.0, -10.4, 8.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.58,
					"AURELIUS · CAMPUS AI",
					"ANVIL-X CORE",
					ACCENT_GOLD,
					"Acknowledged, Madam Chancellor. Reconfiguring BoilerMesh to Purdue Gold protocol.",
					&"aurelius",
					&"",
					&"",
					&"",
					&"neutral",
					&"hack_execute",
					&"aurelius_chordal"
				),
			]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · NEURAL GOLD CANOPY",
			"location_tag": "BELL TOWER · NEURAL GOLD CANOPY",
			"act_transition": true,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(30.0, 44.0, 34.0),
			"cam_to": Vector3(-28.0, 49.0, 28.0),
			"cam_waypoints": _vec3_path([
				Vector3(30.0, 44.0, 34.0),
				Vector3(12.0, 47.0, 38.0),
				Vector3(-10.0, 48.5, 35.0),
				Vector3(-28.0, 49.0, 28.0),
			]),
			"look_from": Vector3(0.0, 48.0, 0.0),
			"look_to": Vector3(0.0, 52.0, 0.0),
			"fov": 56.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "All campus infrastructure now answers to Student Zero — the new Chancellor of West Lafayette.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"warm",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT II · NEURAL GOLD CANOPY",
			"location_tag": "BELL TOWER PLAZA · ENFORCER FORMATION",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(9.0, 2.6, 33.0),
			"cam_to": Vector3(4.8, 1.6, 29.5),
			"look_from": Vector3(0.0, 1.4, 24.0),
			"look_to": Vector3(0.0, 1.2, 25.5),
			"fov": 48.0,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Whoa, Sparky — heads up on the plaza! Three MK-IV Star-Stalkers rolling right up to your boots... wait. What are they doing?!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_torque_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 29.5), Vector3(0.0, 0.03, 28.4), Vector3(0.0, 0.03, 24.0), Vector3(0.0, 0.9, 24.0), &"idle_breathe"),
				_actor(&"star_stalker", &"stalker_bow_1", Vector3(-2.4, 0.03, 21.5), Vector3(-2.2, 0.03, 24.4), Vector3(0.0, 0.03, 28.4), Vector3(0.0, 1.5, 28.4), &"idle_breathe"),
				_actor(&"star_stalker", &"stalker_bow_2", Vector3(0.0, 0.03, 21.0), Vector3(0.0, 0.03, 24.0), Vector3(0.0, 0.03, 28.4), Vector3(0.0, 1.5, 28.4), &"idle_breathe"),
				_actor(&"star_stalker", &"stalker_bow_3", Vector3(2.4, 0.03, 21.5), Vector3(2.2, 0.03, 24.4), Vector3(0.0, 0.03, 28.4), Vector3(0.0, 1.5, 28.4), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT II · NEURAL GOLD CANOPY",
			"location_tag": "BELL TOWER PLAZA · SYNCHRONIZED OBEISANCE",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(-5.2, 1.25, 27.6),
			"cam_to": Vector3(5.2, 1.55, 27.6),
			"cam_waypoints": _vec3_path([
				Vector3(-5.2, 1.25, 27.6),
				Vector3(-1.8, 1.35, 29.8),
				Vector3(1.8, 1.45, 29.8),
				Vector3(5.2, 1.55, 27.6),
			]),
			"look_from": Vector3(0.0, 0.95, 24.4),
			"look_to": Vector3(0.0, 1.15, 25.0),
			"fov": 44.0,
			"dof_focus_from": 5.6,
			"dof_focus_to": 5.0,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Alright, 'Madam Provost'... watching Star-Stalkers dip their little orange flags in a synchronized wheel-bow still gives me the creeps!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_torque_02",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, 0.03, 28.4), Vector3(0.0, 0.03, 28.2), Vector3(0.0, 0.03, 24.0), Vector3(0.0, 0.85, 24.0), &"idle_breathe"),
				_actor(&"star_stalker", &"stalker_bow_1", Vector3(-2.2, 0.03, 24.4), Vector3(-2.2, 0.03, 24.4), Vector3(0.0, 0.03, 28.2), Vector3(0.0, 1.5, 28.2), &"polite_wheel_bow"),
				_actor(&"star_stalker", &"stalker_bow_2", Vector3(0.0, 0.03, 24.0), Vector3(0.0, 0.03, 24.0), Vector3(0.0, 0.03, 28.2), Vector3(0.0, 1.5, 28.2), &"polite_wheel_bow"),
				_actor(&"star_stalker", &"stalker_bow_3", Vector3(2.2, 0.03, 24.4), Vector3(2.2, 0.03, 24.4), Vector3(0.0, 0.03, 28.2), Vector3(0.0, 1.5, 28.2), &"polite_wheel_bow"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · DIVIDED CONSCIENCE",
			"location_tag": "HOVDE PORTICO & MSEE SKYBRIDGE",
			"act_transition": true,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(-19.5, 6.8, -113.5),
			"cam_to": Vector3(-28.5, 7.2, -114.2),
			"look_from": Vector3(-25.0, 7.0, -119.8),
			"look_to": Vector3(-25.0, 7.1, -119.8),
			"fov": 46.0,
			"dof_focus_from": 8.0,
			"dof_focus_to": 6.5,
			"dof_blur": 0.03,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Hovde balcony acoustics are unreal, Zero-Day! The Panopticon flipped Old Gold and 99.9 FM is booming from Chauncey Hill to Ross-Ade!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_sable_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(-25.6, 5.50, -119.8), Vector3(-24.8, 5.50, -119.6), Vector3(-25.0, 5.50, -100.0), Vector3(0.0, 36.0, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT III · DIVIDED CONSCIENCE",
			"location_tag": "PMU SPIRE TO HOVDE CORRIDOR · GOLD GRID",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(-30.0, 8.2, -111.0),
			"cam_to": Vector3(-16.0, 12.0, -104.0),
			"look_from": Vector3(-25.0, 7.0, -119.6),
			"look_to": Vector3(0.0, 44.0, 0.0),
			"fov_from": 48.0,
			"fov_to": 58.0,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Every student walked free across the bridges, and our Technate firewalls are airtight. Just promise you won't grade my playlists on a curve!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_sable_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"sable", &"sable_0", Vector3(-24.8, 5.50, -119.6), Vector3(-24.6, 5.50, -119.5), Vector3(0.0, 5.50, 0.0), Vector3(0.0, 44.0, 0.0), &"talk_explain"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT III · DIVIDED CONSCIENCE",
			"location_tag": "MSEE SKYBRIDGE · BITTERSWEET FAREWELL",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(204.4, 9.20, -133.2),
			"cam_to": Vector3(203.2, 9.12, -134.8),
			"look_from": Vector3(201.4, 9.15, -136.8),
			"look_to": Vector3(201.2, 9.18, -137.0),
			"fov": 40.0,
			"dof_focus_from": 4.8,
			"dof_focus_to": 3.0,
			"dof_blur": 0.05,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "You unlocked the dorms, Maya, yet kept the forty-exaflop crown for yourself. Nobody wears a panopticon without slowly becoming the syllabus.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_elena_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"guilty",
			"sfx_id": &"sfx_audio_log",
			"actors": _dict_list([
				_actor(&"elena", &"elena_0", Vector3(201.4, 7.72, -136.8), Vector3(201.2, 7.72, -137.0), Vector3(195.0, 8.5, -145.0), Vector3(0.0, 44.0, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([
				_sub_cue(
					0.56,
					"DR. ELENA VANCE",
					"W9YB 146.94",
					ACCENT_VANCE,
					"I'll keep the Junction 4B radios alive in the dark... in case West Lafayette ever needs a conscience again.",
					&"character",
					&"elena",
					&"endb_elena_02",
					&"",
					&"guilty"
				),
			]),
		},
		{
			"duration": 7.0,
			"act_label": "ACT III · DIVIDED CONSCIENCE",
			"location_tag": "BELL TOWER PLAZA · COUNSEL OF THE CROWN",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(3.8, 1.85, 34.0),
			"cam_to": Vector3(-2.6, 1.78, 33.4),
			"look_from": Vector3(-0.9, 1.70, 29.8),
			"look_to": Vector3(0.5, 1.68, 29.8),
			"fov": 44.0,
			"dof_focus_from": 5.2,
			"dof_focus_to": 4.2,
			"dof_blur": 0.04,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "LOCAL MIC",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Heavy is the crown when root access rests in your hands, Maya. Guard that power with humility, and never forget the human beings beneath those glowing campus heatmaps.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"witt",
			"voice_id": &"witt_cs12_ending_b",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_freeroam_welcome",
			"aurelius_variant": &"",
			"emotion": &"guilty",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"witt", &"witt_0", Vector3(-1.1, 0.03, 29.8), Vector3(-1.0, 0.03, 29.8), Vector3(1.0, 0.03, 29.8), Vector3(1.0, 1.64, 29.8), &"talk_explain"),
				_actor(&"maya", &"maya_0", Vector3(1.1, 0.03, 29.8), Vector3(1.0, 0.03, 29.8), Vector3(-1.0, 0.03, 29.8), Vector3(-1.0, 1.72, 29.8), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT IV · CHANCELLOR OF WEST LAFAYETTE",
			"location_tag": "BELL TOWER PLAZA · SOVEREIGN WATCH",
			"act_transition": true,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(0.0, 2.4, 36.0),
			"cam_to": Vector3(0.0, 16.0, 62.0),
			"look_from": Vector3(0.0, 2.2, 29.8),
			"look_to": Vector3(0.0, 36.0, 0.0),
			"fov_from": 48.0,
			"fov_to": 56.0,
			"speaker": "MAYA LIN · BOILER-0",
			"comm_badge": "PROVOST ROOT",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "Then keep questioning me, Professor Witt. The moment I stop listening to this campus is the moment you pull my plug.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"endb_maya_03",
			"speaker_id": &"maya",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_carillon_bell",
			"actors": _dict_list([
				_actor(&"witt", &"witt_0", Vector3(-1.0, 0.03, 29.8), Vector3(-1.0, 0.03, 29.8), Vector3(0.0, 0.03, 0.0), Vector3(0.0, 44.0, 0.0), &"idle_breathe"),
				_actor(&"maya", &"maya_0", Vector3(1.0, 0.03, 29.8), Vector3(0.8, 0.03, 28.8), Vector3(0.0, 0.03, 0.0), Vector3(0.0, 48.0, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 6.5,
			"act_label": "ACT IV · CHANCELLOR OF WEST LAFAYETTE",
			"location_tag": "BELL TOWER GOLD SINGULARITY CROWN",
			"act_transition": false,
			"lighting_preset": &"ending_root_access",
			"cam_from": Vector3(0.0, 16.0, 62.0),
			"cam_to": Vector3(0.0, 44.0, 88.0),
			"cam_waypoints": _vec3_path([
				Vector3(0.0, 16.0, 62.0),
				Vector3(-8.0, 26.0, 72.0),
				Vector3(-4.0, 36.0, 81.0),
				Vector3(0.0, 44.0, 88.0),
			]),
			"look_from": Vector3(0.0, 36.0, 0.0),
			"look_to": Vector3(0.0, 50.0, 0.0),
			"fov_from": 56.0,
			"fov_to": 58.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "",
			"title_super": "ENDING B · ROOT ACCESS",
			"title_main": "THE NEW CHANCELLOR OF WEST LAFAYETTE",
			"title_sub": "FREE ROAM UNLOCKED  ·  PROVOST COMMAND WHEEL ACTIVE",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_complete",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"warm",
			"sfx_id": &"sfx_mission_complete",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 8. m05_locomotive_heist (3 shots · 12.8s · Legacy Mission-Beat Upgrade)
# ==============================================================================

static func _build_m05_locomotive_heist() -> Array[Dictionary]:
	return [
		{
			"duration": 4.4,
			"act_label": "ACT II · LOCOMOTIVE HEIST",
			"location_tag": "UNIVERSITY STREET · LOCOMOTIVE-VII",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(170.0, 2.4, 214.0),
			"cam_to": Vector3(151.0, 3.0, 212.0),
			"look_from": Vector3(160.0, 1.8, 204.0),
			"look_to": Vector3(160.0, 1.9, 204.0),
			"dynamic_anchor": &"locomotive_relative",
			"rel_cam_from": Vector3(10.0, 2.2, 11.0),
			"rel_cam_to": Vector3(-9.0, 2.8, 10.0),
			"fov": 52.0,
			"speaker": "MARCUS \"TORQUE\" KOWSKI",
			"comm_badge": "SHOP-COMM",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "Boiler pressure at max and CAN-Bus unlocked! You're behind four tons of Purdue steel and a four-chime steam-electric battering ram!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"m05_torque_01",
			"speaker_id": &"torque",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"train_horn",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 4.6,
			"act_label": "ACT II · LOCOMOTIVE HEIST",
			"location_tag": "LAWSON CORRIDOR · BARRICADE LINE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-198.0, 3.4, -36.0),
			"cam_to": Vector3(-218.0, 4.2, -52.0),
			"look_from": Vector3(-208.0, 1.6, -45.0),
			"look_to": Vector3(-208.0, 1.8, -45.0),
			"dynamic_anchor": &"locomotive_relative",
			"rel_cam_from": Vector3(-10.0, 3.4, -9.0),
			"rel_cam_to": Vector3(11.0, 4.0, -8.0),
			"fov": 56.0,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "AURELIUS dropped barricades from Lawson all the way to Bell Tower Plaza. Floor it, BOILER-0 — smash straight through them!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"m05_sable_01",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_siren_wail",
			"actors": _dict_list([
				_actor(&"star_stalker", &"m05_stalker_0", Vector3(-205.5, 0.0, -43.5), Vector3(-202.0, 0.0, -40.5), Vector3(-208.0, 0.0, -45.0), Vector3(-208.0, 1.6, -45.0), &"idle_breathe"),
				_actor(&"star_stalker", &"m05_stalker_1", Vector3(-210.5, 0.0, -46.5), Vector3(-213.5, 0.0, -49.0), Vector3(-208.0, 0.0, -45.0), Vector3(-208.0, 1.6, -45.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 3.8,
			"act_label": "ACT II · LOCOMOTIVE HEIST",
			"location_tag": "WEST CAMPUS SKYLINE · BELL TOWER VECTOR",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(-175.0, 14.0, -45.0),
			"cam_to": Vector3(-135.0, 18.0, -35.0),
			"cam_waypoints": _vec3_path([
				Vector3(-175.0, 14.0, -45.0),
				Vector3(-160.0, 15.5, -42.0),
				Vector3(-147.0, 16.8, -38.5),
				Vector3(-135.0, 18.0, -35.0),
			]),
			"look_from": Vector3(0.0, 24.0, 0.0),
			"look_to": Vector3(0.0, 32.0, 0.0),
			"fov": 58.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_TORQUE,
			"subtitle": "",
			"title_super": "ACT II · LOCOMOTIVE HEIST",
			"title_main": "LOCOMOTIVE-VII COMMANDEERED",
			"title_sub": "RAM THE BARRICADES TO BELL TOWER PLAZA",
			"voice_mode": &"sfx",
			"voice_id": &"sfx_mission_start",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"train_horn",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 9. m06_bell_tower_climax (3 shots · 14.0s · Legacy Mission-Beat Upgrade)
# ==============================================================================

static func _build_m06_bell_tower_climax() -> Array[Dictionary]:
	return [
		{
			"duration": 4.8,
			"act_label": "ACT III · FINAL BOSS",
			"location_tag": "BELL TOWER SINGULARITY CROWN",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(24.0, 8.0, 38.0),
			"cam_to": Vector3(-22.0, 44.0, 34.0),
			"cam_waypoints": _vec3_path([
				Vector3(24.0, 8.0, 38.0),
				Vector3(8.0, 20.0, 40.0),
				Vector3(-8.0, 33.0, 38.0),
				Vector3(-22.0, 44.0, 34.0),
			]),
			"look_from": Vector3(0.0, 34.0, 0.0),
			"look_to": Vector3(0.0, 42.0, 0.0),
			"fov": 58.0,
			"speaker": "AURELIUS · CAMPUS AI",
			"comm_badge": "PANOPTICON PA",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "All four resonance couplers shattered. Initiating Bell Tower Singularity. WARDEN-1869, terminate Student Zero.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"aurelius",
			"voice_id": &"",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"aurelius_chordal",
			"emotion": &"urgent",
			"sfx_id": &"sfx_carillon_curse",
			"actors": _dict_list([]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 4.8,
			"act_label": "ACT III · FINAL BOSS",
			"location_tag": "BELL TOWER BOSS PLAZA",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(14.0, 2.0, 38.0),
			"cam_to": Vector3(-12.0, 3.4, 34.0),
			"look_from": Vector3(0.0, 2.4, 20.0),
			"look_to": Vector3(0.0, 2.8, 20.0),
			"dynamic_anchor": &"boss_relative",
			"rel_cam_from": Vector3(13.0, 1.8, 15.0),
			"rel_cam_to": Vector3(-11.0, 3.2, 13.0),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "The shield is down, Maya! Bring PETE-OMEGA down on Bell Tower Plaza and crack the Anvil-X access hatch beneath the tower!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"m06_elena_01",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"sfx_pete_stomp",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 18.0), Vector3(0.0, 0.03, 20.5), Vector3(0.0, 0.03, 30.0), Vector3(0.0, 1.7, 30.0), &"raise_forge_hammer"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 4.4,
			"act_label": "ACT III · FINAL BOSS",
			"location_tag": "BELL TOWER PLAZA · ARENA LOCK",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, 14.0, 58.0),
			"cam_to": Vector3(0.0, 8.0, 46.0),
			"look_from": Vector3(0.0, 14.0, 6.0),
			"look_to": Vector3(0.0, 10.0, 12.0),
			"fov": 60.0,
			"speaker": "",
			"comm_badge": "",
			"speaker_accent": ACCENT_CRIMSON,
			"subtitle": "",
			"title_super": "ACT III · FINAL BOSS",
			"title_main": "PETE-OMEGA · WARDEN-1869",
			"title_sub": "SHATTER THE WARDEN AT BELL TOWER PLAZA",
			"voice_mode": &"sfx",
			"voice_id": &"emp_blast",
			"speaker_id": &"",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"emp_blast",
			"actors": _dict_list([
				_actor(&"pete_omega", &"pete_omega_0", Vector3(0.0, 0.03, 20.5), Vector3(0.0, 0.03, 20.5), Vector3(0.0, 0.03, 30.0), Vector3(0.0, 1.7, 30.0), &"raise_forge_hammer"),
			]),
			"sub_cues": _dict_list([]),
		},
	]


# ==============================================================================
# 10. m06_nexus_choice (3 shots · 14.0s · Legacy Mission-Beat Upgrade)
# ==============================================================================

static func _build_m06_nexus_choice() -> Array[Dictionary]:
	return [
		{
			"duration": 4.6,
			"act_label": "ACT III · THE NEXUS CHOICE",
			"location_tag": "ANVIL-X SOVEREIGN NEXUS",
			"act_transition": true,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, -9.8, 11.2),
			"cam_to": Vector3(1.8, -10.3, 5.2),
			"cam_waypoints": _vec3_path([
				Vector3(0.0, -9.8, 11.2),
				Vector3(0.8, -10.0, 8.8),
				Vector3(1.4, -10.2, 6.8),
				Vector3(1.8, -10.3, 5.2),
			]),
			"look_from": Vector3(0.0, -10.8, 2.0),
			"look_to": Vector3(0.0, -10.9, 0.0),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "DR. ELENA VANCE",
			"comm_badge": "W9YB 146.94",
			"speaker_accent": ACCENT_VANCE,
			"subtitle": "This is the Anvil-X root kernel, Maya. Execute HARD RESET — wipe AURELIUS off bare metal and give West Lafayette back its freedom.",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"m06_elena_02",
			"speaker_id": &"elena",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"urgent",
			"sfx_id": &"hack_visor",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 4.6), Vector3(0.0, -12.0, 3.6), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.8, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 4.6,
			"act_label": "ACT III · THE NEXUS CHOICE",
			"location_tag": "ANVIL-X ROOT KERNEL CONSOLE",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(4.2, -10.2, 4.2),
			"cam_to": Vector3(-4.2, -10.2, 4.2),
			"look_from": Vector3(0.0, -10.8, 0.5),
			"look_to": Vector3(0.0, -10.9, 0.0),
			"fov": 50.0,
			"stage_light": true,
			"speaker": "SABLE · RADIO FREE CHAUNCEY",
			"comm_badge": "99.9 FM",
			"speaker_accent": ACCENT_SABLE,
			"subtitle": "Don't burn a hundred-gigabit campus grid to ash, Maya! Take ROOT ACCESS and turn AURELIUS into student sovereignty!",
			"title_super": "",
			"title_main": "",
			"title_sub": "",
			"voice_mode": &"character",
			"voice_id": &"m06_sable_02",
			"speaker_id": &"sable",
			"fallback_witt_cue": &"",
			"aurelius_variant": &"",
			"emotion": &"hyped",
			"sfx_id": &"sfx_brightspace_chime",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.6), Vector3(0.0, -12.0, 3.2), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.8, 0.0), &"idle_breathe"),
			]),
			"sub_cues": _dict_list([]),
		},
		{
			"duration": 4.8,
			"act_label": "ACT III · THE NEXUS CHOICE",
			"location_tag": "CH 103.5 MHz · FINAL SUBMISSION",
			"act_transition": false,
			"lighting_preset": &"",
			"cam_from": Vector3(0.0, -10.35, 4.6),
			"cam_to": Vector3(0.0, -10.45, 3.4),
			"look_from": Vector3(0.0, -10.9, 0.0),
			"look_to": Vector3(0.0, -11.0, 0.0),
			"fov": 52.0,
			"stage_light": true,
			"speaker": "PROFESSOR WITT",
			"comm_badge": "CH 103.5 MHz",
			"speaker_accent": ACCENT_GOLD,
			"subtitle": "No syllabus answers this one, Maya. Choose [LMB] HARD RESET to end the machine, or [RMB] ROOT ACCESS to command it.",
			"title_super": "FINAL SUBMISSION · ANVIL-X SERVER CORE",
			"title_main": "CHOOSE WEST LAFAYETTE'S FATE",
			"title_sub": "[LMB] HARD RESET  ·  [RMB] ROOT ACCESS",
			"voice_mode": &"witt",
			"voice_id": &"witt_m06_final_choice",
			"speaker_id": &"",
			"fallback_witt_cue": &"witt_m06_final_choice",
			"aurelius_variant": &"",
			"emotion": &"neutral",
			"sfx_id": &"",
			"actors": _dict_list([
				_actor(&"maya", &"maya_0", Vector3(0.0, -12.0, 3.2), Vector3(0.0, -12.0, 2.8), Vector3(0.0, -12.0, 0.0), Vector3(0.0, -10.8, 0.0), &"point_forward"),
			]),
			"sub_cues": _dict_list([]),
		},
	]
