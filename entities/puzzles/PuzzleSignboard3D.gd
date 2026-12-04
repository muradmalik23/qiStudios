class_name PuzzleSignboard3D
extends Node3D
## Portal-inspired 3D Backlit Architectural Chamber Placard & Live Telemetry Signboard.
## Self-constructs a 1.35m x 1.85m x 0.08m obsidian & brushed-bronze wall bezel with a
## frosted slate-alabaster backlit diagnostic panel, chamber number & title typography,
## 3D beveled geometric hazard badge tiles, and live [■] / [□] HDR emissive pip indicators
## synchronized via duck-typed conduit signals and polling.

const _UIThemeFactoryScript = preload("res://ui/UIThemeFactory.gd")

const SIGNBOARD_WIDTH_M: float = 1.35
const SIGNBOARD_HEIGHT_M: float = 1.85
const SIGNBOARD_DEPTH_M: float = 0.08

const _MAX_PIPS: int = 16
const _MAX_PIPS_PER_ROW: int = 8
const _MAX_HAZARD_TILES: int = 6

const _PIP_CHAR_ACTIVE: String = "[■]"
const _PIP_CHAR_INACTIVE: String = "[□]"

# Active [■]: Luminous HDR Purdue Gold; Inactive [□]: Muted Crimson.
const COLOR_PIP_ACTIVE_ALBEDO: Color = Color(1.0, 0.78, 0.24, 1.0)
const COLOR_PIP_ACTIVE_EMISSION: Color = Color(1.0, 0.74, 0.14, 1.0)
const ENERGY_PIP_ACTIVE: float = 3.4

const COLOR_PIP_INACTIVE_ALBEDO: Color = Color(0.42, 0.09, 0.12, 1.0)
const COLOR_PIP_INACTIVE_EMISSION: Color = Color(0.58, 0.10, 0.14, 1.0)
const ENERGY_PIP_INACTIVE: float = 0.85

# Face panel & top status header accent palette.
const COLOR_FACE_UNPOWERED_ALBEDO: Color = Color(0.115, 0.128, 0.152, 1.0)
const COLOR_FACE_UNPOWERED_EMISSION: Color = Color(0.16, 0.175, 0.215, 1.0)
const ENERGY_FACE_UNPOWERED: float = 0.28

const COLOR_FACE_POWERED_ALBEDO: Color = Color(0.165, 0.168, 0.176, 1.0)
const COLOR_FACE_POWERED_EMISSION: Color = Color(0.34, 0.30, 0.22, 1.0)
const ENERGY_FACE_POWERED: float = 0.52

const COLOR_HEADER_UNPOWERED_ALBEDO: Color = Color(0.56, 0.11, 0.14, 1.0)
const COLOR_HEADER_UNPOWERED_EMISSION: Color = Color(0.58, 0.10, 0.14, 1.0)
const ENERGY_HEADER_UNPOWERED: float = 1.05

const COLOR_HEADER_POWERED_ALBEDO: Color = Color(0.96, 0.75, 0.22, 1.0)
const COLOR_HEADER_POWERED_EMISSION: Color = Color(1.0, 0.74, 0.14, 1.0)
const ENERGY_HEADER_POWERED: float = 2.85

# Typography palette.
const COLOR_TEXT_NUMBER_UNPOWERED: Color = Color(0.955, 0.945, 0.920, 1.0)
const COLOR_TEXT_NUMBER_POWERED: Color = Color(1.0, 0.935, 0.760, 1.0)
const COLOR_TEXT_TITLE_UNPOWERED: Color = Color(0.84, 0.69, 0.36, 1.0)
const COLOR_TEXT_TITLE_POWERED: Color = Color(1.0, 0.82, 0.34, 1.0)
const COLOR_TEXT_SUBTITLE: Color = Color(0.70, 0.75, 0.82, 1.0)
const COLOR_TEXT_HAZARD: Color = Color(0.95, 0.88, 0.74, 1.0)
const COLOR_TEXT_HAZARD_IDLE: Color = Color(0.54, 0.58, 0.65, 0.92)
const COLOR_TEXT_PIP_POWERED: Color = Color(1.0, 0.80, 0.26, 1.0)
const COLOR_TEXT_PIP_PARTIAL: Color = Color(0.953, 0.941, 0.918, 1.0)
const COLOR_TEXT_PIP_UNPOWERED: Color = Color(0.86, 0.42, 0.45, 1.0)
const COLOR_LABEL_OUTLINE: Color = Color(0.024, 0.030, 0.042, 0.88)

# Orthonormal right-handed basis mapping local +Y extrusion onto +Z (front face).
const _BASIS_FACE_PLUS_Z: Basis = Basis(
	Vector3(1.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 1.0),
	Vector3(0.0, -1.0, 0.0)
)

signal signboard_power_changed(powered: bool)
signal signboard_telemetry_updated(pip_string: String, powered: bool)

var _chamber_number: int = 1
@export var chamber_number: int = 1:
	get:
		return _chamber_number
	set(value):
		_chamber_number = value
		if _built:
			_refresh_header_labels()

var _chamber_title: String = "CAPACITOR INDUCTION"
@export var chamber_title: String = "CAPACITOR INDUCTION":
	get:
		return _chamber_title
	set(value):
		_chamber_title = value
		if _built:
			_refresh_header_labels()

var _subtitle_text: String = "ECE TEST CHAMBER · LIVE TELEMETRY"
@export var subtitle_text: String = "ECE TEST CHAMBER · LIVE TELEMETRY":
	get:
		return _subtitle_text
	set(value):
		_subtitle_text = value
		if _built:
			_refresh_header_labels()

var _active_hazards: PackedStringArray = PackedStringArray()
@export var active_hazards: PackedStringArray = PackedStringArray():
	get:
		return _active_hazards
	set(value):
		_active_hazards = value.duplicate()
		if _built:
			_rebuild_hazard_tiles()

var _conduit_line_path: NodePath = NodePath()
@export var conduit_line_path: NodePath = NodePath():
	get:
		return _conduit_line_path
	set(value):
		_conduit_line_path = value
		if is_inside_tree():
			if _conduit_line_path.is_empty():
				bind_conduit_line(null)
			else:
				var resolved: Node = get_node_or_null(_conduit_line_path)
				bind_conduit_line(resolved)

var _total_pips_override: int = 0
@export var total_pips_override: int = 0:
	get:
		return _total_pips_override
	set(value):
		_total_pips_override = maxi(value, 0)
		_sync_telemetry(true)

# Internal state & scene nodes.
var _built: bool = false
var _is_powered: bool = false
var _bound_conduit: Variant = null
var _pip_states: Array[bool] = [false]
var _last_applied_powered: bool = false
var _last_applied_pips: Array[bool] = []
var _has_applied_once: bool = false

var _frame_mesh: MeshInstance3D = null
var _face_mesh: MeshInstance3D = null
var _header_accent_mesh: MeshInstance3D = null
var _backlight: OmniLight3D = null
var _chamber_number_label: Label3D = null
var _chamber_title_label: Label3D = null
var _subtitle_label: Label3D = null
var _hazard_tiles_root: Node3D = null
var _pip_blocks_root: Node3D = null
var _pip_readout_label: Label3D = null

var _face_mat: StandardMaterial3D = null
var _header_accent_mat: StandardMaterial3D = null
var _hazard_glyph_mat: StandardMaterial3D = null
var _pip_materials: Array[StandardMaterial3D] = []


# ==============================================================================
# Lifecycle
# ==============================================================================

func _enter_tree() -> void:
	if not is_in_group(&"puzzle_signboards"):
		add_to_group(&"puzzle_signboards")
	if _built and is_instance_valid(_bound_conduit):
		_connect_bound_conduit_signal()


func _ready() -> void:
	if not is_in_group(&"puzzle_signboards"):
		add_to_group(&"puzzle_signboards")

	if not _built:
		_build_signboard_hierarchy()
		_built = true

	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null
		if not _conduit_line_path.is_empty():
			_try_resolve_conduit_path()

	_refresh_header_labels()
	_rebuild_hazard_tiles()
	_sync_telemetry(true)


func _exit_tree() -> void:
	_disconnect_bound_conduit_signal()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return

	if not is_instance_valid(_bound_conduit):
		if typeof(_bound_conduit) != TYPE_NIL:
			_bound_conduit = null
			_sync_telemetry(false)
		if not _conduit_line_path.is_empty() and is_inside_tree():
			_try_resolve_conduit_path()

	if is_instance_valid(_bound_conduit):
		_sync_telemetry(false)


# ==============================================================================
# Public API
# ==============================================================================

func bind_conduit_line(conduit: Node) -> void:
	_disconnect_bound_conduit_signal()

	if not is_instance_valid(conduit) or conduit == self:
		_bound_conduit = null
		_sync_telemetry(true)
		return

	_bound_conduit = conduit
	_connect_bound_conduit_signal()
	_sync_telemetry(true)


func set_chamber_info(num: int, title: String, hazards: PackedStringArray = PackedStringArray()) -> void:
	_chamber_number = num
	_chamber_title = title
	_active_hazards = hazards.duplicate()
	if _built:
		_refresh_header_labels()
		_rebuild_hazard_tiles()


func set_powered(active: bool) -> void:
	var prev_powered: bool = _is_powered
	_is_powered = active
	_refresh_pips_preserving_explicit_power()
	if _built:
		_apply_visual_telemetry(true)
	if prev_powered != _is_powered:
		signboard_power_changed.emit(_is_powered)
		signboard_telemetry_updated.emit(_format_pip_states(_pip_states), _is_powered)


func is_powered() -> bool:
	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null
		if not _conduit_line_path.is_empty() and is_inside_tree():
			_try_resolve_conduit_path()
	if is_instance_valid(_bound_conduit):
		var live_conduit: Node = _bound_conduit as Node
		if live_conduit != null and live_conduit.has_method(&"is_powered"):
			_is_powered = bool(live_conduit.call(&"is_powered"))
	return _is_powered


func get_pip_string() -> String:
	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null
		if not _conduit_line_path.is_empty() and is_inside_tree():
			_try_resolve_conduit_path()
	_sync_telemetry(false)
	return _format_pip_states(_pip_states)


func get_display_summary() -> String:
	var num_str: String = "CHAMBER %02d" % maxi(_chamber_number, 0)
	var title_str: String = _sanitize_ui_text(_chamber_title).to_upper()
	var sub_str: String = _sanitize_ui_text(_subtitle_text).to_upper()
	var clean_hazards: PackedStringArray = _get_sanitized_hazards()
	var pip_str: String = get_pip_string()

	var parts: PackedStringArray = PackedStringArray()
	parts.append(num_str)
	if not title_str.is_empty():
		parts.append(title_str)
	if not sub_str.is_empty():
		parts.append(sub_str)
	if not clean_hazards.is_empty():
		parts.append(", ".join(clean_hazards))
	parts.append(pip_str)

	return _sanitize_ui_text(" · ".join(parts))


func get_pip_states() -> Array[bool]:
	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null
		if not _conduit_line_path.is_empty() and is_inside_tree():
			_try_resolve_conduit_path()
	_sync_telemetry(false)
	return _pip_states.duplicate()


func get_pip_count() -> int:
	return get_pip_states().size()


func get_bound_conduit() -> Node:
	if is_instance_valid(_bound_conduit) and _bound_conduit is Node:
		return _bound_conduit as Node
	_bound_conduit = null
	return null


# ==============================================================================
# Conduit Signal & Telemetry Synchronization
# ==============================================================================

func _try_resolve_conduit_path() -> void:
	if _conduit_line_path.is_empty() or not is_inside_tree():
		return
	var candidate: Node = get_node_or_null(_conduit_line_path)
	if is_instance_valid(candidate) and candidate != self:
		bind_conduit_line(candidate)


func _connect_bound_conduit_signal() -> void:
	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null
		return
	var live_conduit: Node = _bound_conduit as Node
	if live_conduit != null and live_conduit.has_signal(&"conduit_power_changed"):
		if not live_conduit.is_connected(&"conduit_power_changed", _on_conduit_power_changed):
			live_conduit.connect(&"conduit_power_changed", _on_conduit_power_changed)


func _disconnect_bound_conduit_signal() -> void:
	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null
		return
	var live_conduit: Node = _bound_conduit as Node
	if live_conduit != null and live_conduit.has_signal(&"conduit_power_changed"):
		if live_conduit.is_connected(&"conduit_power_changed", _on_conduit_power_changed):
			live_conduit.disconnect(&"conduit_power_changed", _on_conduit_power_changed)


func _on_conduit_power_changed(
	_cid: Variant = null,
	_powered: Variant = null,
	_extra: Variant = null
) -> void:
	if is_instance_valid(_bound_conduit):
		var live_conduit: Node = _bound_conduit as Node
		if live_conduit != null and not live_conduit.has_method(&"is_powered"):
			if typeof(_powered) == TYPE_BOOL:
				_is_powered = bool(_powered)
			elif typeof(_cid) == TYPE_BOOL:
				_is_powered = bool(_cid)
	else:
		_bound_conduit = null
	_sync_telemetry(false)


func _extract_conduit_raw_states(conduit_var: Variant) -> Array[bool]:
	var raw_states: Array[bool] = []
	if not is_instance_valid(conduit_var):
		return raw_states
	var conduit: Node = conduit_var as Node
	if conduit == null:
		return raw_states

	if conduit.has_method(&"get_input_states"):
		var states_var: Variant = conduit.call(&"get_input_states")
		if typeof(states_var) == TYPE_ARRAY:
			var arr: Array = states_var
			for entry: Variant in arr:
				raw_states.append(bool(entry))
		elif typeof(states_var) == TYPE_PACKED_BYTE_ARRAY:
			var bytes: PackedByteArray = states_var
			for b: int in bytes:
				raw_states.append(b != 0)
		elif typeof(states_var) == TYPE_DICTIONARY:
			var dict_val: Dictionary = states_var
			for k: Variant in dict_val.keys():
				raw_states.append(bool(dict_val[k]))
	elif conduit.has_method(&"get_input_count"):
		var cnt_var: Variant = conduit.call(&"get_input_count")
		if typeof(cnt_var) == TYPE_INT or typeof(cnt_var) == TYPE_FLOAT:
			var cnt: int = int(cnt_var)
			if cnt > 0:
				var fallback_state: bool = _is_powered
				if conduit.has_method(&"is_powered"):
					fallback_state = bool(conduit.call(&"is_powered"))
				var clamped: int = clampi(cnt, 1, _MAX_PIPS)
				for _idx: int in range(clamped):
					raw_states.append(fallback_state)

	return raw_states


func _compute_desired_pips(read_conduit_power: bool) -> Array[bool]:
	var next_pips: Array[bool] = []

	if not is_instance_valid(_bound_conduit):
		_bound_conduit = null

	if is_instance_valid(_bound_conduit):
		var live_conduit: Node = _bound_conduit as Node
		if read_conduit_power and live_conduit != null and live_conduit.has_method(&"is_powered"):
			_is_powered = bool(live_conduit.call(&"is_powered"))

		var raw_states: Array[bool] = _extract_conduit_raw_states(_bound_conduit)
		if _total_pips_override > 0:
			var target_cnt: int = clampi(_total_pips_override, 1, _MAX_PIPS)
			var raw_empty: bool = raw_states.is_empty()
			for i: int in range(target_cnt):
				if i < raw_states.size():
					next_pips.append(raw_states[i])
				elif raw_empty:
					next_pips.append(_is_powered)
				else:
					next_pips.append(false)
		elif not raw_states.is_empty():
			var capped_cnt: int = mini(raw_states.size(), _MAX_PIPS)
			for i: int in range(capped_cnt):
				next_pips.append(raw_states[i])
		else:
			next_pips.append(_is_powered)
	else:
		var fallback_cnt: int = clampi(_total_pips_override, 1, _MAX_PIPS) if _total_pips_override > 0 else 1
		for _i: int in range(fallback_cnt):
			next_pips.append(_is_powered)

	if next_pips.is_empty():
		next_pips.append(_is_powered)
	return next_pips


func _refresh_pips_preserving_explicit_power() -> void:
	_pip_states = _compute_desired_pips(false)


func _sync_telemetry(force_visuals: bool) -> void:
	var prev_powered: bool = _is_powered
	var prev_pips: Array[bool] = _pip_states.duplicate()

	_pip_states = _compute_desired_pips(true)

	var power_changed: bool = (prev_powered != _is_powered)
	var pips_changed: bool = not _bool_arrays_equal(prev_pips, _pip_states)
	var needs_apply: bool = (
		force_visuals
		or not _has_applied_once
		or (_is_powered != _last_applied_powered)
		or not _bool_arrays_equal(_pip_states, _last_applied_pips)
	)

	if _built and needs_apply:
		_apply_visual_telemetry(force_visuals)

	if power_changed:
		signboard_power_changed.emit(_is_powered)
	if power_changed or pips_changed:
		signboard_telemetry_updated.emit(_format_pip_states(_pip_states), _is_powered)


# ==============================================================================
# Procedural 3D Signboard Construction (1.35m x 1.85m x 0.08m)
# ==============================================================================

func _build_signboard_hierarchy() -> void:
	_ensure_instance_materials()

	# 1. Obsidian & Brushed-Bronze Architectural Bezel (1.35m x 1.85m x 0.08m).
	_frame_mesh = _ensure_mesh_child("SignboardFrameMesh")
	_frame_mesh.mesh = _build_frame_array_mesh()

	# 2. Backlit Frosted Diagnostic Face Panel.
	_face_mesh = _ensure_mesh_child("SignboardFaceMesh")
	_face_mesh.mesh = _build_face_array_mesh()
	_face_mesh.material_override = _face_mat

	# 3. Top Status Header Accent Strip (Muted Crimson <-> Luminous Purdue Gold).
	_header_accent_mesh = _ensure_mesh_child("HeaderAccentMesh")
	_header_accent_mesh.mesh = _build_header_accent_mesh()
	_header_accent_mesh.material_override = _header_accent_mat

	# 4. Soft Architectural OmniLight3D Backlight.
	var existing_light: Node = get_node_or_null("SignboardBacklight")
	if existing_light != null and is_instance_valid(existing_light) and existing_light is OmniLight3D:
		_backlight = existing_light as OmniLight3D
	else:
		_backlight = OmniLight3D.new()
		_backlight.name = "SignboardBacklight"
		add_child(_backlight)
	_backlight.position = Vector3(0.0, 0.08, 0.22)
	_backlight.shadow_enabled = false
	_backlight.omni_range = 2.4
	_backlight.omni_attenuation = 1.15
	_backlight.distance_fade_enabled = true
	_backlight.distance_fade_begin = 28.0
	_backlight.distance_fade_length = 10.0

	var font_display_bold: Font = _resolve_ui_font(&"display_bold")
	var font_display_semi: Font = _resolve_ui_font(&"display_semibold")
	var font_mono_bold: Font = _resolve_ui_font(&"mono_bold")

	# 5. Crisp Backlit Label3D Readouts (proud of face at z = +0.046m, unshaded).
	_chamber_number_label = _ensure_label_child("ChamberNumberLabel")
	_configure_label3d(
		_chamber_number_label,
		Vector3(0.0, 0.625, 0.046),
		0.0015,
		90,
		font_display_bold,
		COLOR_TEXT_NUMBER_UNPOWERED,
		8,
		TextServer.AUTOWRAP_OFF,
		760.0
	)

	_chamber_title_label = _ensure_label_child("ChamberTitleLabel")
	_configure_label3d(
		_chamber_title_label,
		Vector3(0.0, 0.415, 0.046),
		0.0014,
		52,
		font_display_semi,
		COLOR_TEXT_TITLE_UNPOWERED,
		6,
		TextServer.AUTOWRAP_WORD_SMART,
		790.0
	)

	_subtitle_label = _ensure_label_child("SubtitleLabel")
	_configure_label3d(
		_subtitle_label,
		Vector3(0.0, 0.180, 0.046),
		0.0012,
		34,
		font_mono_bold,
		COLOR_TEXT_SUBTITLE,
		5,
		TextServer.AUTOWRAP_WORD_SMART,
		920.0
	)

	# 6. Hazard Badges / 3D Geometric Hazard Tiles Root.
	_hazard_tiles_root = _ensure_node3d_child("HazardTilesRoot")
	_hazard_tiles_root.position = Vector3(0.0, -0.130, 0.0)

	# 7. Live [■] [□] 3D Emissive Pip Blocks Root + PipReadoutLabel.
	_pip_blocks_root = _ensure_node3d_child("PipBlocksRoot")
	_pip_blocks_root.position = Vector3(0.0, -0.535, 0.0)

	# Keep default fallback font on PipReadoutLabel so Unicode U+25A0 / U+25A1 render crisply.
	_pip_readout_label = _ensure_label_child("PipReadoutLabel")
	_configure_label3d(
		_pip_readout_label,
		Vector3(0.0, -0.735, 0.046),
		0.0014,
		50,
		null,
		COLOR_TEXT_PIP_UNPOWERED,
		7,
		TextServer.AUTOWRAP_OFF,
		800.0
	)


func _ensure_instance_materials() -> void:
	if _face_mat == null:
		_face_mat = StandardMaterial3D.new()
		_face_mat.vertex_color_use_as_albedo = false
		_face_mat.albedo_color = COLOR_FACE_UNPOWERED_ALBEDO
		_face_mat.roughness = 0.80
		_face_mat.metallic = 0.08
		_face_mat.metallic_specular = 0.35
		_face_mat.emission_enabled = true
		_face_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		_face_mat.emission = COLOR_FACE_UNPOWERED_EMISSION
		_face_mat.emission_energy_multiplier = ENERGY_FACE_UNPOWERED

	if _header_accent_mat == null:
		_header_accent_mat = StandardMaterial3D.new()
		_header_accent_mat.vertex_color_use_as_albedo = false
		_header_accent_mat.albedo_color = COLOR_HEADER_UNPOWERED_ALBEDO
		_header_accent_mat.roughness = 0.30
		_header_accent_mat.metallic = 0.18
		_header_accent_mat.emission_enabled = true
		_header_accent_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		_header_accent_mat.emission = COLOR_HEADER_UNPOWERED_EMISSION
		_header_accent_mat.emission_energy_multiplier = ENERGY_HEADER_UNPOWERED

	if _hazard_glyph_mat == null:
		_hazard_glyph_mat = StandardMaterial3D.new()
		_hazard_glyph_mat.vertex_color_use_as_albedo = false
		_hazard_glyph_mat.albedo_color = Color(0.92, 0.64, 0.22, 1.0)
		_hazard_glyph_mat.roughness = 0.28
		_hazard_glyph_mat.metallic = 0.24
		_hazard_glyph_mat.emission_enabled = true
		_hazard_glyph_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		_hazard_glyph_mat.emission = Color(0.96, 0.62, 0.16, 1.0)
		_hazard_glyph_mat.emission_energy_multiplier = 1.65


func _build_frame_array_mesh() -> ArrayMesh:
	var vc_dark_b: Color = ArchPrimitives.encode_vcolor(0.76, 0.12, 0.0, 0.0)
	var vc_dark_t: Color = ArchPrimitives.encode_vcolor(0.98, 0.04, 0.0, 0.0)
	var vc_bronze_b: Color = ArchPrimitives.encode_vcolor(0.84, 0.08, 0.0, 0.1)
	var vc_bronze_t: Color = ArchPrimitives.encode_vcolor(1.00, 0.02, 0.0, 0.1)

	# Surface 0: Obsidian dark-metal outer structural chassis (exact 1.35m x 1.85m x 0.08m).
	var st_dark: SurfaceTool = ArchPrimitives.begin_surface()
	# Rear structural mounting backplate: Z [-0.040, +0.008].
	ArchPrimitives.add_box(
		st_dark,
		Vector3(0.0, 0.0, -0.016),
		Vector3(SIGNBOARD_WIDTH_M, SIGNBOARD_HEIGHT_M, 0.048),
		vc_dark_b,
		vc_dark_t
	)
	# Perimeter bezel walls: Z [+0.008, +0.040] (total Z span = 0.080m).
	ArchPrimitives.add_box(
		st_dark,
		Vector3(0.0, 0.8975, 0.024),
		Vector3(SIGNBOARD_WIDTH_M, 0.055, 0.032),
		vc_dark_b,
		vc_dark_t
	)
	ArchPrimitives.add_box(
		st_dark,
		Vector3(0.0, -0.8975, 0.024),
		Vector3(SIGNBOARD_WIDTH_M, 0.055, 0.032),
		vc_dark_b,
		vc_dark_t
	)
	ArchPrimitives.add_box(
		st_dark,
		Vector3(-0.6475, 0.0, 0.024),
		Vector3(0.055, 1.74, 0.032),
		vc_dark_b,
		vc_dark_t
	)
	ArchPrimitives.add_box(
		st_dark,
		Vector3(0.6475, 0.0, 0.024),
		Vector3(0.055, 1.74, 0.032),
		vc_dark_b,
		vc_dark_t
	)
	var frame_array_mesh: ArrayMesh = ArchPrimitives.commit_surface(
		st_dark,
		MaterialLibrary.get_dark_metal(),
		null,
		false
	)

	# Surface 1: Brushed-bronze beveled inner perimeter trim, corner fasteners & section rules.
	var st_bronze: SurfaceTool = ArchPrimitives.begin_surface()
	# Inner perimeter trim rails framing the diagnostic window.
	ArchPrimitives.add_tapered_prism(
		st_bronze,
		Vector3(0.0, 0.863, 0.024),
		Vector2(1.240, 0.014),
		Vector2(1.232, 0.008),
		0.014,
		vc_bronze_b,
		vc_bronze_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	ArchPrimitives.add_tapered_prism(
		st_bronze,
		Vector3(0.0, -0.863, 0.024),
		Vector2(1.240, 0.014),
		Vector2(1.232, 0.008),
		0.014,
		vc_bronze_b,
		vc_bronze_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	ArchPrimitives.add_tapered_prism(
		st_bronze,
		Vector3(-0.613, 0.0, 0.024),
		Vector2(0.014, 1.712),
		Vector2(0.008, 1.704),
		0.014,
		vc_bronze_b,
		vc_bronze_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	ArchPrimitives.add_tapered_prism(
		st_bronze,
		Vector3(0.613, 0.0, 0.024),
		Vector2(0.014, 1.712),
		Vector2(0.008, 1.704),
		0.014,
		vc_bronze_b,
		vc_bronze_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)

	# Horizontal architectural section divider rules.
	var divider_ys: PackedFloat32Array = PackedFloat32Array([0.265, 0.095, -0.355])
	for div_y: float in divider_ys:
		ArchPrimitives.add_tapered_prism(
			st_bronze,
			Vector3(0.0, div_y, 0.024),
			Vector2(1.130, 0.009),
			Vector2(1.122, 0.005),
			0.010,
			vc_bronze_b,
			vc_bronze_t,
			1.0,
			_BASIS_FACE_PLUS_Z
		)

	# Four corner octagonal bronze anchor caps (kept flush inside z <= +0.040m).
	var corner_xs: PackedFloat32Array = PackedFloat32Array([-0.646, 0.646])
	var corner_ys: PackedFloat32Array = PackedFloat32Array([-0.896, 0.896])
	for cx: float in corner_xs:
		for cy: float in corner_ys:
			ArchPrimitives.add_cylinder(
				st_bronze,
				Vector3(cx, cy, 0.036),
				0.013,
				0.010,
				0.004,
				8,
				false,
				true,
				vc_bronze_b,
				vc_bronze_t,
				_BASIS_FACE_PLUS_Z
			)

	ArchPrimitives.commit_surface(
		st_bronze,
		MaterialLibrary.get_bronze_gold_metal(),
		frame_array_mesh,
		false
	)
	return frame_array_mesh


func _build_face_array_mesh() -> ArrayMesh:
	var vc_b: Color = ArchPrimitives.encode_vcolor(0.90, 0.04, 0.0, 0.0)
	var vc_t: Color = ArchPrimitives.encode_vcolor(1.00, 0.00, 0.0, 0.0)
	var st_face: SurfaceTool = ArchPrimitives.begin_surface()
	# Recessed diagnostic frosted slate-alabaster panel (front surface at z = +0.024m).
	ArchPrimitives.add_box(
		st_face,
		Vector3(0.0, 0.0, 0.016),
		Vector3(1.212, 1.712, 0.016),
		vc_b,
		vc_t
	)
	return ArchPrimitives.commit_surface(st_face, null, null, false)


func _build_header_accent_mesh() -> ArrayMesh:
	var vc_b: Color = ArchPrimitives.encode_vcolor(0.92, 0.02, 0.0, 0.0)
	var vc_t: Color = ArchPrimitives.encode_vcolor(1.00, 0.00, 0.0, 0.0)
	var st_hdr: SurfaceTool = ArchPrimitives.begin_surface()
	ArchPrimitives.add_tapered_prism(
		st_hdr,
		Vector3(0.0, 0.790, 0.024),
		Vector2(1.130, 0.036),
		Vector2(1.118, 0.024),
		0.013,
		vc_b,
		vc_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	return ArchPrimitives.commit_surface(st_hdr, null, null, false)


# ==============================================================================
# Dynamic 3D Hazard Tiles & Live [■] [□] Pip Blocks
# ==============================================================================

func _refresh_header_labels() -> void:
	if not _built:
		return
	if _chamber_number_label != null and is_instance_valid(_chamber_number_label):
		_chamber_number_label.text = "CHAMBER %02d" % maxi(_chamber_number, 0)
	if _chamber_title_label != null and is_instance_valid(_chamber_title_label):
		var clean_title: String = _sanitize_ui_text(_chamber_title).to_upper()
		_chamber_title_label.text = clean_title if not clean_title.is_empty() else "TEST CHAMBER"
	if _subtitle_label != null and is_instance_valid(_subtitle_label):
		var clean_sub: String = _sanitize_ui_text(_subtitle_text).to_upper()
		_subtitle_label.text = clean_sub if not clean_sub.is_empty() else "ECE TEST CHAMBER · LIVE TELEMETRY"


func _rebuild_hazard_tiles() -> void:
	if not _built or _hazard_tiles_root == null or not is_instance_valid(_hazard_tiles_root):
		return

	_clear_children_immediate(_hazard_tiles_root)
	_ensure_instance_materials()

	var hazards: PackedStringArray = _get_sanitized_hazards()
	var total: int = mini(hazards.size(), _MAX_HAZARD_TILES)
	var font_mono: Font = _resolve_ui_font(&"mono_bold")

	if total <= 0:
		# Subtle architectural inactive hazard slot rule when active_hazards is empty.
		var idle_mesh_inst := MeshInstance3D.new()
		idle_mesh_inst.name = "HazardIdleRuleMesh"
		var st_idle_dark: SurfaceTool = ArchPrimitives.begin_surface()
		var st_idle_bronze: SurfaceTool = ArchPrimitives.begin_surface()
		var vc_b: Color = ArchPrimitives.encode_vcolor(0.82, 0.06, 0.0, 0.0)
		var vc_t: Color = ArchPrimitives.encode_vcolor(0.98, 0.02, 0.0, 0.0)
		for slot_i: int in range(3):
			var slot_x: float = float(slot_i - 1) * 0.375
			ArchPrimitives.add_tapered_prism(
				st_idle_dark,
				Vector3(slot_x, 0.0, 0.024),
				Vector2(0.340, 0.145),
				Vector2(0.328, 0.133),
				0.006,
				vc_b,
				vc_t,
				1.0,
				_BASIS_FACE_PLUS_Z
			)
			ArchPrimitives.add_tapered_prism(
				st_idle_bronze,
				Vector3(slot_x, -0.056, 0.030),
				Vector2(0.240, 0.006),
				Vector2(0.236, 0.004),
				0.004,
				vc_b,
				vc_t,
				1.0,
				_BASIS_FACE_PLUS_Z
			)
		var idle_arr: ArrayMesh = ArchPrimitives.commit_surface(
			st_idle_dark,
			MaterialLibrary.get_dark_metal(),
			null,
			false
		)
		ArchPrimitives.commit_surface(
			st_idle_bronze,
			MaterialLibrary.get_bronze_gold_metal(),
			idle_arr,
			false
		)
		idle_mesh_inst.mesh = idle_arr
		_hazard_tiles_root.add_child(idle_mesh_inst)

		var idle_lbl := Label3D.new()
		idle_lbl.name = "HazardIdleLabel"
		_configure_label3d(
			idle_lbl,
			Vector3(0.0, 0.006, 0.046),
			0.00115,
			28,
			font_mono,
			COLOR_TEXT_HAZARD_IDLE,
			5,
			TextServer.AUTOWRAP_WORD_SMART,
			940.0
		)
		idle_lbl.text = "NOMINAL ENVIRONMENT · ZERO ACTIVE HAZARDS"
		_hazard_tiles_root.add_child(idle_lbl)
		return

	var rows: int = 1 if total <= 3 else 2
	var max_cols: int = total if rows == 1 else int(ceili(float(total) * 0.5))
	var gap_x: float = 0.035
	var avail_w: float = 1.11
	var tile_w: float = minf(0.355, (avail_w - float(maxi(max_cols - 1, 0)) * gap_x) / float(maxi(max_cols, 1)))
	var tile_h: float = 0.275 if rows == 1 else 0.172
	var row_step_y: float = 0.192

	for idx: int in range(total):
		var row_idx: int = 0 if rows == 1 else (idx / max_cols)
		var cols_in_row: int = total if rows == 1 else mini(max_cols, total - row_idx * max_cols)
		var col_idx: int = idx if rows == 1 else (idx - row_idx * max_cols)

		var row_span_w: float = float(cols_in_row) * tile_w + float(maxi(cols_in_row - 1, 0)) * gap_x
		var tile_x: float = -0.5 * row_span_w + (float(col_idx) + 0.5) * tile_w + float(col_idx) * gap_x
		var tile_y: float = 0.0 if rows == 1 else ((0.5 - float(row_idx)) * row_step_y)

		# Strictly indexed child node names (never embedding raw hazard strings into Node.name).
		var tile_root := Node3D.new()
		tile_root.name = "HazardTile_%d" % idx
		tile_root.position = Vector3(tile_x, tile_y, 0.0)
		_hazard_tiles_root.add_child(tile_root)

		var plate_mesh := MeshInstance3D.new()
		plate_mesh.name = "HazardPlate_%d" % idx
		plate_mesh.mesh = _build_single_hazard_plate_mesh(tile_w, tile_h)
		tile_root.add_child(plate_mesh)

		var hazard_caption: String = hazards[idx]
		var glyph_mesh := MeshInstance3D.new()
		glyph_mesh.name = "HazardGlyph_%d" % idx
		var glyph_y: float = tile_h * 0.18
		var glyph_r: float = minf(tile_w, tile_h) * (0.19 if rows == 1 else 0.21)
		glyph_mesh.mesh = _build_hazard_glyph_mesh(hazard_caption, glyph_y, glyph_r)
		glyph_mesh.material_override = _hazard_glyph_mat
		tile_root.add_child(glyph_mesh)

		var haz_label := Label3D.new()
		haz_label.name = "HazardLabel_%d" % idx
		var lbl_y: float = -tile_h * 0.24
		var px_size: float = 0.0011 if rows == 1 else 0.0010
		var f_size: int = 26 if rows == 1 else 23
		var wrap_px: float = (tile_w - 0.032) / px_size
		_configure_label3d(
			haz_label,
			Vector3(0.0, lbl_y, 0.046),
			px_size,
			f_size,
			font_mono,
			COLOR_TEXT_HAZARD,
			5,
			TextServer.AUTOWRAP_WORD_SMART,
			wrap_px
		)
		haz_label.text = hazard_caption
		tile_root.add_child(haz_label)


func _build_single_hazard_plate_mesh(tile_w: float, tile_h: float) -> ArrayMesh:
	var vc_b: Color = ArchPrimitives.encode_vcolor(0.78, 0.10, 0.0, 0.0)
	var vc_t: Color = ArchPrimitives.encode_vcolor(0.98, 0.02, 0.0, 0.0)

	var st_bronze: SurfaceTool = ArchPrimitives.begin_surface()
	ArchPrimitives.add_tapered_prism(
		st_bronze,
		Vector3(0.0, 0.0, 0.024),
		Vector2(tile_w, tile_h),
		Vector2(maxf(tile_w - 0.010, 0.02), maxf(tile_h - 0.010, 0.02)),
		0.006,
		vc_b,
		vc_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	var plate_arr: ArrayMesh = ArchPrimitives.commit_surface(
		st_bronze,
		MaterialLibrary.get_bronze_gold_metal(),
		null,
		false
	)

	var st_dark: SurfaceTool = ArchPrimitives.begin_surface()
	ArchPrimitives.add_tapered_prism(
		st_dark,
		Vector3(0.0, 0.0, 0.030),
		Vector2(maxf(tile_w - 0.018, 0.02), maxf(tile_h - 0.018, 0.02)),
		Vector2(maxf(tile_w - 0.028, 0.02), maxf(tile_h - 0.028, 0.02)),
		0.005,
		vc_b,
		vc_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	ArchPrimitives.commit_surface(
		st_dark,
		MaterialLibrary.get_dark_metal(),
		plate_arr,
		false
	)
	return plate_arr


func _build_hazard_glyph_mesh(caption: String, center_y: float, radius: float) -> ArrayMesh:
	var upper: String = caption.to_upper()
	var segments: int = 4
	var roll_rad: float = 0.0

	if (
		upper.contains("VOLT")
		or upper.contains("CAPACITOR")
		or upper.contains("SHOCK")
		or upper.contains("EMP")
		or upper.contains("ARC")
	):
		segments = 3
		roll_rad = PI * 0.5
	elif (
		upper.contains("CRYO")
		or upper.contains("LN2")
		or upper.contains("THERM")
		or upper.contains("STEAM")
	):
		segments = 6
		roll_rad = PI / 6.0
	elif (
		upper.contains("TURRET")
		or upper.contains("DRONE")
		or upper.contains("MECH")
		or upper.contains("HEAVY")
	):
		segments = 8
		roll_rad = PI / 8.0
	else:
		# Default geometric diamond prism (e.g. laser / optic / general hazard).
		segments = 4
		roll_rad = 0.0

	var glyph_basis: Basis = Basis(Vector3(0.0, 0.0, 1.0), roll_rad) * _BASIS_FACE_PLUS_Z
	var vc_b: Color = ArchPrimitives.encode_vcolor(0.90, 0.02, 0.0, 0.0)
	var vc_t: Color = ArchPrimitives.encode_vcolor(1.00, 0.00, 0.0, 0.0)
	var st_glyph: SurfaceTool = ArchPrimitives.begin_surface()
	ArchPrimitives.add_cylinder(
		st_glyph,
		Vector3(0.0, center_y, 0.035),
		maxf(radius, 0.012),
		maxf(radius * 0.72, 0.008),
		0.007,
		segments,
		false,
		true,
		vc_b,
		vc_t,
		glyph_basis
	)
	return ArchPrimitives.commit_surface(st_glyph, null, null, false)


func _rebuild_pip_blocks(pip_count: int) -> void:
	if not _built or _pip_blocks_root == null or not is_instance_valid(_pip_blocks_root):
		return

	_clear_children_immediate(_pip_blocks_root)
	_pip_materials.clear()

	var safe_count: int = clampi(pip_count, 1, _MAX_PIPS)
	var rows: int = 1 if safe_count <= _MAX_PIPS_PER_ROW else 2
	var max_cols: int = safe_count if rows == 1 else int(ceili(float(safe_count) * 0.5))

	var gap_x: float = 0.036 if max_cols <= 6 else 0.024
	var max_span_w: float = 1.06
	var raw_size: float = (max_span_w - float(maxi(max_cols - 1, 0)) * gap_x) / float(maxi(max_cols, 1))
	var pip_size: float = clampf(raw_size, 0.068, 0.116 if rows == 1 else 0.082)
	var row_step_y: float = 0.102

	var socket_mesh: ArrayMesh = _build_pip_socket_mesh(pip_size + 0.022)
	var block_mesh: ArrayMesh = _build_pip_block_mesh(pip_size)

	for idx: int in range(safe_count):
		var row_idx: int = 0 if rows == 1 else (idx / max_cols)
		var cols_in_row: int = safe_count if rows == 1 else mini(max_cols, safe_count - row_idx * max_cols)
		var col_idx: int = idx if rows == 1 else (idx - row_idx * max_cols)

		var row_w: float = float(cols_in_row) * (pip_size + 0.022) + float(maxi(cols_in_row - 1, 0)) * gap_x
		var px: float = -0.5 * row_w + (float(col_idx) + 0.5) * (pip_size + 0.022) + float(col_idx) * gap_x
		var py: float = 0.0 if rows == 1 else ((0.5 - float(row_idx)) * row_step_y)

		var socket_inst := MeshInstance3D.new()
		socket_inst.name = "PipSocket_%d" % idx
		socket_inst.position = Vector3(px, py, 0.0)
		socket_inst.mesh = socket_mesh
		_pip_blocks_root.add_child(socket_inst)

		var pip_mat := StandardMaterial3D.new()
		pip_mat.vertex_color_use_as_albedo = false
		pip_mat.roughness = 0.24
		pip_mat.metallic = 0.12
		pip_mat.emission_enabled = true
		pip_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		pip_mat.albedo_color = COLOR_PIP_INACTIVE_ALBEDO
		pip_mat.emission = COLOR_PIP_INACTIVE_EMISSION
		pip_mat.emission_energy_multiplier = ENERGY_PIP_INACTIVE
		_pip_materials.append(pip_mat)

		var block_inst := MeshInstance3D.new()
		block_inst.name = "PipBlock_%d" % idx
		block_inst.position = Vector3(px, py, 0.0)
		block_inst.mesh = block_mesh
		block_inst.material_override = pip_mat
		_pip_blocks_root.add_child(block_inst)


func _build_pip_socket_mesh(outer_size: float) -> ArrayMesh:
	var vc_b: Color = ArchPrimitives.encode_vcolor(0.74, 0.10, 0.0, 0.0)
	var vc_t: Color = ArchPrimitives.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var st_sock: SurfaceTool = ArchPrimitives.begin_surface()
	ArchPrimitives.add_tapered_prism(
		st_sock,
		Vector3(0.0, 0.0, 0.024),
		Vector2(outer_size, outer_size),
		Vector2(maxf(outer_size - 0.010, 0.02), maxf(outer_size - 0.010, 0.02)),
		0.008,
		vc_b,
		vc_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	return ArchPrimitives.commit_surface(
		st_sock,
		MaterialLibrary.get_dark_metal(),
		null,
		false
	)


func _build_pip_block_mesh(pip_size: float) -> ArrayMesh:
	var vc_b: Color = ArchPrimitives.encode_vcolor(0.92, 0.02, 0.0, 0.0)
	var vc_t: Color = ArchPrimitives.encode_vcolor(1.00, 0.00, 0.0, 0.0)
	var st_pip: SurfaceTool = ArchPrimitives.begin_surface()
	ArchPrimitives.add_tapered_prism(
		st_pip,
		Vector3(0.0, 0.0, 0.031),
		Vector2(pip_size, pip_size),
		Vector2(maxf(pip_size * 0.80, 0.016), maxf(pip_size * 0.80, 0.016)),
		0.011,
		vc_b,
		vc_t,
		1.0,
		_BASIS_FACE_PLUS_Z
	)
	return ArchPrimitives.commit_surface(st_pip, null, null, false)


func _apply_visual_telemetry(force_rebuild: bool) -> void:
	if not _built:
		return
	_ensure_instance_materials()

	var desired_count: int = clampi(_pip_states.size(), 1, _MAX_PIPS)
	if force_rebuild or _pip_materials.size() != desired_count:
		_rebuild_pip_blocks(desired_count)

	var active_count: int = 0
	for i: int in range(mini(_pip_states.size(), _pip_materials.size())):
		var on_state: bool = _pip_states[i]
		if on_state:
			active_count += 1
		var pmat: StandardMaterial3D = _pip_materials[i]
		if pmat != null and is_instance_valid(pmat):
			if on_state:
				pmat.albedo_color = COLOR_PIP_ACTIVE_ALBEDO
				pmat.emission = COLOR_PIP_ACTIVE_EMISSION
				pmat.emission_energy_multiplier = ENERGY_PIP_ACTIVE
			else:
				pmat.albedo_color = COLOR_PIP_INACTIVE_ALBEDO
				pmat.emission = COLOR_PIP_INACTIVE_EMISSION
				pmat.emission_energy_multiplier = ENERGY_PIP_INACTIVE

	var all_pips_active: bool = (desired_count > 0 and active_count == desired_count)
	var chamber_lit: bool = _is_powered

	# Update face panel, top status header accent strip & OmniLight3D backlight.
	if _face_mat != null and is_instance_valid(_face_mat):
		if chamber_lit:
			_face_mat.albedo_color = COLOR_FACE_POWERED_ALBEDO
			_face_mat.emission = COLOR_FACE_POWERED_EMISSION
			_face_mat.emission_energy_multiplier = ENERGY_FACE_POWERED
		else:
			_face_mat.albedo_color = COLOR_FACE_UNPOWERED_ALBEDO
			_face_mat.emission = COLOR_FACE_UNPOWERED_EMISSION
			_face_mat.emission_energy_multiplier = ENERGY_FACE_UNPOWERED

	if _header_accent_mat != null and is_instance_valid(_header_accent_mat):
		if chamber_lit:
			_header_accent_mat.albedo_color = COLOR_HEADER_POWERED_ALBEDO
			_header_accent_mat.emission = COLOR_HEADER_POWERED_EMISSION
			_header_accent_mat.emission_energy_multiplier = ENERGY_HEADER_POWERED
		else:
			_header_accent_mat.albedo_color = COLOR_HEADER_UNPOWERED_ALBEDO
			_header_accent_mat.emission = COLOR_HEADER_UNPOWERED_EMISSION
			_header_accent_mat.emission_energy_multiplier = ENERGY_HEADER_UNPOWERED

	if _backlight != null and is_instance_valid(_backlight):
		if chamber_lit:
			_backlight.light_color = Color(1.0, 0.88, 0.60, 1.0)
			_backlight.light_energy = 0.85
		else:
			_backlight.light_color = Color(0.84, 0.78, 0.80, 1.0)
			_backlight.light_energy = 0.36

	if _chamber_number_label != null and is_instance_valid(_chamber_number_label):
		_chamber_number_label.modulate = COLOR_TEXT_NUMBER_POWERED if chamber_lit else COLOR_TEXT_NUMBER_UNPOWERED

	if _chamber_title_label != null and is_instance_valid(_chamber_title_label):
		_chamber_title_label.modulate = COLOR_TEXT_TITLE_POWERED if chamber_lit else COLOR_TEXT_TITLE_UNPOWERED

	if _pip_readout_label != null and is_instance_valid(_pip_readout_label):
		_pip_readout_label.text = _format_pip_states(_pip_states)
		_pip_readout_label.font_size = 50 if desired_count <= 8 else (38 if desired_count <= 12 else 30)
		if chamber_lit or all_pips_active:
			_pip_readout_label.modulate = COLOR_TEXT_PIP_POWERED
		elif active_count > 0:
			_pip_readout_label.modulate = COLOR_TEXT_PIP_PARTIAL
		else:
			_pip_readout_label.modulate = COLOR_TEXT_PIP_UNPOWERED

	_last_applied_powered = _is_powered
	_last_applied_pips = _pip_states.duplicate()
	_has_applied_once = true


# ==============================================================================
# Internal Helpers (Sanitization, Child Management & Typography)
# ==============================================================================

static func _sanitize_ui_text(raw_text: String) -> String:
	if raw_text.is_empty():
		return ""
	var slash_pair: String = String.chr(47) + String.chr(47)
	var spaced_pair: String = " " + slash_pair + " "
	var cleaned: String = raw_text.strip_edges()
	while cleaned.contains(spaced_pair):
		cleaned = cleaned.replace(spaced_pair, " · ")
	while cleaned.contains(slash_pair):
		cleaned = cleaned.replace(slash_pair, " · ")
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	return cleaned.strip_edges()


func _get_sanitized_hazards() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for raw_item: String in _active_hazards:
		var clean_item: String = _sanitize_ui_text(raw_item).to_upper()
		if not clean_item.is_empty():
			out.append(clean_item)
	return out


static func _format_pip_states(states: Array[bool]) -> String:
	if states.is_empty():
		return _PIP_CHAR_INACTIVE
	var tokens: PackedStringArray = PackedStringArray()
	for st: bool in states:
		tokens.append(_PIP_CHAR_ACTIVE if st else _PIP_CHAR_INACTIVE)
	return " ".join(tokens)


static func _bool_arrays_equal(a: Array[bool], b: Array[bool]) -> bool:
	if a.size() != b.size():
		return false
	for i: int in range(a.size()):
		if a[i] != b[i]:
			return false
	return true


static func _resolve_ui_font(role: StringName) -> Font:
	var font_var: Variant = _UIThemeFactoryScript.get_font(role)
	if font_var != null and is_instance_valid(font_var) and font_var is Font:
		return font_var as Font
	return null


func _ensure_mesh_child(node_name: String) -> MeshInstance3D:
	var existing: Node = get_node_or_null(node_name)
	if existing != null and is_instance_valid(existing) and existing is MeshInstance3D:
		return existing as MeshInstance3D
	var inst := MeshInstance3D.new()
	inst.name = node_name
	add_child(inst)
	return inst


func _ensure_node3d_child(node_name: String) -> Node3D:
	var existing: Node = get_node_or_null(node_name)
	if existing != null and is_instance_valid(existing) and existing is Node3D:
		return existing as Node3D
	var inst := Node3D.new()
	inst.name = node_name
	add_child(inst)
	return inst


func _ensure_label_child(node_name: String) -> Label3D:
	var existing: Node = get_node_or_null(node_name)
	if existing != null and is_instance_valid(existing) and existing is Label3D:
		return existing as Label3D
	var inst := Label3D.new()
	inst.name = node_name
	add_child(inst)
	return inst


static func _configure_label3d(
	lbl: Label3D,
	pos: Vector3,
	px_size: float,
	f_size: int,
	font_res: Font,
	color: Color,
	outline_px: int,
	wrap_mode: TextServer.AutowrapMode,
	wrap_width_px: float
) -> void:
	lbl.position = pos
	lbl.shaded = false
	lbl.double_sided = false
	lbl.pixel_size = px_size if (is_finite(px_size) and px_size > 0.0) else 0.0014
	lbl.font_size = maxi(f_size, 8)
	if font_res != null:
		lbl.font = font_res
	lbl.modulate = color
	lbl.outline_size = maxi(outline_px, 0)
	lbl.outline_modulate = COLOR_LABEL_OUTLINE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = wrap_mode
	lbl.width = wrap_width_px if (is_finite(wrap_width_px) and wrap_width_px > 0.0) else 760.0


static func _clear_children_immediate(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	for idx: int in range(parent.get_child_count() - 1, -1, -1):
		var child: Node = parent.get_child(idx)
		parent.remove_child(child)
		if is_instance_valid(child):
			child.free()
