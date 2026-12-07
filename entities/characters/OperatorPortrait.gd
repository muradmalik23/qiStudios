extends SubViewportContainer
## Lobby 3D operator portrait (Characters team). Drop-in Control for the PlayerCard avatar zone.
##   var P := load("res://entities/characters/OperatorPortrait.gd")
##   var p: SubViewportContainer = P.new(); card.add_child(p); p.setup(variant, accent, "Name", {})
##   p.set_state(&"idle" | &"ready" | &"empty" | &"host"); p.set_live(false) when hidden.
## Own World3D (isolated lighting), transparent background, 3-point + accent rim rig, three-quarter
## waist-up framing, operator holding its weapon in a lobby pose. Cheap: one SubViewport sized to this
## Control (stretch), MSAA 2x max, UPDATE_WHEN_VISIBLE, UPDATE_DISABLED while hidden / not live, no shadows.
## Everything is guarded load(): if OperatorCharacter.gd (or its body) is missing, is_operator_ready() is
## false and the caller keeps its 2D fallback. No class_name on purpose.

const OPERATOR_PATH := "res://entities/characters/OperatorCharacter.gd"
const FACTORY_PATH := "res://entities/weapons/viewmodels/ViewmodelFactory.gd"
## Default lobby weapon per variant (slot): LEAD carbine, TECH arc rifle, BREACHER scatter, SCOUT nailer, MEDIC sidearm.
const VARIANT_WEAPON: Array[StringName] = [&"zucrow_carbine", &"tesla_arc_rifle", &"cryo_scatter_12", &"coil_nailer_2k1", &"zucrow_carbine"]
const STATES: Array[StringName] = [&"idle", &"ready", &"empty", &"host"]

## Framing: &"waist" (head to mid-thigh, default for the ~330x240 card zone) or &"full".
@export var framing: StringName = &"waist"
@export var msaa: Viewport.MSAA = Viewport.MSAA_2X

var variant := 0
var accent := Color(0.812, 0.725, 0.569)
var display_name := ""
var cosmetics: Dictionary = {}
var state: StringName = &"idle"

var _vp: SubViewport
var _world_root: Node3D
var _cam: Camera3D
var _pivot: Node3D
var _op: Node3D = null
var _rim: Light3D
var _rim2: Light3D
var _weapon_id: StringName = &""
var _live := true
var _built_variant := -1
var _t := 0.0
var _turn := 0.0          # small idle sway of the turntable (rad)


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_build_stage()


func _ready() -> void:
	visibility_changed.connect(_refresh_update_mode)
	_refresh_update_mode()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE and _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	elif what == NOTIFICATION_ENTER_TREE and _vp != null:
		_refresh_update_mode()


# ------------------------------------------------------------------ public API
func setup(p_variant: int, p_accent: Color, p_display_name: String = "", p_cosmetics: Dictionary = {}) -> void:
	variant = posmod(p_variant, 5)
	accent = p_accent
	display_name = p_display_name
	cosmetics = p_cosmetics.duplicate()
	_apply_lights()
	_ensure_operator()
	if _op != null:
		if _built_variant != variant or not _op.has_meta(&"portrait_accent") or Color(_op.get_meta(&"portrait_accent")) != accent:
			_op.call(&"build", variant, accent, _op_cosmetics())
			_op.set_meta(&"portrait_accent", accent)
			_built_variant = variant
			_weapon_id = &""
		elif _op.has_method(&"set_cosmetics"):
			_op.call(&"set_cosmetics", _op_cosmetics())
		_ensure_weapon()
		_apply_pose(true)


func set_state(p_state: StringName) -> void:
	if not STATES.has(p_state):
		p_state = &"idle"
	var changed := p_state != state
	state = p_state
	if _op != null:
		_op.visible = state != &"empty"
	if changed:
		_apply_pose(false)
	_refresh_update_mode()


func set_live(on: bool) -> void:
	_live = on
	_refresh_update_mode()


func is_live() -> bool:
	return _live


## True when a real operator body is loaded and shown (callers hide their 2D fallback only then).
func is_operator_ready() -> bool:
	return _op != null and is_instance_valid(_op)


func get_operator() -> Node3D:
	return _op


func get_sub_viewport() -> SubViewport:
	return _vp


func get_camera() -> Camera3D:
	return _cam


# ------------------------------------------------------------------ internals
func _op_cosmetics() -> Dictionary:
	var c := cosmetics.duplicate()
	c.erase("weapon")
	return c


func _refresh_update_mode() -> void:
	if _vp == null:
		return
	var on := _live and state != &"empty" and is_inside_tree() and is_visible_in_tree() and _op != null
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if on else SubViewport.UPDATE_DISABLED
	set_process(on)
	if _op != null:
		if _op.has_method(&"set_auto_advance"):
			_op.call(&"set_auto_advance", false)   # we drive it from _process only while live
		_op.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	_t += delta
	if _op != null and _op.has_method(&"advance"):
		_op.call(&"advance", minf(delta, 0.1))
	# gentle turntable breathing so the static camera never looks frozen
	_turn = 0.06 * sin(_t * 0.45 + float(variant) * 1.3)
	if _pivot != null:
		_pivot.rotation.y = _base_yaw() + _turn


func _base_yaw() -> float:
	# three-quarter view toward the camera-left; slight per-variant variety
	return deg_to_rad(-24.0 + 4.0 * float(variant % 3))


func _build_stage() -> void:
	_vp = SubViewport.new()
	_vp.name = "PortraitViewport"
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = mini(int(msaa), int(Viewport.MSAA_2X)) as Viewport.MSAA
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_vp.use_debanding = false
	_vp.positional_shadow_atlas_size = 0
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.audio_listener_enable_3d = false
	_vp.physics_object_picking = false
	_vp.gui_disable_input = true
	_vp.size = Vector2i(330, 240)
	add_child(_vp)
	_world_root = Node3D.new()
	_world_root.name = "Stage"
	_vp.add_child(_world_root)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.44, 0.5)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	_world_root.add_child(we)

	_pivot = Node3D.new()
	_pivot.name = "Turntable"
	_pivot.rotation.y = _base_yaw()
	_world_root.add_child(_pivot)

	_cam = Camera3D.new()
	_cam.name = "PortraitCamera"
	_cam.current = true
	_cam.near = 0.05
	_cam.far = 30.0
	_world_root.add_child(_cam)
	_frame_camera()

	# key: warm, high camera-left
	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.light_color = Color(1.0, 0.93, 0.84)
	key.light_energy = 1.55
	key.shadow_enabled = false
	_world_root.add_child(key)
	key.look_at_from_position(Vector3(-2.2, 3.2, -2.6), Vector3(0, 1.2, 0), Vector3.UP)
	# fill: cool, low camera-right
	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.light_color = Color(0.72, 0.8, 1.0)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	_world_root.add_child(fill)
	fill.look_at_from_position(Vector3(2.6, 1.1, -2.2), Vector3(0, 1.2, 0), Vector3.UP)
	# rims: two accent-coloured back lights (behind left/right) for a hard silhouette edge
	_rim = DirectionalLight3D.new()
	_rim.name = "RimL"
	_rim.light_energy = 2.2
	_rim.shadow_enabled = false
	_world_root.add_child(_rim)
	_rim.look_at_from_position(Vector3(-1.8, 2.0, 2.4), Vector3(0, 1.3, 0), Vector3.UP)
	_rim2 = DirectionalLight3D.new()
	_rim2.name = "RimR"
	_rim2.light_energy = 1.4
	_rim2.shadow_enabled = false
	_world_root.add_child(_rim2)
	_rim2.look_at_from_position(Vector3(2.0, 2.6, 2.0), Vector3(0, 1.4, 0), Vector3.UP)
	_apply_lights()


func _frame_camera() -> void:
	if _cam == null:
		return
	if framing == &"full":
		_cam.fov = 30.0
		_cam.look_at_from_position(Vector3(0.0, 1.05, -4.1), Vector3(0.0, 0.95, 0.0), Vector3.UP)
	else:
		# waist-up three-quarter: head near the top third, weapon in frame
		_cam.fov = 27.0
		_cam.look_at_from_position(Vector3(0.0, 1.42, -3.05), Vector3(0.0, 1.30, 0.0), Vector3.UP)


func _apply_lights() -> void:
	if _rim == null:
		return
	_rim.light_color = accent.lerp(Color.WHITE, 0.25)
	_rim2.light_color = accent.lerp(Color(1.0, 0.95, 0.85), 0.55)


func _ensure_operator() -> void:
	if _op != null and is_instance_valid(_op):
		return
	if not ResourceLoader.exists(OPERATOR_PATH):
		return
	var scr := load(OPERATOR_PATH) as Script
	if scr == null or not scr.can_instantiate():
		return
	var n: Variant = scr.new()
	if not (n is Node3D):
		if n is Node:
			(n as Node).free()
		return
	var op := n as Node3D
	if not op.has_method(&"build"):
		op.free()
		return
	op.name = "Operator"
	_pivot.add_child(op)
	_op = op
	_op.visible = state != &"empty"
	if _op.has_method(&"set_shadow"):
		_op.call(&"set_shadow", false)
	if _op.has_method(&"set_lod_bias"):
		_op.call(&"set_lod_bias", 2.0)
	_refresh_update_mode()


func _ensure_weapon() -> void:
	if _op == null or not _op.has_method(&"set_weapon_model"):
		return
	var wid := StringName(str(cosmetics.get("weapon", VARIANT_WEAPON[variant % VARIANT_WEAPON.size()])))
	if wid == _weapon_id:
		return
	_weapon_id = wid
	var model: Node3D = null
	if ResourceLoader.exists(FACTORY_PATH):
		var fs := load(FACTORY_PATH) as Script
		if fs != null:
			var m: Variant = fs.call(&"build_world_model", wid, 0)
			if m is Node3D:
				model = m
	_op.call(&"set_weapon_model", model, wid)


func _apply_pose(force: bool) -> void:
	if _op == null or not _op.has_method(&"play_pose"):
		return
	var pose: StringName = &"lobby_idle"
	match state:
		&"ready":
			pose = &"lobby_ready"
		&"host":
			pose = &"lobby_inspect"
	if force or not _op.has_meta(&"portrait_pose") or StringName(_op.get_meta(&"portrait_pose")) != pose:
		_op.call(&"play_pose", pose)
		_op.set_meta(&"portrait_pose", pose)
