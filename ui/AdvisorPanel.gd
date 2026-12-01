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
const DEFAULT_DURATION_SEC: float = 6.0
const MIN_DURATION_SEC: float = 0.5
const MAX_DURATION_SEC: float = 60.0

const PANEL_WIDTH: float = 460.0
const PANEL_MIN_HEIGHT: float = 208.0
const MIN_SLOT_WIDTH: float = 300.0
const MAX_SLOT_WIDTH: float = 480.0
const COMPACT_WIDTH_THRESHOLD: float = 420.0
const PORTRAIT_SIZE_STANDARD: Vector2 = Vector2(132.0, 176.0)
const PORTRAIT_SIZE_COMPACT: Vector2 = Vector2(96.0, 128.0)
const GUIDANCE_FONT_SIZE_STANDARD: int = 14
const GUIDANCE_LINE_SPACING_STANDARD: int = 2
const GUIDANCE_MIN_HEIGHT_STANDARD: float = 84.0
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
const WAVEFORM_BAR_WIDTH: float = 4.0
const WAVEFORM_MIN_HEIGHT: float = 3.0
const WAVEFORM_MAX_HEIGHT: float = 18.0

const DEFAULT_CARD_BG: Color = Color(0.043, 0.055, 0.086, 0.90)
const DEFAULT_BADGE_BG: Color = Color(0.075, 0.094, 0.141, 0.95)
const DEFAULT_PORTRAIT_BG: Color = Color(0.024, 0.031, 0.051, 1.0)
const DEFAULT_GOLD_BORDER: Color = Color(0.812, 0.725, 0.569, 0.95)
const DEFAULT_GOLD_ACCENT: Color = Color(0.878, 0.706, 0.298, 1.0)

const EXPRESSION_THEMES: Dictionary = {
	&"calm": {
		"badge": "CALM",
		"accent": Color(0.878, 0.706, 0.298, 1.0),
		"border": Color(0.812, 0.725, 0.569, 0.95),
		"portrait_border": Color(0.812, 0.725, 0.569, 0.95),
	},
	&"encouraging": {
		"badge": "ENCOURAGING",
		"accent": Color(0.298, 0.878, 0.659, 1.0),
		"border": Color(0.478, 0.851, 0.702, 0.95),
		"portrait_border": Color(0.298, 0.878, 0.659, 0.95),
	},
	&"concerned": {
		"badge": "CONCERNED",
		"accent": Color(1.0, 0.353, 0.306, 1.0),
		"border": Color(0.910, 0.416, 0.329, 0.95),
		"portrait_border": Color(1.0, 0.353, 0.306, 0.95),
	},
	&"skeptical": {
		"badge": "SKEPTICAL",
		"accent": Color(0.941, 0.659, 0.188, 1.0),
		"border": Color(0.851, 0.651, 0.322, 0.95),
		"portrait_border": Color(0.941, 0.659, 0.188, 0.95),
	},
	&"profile_left": {
		"badge": "TACTICAL L",
		"accent": Color(0.220, 0.851, 0.941, 1.0),
		"border": Color(0.447, 0.784, 0.847, 0.95),
		"portrait_border": Color(0.220, 0.851, 0.941, 0.95),
	},
	&"profile_right": {
		"badge": "TACTICAL R",
		"accent": Color(0.392, 0.784, 0.961, 1.0),
		"border": Color(0.486, 0.733, 0.878, 0.95),
		"portrait_border": Color(0.392, 0.784, 0.961, 0.95),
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
@onready var _waveform_bars_container: HBoxContainer = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow/WaveformBars
@onready var _guidance_label: Label = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/GuidanceLabel
@onready var _duration_fill: ColorRect = $OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/DurationTrack/DurationFill

var _card_style: StyleBoxFlat = null
var _badge_style: StyleBoxFlat = null
var _portrait_style: StyleBoxFlat = null
var _styleboxes_duplicated: bool = false

var _waveform_bars: Array[ColorRect] = []
var _waveform_heights: PackedFloat32Array = PackedFloat32Array()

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
	var portrait_size: Vector2 = PORTRAIT_SIZE_COMPACT if is_compact else PORTRAIT_SIZE_STANDARD
	var margin_h: int = 8 if is_compact else 10
	var body_sep: int = 8 if is_compact else 12
	var guidance_font_size: int = GUIDANCE_FONT_SIZE_COMPACT if is_compact else GUIDANCE_FONT_SIZE_STANDARD
	var guidance_line_spacing: int = GUIDANCE_LINE_SPACING_COMPACT if is_compact else GUIDANCE_LINE_SPACING_STANDARD
	var guidance_min_h: float = GUIDANCE_MIN_HEIGHT_COMPACT if is_compact else GUIDANCE_MIN_HEIGHT_STANDARD
	var guidance_min_w: float = maxf(GUIDANCE_MIN_WIDTH_FLOOR, target_w - portrait_size.x - 48.0)
	var portrait_box_w: float = portrait_size.x + 4.0
	var available_guidance_w: float = maxf(
		guidance_min_w,
		target_w - 4.0 - float(margin_h * 2) - portrait_box_w - float(body_sep)
	)
	_current_guidance_width = available_guidance_w

	if _content_margin != null:
		_content_margin.add_theme_constant_override(&"margin_left", margin_h)
		_content_margin.add_theme_constant_override(&"margin_right", margin_h)
	if _body_hbox != null:
		_body_hbox.add_theme_constant_override(&"separation", body_sep)
	if _waveform_row != null:
		_waveform_row.add_theme_constant_override(&"separation", 4 if is_compact else 8)
	if _waveform_bars_container != null:
		_waveform_bars_container.add_theme_constant_override(&"separation", 2 if is_compact else 3)
		_waveform_bars_container.custom_minimum_size = Vector2(68.0 if is_compact else 84.0, 18.0)
	if _header_title_label != null:
		_header_title_label.add_theme_font_size_override(&"font_size", 12 if is_compact else 13)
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


func _duplicate_styleboxes() -> void:
	if _styleboxes_duplicated:
		return
	_styleboxes_duplicated = true
	var base_card: StyleBox = get_theme_stylebox(&"panel")
	if base_card is StyleBoxFlat:
		_card_style = (base_card as StyleBoxFlat).duplicate() as StyleBoxFlat
	else:
		_card_style = StyleBoxFlat.new()
		_card_style.bg_color = DEFAULT_CARD_BG
		_card_style.border_width_left = 2
		_card_style.border_width_top = 2
		_card_style.border_width_right = 2
		_card_style.border_width_bottom = 2
		_card_style.border_color = DEFAULT_GOLD_BORDER
		_card_style.corner_radius_top_left = 6
		_card_style.corner_radius_top_right = 2
		_card_style.corner_radius_bottom_right = 6
		_card_style.corner_radius_bottom_left = 2
	add_theme_stylebox_override(&"panel", _card_style)

	if _expression_tag_panel != null:
		var base_badge: StyleBox = _expression_tag_panel.get_theme_stylebox(&"panel")
		if base_badge is StyleBoxFlat:
			_badge_style = (base_badge as StyleBoxFlat).duplicate() as StyleBoxFlat
		else:
			_badge_style = StyleBoxFlat.new()
			_badge_style.bg_color = DEFAULT_BADGE_BG
			_badge_style.border_width_left = 1
			_badge_style.border_width_top = 1
			_badge_style.border_width_right = 1
			_badge_style.border_width_bottom = 1
			_badge_style.border_color = DEFAULT_GOLD_ACCENT
			_badge_style.corner_radius_top_left = 3
			_badge_style.corner_radius_top_right = 3
			_badge_style.corner_radius_bottom_right = 3
			_badge_style.corner_radius_bottom_left = 3
		_expression_tag_panel.add_theme_stylebox_override(&"panel", _badge_style)

	if _portrait_border_panel != null:
		var base_portrait: StyleBox = _portrait_border_panel.get_theme_stylebox(&"panel")
		if base_portrait is StyleBoxFlat:
			_portrait_style = (base_portrait as StyleBoxFlat).duplicate() as StyleBoxFlat
		else:
			_portrait_style = StyleBoxFlat.new()
			_portrait_style.bg_color = DEFAULT_PORTRAIT_BG
			_portrait_style.border_width_left = 2
			_portrait_style.border_width_top = 2
			_portrait_style.border_width_right = 2
			_portrait_style.border_width_bottom = 2
			_portrait_style.border_color = DEFAULT_GOLD_BORDER
			_portrait_style.corner_radius_top_left = 3
			_portrait_style.corner_radius_top_right = 3
			_portrait_style.corner_radius_bottom_right = 3
			_portrait_style.corner_radius_bottom_left = 3
		_portrait_border_panel.add_theme_stylebox_override(&"panel", _portrait_style)


func _ensure_waveform_bars() -> void:
	_waveform_bars.clear()
	if _waveform_bars_container == null:
		return

	for child: Node in _waveform_bars_container.get_children():
		if child is ColorRect:
			var bar_rect: ColorRect = child as ColorRect
			bar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar_rect.size_flags_vertical = Control.SIZE_SHRINK_END
			bar_rect.custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, WAVEFORM_MIN_HEIGHT)
			_waveform_bars.append(bar_rect)

	while _waveform_bars.size() < WAVEFORM_BAR_COUNT:
		var new_bar: ColorRect = ColorRect.new()
		new_bar.name = "Bar%02d" % (_waveform_bars.size() + 1)
		new_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		new_bar.size_flags_vertical = Control.SIZE_SHRINK_END
		new_bar.custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, WAVEFORM_MIN_HEIGHT)
		new_bar.color = DEFAULT_GOLD_ACCENT
		_waveform_bars_container.add_child(new_bar)
		_waveform_bars.append(new_bar)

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

	if _expression_tag_label != null:
		_expression_tag_label.text = badge_text
		_expression_tag_label.add_theme_color_override(&"font_color", accent_color)
	if _top_accent_bar != null:
		_top_accent_bar.color = accent_color
	if _live_indicator_dot != null:
		_live_indicator_dot.color = accent_color
	if _header_divider != null:
		_header_divider.color = Color(border_color.r, border_color.g, border_color.b, 0.34)
	if _duration_fill != null:
		_duration_fill.color = Color(accent_color.r, accent_color.g, accent_color.b, 0.90)
	if _card_style != null:
		_card_style.border_color = border_color
	if _badge_style != null:
		_badge_style.border_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.92)
	if _portrait_style != null:
		_portrait_style.border_color = portrait_border_color

	var bar_color: Color = Color(accent_color.r, accent_color.g, accent_color.b, 0.92)
	for bar_rect: ColorRect in _waveform_bars:
		bar_rect.color = bar_color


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
	var pulse: float = 0.55 + 0.45 * sin(_wave_time * 5.2)
	_live_indicator_dot.modulate.a = clampf(pulse, 0.15, 1.0)


func _update_waveform_instant() -> void:
	if _waveform_bars.is_empty():
		return
	var bar_count_f: float = maxf(float(_waveform_bars.size()), 1.0)
	for idx: int in range(_waveform_bars.size()):
		var norm_pos: float = (float(idx) + 0.5) / bar_count_f
		var bell: float = sin(norm_pos * PI)
		var energy: float = clampf(bell * (0.45 + 0.35 * sin(float(idx) * 1.1 + 0.8)), 0.12, 0.85)
		var bar_h: float = clampf(lerpf(WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT, energy), WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT)
		_waveform_heights[idx] = bar_h
		_waveform_bars[idx].custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, bar_h)


func _update_waveform(dt: float) -> void:
	if _waveform_bars.is_empty():
		return

	var live_level: float = _sample_voice_bus_level()
	var voice_playing: bool = _is_advisor_voice_playing()
	var smooth_weight: float = clampf(dt * 18.0, 0.0, 1.0)
	var bar_count_f: float = maxf(float(_waveform_bars.size()), 1.0)
	var syllable: float = 0.58 + 0.42 * sin(_wave_time * 6.5 + 0.45 * sin(_wave_time * 2.3))

	for idx: int in range(_waveform_bars.size()):
		var idx_f: float = float(idx)
		var norm_pos: float = (idx_f + 0.5) / bar_count_f
		var bell: float = sin(norm_pos * PI)
		var harmonic: float = (
			0.52
			+ 0.28 * sin(_wave_time * (8.2 + idx_f * 1.15) + idx_f * 0.72)
			+ 0.20 * cos(_wave_time * (12.8 - idx_f * 0.55) + idx_f * 1.35)
		)
		var synth_energy: float = clampf(bell * syllable * harmonic, 0.08, 0.92)
		var combined_energy: float = synth_energy
		if live_level > 0.01:
			combined_energy = clampf(lerpf(synth_energy, live_level * (0.65 + 0.35 * bell), 0.65), 0.08, 1.0)
		elif voice_playing:
			combined_energy = clampf(synth_energy * 1.06, 0.12, 0.96)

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
		_waveform_bars[idx].custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, next_h)


func _relax_waveform(dt: float) -> void:
	if _waveform_bars.is_empty():
		return
	var relax_weight: float = clampf(dt * 12.0, 0.0, 1.0)
	for idx: int in range(_waveform_bars.size()):
		var cur_h: float = _waveform_heights[idx]
		if cur_h > WAVEFORM_MIN_HEIGHT + 0.02:
			var next_h: float = clampf(lerpf(cur_h, WAVEFORM_MIN_HEIGHT, relax_weight), WAVEFORM_MIN_HEIGHT, WAVEFORM_MAX_HEIGHT)
			_waveform_heights[idx] = next_h
			_waveform_bars[idx].custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, next_h)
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
	if _waveform_bars_container == null:
		_waveform_bars_container = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/WaveformRow/WaveformBars") as HBoxContainer
	if _guidance_label == null:
		_guidance_label = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/GuidanceLabel") as Label
	if _duration_fill == null:
		_duration_fill = get_node_or_null("OuterVBox/ContentMargin/MainVBox/BodyHBox/ContentColumn/DurationTrack/DurationFill") as ColorRect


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
