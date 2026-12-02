class_name AdvisorPanel
extends PanelContainer

## Professor Witt Wise Advisor Comm Panel (M4D-3 / R4).
## Displays Professor Witt's 3:4 portrait, mood-coded tactical header badge,
## 12-bar encrypted voice waveform, wrapped guidance subtitle, countdown bar,
## and [K] CONSULT prompt on the mid-right HUD band.

const EXPR_CALM: StringName = &"calm"
const EXPR_ENCOURAGING: StringName = &"encouraging"
const EXPR_CONCERNED: StringName = &"concerned"
const EXPR_SKEPTICAL: StringName = &"skeptical"
const EXPR_PROFILE_LEFT: StringName = &"profile_left"
const EXPR_PROFILE_RIGHT: StringName = &"profile_right"

const CANONICAL_EXPRESSIONS: Array[StringName] = [
	EXPR_CALM,
	EXPR_ENCOURAGING,
	EXPR_CONCERNED,
	EXPR_SKEPTICAL,
	EXPR_PROFILE_LEFT,
	EXPR_PROFILE_RIGHT,
]

const VOICE_ADVISOR_BUS: StringName = &"Voice_Advisor"
const PORTRAIT_PATH_PATTERN: String = "res://assets/textures/advisor/witt_%s.jpg"
const THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"
const PORTRAIT_SHADER_PATH: String = "res://shaders/advisor_portrait_comm.gdshader"
const DEFAULT_DURATION_SEC: float = 6.0
const MIN_DURATION_SEC: float = 0.5
const MAX_DURATION_SEC: float = 60.0

const PANEL_WIDTH: float = 472.0
const PANEL_MIN_HEIGHT: float = 224.0
const MIN_SLOT_WIDTH: float = 300.0
const MAX_SLOT_WIDTH: float = 472.0
const COMPACT_WIDTH_THRESHOLD: float = 420.0
const PORTRAIT_SIZE_STANDARD: Vector2 = Vector2(126.0, 168.0)
const PORTRAIT_SIZE_COMPACT: Vector2 = Vector2(96.0, 128.0)
const GUIDANCE_FONT_SIZE_STANDARD: int = 14
const GUIDANCE_FONT_SIZE_LONG: int = 13
const GUIDANCE_LINE_SPACING_SHORT: int = 3
const GUIDANCE_LINE_SPACING_STANDARD: int = 2
const GUIDANCE_MIN_HEIGHT_STANDARD: float = 80.0
const GUIDANCE_FONT_SIZE_COMPACT: int = 12
const GUIDANCE_LINE_SPACING_COMPACT: int = 1
const GUIDANCE_MIN_HEIGHT_COMPACT: float = 64.0
const GUIDANCE_MIN_WIDTH_FLOOR: float = 120.0
const RIGHT_MARGIN: float = 24.0
const SLIDE_NUDGE_PX: float = 16.0
const FULLSCREEN_ANCHOR_TOP: float = 0.20

const SHOW_TWEEN_SEC: float = 0.15
const DISMISS_TWEEN_SEC: float = 0.14

const WAVEFORM_BAR_COUNT: int = 12
const WAVEFORM_BAR_WIDTH: float = 5.0
const WAVEFORM_BAR_WIDTH_COMPACT: float = 4.0
const WAVEFORM_MIN_HEIGHT: float = 5.0
const WAVEFORM_MAX_HEIGHT: float = 24.0
const WAVEFORM_INSTANT_PROFILE: Array[float] = [
	0.24, 0.44, 0.74, 0.56, 0.92, 1.00, 0.80, 0.96, 0.66, 0.50, 0.32, 0.20,
]

const DEFAULT_CARD_BG: Color = Color(0.039, 0.063, 0.094, 0.88)
const DEFAULT_BADGE_BG: Color = Color(0.051, 0.078, 0.122, 0.94)
const DEFAULT_PORTRAIT_BG: Color = Color(0.024, 0.039, 0.071, 1.0)
const DEFAULT_GOLD_BORDER: Color = Color(0.847, 0.710, 0.416, 0.88)
const DEFAULT_GOLD_ACCENT: Color = Color(0.941, 0.769, 0.318, 1.0)
const COLOR_TEXT_PRIMARY: Color = Color(0.957, 0.949, 0.925, 1.0)
const COLOR_TEXT_MUTED: Color = Color(0.561, 0.608, 0.682, 0.92)

const EXPRESSION_THEMES: Dictionary = {
	&"calm": {
		"badge": "CALM",
		"accent": Color(0.941, 0.769, 0.318, 1.0),
		"border": Color(0.847, 0.710, 0.416, 0.88),
		"portrait_border": Color(0.847, 0.710, 0.416, 0.90),
		"pulse_speed": 0.0,
		"profile_mode": 0.0,
	},
	&"encouraging": {
		"badge": "ENCOURAGING",
		"accent": Color(0.235, 0.878, 0.608, 1.0),
		"border": Color(0.235, 0.878, 0.608, 0.86),
		"portrait_border": Color(0.235, 0.878, 0.608, 0.90),
		"pulse_speed": 0.0,
		"profile_mode": 0.0,
	},
	&"concerned": {
		"badge": "CONCERNED",
		"accent": Color(1.000, 0.231, 0.306, 1.0),
		"border": Color(1.000, 0.231, 0.306, 0.88),
		"portrait_border": Color(1.000, 0.231, 0.306, 0.92),
		"pulse_speed": 2.4,
		"profile_mode": 0.0,
	},
	&"skeptical": {
		"badge": "SKEPTICAL",
		"accent": Color(0.306, 0.886, 1.000, 1.0),
		"border": Color(0.306, 0.886, 1.000, 0.86),
		"portrait_border": Color(0.306, 0.886, 1.000, 0.90),
		"pulse_speed": 0.0,
		"profile_mode": 0.0,
	},
	&"profile_left": {
		"badge": "TACTICAL L",
		"accent": Color(0.306, 0.886, 1.000, 1.0),
		"border": Color(0.847, 0.710, 0.416, 0.88),
		"portrait_border": Color(0.306, 0.886, 1.000, 0.90),
		"pulse_speed": 0.0,
		"profile_mode": 1.0,
	},
	&"profile_right": {
		"badge": "TACTICAL R",
		"accent": Color(0.941, 0.769, 0.318, 1.0),
		"border": Color(0.306, 0.886, 1.000, 0.86),
		"portrait_border": Color(0.847, 0.710, 0.416, 0.90),
		"pulse_speed": 0.0,
		"profile_mode": 1.0,
	},
}

@onready var _top_accent_bar: ColorRect = $OuterVBox/TopAccentBar
@onready var _content_margin: MarginContainer = $OuterVBox/ContentMargin
@onready var _live_indicator_dot: ColorRect = $OuterVBox/ContentMargin/MainVBox/HeaderRow/LiveIndicatorDot
@onready var _header_title_label: Label = $OuterVBox/ContentMargin/MainVBox/HeaderRow/HeaderTitleLabel
@onready var _expression_tag_panel: PanelContainer = $OuterVBox/ContentMargin/MainVBox/HeaderRow/ExpressionTagPanel
@onready var _expression_tag_label: Label = $OuterVBox/ContentMargin/MainVBox/HeaderRow/ExpressionTagPanel/ExpressionTagLabel
@onready var _header_divider: ColorRect = $OuterVBox/ContentMargin/MainVBox/HeaderDivider
@onready var _body_hbox: HBoxContainer = $OuterVBox/ContentMargin/MainVBox/BodyHBox
@onready var _portrait_border_panel: PanelContainer = $OuterVBox/ContentMargin/MainVBox/BodyHBox/PortraitBorderPanel
@onready var _portrait_rect: TextureRect = $OuterVBox/ContentMargin/MainVBox/BodyHBox/PortraitBorderPanel/PortraitTextureRect
@onready var _waveform_row: HBoxContainer = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow
@onready var _channel_tag_label: Label = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow/ChannelTagLabel
@onready var _waveform_bars_container: HBoxContainer = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow/WaveformBars
@onready var _guidance_label: Label = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/GuidanceLabel
@onready var _duration_fill: ColorRect = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/DurationTrack/DurationFill
@onready var _dismiss_hint_label: Label = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/FooterRow/DismissHintLabel

var _tf: GDScript = null
var _glass_material: ShaderMaterial = null
var _portrait_material: ShaderMaterial = null
var _using_glass_panel: bool = false
var _typography_applied: bool = false

var _card_style: StyleBoxFlat = null
var _badge_style: StyleBoxFlat = null
var _portrait_style: StyleBoxFlat = null
var _styleboxes_duplicated: bool = false

var _waveform_bars: Array[Control] = []
var _waveform_bar_styles: Array[StyleBoxFlat] = []
var _waveform_heights: PackedFloat32Array = PackedFloat32Array()
var _current_accent: Color = DEFAULT_GOLD_ACCENT
var _current_bar_width: float = WAVEFORM_BAR_WIDTH

var _initialized: bool = false
var _showing: bool = false
var _dismissing_in_flight: bool = false
var _current_expression: StringName = EXPR_CALM
var _current_text: String = ""
var _total_duration_sec: float = DEFAULT_DURATION_SEC
var _remaining_sec: float = 0.0
var _wave_time: float = 0.0

var _is_localized_slot: bool = false
var _current_target_width: float = PANEL_WIDTH
var _current_guidance_width: float = 280.0
var _rest_offset_left: float = -(PANEL_WIDTH + RIGHT_MARGIN)
var _rest_offset_right: float = -RIGHT_MARGIN

var _active_tween: Tween = null
var _connected_event_bus: Node = null
var _connected_viewport: Viewport = null
var _connected_parent_ctrl: Control = null


func _enter_tree() -> void:
	if not _initialized:
		return
	_connect_event_bus()
	_connect_layout_signals()
	_apply_adaptive_layout()
	if _showing:
		modulate.a = 1.0
		_sync_panel_height_immediate()
	elif _dismissing_in_flight:
		visible = false
		modulate.a = 1.0
		_dismissing_in_flight = false
	call_deferred(&"_on_layout_resized")


func _ready() -> void:
	_ensure_node_refs()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enforce_mouse_filter_ignore(self)
	_duplicate_styleboxes()
	_ensure_waveform_bars()
	_sync_header_metadata()
	if _showing:
		_apply_expression_theme(_current_expression)
		if _portrait_rect != null:
			var resolved_tex: Texture2D = _resolve_portrait_texture(_current_expression)
			if resolved_tex != null:
				_portrait_rect.texture = resolved_tex
		_apply_adaptive_layout()
		_connect_layout_signals()
		_connect_event_bus()
		_update_waveform_instant()
		_sync_panel_height_immediate()
		call_deferred(&"_sync_panel_height_deferred")
		visible = true
		modulate.a = 1.0
	else:
		_apply_expression_theme(EXPR_CALM)
		_prehydrate_calm_portrait()
		_apply_adaptive_layout()
		_connect_layout_signals()
		_connect_event_bus()
		_showing = false
		_dismissing_in_flight = false
		_remaining_sec = 0.0
		visible = false
		modulate.a = 1.0
	_initialized = true


func _exit_tree() -> void:
	_kill_tween()
	_disconnect_event_bus()
	_disconnect_layout_signals()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	var visual_dt: float = minf(delta, 0.1)

	if _showing:
		_wave_time = fmod(_wave_time + visual_dt, 10000.0)
		_remaining_sec = maxf(0.0, _remaining_sec - delta)
		_update_duration_bar()
		_update_live_indicator()
		_update_waveform(visual_dt)
		if _remaining_sec <= 0.0:
			dismiss(false)
	else:
		_relax_waveform(visual_dt)


func show_advisor_message(
	expression: StringName,
	line_text: String,
	duration_sec: float = DEFAULT_DURATION_SEC,
	immediate: bool = false
) -> void:
	_ensure_node_refs()
	_duplicate_styleboxes()
	_ensure_waveform_bars()

	var clean_text: String = line_text.strip_edges()
	if clean_text.is_empty():
		dismiss(immediate)
		return

	var resolved_expr: StringName = _sanitize_expression(expression)
	var safe_dur: float = _sanitize_duration(duration_sec)
	var was_visible: bool = visible and _showing

	_kill_tween()
	_dismissing_in_flight = false

	_current_expression = resolved_expr
	_current_text = clean_text
	_total_duration_sec = safe_dur
	_remaining_sec = safe_dur
	_wave_time = 1.35

	_showing = true
	visible = true
	_apply_adaptive_layout()

	if _portrait_rect != null:
		_portrait_rect.texture = _resolve_portrait_texture(resolved_expr)
	if _guidance_label != null:
		_guidance_label.size.x = _current_guidance_width
		_guidance_label.text = clean_text

	_apply_expression_theme(resolved_expr)
	_update_duration_bar()
	_update_waveform_instant()
	_sync_panel_height_immediate()

	if immediate or not is_inside_tree():
		modulate.a = 1.0
		offset_left = _rest_offset_left
		offset_right = _rest_offset_right
		return

	var start_alpha: float = clampf(modulate.a, 0.0, 1.0) if was_visible else 0.0
	modulate.a = start_alpha

	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_OUT)
	tween.set_parallel(true)
	tween.tween_property(self, ^"modulate:a", 1.0, SHOW_TWEEN_SEC)

	if not _is_localized_slot and not was_visible:
		offset_left = _rest_offset_left + SLIDE_NUDGE_PX
		offset_right = _rest_offset_right + SLIDE_NUDGE_PX
		tween.tween_property(self, ^"offset_left", _rest_offset_left, SHOW_TWEEN_SEC)
		tween.tween_property(self, ^"offset_right", _rest_offset_right, SHOW_TWEEN_SEC)
	else:
		offset_left = _rest_offset_left
		offset_right = _rest_offset_right

	_active_tween = tween


func dismiss(immediate: bool = false) -> void:
	if not _showing and not visible:
		_kill_tween()
		_dismissing_in_flight = false
		_remaining_sec = 0.0
		modulate.a = 1.0
		return

	_showing = false
	_remaining_sec = 0.0
	_kill_tween()
	_update_duration_bar()

	if immediate or not is_inside_tree() or not visible:
		visible = false
		modulate.a = 1.0
		_dismissing_in_flight = false
		_apply_adaptive_layout()
		return

	_dismissing_in_flight = true
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_property(self, ^"modulate:a", 0.0, DISMISS_TWEEN_SEC)
	tween.finished.connect(_on_dismiss_tween_finished)
	_active_tween = tween


func get_portrait_texture_rect() -> TextureRect:
	_ensure_node_refs()
	return _portrait_rect


func get_current_expression() -> StringName:
	return _current_expression


func get_current_text() -> String:
	return _current_text


func get_current_line_text() -> String:
	return _current_text


func get_guidance_label() -> Label:
	_ensure_node_refs()
	return _guidance_label


func get_remaining_duration() -> float:
	return _remaining_sec


func is_showing() -> bool:
	return _showing


func _on_advisor_message(
	_advisor_id: StringName,
	expression: StringName,
	line_text: String,
	_audio_clip_id: StringName,
	duration_sec: float
) -> void:
	show_advisor_message(expression, line_text, duration_sec, false)


func _on_advisor_dismissed() -> void:
	dismiss(false)


func _on_dismiss_tween_finished() -> void:
	_active_tween = null
	_dismissing_in_flight = false
	if not _showing:
		visible = false
		modulate.a = 1.0
		_apply_adaptive_layout()


func _on_layout_resized() -> void:
	if not is_inside_tree():
		return
	var was_tweening: bool = _active_tween != null and _active_tween.is_valid() and _active_tween.is_running()
	if was_tweening and _showing:
		_kill_tween()
		_apply_adaptive_layout()
		_sync_panel_height_immediate()
		call_deferred(&"_sync_panel_height_deferred")
		modulate.a = 1.0
	elif was_tweening:
		_apply_adaptive_layout()
		_sync_panel_height_immediate()
		call_deferred(&"_sync_panel_height_deferred")
	else:
		_apply_adaptive_layout()
		if _showing or visible:
			_sync_panel_height_immediate()
			call_deferred(&"_sync_panel_height_deferred")


func _connect_event_bus() -> void:
	var event_bus: Node = _get_event_bus_autoload()
	if event_bus == null:
		return
	if event_bus.has_signal(&"advisor_message") and not event_bus.is_connected(&"advisor_message", _on_advisor_message):
		var _err_msg: int = event_bus.connect(&"advisor_message", _on_advisor_message)
	if event_bus.has_signal(&"advisor_dismissed") and not event_bus.is_connected(&"advisor_dismissed", _on_advisor_dismissed):
		var _err_dis: int = event_bus.connect(&"advisor_dismissed", _on_advisor_dismissed)
	_connected_event_bus = event_bus


func _disconnect_event_bus() -> void:
	var event_bus: Node = _connected_event_bus
	if event_bus == null or not is_instance_valid(event_bus):
		event_bus = _get_event_bus_autoload()
	if event_bus != null and is_instance_valid(event_bus):
		if event_bus.has_signal(&"advisor_message") and event_bus.is_connected(&"advisor_message", _on_advisor_message):
			event_bus.disconnect(&"advisor_message", _on_advisor_message)
		if event_bus.has_signal(&"advisor_dismissed") and event_bus.is_connected(&"advisor_dismissed", _on_advisor_dismissed):
			event_bus.disconnect(&"advisor_dismissed", _on_advisor_dismissed)
	_connected_event_bus = null


func _connect_layout_signals() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_layout_resized):
		var _err_vp: int = vp.size_changed.connect(_on_layout_resized)
		_connected_viewport = vp

	var parent_node: Node = get_parent()
	if parent_node is Control:
		var parent_ctrl: Control = parent_node as Control
		if not parent_ctrl.resized.is_connected(_on_layout_resized):
			var _err_p: int = parent_ctrl.resized.connect(_on_layout_resized)
			_connected_parent_ctrl = parent_ctrl


func _disconnect_layout_signals() -> void:
	if _connected_viewport != null and is_instance_valid(_connected_viewport):
		if _connected_viewport.size_changed.is_connected(_on_layout_resized):
			_connected_viewport.size_changed.disconnect(_on_layout_resized)
	_connected_viewport = null

	if _connected_parent_ctrl != null and is_instance_valid(_connected_parent_ctrl):
		if _connected_parent_ctrl.resized.is_connected(_on_layout_resized):
			_connected_parent_ctrl.resized.disconnect(_on_layout_resized)
	_connected_parent_ctrl = null


func _apply_adaptive_layout() -> void:
	_ensure_node_refs()
	var vp_size: Vector2 = _get_effective_viewport_size()
	var parent_node: Node = get_parent()
	var localized_slot: bool = false
	var parent_width: float = 0.0

	if parent_node is Control:
		var parent_ctrl: Control = parent_node as Control
		var parent_size: Vector2 = parent_ctrl.size
		if parent_size.x >= MIN_SLOT_WIDTH and parent_size.x < vp_size.x * 0.75:
			localized_slot = true
			parent_width = parent_size.x

	_is_localized_slot = localized_slot
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END

	var target_w: float = PANEL_WIDTH
	if _is_localized_slot:
		target_w = clampf(parent_width, MIN_SLOT_WIDTH, MAX_SLOT_WIDTH)
		anchor_top = 0.0
		anchor_bottom = 0.0
		if parent_width <= MAX_SLOT_WIDTH:
			anchor_left = 0.0
			anchor_right = 1.0
			_rest_offset_left = 0.0
			_rest_offset_right = 0.0
		else:
			anchor_left = 1.0
			anchor_right = 1.0
			_rest_offset_left = -MAX_SLOT_WIDTH
			_rest_offset_right = 0.0
	else:
		anchor_left = 1.0
		anchor_right = 1.0
		anchor_top = FULLSCREEN_ANCHOR_TOP
		anchor_bottom = FULLSCREEN_ANCHOR_TOP
		_rest_offset_left = -(PANEL_WIDTH + RIGHT_MARGIN)
		_rest_offset_right = -RIGHT_MARGIN

	_current_target_width = target_w
	custom_minimum_size = Vector2(target_w, PANEL_MIN_HEIGHT)

	var is_compact: bool = target_w < COMPACT_WIDTH_THRESHOLD
	var is_long_text: bool = _current_text.length() > 180
	var is_short_text: bool = _current_text.length() <= 130
	var portrait_size: Vector2 = PORTRAIT_SIZE_COMPACT if is_compact else PORTRAIT_SIZE_STANDARD
	var body_sep: int = 8 if is_compact else 12
	var guidance_font_size: int = (
		GUIDANCE_FONT_SIZE_COMPACT
		if is_compact
		else (GUIDANCE_FONT_SIZE_LONG if is_long_text else GUIDANCE_FONT_SIZE_STANDARD)
	)
	var guidance_line_spacing: int = (
		GUIDANCE_LINE_SPACING_COMPACT
		if is_compact
		else (GUIDANCE_LINE_SPACING_SHORT if is_short_text else GUIDANCE_LINE_SPACING_STANDARD)
	)
	var guidance_min_h: float = GUIDANCE_MIN_HEIGHT_COMPACT if is_compact else GUIDANCE_MIN_HEIGHT_STANDARD
	var portrait_box_w: float = portrait_size.x + 4.0
	var root_pad_h: float = 28.0
	var available_guidance_w: float = maxf(
		GUIDANCE_MIN_WIDTH_FLOOR,
		target_w - root_pad_h - portrait_box_w - float(body_sep)
	)
	var guidance_min_w: float = clampf(
		target_w - portrait_size.x - 70.0,
		GUIDANCE_MIN_WIDTH_FLOOR,
		available_guidance_w
	)
	_current_guidance_width = available_guidance_w
	_current_bar_width = WAVEFORM_BAR_WIDTH_COMPACT if is_compact else WAVEFORM_BAR_WIDTH

	if _content_margin != null:
		_content_margin.add_theme_constant_override(&"margin_left", 0)
		_content_margin.add_theme_constant_override(&"margin_right", 0)
		_content_margin.add_theme_constant_override(&"margin_top", 0)
		_content_margin.add_theme_constant_override(&"margin_bottom", 0)
	if _body_hbox != null:
		_body_hbox.add_theme_constant_override(&"separation", body_sep)
	if _waveform_row != null:
		_waveform_row.add_theme_constant_override(&"separation", 4 if is_compact else 8)
		_waveform_row.custom_minimum_size = Vector2(0.0, 20.0 if is_compact else WAVEFORM_MAX_HEIGHT)
	if _waveform_bars_container != null:
		_waveform_bars_container.add_theme_constant_override(&"separation", 2 if is_compact else 3)
		_waveform_bars_container.custom_minimum_size = Vector2(72.0 if is_compact else 96.0, 20.0 if is_compact else WAVEFORM_MAX_HEIGHT)
	for idx_b: int in range(_waveform_bars.size()):
		var cur_bh: float = _waveform_heights[idx_b] if idx_b < _waveform_heights.size() else WAVEFORM_MIN_HEIGHT
		_waveform_bars[idx_b].custom_minimum_size = Vector2(_current_bar_width, cur_bh)
	if _header_title_label != null:
		_header_title_label.add_theme_font_size_override(&"font_size", 12 if is_compact else 14)
	if _portrait_rect != null:
		_portrait_rect.custom_minimum_size = portrait_size
	if _guidance_label != null:
		_guidance_label.custom_minimum_size = Vector2(guidance_min_w, guidance_min_h)
		_guidance_label.add_theme_font_size_override(&"font_size", guidance_font_size)
		_guidance_label.add_theme_constant_override(&"line_spacing", guidance_line_spacing)
		if (_showing or visible) and not _current_text.is_empty():
			_guidance_label.size.x = available_guidance_w
			if _guidance_label.text == _current_text:
				_guidance_label.text = ""
			_guidance_label.text = _current_text

	offset_left = _rest_offset_left
	offset_right = _rest_offset_right
	offset_top = 0.0
	offset_bottom = PANEL_MIN_HEIGHT


func _sync_panel_height_immediate() -> void:
	var min_sz: Vector2 = get_combined_minimum_size()
	var target_h: float = maxf(PANEL_MIN_HEIGHT, min_sz.y)
	if not is_finite(target_h) or target_h < PANEL_MIN_HEIGHT:
		target_h = PANEL_MIN_HEIGHT
	var target_w: float = maxf(_current_target_width, min_sz.x)
	if not is_finite(target_w) or target_w < MIN_SLOT_WIDTH:
		target_w = _current_target_width
	offset_bottom = offset_top + target_h
	if is_equal_approx(anchor_left, anchor_right) and is_equal_approx(anchor_top, anchor_bottom):
		size = Vector2(target_w, target_h)


func _sync_panel_height_deferred() -> void:
	if not is_inside_tree():
		return
	if _showing or visible:
		_sync_panel_height_immediate()


func _get_effective_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if vp != null:
		var vis_rect: Rect2 = vp.get_visible_rect()
		if vis_rect.size.x > 0.0 and vis_rect.size.y > 0.0:
			return vis_rect.size
	return Vector2(2560.0, 1440.0)


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(THEME_FACTORY_PATH) as GDScript
	return _tf


static func _make_chamfered_fallback(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 2,
	chamfer_tl: int = 6,
	chamfer_br: int = 6,
	chamfer_other: int = 4,
	pad_left: float = 8.0,
	pad_right: float = 8.0,
	pad_top: float = 6.0,
	pad_bottom: float = 6.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = left_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = chamfer_tl
	sb.corner_radius_top_right = chamfer_other
	sb.corner_radius_bottom_right = chamfer_br
	sb.corner_radius_bottom_left = chamfer_other
	sb.corner_detail = 1
	sb.content_margin_left = pad_left
	sb.content_margin_right = pad_right
	sb.content_margin_top = pad_top
	sb.content_margin_bottom = pad_bottom
	return sb


func _duplicate_styleboxes() -> void:
	var tf: GDScript = _get_theme_factory()
	if _styleboxes_duplicated:
		if not _using_glass_panel and tf != null:
			_apply_root_glass_or_fallback(tf)
		if _portrait_material == null:
			_ensure_portrait_shader(tf)
		if not _typography_applied:
			_apply_typography(tf)
		return
	_styleboxes_duplicated = true

	_apply_root_glass_or_fallback(tf)

	if _expression_tag_panel != null:
		var badge_sb: StyleBoxFlat = null
		if tf != null and tf.has_method(&"make_chamfered_stylebox"):
			var res_b: Variant = tf.call(&"make_chamfered_stylebox", DEFAULT_BADGE_BG, DEFAULT_GOLD_ACCENT, 1, 2, 4, 8.0, 2.0)
			if res_b is StyleBoxFlat:
				badge_sb = res_b as StyleBoxFlat
		if badge_sb == null:
			badge_sb = _make_chamfered_fallback(DEFAULT_BADGE_BG, DEFAULT_GOLD_ACCENT, 1, 2, 4, 4, 4, 8.0, 8.0, 2.0, 2.0)
		_badge_style = badge_sb
		_expression_tag_panel.add_theme_stylebox_override(&"panel", _badge_style)

	if _portrait_border_panel != null:
		var portrait_sb: StyleBoxFlat = null
		if tf != null and tf.has_method(&"make_chamfered_stylebox"):
			var res_p: Variant = tf.call(&"make_chamfered_stylebox", DEFAULT_PORTRAIT_BG, DEFAULT_GOLD_BORDER, 1, 1, 6, 2.0, 2.0)
			if res_p is StyleBoxFlat:
				portrait_sb = res_p as StyleBoxFlat
		if portrait_sb == null:
			portrait_sb = _make_chamfered_fallback(DEFAULT_PORTRAIT_BG, DEFAULT_GOLD_BORDER, 1, 1, 6, 6, 6, 2.0, 2.0, 2.0, 2.0)
		_portrait_style = portrait_sb
		_portrait_border_panel.add_theme_stylebox_override(&"panel", _portrait_style)

	_ensure_portrait_shader(tf)
	_apply_typography(tf)


func _apply_root_glass_or_fallback(tf: GDScript) -> void:
	if tf != null and tf.has_method(&"apply_glass_panel"):
		var mat_var: Variant = tf.call(
			&"apply_glass_panel",
			self,
			DEFAULT_GOLD_ACCENT,
			{
				"pad_left": 14.0,
				"pad_right": 14.0,
				"pad_top": 12.0,
				"pad_bottom": 12.0,
				"chamfer_tl": 12.0,
				"chamfer_br": 12.0,
				"chamfer_tr": 4.0,
				"chamfer_bl": 4.0,
				"border_thickness": 1.25,
				"bracket_length": 14.0,
				"top_accent_width": 0.30,
				"scanline_strength": 0.032,
				"glow_intensity": 0.24,
			}
		)
		if mat_var is ShaderMaterial:
			_glass_material = mat_var as ShaderMaterial
			_using_glass_panel = true
			_card_style = null
			if _top_accent_bar != null:
				_top_accent_bar.visible = false
			return

	_using_glass_panel = false
	_glass_material = null
	_card_style = _make_chamfered_fallback(
		DEFAULT_CARD_BG,
		DEFAULT_GOLD_BORDER,
		1,
		2,
		12,
		12,
		4,
		14.0,
		14.0,
		12.0,
		12.0
	)
	_card_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_card_style.shadow_size = 6
	_card_style.shadow_offset = Vector2(0.0, 3.0)
	add_theme_stylebox_override(&"panel", _card_style)
	if _top_accent_bar != null:
		_top_accent_bar.visible = true


func _ensure_portrait_shader(tf: GDScript) -> void:
	if _portrait_rect == null or _portrait_material != null:
		return
	if tf != null and tf.has_method(&"make_advisor_portrait_material"):
		var mat_var: Variant = tf.call(&"make_advisor_portrait_material", _current_accent, 0.0)
		if mat_var is ShaderMaterial:
			_portrait_material = mat_var as ShaderMaterial
			_portrait_rect.material = _portrait_material
			return
	if ResourceLoader.exists(PORTRAIT_SHADER_PATH):
		var sh_res: Resource = ResourceLoader.load(PORTRAIT_SHADER_PATH)
		if sh_res is Shader:
			var sm := ShaderMaterial.new()
			sm.shader = sh_res as Shader
			sm.set_shader_parameter(&"accent_color", _current_accent)
			sm.set_shader_parameter(&"profile_mode", 0.0)
			_portrait_material = sm
			_portrait_rect.material = _portrait_material


func _apply_typography(tf: GDScript) -> void:
	if tf != null and tf.has_method(&"style_label"):
		_typography_applied = true
		if _header_title_label != null:
			tf.call(&"style_label", _header_title_label, &"display_bold", 14, DEFAULT_GOLD_ACCENT, true)
		if _expression_tag_label != null:
			tf.call(&"style_label", _expression_tag_label, &"display_bold", 11, _current_accent, false)
		if _channel_tag_label != null:
			tf.call(&"style_label", _channel_tag_label, &"micro", 10, COLOR_TEXT_MUTED, false)
		if _guidance_label != null:
			tf.call(&"style_label", _guidance_label, &"body_medium", GUIDANCE_FONT_SIZE_STANDARD, COLOR_TEXT_PRIMARY, true)
		if _dismiss_hint_label != null:
			tf.call(&"style_label", _dismiss_hint_label, &"mono_bold", 11, Color(DEFAULT_GOLD_BORDER.r, DEFAULT_GOLD_BORDER.g, DEFAULT_GOLD_BORDER.b, 0.92), false)
	else:
		if _header_title_label != null:
			_header_title_label.add_theme_font_size_override(&"font_size", 14)
			_header_title_label.add_theme_color_override(&"font_color", DEFAULT_GOLD_ACCENT)
		if _expression_tag_label != null:
			_expression_tag_label.add_theme_font_size_override(&"font_size", 11)
		if _channel_tag_label != null:
			_channel_tag_label.add_theme_font_size_override(&"font_size", 10)
			_channel_tag_label.add_theme_color_override(&"font_color", COLOR_TEXT_MUTED)
		if _guidance_label != null:
			_guidance_label.add_theme_font_size_override(&"font_size", GUIDANCE_FONT_SIZE_STANDARD)
			_guidance_label.add_theme_color_override(&"font_color", COLOR_TEXT_PRIMARY)
		if _dismiss_hint_label != null:
			_dismiss_hint_label.add_theme_font_size_override(&"font_size", 11)
			_dismiss_hint_label.add_theme_color_override(&"font_color", Color(DEFAULT_GOLD_BORDER.r, DEFAULT_GOLD_BORDER.g, DEFAULT_GOLD_BORDER.b, 0.92))


static func _make_wavebar_style(accent: Color, norm_energy: float = 0.5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, lerpf(0.58, 0.90, norm_energy))
	sb.border_width_top = 2
	sb.border_color = accent.lightened(lerpf(0.35, 0.72, norm_energy))
	sb.corner_radius_top_left = 1
	sb.corner_radius_top_right = 1
	sb.corner_detail = 1
	return sb


func _ensure_waveform_bars() -> void:
	_waveform_bars.clear()
	_waveform_bar_styles.clear()
	if _waveform_bars_container == null:
		return

	for child: Node in _waveform_bars_container.get_children():
		if child is Panel or child is ColorRect:
			var bar_ctrl: Control = child as Control
			bar_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar_ctrl.size_flags_vertical = Control.SIZE_SHRINK_END
			bar_ctrl.custom_minimum_size = Vector2(_current_bar_width, WAVEFORM_MIN_HEIGHT)
			_waveform_bars.append(bar_ctrl)
			if bar_ctrl is Panel:
				var sb: StyleBoxFlat = _make_wavebar_style(_current_accent, 0.4)
				(bar_ctrl as Panel).add_theme_stylebox_override(&"panel", sb)
				_waveform_bar_styles.append(sb)
			else:
				_waveform_bar_styles.append(null)

	while _waveform_bars.size() < WAVEFORM_BAR_COUNT:
		var new_bar := Panel.new()
		new_bar.name = "Bar%02d" % (_waveform_bars.size() + 1)
		new_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		new_bar.size_flags_vertical = Control.SIZE_SHRINK_END
		new_bar.custom_minimum_size = Vector2(_current_bar_width, WAVEFORM_MIN_HEIGHT)
		var new_sb: StyleBoxFlat = _make_wavebar_style(_current_accent, 0.4)
		new_bar.add_theme_stylebox_override(&"panel", new_sb)
		_waveform_bars_container.add_child(new_bar)
		_waveform_bars.append(new_bar)
		_waveform_bar_styles.append(new_sb)

	_waveform_heights.resize(_waveform_bars.size())
	for idx: int in range(_waveform_heights.size()):
		_waveform_heights[idx] = WAVEFORM_MIN_HEIGHT


func _sync_header_metadata() -> void:
	if _header_title_label == null:
		return
	var channel_text: String = "CH 103.5"
	var advisor: Node = _get_advisor_autoload()
	if advisor != null and advisor.has_method(&"get_channel_label"):
		var ch_var: Variant = advisor.call(&"get_channel_label")
		if ch_var is String:
			var trimmed: String = (ch_var as String).strip_edges()
			if not trimmed.is_empty():
				channel_text = trimmed.to_upper()
	_header_title_label.text = "PROF. WITT // %s" % channel_text


func _prehydrate_calm_portrait() -> void:
	if _portrait_rect == null:
		return
	_portrait_rect.texture = _resolve_portrait_texture(EXPR_CALM)


func _apply_expression_theme(expression: StringName) -> void:
	var resolved_expr: StringName = _sanitize_expression(expression)
	var theme_var: Variant = EXPRESSION_THEMES.get(resolved_expr, EXPRESSION_THEMES[EXPR_CALM])
	var theme_dict: Dictionary = theme_var as Dictionary if theme_var is Dictionary else {}

	var badge_text: String = String(theme_dict.get("badge", "CALM"))
	var accent_var: Variant = theme_dict.get("accent", DEFAULT_GOLD_ACCENT)
	var accent_color: Color = accent_var as Color if accent_var is Color else DEFAULT_GOLD_ACCENT
	var border_var: Variant = theme_dict.get("border", DEFAULT_GOLD_BORDER)
	var border_color: Color = border_var as Color if border_var is Color else DEFAULT_GOLD_BORDER
	var portrait_var: Variant = theme_dict.get("portrait_border", DEFAULT_GOLD_BORDER)
	var portrait_border_color: Color = portrait_var as Color if portrait_var is Color else DEFAULT_GOLD_BORDER
	var pulse_speed: float = float(theme_dict.get("pulse_speed", 0.0))
	var profile_mode: float = float(theme_dict.get("profile_mode", 0.0))

	_current_accent = accent_color
	var tf: GDScript = _get_theme_factory()
	if _portrait_material == null:
		_ensure_portrait_shader(tf)

	if _expression_tag_label != null:
		_expression_tag_label.text = badge_text
		_expression_tag_label.add_theme_color_override(&"font_color", accent_color)
	if _top_accent_bar != null:
		_top_accent_bar.color = accent_color
	if _live_indicator_dot != null:
		_live_indicator_dot.color = accent_color
	if _header_divider != null:
		_header_divider.color = Color(border_color.r, border_color.g, border_color.b, 0.36)
	if _duration_fill != null:
		_duration_fill.color = Color(accent_color.r, accent_color.g, accent_color.b, 0.94)

	if _using_glass_panel:
		if tf != null and tf.has_method(&"update_glass_accent"):
			tf.call(&"update_glass_accent", self, accent_color, border_color.a, pulse_speed)
		if _glass_material != null:
			_glass_material.set_shader_parameter(&"accent_color", accent_color)
			_glass_material.set_shader_parameter(&"border_color", border_color)
			_glass_material.set_shader_parameter(&"pulse_speed", pulse_speed)
	elif _card_style != null:
		_card_style.border_color = border_color

	if _portrait_material != null:
		if tf != null and tf.has_method(&"update_advisor_portrait_material"):
			tf.call(&"update_advisor_portrait_material", _portrait_material, accent_color, profile_mode)
		else:
			_portrait_material.set_shader_parameter(&"accent_color", accent_color)
			_portrait_material.set_shader_parameter(&"profile_mode", profile_mode)

	if _badge_style != null:
		_badge_style.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.92)
	if _portrait_style != null:
		_portrait_style.border_color = portrait_border_color

	for idx: int in range(_waveform_bars.size()):
		var cur_h: float = _waveform_heights[idx] if idx < _waveform_heights.size() else WAVEFORM_MIN_HEIGHT
		_sync_waveform_bar_visual(idx, cur_h)


func _resolve_portrait_texture(expression: StringName) -> Texture2D:
	var resolved_expr: StringName = _sanitize_expression(expression)
	var advisor: Node = _get_advisor_autoload()

	if advisor != null and advisor.has_method(&"get_portrait_texture"):
		var tex_var: Variant = advisor.call(&"get_portrait_texture", resolved_expr)
		if tex_var is Texture2D:
			return tex_var as Texture2D

	var direct_path: String = PORTRAIT_PATH_PATTERN % String(resolved_expr)
	if ResourceLoader.exists(direct_path):
		var direct_res: Resource = ResourceLoader.load(direct_path)
		if direct_res is Texture2D:
			return direct_res as Texture2D

	if resolved_expr != EXPR_CALM:
		if advisor != null and advisor.has_method(&"get_portrait_texture"):
			var calm_var: Variant = advisor.call(&"get_portrait_texture", EXPR_CALM)
			if calm_var is Texture2D:
				return calm_var as Texture2D
		var calm_path: String = PORTRAIT_PATH_PATTERN % String(EXPR_CALM)
		if ResourceLoader.exists(calm_path):
			var calm_res: Resource = ResourceLoader.load(calm_path)
			if calm_res is Texture2D:
				return calm_res as Texture2D

	return null


func _sanitize_expression(expression: StringName) -> StringName:
	if CANONICAL_EXPRESSIONS.has(expression):
		return expression
	var lowered: StringName = StringName(String(expression).strip_edges().to_lower())
	if CANONICAL_EXPRESSIONS.has(lowered):
		return lowered
	return EXPR_CALM


func _sanitize_duration(duration_sec: float) -> float:
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return DEFAULT_DURATION_SEC
	return clampf(duration_sec, MIN_DURATION_SEC, MAX_DURATION_SEC)


func _update_duration_bar() -> void:
	if _duration_fill == null:
		return
	var ratio: float = 0.0
	if _showing and is_finite(_remaining_sec) and is_finite(_total_duration_sec) and _total_duration_sec > 0.0:
		ratio = clampf(_remaining_sec / _total_duration_sec, 0.0, 1.0)
	_duration_fill.anchor_right = ratio


func _update_live_indicator() -> void:
	if _live_indicator_dot == null:
		return
	var pulse: float = 0.58 + 0.42 * sin(_wave_time * 5.2)
	_live_indicator_dot.modulate.a = clampf(pulse, 0.18, 1.0)


func _sync_waveform_bar_visual(idx: int, bar_h: float) -> void:
	if idx < 0 or idx >= _waveform_bars.size():
		return
	var bar_ctrl: Control = _waveform_bars[idx]
	bar_ctrl.custom_minimum_size = Vector2(_current_bar_width, bar_h)
	var span: float = maxf(1.0, WAVEFORM_MAX_HEIGHT - WAVEFORM_MIN_HEIGHT)
	var norm_h: float = clampf((bar_h - WAVEFORM_MIN_HEIGHT) / span, 0.0, 1.0)
	if idx < _waveform_bar_styles.size() and _waveform_bar_styles[idx] != null:
		var sb: StyleBoxFlat = _waveform_bar_styles[idx]
		sb.bg_color = Color(_current_accent.r, _current_accent.g, _current_accent.b, lerpf(0.58, 0.90, norm_h))
		sb.border_color = _current_accent.lightened(lerpf(0.35, 0.72, norm_h))
	elif bar_ctrl is ColorRect:
		(bar_ctrl as ColorRect).color = Color(_current_accent.r, _current_accent.g, _current_accent.b, lerpf(0.72, 0.98, norm_h))


func _update_waveform_instant() -> void:
	if _waveform_bars.is_empty():
		return
	var bar_count_f: float = maxf(float(_waveform_bars.size()), 1.0)
	for idx: int in range(_waveform_bars.size()):
		var energy: float = 0.5
		if idx < WAVEFORM_INSTANT_PROFILE.size():
			energy = WAVEFORM_INSTANT_PROFILE[idx]
		else:
			var norm_pos: float = (float(idx) + 0.5) / bar_count_f
			energy = clampf(pow(sin(norm_pos * PI), 0.7) * 0.9, 0.18, 1.0)
		var bar_h: float = clampf(lerpf(WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT, energy), WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT)
		_waveform_heights[idx] = bar_h
		_sync_waveform_bar_visual(idx, bar_h)


func _update_waveform(dt: float) -> void:
	if _waveform_bars.is_empty():
		return

	var live_level: float = _sample_voice_bus_level()
	var voice_playing: bool = _is_advisor_voice_playing()
	var smooth_weight: float = clampf(dt * 18.0, 0.0, 1.0)
	var bar_count_f: float = maxf(float(_waveform_bars.size()), 1.0)
	var syllable: float = 0.70 + 0.30 * sin(_wave_time * 6.5 + 0.45 * sin(_wave_time * 2.3))

	for idx: int in range(_waveform_bars.size()):
		var idx_f: float = float(idx)
		var norm_pos: float = (idx_f + 0.5) / bar_count_f
		var bell: float = pow(sin(norm_pos * PI), 0.65)
		var harmonic: float = (
			0.58
			+ 0.25 * sin(_wave_time * (8.2 + idx_f * 1.15) + idx_f * 0.72)
			+ 0.17 * cos(_wave_time * (12.8 - idx_f * 0.55) + idx_f * 1.35)
		)
		var synth_energy: float = clampf(bell * syllable * harmonic, 0.14, 0.98)
		var combined_energy: float = synth_energy
		if live_level > 0.01:
			combined_energy = clampf(lerpf(synth_energy, live_level * (0.65 + 0.35 * bell), 0.65), 0.14, 1.0)
		elif voice_playing:
			combined_energy = clampf(synth_energy * 1.08, 0.18, 1.0)

		var target_h: float = clampf(
			lerpf(WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT, combined_energy),
			WAVEFORM_MIN_HEIGHT,
			WAVEFORM_MAX_HEIGHT
		)
		var cur_h: float = _waveform_heights[idx]
		var next_h: float = lerpf(cur_h, target_h, smooth_weight)
		if not is_finite(next_h):
			next_h = WAVEFORM_MIN_HEIGHT
		next_h = clampf(next_h, WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT)
		_waveform_heights[idx] = next_h
		_sync_waveform_bar_visual(idx, next_h)


func _relax_waveform(dt: float) -> void:
	if _waveform_bars.is_empty():
		return
	var relax_weight: float = clampf(dt * 12.0, 0.0, 1.0)
	for idx: int in range(_waveform_bars.size()):
		var cur_h: float = _waveform_heights[idx]
		if cur_h > WAVEFORM_MIN_HEIGHT + 0.02:
			var next_h: float = clampf(lerpf(cur_h, WAVEFORM_MIN_HEIGHT, relax_weight), WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT)
			_waveform_heights[idx] = next_h
			_sync_waveform_bar_visual(idx, next_h)
	if _live_indicator_dot != null:
		_live_indicator_dot.modulate.a = 0.45


func _sample_voice_bus_level() -> float:
	if AudioServer.get_driver_name() == "Dummy":
		return 0.0
	var bus_idx: int = AudioServer.get_bus_index(VOICE_ADVISOR_BUS)
	if bus_idx < 0:
		return 0.0
	var peak_l: float = AudioServer.get_bus_peak_volume_left_db(bus_idx, 0)
	var peak_r: float = AudioServer.get_bus_peak_volume_right_db(bus_idx, 0)
	var peak_db: float = maxf(peak_l, peak_r)
	if not is_finite(peak_db) or peak_db <= -72.0:
		return 0.0
	return clampf(db_to_linear(peak_db) * 2.4, 0.0, 1.0)


func _is_advisor_voice_playing() -> bool:
	var synth: Node = _get_audio_synth_autoload()
	if synth != null and synth.has_method(&"is_advisor_voice_playing"):
		var playing_var: Variant = synth.call(&"is_advisor_voice_playing")
		if playing_var is bool:
			return playing_var as bool
	return false


func _kill_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null


func _enforce_mouse_filter_ignore(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_enforce_mouse_filter_ignore(child)


func _ensure_node_refs() -> void:
	if _top_accent_bar == null:
		_top_accent_bar = get_node_or_null("OuterVBox/TopAccentBar") as ColorRect
	if _content_margin == null:
		_content_margin = get_node_or_null("OuterVBox/ContentMargin") as MarginContainer
	if _live_indicator_dot == null:
		_live_indicator_dot = get_node_or_null("OuterVBox/ContentMargin/MainVBox/HeaderRow/LiveIndicatorDot") as ColorRect
	if _header_title_label == null:
		_header_title_label = get_node_or_null("OuterVBox/ContentMargin/MainVBox/HeaderRow/HeaderTitleLabel") as Label
	if _expression_tag_panel == null:
		_expression_tag_panel = get_node_or_null("OuterVBox/ContentMargin/MainVBox/HeaderRow/ExpressionTagPanel") as PanelContainer
	if _expression_tag_label == null:
		_expression_tag_label = get_node_or_null("OuterVBox/ContentMargin/MainVBox/HeaderRow/ExpressionTagPanel/ExpressionTagLabel") as Label
	if _header_divider == null:
		_header_divider = get_node_or_null("OuterVBox/ContentMargin/MainVBox/HeaderDivider") as ColorRect
	if _body_hbox == null:
		_body_hbox = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox") as HBoxContainer
	if _portrait_border_panel == null:
		_portrait_border_panel = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/PortraitBorderPanel") as PanelContainer
	if _portrait_rect == null:
		_portrait_rect = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/PortraitBorderPanel/PortraitTextureRect") as TextureRect
	if _waveform_row == null:
		_waveform_row = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow") as HBoxContainer
	if _channel_tag_label == null:
		_channel_tag_label = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow/ChannelTagLabel") as Label
	if _waveform_bars_container == null:
		_waveform_bars_container = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow/WaveformBars") as HBoxContainer
	if _guidance_label == null:
		_guidance_label = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/GuidanceLabel") as Label
	if _duration_fill == null:
		_duration_fill = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/DurationTrack/DurationFill") as ColorRect
	if _dismiss_hint_label == null:
		_dismiss_hint_label = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/FooterRow/DismissHintLabel") as Label


func _get_event_bus_autoload() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _get_advisor_autoload() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/ProfessorWittAdvisor")


func _get_audio_synth_autoload() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")
