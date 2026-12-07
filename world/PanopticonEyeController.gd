class_name PanopticonEyeController
extends Node3D
## The AURELIUS Eye: a cosmetic threat indicator on top of the Bell Tower (BOILER DOWN PvE).
##
## This replaces the legacy story Panopticon. The lock, heat, curse knockback, couplers and
## MissionManager logic are gone. What remains is a slowly sweeping volumetric beam that
## shows the match threat:
##   calm   - cyan-white, slow sweep         (Match.get_threat_level() ~ 0)
##   threat - amber -> red, faster/brighter (threat -> 1)
##   boss   - strong red pulse + fast sweep while Match.state == "boss" after EventBus.boss_spawned
##   victory- golden, dim, almost still     (results with victory / final boss defeated)
## It runs on every peer and does no gameplay or networking. All legacy public members are
## kept as harmless stubs, because PurdueOneToOneWorld, CutsceneDirector and DestructibleProp
## still call them by duck typing.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")

const VOLUMETRIC_BEAM_SHADER_PATH: String = "res://shaders/volumetric_beam.gdshader"
const GLOBAL_PANOPTICON_ORIGIN_PARAM: StringName = &"global_panopticon_origin"
const GLOBAL_PANOPTICON_ORIGIN_NAME: String = "global_panopticon_origin"

const EYE_MOUNT_HEIGHT_M: float = 52.0
const EYE_HIGH_MOUNT_THRESHOLD_Y: float = 20.0

const CONE_RANGE_M: float = 180.0
const CONE_HALF_ANGLE_DEG: float = 18.0
const BASE_SWEEP_SPEED_DEG: float = 12.0
const ALERT_SWEEP_SPEED_DEG: float = 36.0
const BOSS_SWEEP_SPEED_DEG: float = 75.0
const VICTORY_SWEEP_SPEED_DEG: float = 3.0
const DEFAULT_BEAM_PITCH_DEG: float = 17.0

const BEAM_FRUSTUM_START_Z: float = -0.75
const BEAM_FRUSTUM_LENGTH: float = 149.25
const BEAM_FRUSTUM_APEX_RADIUS: float = 0.55
const BEAM_FRUSTUM_FAR_RADIUS: float = 15.5
const BEAM_FRUSTUM_RADIAL_SEGS: int = 36
const BEAM_FRUSTUM_AXIAL_RINGS: int = 8

const COLOR_CALM: Color = Color(0.75, 0.95, 1.0)
const COLOR_AMBER: Color = Color(1.0, 0.68, 0.18)
const COLOR_RED: Color = Color(1.0, 0.16, 0.12)
const COLOR_VICTORY: Color = Color(0.81, 0.73, 0.57)  # Purdue gold #CFB991
const BEAM_ALPHA_CALM: float = 0.16
const BEAM_ALPHA_MAX: float = 0.30

const MODE_CALM: StringName = &"calm"
const MODE_ALERT: StringName = &"alert"
const MODE_BOSS: StringName = &"boss"
const MODE_VICTORY: StringName = &"victory"

const FINAL_BOSS_IDS: Array[StringName] = [&"carillon_overlord"]

@export var cone_range: float = CONE_RANGE_M
@export var cone_half_angle_deg: float = CONE_HALF_ANGLE_DEG
@export var base_sweep_speed_deg: float = BASE_SWEEP_SPEED_DEG
@export var alert_sweep_speed_deg: float = ALERT_SWEEP_SPEED_DEG
## Legacy exports (unused, kept so old scenes/tests that set them still load).
@export var lock_time_sec: float = 2.25
@export var lock_heat_per_sec: float = 0.0
@export var curse_enabled: bool = false

var _sweep_angle_deg: float = 0.0
var _beam_pitch_deg: float = DEFAULT_BEAM_PITCH_DEG
var _threat: float = 0.0           # smoothed 0..1
var _threat_override: float = -1.0 # test hook (>= 0 replaces Match.get_threat_level())
var _boss_alert: bool = false
var _victory: bool = false
var _mode: StringName = MODE_CALM
var _pulse_t: float = 0.0
var _cur_color: Color = COLOR_CALM
var _cur_energy: float = 1.6
var _cur_speed: float = BASE_SWEEP_SPEED_DEG
var _last_pushed_origin: Vector3 = Vector3(1e9, 1e9, 1e9)
var _signals_connected: bool = false
var _match_override: Node = null   # test hook

var _target_player_ref: WeakRef = null
var _bell_tower_ref: WeakRef = null
var _tower_eye_light_ref: WeakRef = null

var _eye_pivot: Node3D = null
var _beam_pivot: Node3D = null
var _spot_light: SpotLight3D = null
var _beam_mesh_instance: MeshInstance3D = null
var _beam_shader_material: ShaderMaterial = null

# ---- Legacy property shims ------------------------------------------------------------------
var current_sweep_speed_deg: float:
	get:
		return _cur_speed

var sweep_angle_deg: float:
	get:
		return _sweep_angle_deg
	set(value):
		set_sweep_angle_deg(value)

var sweep_angle_rad: float:
	get:
		return deg_to_rad(_sweep_angle_deg)
	set(value):
		if is_finite(value):
			set_sweep_angle_deg(rad_to_deg(value))

var lock_progress: float:
	get:
		return 0.0
	set(_value):
		pass

var tracking_player: bool:
	get:
		return false

var stun_timer: float:
	get:
		return 0.0

var stun_remaining: float:
	get:
		return 0.0

var panopticon_disabled: bool:
	get:
		return false

var curse_extinguished: bool:
	get:
		return true

var bell_tower_curse_disabled: bool:
	get:
		return true

var target_player: Node3D:
	get:
		return _get_target_node()
	set(value):
		set_target_player(value)

var target: Node3D:
	get:
		return _get_target_node()
	set(value):
		set_target_player(value)


func _enter_tree() -> void:
	if not is_in_group(&"panopticon_eye"):
		add_to_group(&"panopticon_eye")
	_connect_signals()


func _ready() -> void:
	_build_internal_rig()
	_sync_eye_pivot_height()
	_apply_beam_transform()
	_auto_discover_bell_tower()
	_apply_visuals()


func _process(delta: float) -> void:
	step_simulation(delta)


# ==============================================================================
# Public API (new)
# ==============================================================================

## One cosmetic tick. Safe to call manually (tests) and headless.
func step_simulation(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.25)
	_poll_match()
	var target_threat: float = _read_threat()
	_threat = lerpf(_threat, target_threat, minf(1.0, dt * 1.5))
	_pulse_t += dt
	_mode = _compute_mode()

	var color: Color
	var energy: float
	var speed: float
	match _mode:
		MODE_VICTORY:
			color = COLOR_VICTORY
			energy = 0.6
			speed = VICTORY_SWEEP_SPEED_DEG
		MODE_BOSS:
			var pulse: float = 0.5 + 0.5 * sin(_pulse_t * TAU * 1.6)
			color = COLOR_RED.lerp(Color(1.0, 0.45, 0.35), pulse * 0.35)
			energy = lerpf(2.2, 3.4, pulse)
			speed = BOSS_SWEEP_SPEED_DEG
		_:
			color = threat_color(_threat)
			energy = lerpf(1.5, 2.3, _threat)
			speed = lerpf(base_sweep_speed_deg, alert_sweep_speed_deg, _threat)
	var k: float = minf(1.0, dt * 4.0) if dt > 0.0 else 1.0
	_cur_color = _cur_color.lerp(color, k)
	_cur_energy = lerpf(_cur_energy, energy, k)
	_cur_speed = lerpf(_cur_speed, speed, k)

	_sweep_angle_deg = fposmod(_sweep_angle_deg + _cur_speed * dt, 360.0)
	_sync_eye_pivot_height()
	_apply_beam_transform()
	_apply_visuals()


## Calm cyan-white (0) -> amber (0.5) -> red (1).
static func threat_color(t: float) -> Color:
	var x: float = clampf(t, 0.0, 1.0)
	if x < 0.5:
		return COLOR_CALM.lerp(COLOR_AMBER, x * 2.0)
	return COLOR_AMBER.lerp(COLOR_RED, (x - 0.5) * 2.0)


func get_mode() -> StringName:
	return _mode


func get_threat_visual() -> Dictionary:
	return {
		"mode": _mode,
		"threat": _threat,
		"color": _cur_color,
		"energy": _cur_energy,
		"sweep_speed_deg": _cur_speed,
		"boss_alert": _boss_alert,
		"victory": _victory,
	}


## Test hook: >= 0 forces the threat level; < 0 returns to reading Match.
func set_threat_override(v: float) -> void:
	_threat_override = v


## Test hook: use this node instead of /root/Match.
func set_match_override(n: Node) -> void:
	_match_override = n


func set_boss_alert(on: bool) -> void:
	_boss_alert = on


func set_victory(on: bool) -> void:
	_victory = on


# ==============================================================================
# Match / EventBus plumbing
# ==============================================================================

func _get_match() -> Node:
	if _match_override != null and is_instance_valid(_match_override):
		return _match_override
	return MatchUtil.get_autoload("Match")


func _match_state() -> StringName:
	var m: Node = _get_match()
	if m == null:
		return &""
	var s: Variant = m.get(&"state")
	if s == null and m.has_method(&"get_state"):
		s = m.call(&"get_state")
	return StringName(str(s)) if s != null else &""


func _read_threat() -> float:
	if _threat_override >= 0.0:
		return clampf(_threat_override, 0.0, 1.0)
	var m: Node = _get_match()
	if m == null or not m.has_method(&"get_threat_level"):
		return 0.0
	var v: Variant = m.call(&"get_threat_level")
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return 0.0
	var f: float = float(v)
	if not is_finite(f):
		return 0.0
	return clampf(f, 0.0, 1.0)


func _poll_match() -> void:
	var st: StringName = _match_state()
	if _boss_alert and st != &"" and st != &"boss":
		_boss_alert = false
	if st == &"results":
		var m: Node = _get_match()
		var won: Variant = null
		if m != null:
			for key: StringName in [&"victory", &"is_victory", &"won"]:
				won = m.get(key)
				if won != null:
					break
			if won == null and m.has_method(&"is_victory"):
				won = m.call(&"is_victory")
		if won != null and bool(won):
			_victory = true
	elif st == &"lobby" or st == &"intro":
		_victory = false


func _compute_mode() -> StringName:
	if _victory:
		return MODE_VICTORY
	if _boss_alert:
		return MODE_BOSS
	if _threat >= 0.35:
		return MODE_ALERT
	return MODE_CALM


func _connect_signals() -> void:
	if _signals_connected:
		return
	_signals_connected = true
	MatchUtil.connect_bus(&"boss_spawned", _on_boss_spawned)
	MatchUtil.connect_bus(&"boss_defeated", _on_boss_defeated)
	MatchUtil.connect_bus(&"match_state_changed", _on_match_state_changed)


func _on_boss_spawned(_boss_id: StringName, _display_name: String = "") -> void:
	var st: StringName = _match_state()
	if st == &"" or st == &"boss":
		_boss_alert = true


func _on_boss_defeated(boss_id: StringName) -> void:
	_boss_alert = false
	if FINAL_BOSS_IDS.has(boss_id):
		_victory = true


func _on_match_state_changed(state: StringName) -> void:
	if state != &"boss":
		_boss_alert = false
	if state == &"lobby" or state == &"intro":
		_victory = false


# ==============================================================================
# Rig & visuals
# ==============================================================================

func _build_internal_rig() -> void:
	if _eye_pivot == null or not is_instance_valid(_eye_pivot):
		_eye_pivot = Node3D.new()
		_eye_pivot.name = "EyePivot"
		add_child(_eye_pivot)
	if _beam_pivot == null or not is_instance_valid(_beam_pivot):
		_beam_pivot = Node3D.new()
		_beam_pivot.name = "BeamPivot"
		_eye_pivot.add_child(_beam_pivot)
	if _spot_light == null or not is_instance_valid(_spot_light):
		var spot := SpotLight3D.new()
		spot.name = "PanopticonSpotLight"
		spot.spot_range = cone_range
		spot.spot_angle = cone_half_angle_deg
		spot.spot_attenuation = 1.35
		spot.light_color = COLOR_CALM
		spot.light_energy = 3.2
		spot.light_volumetric_fog_energy = 1.8
		spot.shadow_enabled = false
		_beam_pivot.add_child(spot)
		_spot_light = spot
	if _beam_mesh_instance == null or not is_instance_valid(_beam_mesh_instance):
		var mi := MeshInstance3D.new()
		mi.name = "VolumetricBeamCone"
		mi.mesh = _build_volumetric_cone_mesh()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if ResourceLoader.exists(VOLUMETRIC_BEAM_SHADER_PATH):
			var sh_res: Resource = ResourceLoader.load(VOLUMETRIC_BEAM_SHADER_PATH)
			if sh_res is Shader:
				var mat := ShaderMaterial.new()
				mat.shader = sh_res as Shader
				mat.set_shader_parameter(&"beam_color", Color(COLOR_CALM, BEAM_ALPHA_CALM))
				mat.set_shader_parameter(&"beam_energy", 1.6)
				mat.set_shader_parameter(&"edge_softness", 3.0)
				mat.set_shader_parameter(&"near_camera_fade", 3.0)
				mat.set_shader_parameter(&"soft_depth_fade", 2.2)
				mi.material_override = mat
				_beam_shader_material = mat
		if _beam_shader_material == null:
			var fb := StandardMaterial3D.new()
			fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fb.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			fb.albedo_color = Color(COLOR_CALM, BEAM_ALPHA_CALM)
			mi.material_override = fb
		_beam_pivot.add_child(mi)
		_beam_mesh_instance = mi


static func _build_volumetric_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dr: float = BEAM_FRUSTUM_FAR_RADIUS - BEAM_FRUSTUM_APEX_RADIUS
	var inv_slant: float = 1.0 / sqrt(BEAM_FRUSTUM_LENGTH * BEAM_FRUSTUM_LENGTH + dr * dr)
	var cols: int = BEAM_FRUSTUM_RADIAL_SEGS + 1
	var rings: int = BEAM_FRUSTUM_AXIAL_RINGS + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(cols * rings)
	norms.resize(cols * rings)
	uvs.resize(cols * rings)
	for j: int in range(rings):
		var v: float = float(j) / float(BEAM_FRUSTUM_AXIAL_RINGS)
		var z_c: float = BEAM_FRUSTUM_START_Z - v * BEAM_FRUSTUM_LENGTH
		var rad: float = lerpf(BEAM_FRUSTUM_APEX_RADIUS, BEAM_FRUSTUM_FAR_RADIUS, v)
		for i: int in range(cols):
			var u: float = float(i) / float(BEAM_FRUSTUM_RADIAL_SEGS)
			var ang: float = TAU * u
			var ca: float = 1.0 if i == BEAM_FRUSTUM_RADIAL_SEGS else cos(ang)
			var sa: float = 0.0 if i == BEAM_FRUSTUM_RADIAL_SEGS else sin(ang)
			var idx: int = j * cols + i
			verts[idx] = Vector3(rad * ca, rad * sa, z_c)
			norms[idx] = Vector3(ca * BEAM_FRUSTUM_LENGTH, sa * BEAM_FRUSTUM_LENGTH, dr) * inv_slant
			uvs[idx] = Vector2(u, v)
	# Open-ended frustum (no cap discs); CW outward winding matches cull_back.
	for j: int in range(BEAM_FRUSTUM_AXIAL_RINGS):
		for i: int in range(BEAM_FRUSTUM_RADIAL_SEGS):
			var quad: Array[int] = [
				j * cols + i, j * cols + (i + 1), (j + 1) * cols + (i + 1),
				j * cols + i, (j + 1) * cols + (i + 1), (j + 1) * cols + i,
			]
			for q: int in quad:
				st.set_normal(norms[q])
				st.set_uv(uvs[q])
				st.add_vertex(verts[q])
	st.index()
	return st.commit()


func _get_eye_world_origin() -> Vector3:
	var root_pos: Vector3 = global_position if is_inside_tree() else position
	if not root_pos.is_finite():
		return Vector3(0.0, EYE_MOUNT_HEIGHT_M, 0.0)
	if root_pos.y >= EYE_HIGH_MOUNT_THRESHOLD_Y:
		return root_pos
	return root_pos + Vector3(0.0, EYE_MOUNT_HEIGHT_M, 0.0)


func _sync_eye_pivot_height() -> void:
	var root_pos: Vector3 = global_position if is_inside_tree() else position
	if not root_pos.is_finite():
		root_pos = Vector3.ZERO
	var high_mounted: bool = root_pos.y >= EYE_HIGH_MOUNT_THRESHOLD_Y
	if _eye_pivot != null and is_instance_valid(_eye_pivot):
		_eye_pivot.position = Vector3.ZERO if high_mounted else Vector3(0.0, EYE_MOUNT_HEIGHT_M, 0.0)
	var eye_origin: Vector3 = _get_eye_world_origin()
	if eye_origin.distance_squared_to(_last_pushed_origin) > 0.0001:
		_last_pushed_origin = eye_origin
		if ProjectSettings.has_setting("shader_globals/" + GLOBAL_PANOPTICON_ORIGIN_NAME):
			RenderingServer.global_shader_parameter_set(GLOBAL_PANOPTICON_ORIGIN_PARAM, eye_origin)


func _apply_beam_transform() -> void:
	if _beam_pivot != null and is_instance_valid(_beam_pivot):
		_beam_pivot.rotation_degrees = Vector3(0.0, _sweep_angle_deg, 0.0)
	var pitch_rad: float = deg_to_rad(clampf(_beam_pitch_deg, 1.0, 80.0))
	var aligned_basis: Basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -pitch_rad)
	if _spot_light != null and is_instance_valid(_spot_light):
		_spot_light.basis = aligned_basis
	if _beam_mesh_instance != null and is_instance_valid(_beam_mesh_instance):
		_beam_mesh_instance.basis = aligned_basis


func _apply_visuals() -> void:
	var t01: float = 1.0 if _mode == MODE_BOSS else _threat
	var alpha: float = lerpf(BEAM_ALPHA_CALM, BEAM_ALPHA_MAX, t01)
	if _mode == MODE_VICTORY:
		alpha = 0.10
	if _spot_light != null and is_instance_valid(_spot_light):
		_spot_light.spot_range = cone_range
		_spot_light.spot_angle = cone_half_angle_deg
		_spot_light.light_color = _cur_color
		_spot_light.light_energy = _cur_energy * 2.0
		_spot_light.light_volumetric_fog_energy = lerpf(1.6, 2.4, t01)
	if _beam_shader_material != null:
		_beam_shader_material.set_shader_parameter(&"beam_color", Color(_cur_color, alpha))
		_beam_shader_material.set_shader_parameter(&"beam_energy", _cur_energy)
	elif _beam_mesh_instance != null and is_instance_valid(_beam_mesh_instance):
		var fb: Material = _beam_mesh_instance.material_override
		if fb is StandardMaterial3D:
			(fb as StandardMaterial3D).albedo_color = Color(_cur_color, alpha)
	if _tower_eye_light_ref != null:
		var glow_var: Variant = _tower_eye_light_ref.get_ref()
		if glow_var is Light3D and is_instance_valid(glow_var):
			(glow_var as Light3D).light_color = _cur_color
		else:
			_tower_eye_light_ref = null


func _hide_static_bell_tower_beams(tower_root: Node3D) -> void:
	var static_pivot: Node = tower_root.find_child("Socket_VolumetricBeam", true, false)
	if static_pivot is Node3D:
		(static_pivot as Node3D).visible = false
	for cone_name: String in ["VolumetricBeamMesh", "VolumetricBeamCounterCone"]:
		var cone: Node = tower_root.find_child(cone_name, true, false)
		if cone is Node3D:
			(cone as Node3D).visible = false


func _auto_discover_bell_tower() -> void:
	if _bell_tower_ref != null:
		var existing: Variant = _bell_tower_ref.get_ref()
		if existing != null and is_instance_valid(existing):
			return
		_bell_tower_ref = null
	var p: Node = get_parent()
	if p == null:
		return
	if p is Node3D and p.name.to_lower().contains("belltower"):
		bind_bell_tower(p as Node3D)
		return
	var found: Node = p.find_child("BellTower", true, false)
	if found is Node3D:
		bind_bell_tower(found as Node3D)


func _get_target_node() -> Node3D:
	if _target_player_ref == null:
		return null
	var n: Variant = _target_player_ref.get_ref()
	if n is Node3D and is_instance_valid(n):
		return n as Node3D
	return null


# ==============================================================================
# Legacy API (harmless stubs: kept for existing duck-typed callers)
# ==============================================================================

func set_target_player(player: Node3D) -> void:
	_target_player_ref = weakref(player) if player != null else null

func set_player(player: Node3D) -> void:
	set_target_player(player)

func set_target(target_node: Node3D) -> void:
	set_target_player(target_node)

func aim_at(_world_pos: Vector3) -> void:
	pass

func evaluate_target(_world_pos: Vector3, _delta: float = 0.1) -> bool:
	return false

func bind_bell_tower(tower_root: Node3D) -> void:
	if tower_root == null or not is_instance_valid(tower_root):
		_bell_tower_ref = null
		_tower_eye_light_ref = null
		return
	_bell_tower_ref = weakref(tower_root)
	_hide_static_bell_tower_beams(tower_root)
	var glow_node: Node = tower_root.find_child("PanopticonEyeGlowLight", true, false)
	if glow_node is Light3D:
		_tower_eye_light_ref = weakref(glow_node)

func get_cone_range() -> float:
	return cone_range

func get_base_sweep_speed_deg() -> float:
	return base_sweep_speed_deg

func get_current_sweep_speed_deg() -> float:
	return _cur_speed

func get_sweep_speed_deg() -> float:
	return _cur_speed

func get_sweep_angle_deg() -> float:
	return _sweep_angle_deg

func set_sweep_angle_deg(deg: float) -> void:
	if is_finite(deg):
		_sweep_angle_deg = fposmod(deg, 360.0)
		_apply_beam_transform()

func is_tracking_player() -> bool:
	return false

func get_lock_progress() -> float:
	return 0.0

func is_in_steam_tunnels(_world_pos: Vector3) -> bool:
	return false

func is_in_cryo_fog(_world_pos: Vector3) -> bool:
	return false

func has_line_of_sight(_world_pos: Vector3, _target_node: Node3D = null) -> bool:
	return false

func set_curse_enabled(enabled: bool) -> void:
	curse_enabled = enabled

func is_curse_enabled() -> bool:
	return false

func is_panopticon_disabled() -> bool:
	return false

func is_curse_extinguished() -> bool:
	return true

func is_bell_tower_extinguished() -> bool:
	return true

func is_curse_active() -> bool:
	return false

func is_under_bell_tower_arches(_world_pos: Vector3) -> bool:
	return false

func check_curse_protocol(_target_or_pos: Variant = null) -> bool:
	return false

func check_bell_tower_curse(_target_or_pos: Variant = null) -> bool:
	return false

func evaluate_curse_zone(_target_or_pos: Variant = null) -> bool:
	return false

func on_arch_entered(_target_or_pos: Variant = null) -> bool:
	return false

func trigger_curse_protocol(_target_or_pos: Variant = null) -> void:
	pass

func trigger_bell_tower_curse(_target_or_pos: Variant = null) -> void:
	pass

func notify_coupler_destroyed(_coupler_or_index: Variant = null) -> void:
	pass

func on_coupler_destroyed(_coupler_or_index: Variant = null) -> void:
	pass

func destroy_coupler(_coupler_or_index: Variant = null) -> void:
	pass

func register_coupler_destroyed(_coupler_or_index: Variant = null) -> void:
	pass

func get_remaining_couplers() -> int:
	return 0

func get_destroyed_coupler_count() -> int:
	return 0

func reset_couplers() -> void:
	pass

func is_stunned() -> bool:
	return false

func get_stun_remaining() -> float:
	return 0.0

func get_stun_timer() -> float:
	return 0.0
