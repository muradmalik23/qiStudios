class_name AureliusBanner
extends Control
## Campus-wide AURELIUS PA & Sable 99.9 FM Radio Free Chauncey Editorial Broadcast Strip.
## Works both mounted inside ui/HUD.tscn AND standalone (AureliusBanner.new()).
## Features priority preemption/queuing, minimalist 16-bar matte hairline equalizer,
## strict empty-initial-state hygiene, and zero-NaN adversarial sanitization.

const THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

# Editorial Minimalism Palette (Matte Charcoal x Off-White x Muted Crimson / Matte Gold — ZERO neon cyan)
const COLOR_BG_TOP := Color(0.067, 0.082, 0.106, 0.82)
const COLOR_BG_BOT := Color(0.055, 0.067, 0.086, 0.84)
const COLOR_HAIRLINE := Color(1.000, 1.000, 1.000, 0.12)
const COLOR_GOLD_MATTE := Color(0.812, 0.655, 0.322, 1.00)
const COLOR_CRIMSON_MUTED := Color(0.788, 0.275, 0.275, 1.00)
const COLOR_TEXT := Color(0.953, 0.941, 0.918, 1.00)
const COLOR_TEXT_MUTED := Color(0.608, 0.639, 0.686, 1.00)
const COLOR_SHADOW := Color(0.020, 0.024, 0.032, 0.76)

signal banner_layout_changed()

const MAX_QUEUE_SIZE: int = 6
const WAVEFORM_BAR_COUNT: int = 16
const DEFAULT_WIDTH: float = 740.0
const DEFAULT_HEIGHT: float = 84.0
const MAX_HEIGHT: float = 220.0
const BODY_TOP_OFFSET: float = 27.0
const BODY_EXTRA_PAD: float = 16.0  # 8px bottom margin above TimerTrack (-6..-4) + 8px breathing

## Publicly readable current displayed line text (empty when hidden/idle).
var current_text: String = ""

var _tf: GDScript = null
var _tf_checked: bool = false
var _initialized: bool = false
var _connected_event_bus: Node = null

var _current_speaker: String = ""
var _active_priority: int = -1
var _active_is_radio: bool = false
var _is_showing: bool = false
var _remaining_sec: float = 0.0
var _total_sec: float = 1.0
var _accent_color: Color = COLOR_CRIMSON_MUTED
var _wave_time: float = 0.0
var _bar_levels: PackedFloat32Array = PackedFloat32Array()
var _queue: Array[Dictionary] = []

var _ui_built: bool = false
var _panel: Panel = null
var _panel_mat: ShaderMaterial = null
var _panel_style: StyleBoxFlat = null
var _speaker_label: Label = null
var _badge_label: Label = null
var _body_label: Label = null
var _divider: ColorRect = null
var _timer_track: ColorRect = null
var _timer_fill: ColorRect = null
var _waveform_canvas: Control = null
var _last_layout_width: float = -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	_bar_levels.resize(WAVEFORM_BAR_COUNT)
	for i: int in range(WAVEFORM_BAR_COUNT):
		_bar_levels[i] = 0.14


func _enter_tree() -> void:
	if not _initialized:
		return
	_connect_signals()
	var cb_rs := Callable(self, &"_on_banner_resized")
	if not resized.is_connected(cb_rs):
		resized.connect(cb_rs)
	if _waveform_canvas != null and is_instance_valid(_waveform_canvas):
		var cb_wf := Callable(self, &"_draw_waveform")
		if not _waveform_canvas.draw.is_connected(cb_wf):
			_waveform_canvas.draw.connect(cb_wf)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if size.x < 120.0 or size.y < 48.0:
		custom_minimum_size = Vector2(DEFAULT_WIDTH, DEFAULT_HEIGHT)
		size = Vector2(DEFAULT_WIDTH, DEFAULT_HEIGHT)
	_last_layout_width = size.x
	_ensure_ui_built()
	_connect_signals()
	var cb_rs := Callable(self, &"_on_banner_resized")
	if not resized.is_connected(cb_rs):
		resized.connect(cb_rs)
	_initialized = true
	if _is_showing:
		_fit_banner_height()
	else:
		visible = false
		_clear_visual_texts()
		_reset_banner_height()


func _exit_tree() -> void:
	_disconnect_signals()
	var cb_rs := Callable(self, &"_on_banner_resized")
	if resized.is_connected(cb_rs):
		resized.disconnect(cb_rs)
	if _waveform_canvas != null and is_instance_valid(_waveform_canvas):
		var cb_wf := Callable(self, &"_draw_waveform")
		if _waveform_canvas.draw.is_connected(cb_wf):
			_waveform_canvas.draw.disconnect(cb_wf)


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not _is_showing:
		return

	var anim_dt: float = clampf(delta, 1.0 / 120.0, 0.1)
	_wave_time = fmod(_wave_time + anim_dt, 10000.0)

	# Smooth fade-in alpha without creating orphan Tweens on rapid teardown.
	if modulate.a < 1.0:
		modulate.a = move_toward(modulate.a, 1.0, anim_dt * 7.5)

	_remaining_sec -= delta
	if _remaining_sec <= 0.0:
		_advance_or_hide()
		return

	_update_waveform_levels(anim_dt)
	_update_timer_bar()
	if _waveform_canvas != null:
		_waveform_canvas.queue_redraw()


# ==============================================================================
# Public API
# ==============================================================================

func get_current_text() -> String:
	return current_text


func get_current_speaker() -> String:
	return _current_speaker


func is_showing() -> bool:
	return _is_showing and visible


func get_queue_size() -> int:
	return _queue.size()


func show_broadcast(
	speaker: String,
	line_text: String,
	priority: int = 1,
	duration_sec: float = 6.0
) -> void:
	var clean_line: String = line_text.strip_edges()
	if clean_line.is_empty():
		return
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return

	var clean_speaker: String = speaker.strip_edges()
	if clean_speaker.is_empty():
		clean_speaker = "AURELIUS"

	var upper_speaker: String = clean_speaker.to_upper()
	var is_radio: bool = (
		upper_speaker.contains("SABLE")
		or upper_speaker.contains("99.9")
		or upper_speaker.contains("RADIO")
	)
	var safe_priority: int = maxi(0, priority)
	var safe_duration: float = clampf(duration_sec, 0.5, 30.0)

	var item: Dictionary = {
		"speaker": clean_speaker,
		"line_text": clean_line,
		"priority": safe_priority,
		"duration_sec": safe_duration,
		"is_radio": is_radio,
	}
	_submit_item(item)


func show_radio(
	station_name: String,
	track_or_line: String,
	duration_sec: float = 5.5
) -> void:
	var clean_station: String = station_name.strip_edges()
	var clean_line: String = track_or_line.strip_edges()

	if clean_station.is_empty():
		_purge_queued_radio()
		if _is_showing and _active_is_radio:
			_advance_or_hide()
		return

	if clean_line.is_empty():
		return

	var safe_duration: float = 5.5
	if is_finite(duration_sec) and duration_sec > 0.0:
		safe_duration = clampf(duration_sec, 0.5, 30.0)

	var item: Dictionary = {
		"speaker": clean_station,
		"line_text": clean_line,
		"priority": 0,
		"duration_sec": safe_duration,
		"is_radio": true,
	}
	_submit_item(item)


func show_radio_update(
	station_name: String,
	track_or_line: String,
	duration_sec: float = 5.5
) -> void:
	show_radio(station_name, track_or_line, duration_sec)


func dismiss() -> void:
	_queue.clear()
	_finish_hide()


# ==============================================================================
# Signal Wiring (Autoload-Safe)
# ==============================================================================

func _get_event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _connect_signals() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	var cb_pa := Callable(self, &"_on_aurelius_broadcast")
	if bus.has_signal(&"aurelius_broadcast") and not bus.is_connected(&"aurelius_broadcast", cb_pa):
		bus.connect(&"aurelius_broadcast", cb_pa)
	var cb_radio := Callable(self, &"_on_radio_station_changed")
	if bus.has_signal(&"radio_station_changed") and not bus.is_connected(&"radio_station_changed", cb_radio):
		bus.connect(&"radio_station_changed", cb_radio)
	_connected_event_bus = bus


func _disconnect_signals() -> void:
	var bus: Node = _connected_event_bus
	if bus == null or not is_instance_valid(bus):
		bus = _get_event_bus()
	if bus != null and is_instance_valid(bus):
		var cb_pa := Callable(self, &"_on_aurelius_broadcast")
		if bus.has_signal(&"aurelius_broadcast") and bus.is_connected(&"aurelius_broadcast", cb_pa):
			bus.disconnect(&"aurelius_broadcast", cb_pa)
		var cb_radio := Callable(self, &"_on_radio_station_changed")
		if bus.has_signal(&"radio_station_changed") and bus.is_connected(&"radio_station_changed", cb_radio):
			bus.disconnect(&"radio_station_changed", cb_radio)
	_connected_event_bus = null


func _on_aurelius_broadcast(
	speaker: String,
	line_text: String,
	priority: int,
	duration_sec: float
) -> void:
	show_broadcast(speaker, line_text, priority, duration_sec)


func _on_radio_station_changed(station_name: String, track_or_line: String) -> void:
	show_radio(station_name, track_or_line, 5.5)


# ==============================================================================
# Queue & Presentation State Machine
# ==============================================================================

func _submit_item(item: Dictionary) -> void:
	_ensure_ui_built()
	var incoming_prio: int = int(item.get("priority", 0))

	if not _is_showing:
		_activate_item(item)
		return

	if _is_duplicate_item(item):
		return

	# Only strictly higher priority preempts the currently playing broadcast.
	# Equal-priority story lines (e.g. M03 Vance reveal, M06 dual pleas) queue
	# sequentially so same-frame narrative dialogues never overwrite one another.
	if incoming_prio > _active_priority:
		_activate_item(item)
	else:
		_enqueue_item(item)


func _is_duplicate_item(item: Dictionary) -> bool:
	var incoming_speaker: String = String(item.get("speaker", ""))
	var incoming_text: String = String(item.get("line_text", ""))
	if _is_showing and _current_speaker == incoming_speaker and current_text == incoming_text:
		return true
	for queued: Dictionary in _queue:
		if String(queued.get("speaker", "")) == incoming_speaker and String(queued.get("line_text", "")) == incoming_text:
			return true
	return false


func _enqueue_item(item: Dictionary) -> void:
	if _is_duplicate_item(item):
		return
	var incoming_prio: int = int(item.get("priority", 0))
	var insert_idx: int = _queue.size()
	for i: int in range(_queue.size()):
		if incoming_prio > int(_queue[i].get("priority", 0)):
			insert_idx = i
			break
	_queue.insert(insert_idx, item)
	while _queue.size() > MAX_QUEUE_SIZE:
		_queue.pop_back()


func _purge_queued_radio() -> void:
	for i: int in range(_queue.size() - 1, -1, -1):
		if bool(_queue[i].get("is_radio", false)):
			_queue.remove_at(i)


func _activate_item(item: Dictionary) -> void:
	_ensure_ui_built()
	var speaker: String = String(item.get("speaker", "AURELIUS"))
	var line_text: String = String(item.get("line_text", ""))
	var prio: int = int(item.get("priority", 1))
	var dur: float = clampf(float(item.get("duration_sec", 6.0)), 0.5, 30.0)
	var is_radio: bool = bool(item.get("is_radio", false))

	current_text = line_text
	_current_speaker = speaker
	_active_priority = prio
	_active_is_radio = is_radio
	_total_sec = dur
	_remaining_sec = dur
	_is_showing = true

	var theme_info: Dictionary = _classify_speaker(speaker, prio, is_radio)
	_accent_color = theme_info["accent"] as Color
	var header_text: String = String(theme_info["header"])
	var badge_text: String = String(theme_info["badge"])

	_apply_theme_colors(_accent_color)
	_seed_waveform_instant()

	if _speaker_label != null:
		_speaker_label.text = header_text
		_speaker_label.add_theme_color_override(&"font_color", _accent_color)
	if _badge_label != null:
		_badge_label.text = badge_text
		_badge_label.add_theme_color_override(&"font_color", COLOR_TEXT_MUTED)
	if _body_label != null:
		_body_label.text = line_text

	modulate.a = 0.0 if not visible else 1.0
	visible = true
	_fit_banner_height()
	_update_timer_bar()
	if _waveform_canvas != null:
		_waveform_canvas.queue_redraw()


func _advance_or_hide() -> void:
	if not _queue.is_empty():
		var next_item: Dictionary = _queue.pop_front()
		_activate_item(next_item)
	else:
		_finish_hide()


func _finish_hide() -> void:
	_is_showing = false
	_active_priority = -1
	_active_is_radio = false
	_remaining_sec = 0.0
	_total_sec = 1.0
	current_text = ""
	_current_speaker = ""
	visible = false
	modulate.a = 1.0
	_clear_visual_texts()
	_reset_banner_height()


func _clear_visual_texts() -> void:
	if _speaker_label != null:
		_speaker_label.text = ""
	if _badge_label != null:
		_badge_label.text = ""
	if _body_label != null:
		_body_label.text = ""


func _on_banner_resized() -> void:
	if absf(size.x - _last_layout_width) <= 0.5:
		return
	_last_layout_width = size.x
	if _is_showing:
		_fit_banner_height()


func _apply_banner_height(target_h: float) -> void:
	var clamped_h: float = clampf(target_h, DEFAULT_HEIGHT, MAX_HEIGHT)
	var new_bottom: float = offset_top + clamped_h
	var changed: bool = (
		not is_equal_approx(offset_bottom, new_bottom)
		or not is_equal_approx(size.y, clamped_h)
	)
	if changed:
		offset_bottom = new_bottom
		size.y = clamped_h
	banner_layout_changed.emit()


func _reset_banner_height() -> void:
	_apply_banner_height(DEFAULT_HEIGHT)


func _fit_banner_height() -> void:
	if _body_label == null or _body_label.text.is_empty():
		_apply_banner_height(DEFAULT_HEIGHT)
		return

	var line_h: float = float(_body_label.get_line_height())
	if line_h <= 1.0:
		line_h = 18.0
	var line_spacing: float = float(_body_label.get_theme_constant(&"line_spacing"))
	var content_h: float = 0.0

	if _body_label.size.x > 1.0:
		var total_lines: int = maxi(1, _body_label.get_line_count())
		content_h = float(total_lines) * line_h + float(maxi(0, total_lines - 1)) * line_spacing
	else:
		# Off-tree/pre-layout fallback (re-measured accurately in _ready() once mounted)
		var font: Font = _body_label.get_theme_font(&"font")
		var font_px: int = maxi(1, _body_label.get_theme_font_size(&"font_size"))
		var wrap_w: float = maxf(120.0, (size.x if size.x > 120.0 else DEFAULT_WIDTH) - 32.0)
		if font != null:
			var sz: Vector2 = font.get_multiline_string_size(
				_body_label.text, HORIZONTAL_ALIGNMENT_LEFT, wrap_w, font_px
			)
			content_h = sz.y + line_h
		else:
			content_h = line_h * 2.0

	var target_h: float = clampf(ceilf(BODY_TOP_OFFSET + content_h + BODY_EXTRA_PAD), DEFAULT_HEIGHT, MAX_HEIGHT)
	offset_bottom = offset_top + target_h
	size.y = target_h

	# 1-step safety check guarantees get_visible_line_count() == get_line_count() synchronously on frame 0
	if _body_label.size.x > 1.0 and target_h < MAX_HEIGHT:
		var total_lines_post: int = _body_label.get_line_count()
		var vis_lines_post: int = _body_label.get_visible_line_count()
		if vis_lines_post < total_lines_post:
			var missing: int = total_lines_post - vis_lines_post
			target_h = clampf(target_h + float(missing) * maxf(12.0, line_h) + 4.0, DEFAULT_HEIGHT, MAX_HEIGHT)
			offset_bottom = offset_top + target_h
			size.y = target_h

	banner_layout_changed.emit()


func _sanitize_editorial_text(raw: String) -> String:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"sanitize_editorial_text"):
		var res: Variant = tf.call(&"sanitize_editorial_text", raw)
		if res is String:
			return res as String
	if raw.is_empty():
		return raw
	var out: String = ""
	var n: int = raw.length()
	var i: int = 0
	while i < n:
		if i + 1 < n and raw[i] == "/" and raw[i + 1] == "/":
			if i > 0 and raw[i - 1] == ":":
				out += raw.substr(i, 2)
				i += 2
				continue
			while out.ends_with(" "):
				out = out.left(out.length() - 1)
			i += 2
			while i < n and raw[i] == " ":
				i += 1
			out += "  \u00b7  "
		else:
			out += raw[i]
			i += 1
	return out


func _classify_speaker(speaker: String, priority: int, is_radio: bool) -> Dictionary:
	var clean_speaker: String = _sanitize_editorial_text(speaker.strip_edges()).strip_edges()
	var upper: String = clean_speaker.to_upper()
	if is_radio or upper.contains("SABLE") or upper.contains("99.9") or upper.contains("RADIO") or upper.contains("CHAUNCEY"):
		var header: String = "Sable  \u00b7  99.9 FM Radio Free Chauncey"
		if not upper.contains("SABLE") and not upper.contains("99.9") and not clean_speaker.is_empty():
			header = "%s  \u00b7  99.9 FM" % clean_speaker
		return {
			"accent": COLOR_GOLD_MATTE,
			"header": header,
			"badge": "99.9 FM LIVE",
		}

	if (
		upper.is_empty()
		or upper.contains("AURELIUS")
		or upper.contains("PAL")
		or upper.contains("PETE")
		or upper.contains("PANOPTICON")
		or upper.contains("SYSTEM")
	):
		var pa_header: String = "AURELIUS PA  \u00b7  PAL-9000" if (upper.is_empty() or upper == "AURELIUS") else ("%s  \u00b7  PA Broadcast" % clean_speaker)
		return {
			"accent": COLOR_CRIMSON_MUTED,
			"header": pa_header,
			"badge": "PRIORITY %d" % maxi(1, priority),
		}

	return {
		"accent": COLOR_GOLD_MATTE,
		"header": "%s  \u00b7  Campus Comms" % clean_speaker,
		"badge": "COMMS",
	}


# ==============================================================================
# Dynamic UIThemeFactory Integration (Zero Parse-Time Coupling, Safe Fallback)
# ==============================================================================

func _get_theme_factory() -> GDScript:
	if not _tf_checked:
		_tf_checked = true
		if ResourceLoader.exists(THEME_FACTORY_PATH):
			var loaded: Resource = ResourceLoader.load(THEME_FACTORY_PATH)
			if loaded is GDScript:
				_tf = loaded as GDScript
	return _tf


func _make_editorial_fallback_stylebox(bg: Color, left_accent: Color) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_editorial_panel_stylebox"):
		var res: Variant = tf.call(&"make_editorial_panel_stylebox", bg, COLOR_HAIRLINE, left_accent, 2, 2, 0.0, 0.0)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 2
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.border_color = left_accent
	sb.corner_detail = 4
	sb.corner_radius_top_left = 2
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_right = 2
	sb.corner_radius_bottom_left = 2
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	return sb


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		var mat: Variant = tf.call(&"apply_glass_panel", panel, accent, opts)
		if mat is ShaderMaterial:
			_panel_mat = mat as ShaderMaterial
			_panel_style = null
			return
	_panel_mat = null
	_panel_style = _make_editorial_fallback_stylebox(COLOR_BG_BOT, accent)
	panel.add_theme_stylebox_override(&"panel", _panel_style)


func _update_glass_accent(panel: Control, accent: Color) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and panel.material != null and tf.has_method(&"update_glass_accent"):
		tf.call(&"update_glass_accent", panel, accent, 1.0, 0.0)
	if _panel_mat != null:
		_panel_mat.set_shader_parameter(&"accent_color", accent)
		_panel_mat.set_shader_parameter(&"border_color", COLOR_HAIRLINE)
		_panel_mat.set_shader_parameter(&"left_accent_width", 2.0)
		_panel_mat.set_shader_parameter(&"top_accent_width", 0.0)
		_panel_mat.set_shader_parameter(&"pulse_speed", 0.0)
	if _panel_style != null:
		_panel_style.border_color = accent


# ==============================================================================
# UI Construction & Styling (Editorial Minimalism Matte Broadcast Strip)
# ==============================================================================

func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_panel = Panel.new()
	_panel.name = "BannerPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.clip_contents = true
	add_child(_panel)

	_apply_glass_panel(_panel, COLOR_CRIMSON_MUTED, {
		"bg_top": COLOR_BG_TOP,
		"bg_bot": COLOR_BG_BOT,
		"border_color": COLOR_HAIRLINE,
		"border_thickness": 1.0,
		"corner_radius": 2.0,
		"left_accent_width": 2.0,
		"top_accent_width": 0.0,
	})

	_speaker_label = Label.new()
	_speaker_label.name = "SpeakerLabel"
	_speaker_label.anchor_left = 0.0
	_speaker_label.anchor_top = 0.0
	_speaker_label.anchor_right = 0.58
	_speaker_label.anchor_bottom = 0.0
	_speaker_label.offset_left = 16.0
	_speaker_label.offset_top = 5.0
	_speaker_label.offset_right = -6.0
	_speaker_label.offset_bottom = 22.0
	_speaker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_label.clip_text = true
	_speaker_label.text = ""
	_style_label(_speaker_label, &"display_semibold", 12, COLOR_CRIMSON_MUTED)
	_panel.add_child(_speaker_label)

	_waveform_canvas = Control.new()
	_waveform_canvas.name = "WaveformBars"
	_waveform_canvas.anchor_left = 0.58
	_waveform_canvas.anchor_top = 0.0
	_waveform_canvas.anchor_right = 0.78
	_waveform_canvas.anchor_bottom = 0.0
	_waveform_canvas.offset_left = 4.0
	_waveform_canvas.offset_top = 6.0
	_waveform_canvas.offset_right = -6.0
	_waveform_canvas.offset_bottom = 21.0
	_waveform_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waveform_canvas.draw.connect(Callable(self, &"_draw_waveform"))
	_panel.add_child(_waveform_canvas)

	_badge_label = Label.new()
	_badge_label.name = "ChannelBadgeLabel"
	_badge_label.anchor_left = 0.78
	_badge_label.anchor_top = 0.0
	_badge_label.anchor_right = 1.0
	_badge_label.anchor_bottom = 0.0
	_badge_label.offset_left = 4.0
	_badge_label.offset_top = 5.0
	_badge_label.offset_right = -16.0
	_badge_label.offset_bottom = 22.0
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.clip_text = true
	_badge_label.text = ""
	_badge_label.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	_style_label(_badge_label, &"micro", 10, COLOR_TEXT_MUTED, false)
	_panel.add_child(_badge_label)

	_divider = ColorRect.new()
	_divider.name = "HeaderDivider"
	_divider.anchor_left = 0.0
	_divider.anchor_top = 0.0
	_divider.anchor_right = 1.0
	_divider.anchor_bottom = 0.0
	_divider.offset_left = 16.0
	_divider.offset_top = 24.0
	_divider.offset_right = -16.0
	_divider.offset_bottom = 25.0
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.color = COLOR_HAIRLINE
	_panel.add_child(_divider)

	_body_label = Label.new()
	_body_label.name = "BroadcastBodyLabel"
	_body_label.anchor_left = 0.0
	_body_label.anchor_top = 0.0
	_body_label.anchor_right = 1.0
	_body_label.anchor_bottom = 1.0
	_body_label.offset_left = 16.0
	_body_label.offset_top = 27.0
	_body_label.offset_right = -16.0
	_body_label.offset_bottom = -8.0
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.clip_text = false
	_body_label.max_lines_visible = -1
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body_label.text = ""
	_style_label(_body_label, &"body_regular", 13, COLOR_TEXT)
	_body_label.add_theme_constant_override(&"line_spacing", -1)
	_panel.add_child(_body_label)

	_timer_track = ColorRect.new()
	_timer_track.name = "TimerTrack"
	_timer_track.anchor_left = 0.0
	_timer_track.anchor_top = 1.0
	_timer_track.anchor_right = 1.0
	_timer_track.anchor_bottom = 1.0
	_timer_track.offset_left = 16.0
	_timer_track.offset_top = -6.0
	_timer_track.offset_right = -16.0
	_timer_track.offset_bottom = -4.0
	_timer_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_track.color = Color(1.0, 1.0, 1.0, 0.10)
	_panel.add_child(_timer_track)

	_timer_fill = ColorRect.new()
	_timer_fill.name = "TimerFill"
	_timer_fill.anchor_left = 0.0
	_timer_fill.anchor_top = 0.0
	_timer_fill.anchor_right = 1.0
	_timer_fill.anchor_bottom = 1.0
	_timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_fill.color = COLOR_CRIMSON_MUTED
	_timer_track.add_child(_timer_fill)


func _style_label(lbl: Label, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW)
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
	else:
		lbl.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 0)


func _apply_theme_colors(accent: Color) -> void:
	_update_glass_accent(_panel, accent)
	if _divider != null:
		_divider.color = COLOR_HAIRLINE
	if _timer_fill != null:
		_timer_fill.color = Color(accent.r, accent.g, accent.b, 0.90)


func _update_timer_bar() -> void:
	if _timer_fill == null:
		return
	var ratio: float = clampf(_remaining_sec / maxf(0.1, _total_sec), 0.0, 1.0)
	_timer_fill.anchor_right = ratio


func _seed_waveform_instant() -> void:
	var half: float = float(WAVEFORM_BAR_COUNT - 1) * 0.5
	for i: int in range(WAVEFORM_BAR_COUNT):
		var dist_norm: float = absf(float(i) - half) / maxf(1.0, half)
		var envelope: float = 1.0 - dist_norm * 0.52
		var ripple: float = 0.56 + 0.34 * sin(float(i) * 0.85 + 0.6)
		var lvl: float = clampf(envelope * ripple, 0.16, 0.88)
		_bar_levels[i] = lvl


func _update_waveform_levels(dt: float) -> void:
	var vocoder_amp: float = 0.0
	var vocoder_active: bool = false
	if is_inside_tree():
		var synth: Node = get_node_or_null("/root/AudioSynthesizer")
		if synth != null:
			if synth.has_method(&"is_vocoder_speaking"):
				vocoder_active = bool(synth.call(&"is_vocoder_speaking"))
			if synth.has_method(&"get_vocoder_amplitude"):
				var raw_amp: Variant = synth.call(&"get_vocoder_amplitude")
				if typeof(raw_amp) == TYPE_FLOAT or typeof(raw_amp) == TYPE_INT:
					var f_amp: float = float(raw_amp)
					if is_finite(f_amp):
						vocoder_amp = clampf(f_amp, 0.0, 1.0)

	var syllable_gate: float = 0.54 + 0.46 * sin(_wave_time * 9.5) * cos(_wave_time * 3.7)
	var base_drive: float = clampf(syllable_gate, 0.20, 1.0)
	if vocoder_active and vocoder_amp > 0.02:
		base_drive = clampf(lerpf(base_drive * 0.55, vocoder_amp * 1.45, 0.72), 0.18, 1.0)

	var half: float = float(WAVEFORM_BAR_COUNT - 1) * 0.5
	for i: int in range(WAVEFORM_BAR_COUNT):
		var dist_norm: float = absf(float(i) - half) / maxf(1.0, half)
		var center_weight: float = 1.0 - dist_norm * 0.45
		var harmonic: float = 0.50 + 0.30 * sin(_wave_time * 13.0 + float(i) * 0.78) + 0.20 * cos(_wave_time * 7.2 - float(i) * 1.15)
		var target_h: float = clampf(base_drive * center_weight * harmonic, 0.14, 1.0)
		_bar_levels[i] = move_toward(_bar_levels[i], target_h, dt * 8.5)


func _draw_waveform() -> void:
	if _waveform_canvas == null:
		return
	var rect_size: Vector2 = _waveform_canvas.size
	if rect_size.x < 8.0 or rect_size.y < 4.0:
		return

	var count_f: float = float(WAVEFORM_BAR_COUNT)
	var bar_w: float = 2.0
	var total_gap: float = maxf(0.0, rect_size.x - bar_w * count_f)
	var gap: float = total_gap / maxf(1.0, count_f - 1.0)
	var step_x: float = bar_w + minf(gap, 5.0)
	var used_w: float = bar_w * count_f + minf(gap, 5.0) * (count_f - 1.0)
	var start_x: float = maxf(0.0, rect_size.x - used_w)
	var mid_y: float = rect_size.y * 0.5
	var usable_h: float = maxf(3.0, rect_size.y - 2.0)

	# Minimalist 1 px center baseline.
	_waveform_canvas.draw_line(
		Vector2(start_x, mid_y),
		Vector2(start_x + used_w, mid_y),
		Color(1.0, 1.0, 1.0, 0.10),
		1.0
	)

	for i: int in range(WAVEFORM_BAR_COUNT):
		var level: float = clampf(_bar_levels[i], 0.10, 1.0)
		var bar_h: float = maxf(2.0, usable_h * level)
		var x: float = start_x + float(i) * step_x
		var y: float = mid_y - bar_h * 0.5
		var bar_col := Color(_accent_color.r, _accent_color.g, _accent_color.b, lerpf(0.36, 0.86, level))
		_waveform_canvas.draw_rect(Rect2(x, y, bar_w, bar_h), bar_col)
