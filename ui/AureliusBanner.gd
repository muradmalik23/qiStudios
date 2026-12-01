class_name AureliusBanner
extends Control
## Campus-wide AURELIUS PA & Sable 99.9 FM Radio Free Chauncey Broadcast Banner.
## Works both mounted inside ui/HUD.tscn AND standalone (AureliusBanner.new()).
## Features priority preemption/queuing, animated 20-bar vocoder-synced waveform,
## strict empty-initial-state hygiene, and zero-NaN adversarial sanitization.

const COLOR_OBSIDIAN := Color(0.039, 0.051, 0.078, 0.86)
const COLOR_OLD_GOLD := Color(0.812, 0.725, 0.569, 1.0)
const COLOR_GOLD_BRIGHT := Color(0.878, 0.706, 0.298, 1.0)
const COLOR_CYAN := Color(0.220, 0.894, 1.000, 1.0)
const COLOR_CRIMSON := Color(0.902, 0.224, 0.275, 1.0)
const COLOR_TEXT := Color(0.957, 0.945, 0.910, 1.0)
const COLOR_SHADOW := Color(0.0, 0.0, 0.0, 0.82)

const MAX_QUEUE_SIZE: int = 6
const WAVEFORM_BAR_COUNT: int = 20
const DEFAULT_WIDTH: float = 720.0
const DEFAULT_HEIGHT: float = 88.0

## Publicly readable current displayed line text (empty when hidden/idle).
var current_text: String = ""

var _current_speaker: String = ""
var _active_priority: int = -1
var _active_is_radio: bool = false
var _is_showing: bool = false
var _remaining_sec: float = 0.0
var _total_sec: float = 1.0
var _accent_color: Color = COLOR_CRIMSON
var _wave_time: float = 0.0
var _bar_levels: PackedFloat32Array = PackedFloat32Array()
var _queue: Array[Dictionary] = []

var _ui_built: bool = false
var _panel: Panel = null
var _panel_style: StyleBoxFlat = null
var _speaker_label: Label = null
var _badge_label: Label = null
var _body_label: Label = null
var _divider: ColorRect = null
var _timer_track: ColorRect = null
var _timer_fill: ColorRect = null
var _waveform_canvas: Control = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	_bar_levels.resize(WAVEFORM_BAR_COUNT)
	for i: int in range(WAVEFORM_BAR_COUNT):
		_bar_levels[i] = 0.12


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if size.x < 120.0 or size.y < 48.0:
		custom_minimum_size = Vector2(DEFAULT_WIDTH, DEFAULT_HEIGHT)
		size = Vector2(DEFAULT_WIDTH, DEFAULT_HEIGHT)
	_ensure_ui_built()
	_connect_signals()
	if not _is_showing:
		visible = false
		_clear_visual_texts()


func _exit_tree() -> void:
	_disconnect_signals()


func _process(delta: float) -> void:
	if not _is_showing:
		return

	var safe_dt: float = delta if is_finite(delta) and delta > 0.0 else (1.0 / 60.0)
	var anim_dt: float = clampf(safe_dt, 1.0 / 120.0, 0.1)
	_wave_time += anim_dt

	# Smooth fade-in alpha without creating orphan Tweens on rapid teardown.
	if modulate.a < 1.0:
		modulate.a = move_toward(modulate.a, 1.0, anim_dt * 7.5)

	_remaining_sec -= safe_dt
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


func _disconnect_signals() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	var cb_pa := Callable(self, &"_on_aurelius_broadcast")
	if bus.has_signal(&"aurelius_broadcast") and bus.is_connected(&"aurelius_broadcast", cb_pa):
		bus.disconnect(&"aurelius_broadcast", cb_pa)
	var cb_radio := Callable(self, &"_on_radio_station_changed")
	if bus.has_signal(&"radio_station_changed") and bus.is_connected(&"radio_station_changed", cb_radio):
		bus.disconnect(&"radio_station_changed", cb_radio)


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
	var incoming_radio: bool = bool(item.get("is_radio", false))

	if not _is_showing:
		_activate_item(item)
		return

	var should_preempt: bool = false
	if incoming_prio > _active_priority:
		should_preempt = true
	elif incoming_prio == _active_priority:
		if not incoming_radio:
			should_preempt = true
		elif _active_is_radio:
			should_preempt = true

	if should_preempt:
		_activate_item(item)
	else:
		_enqueue_item(item)


func _enqueue_item(item: Dictionary) -> void:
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

	if _speaker_label != null:
		_speaker_label.text = header_text
		_speaker_label.add_theme_color_override(&"font_color", _accent_color)
	if _badge_label != null:
		_badge_label.text = badge_text
		_badge_label.add_theme_color_override(&"font_color", COLOR_OLD_GOLD if not is_radio else COLOR_CYAN)
	if _body_label != null:
		_body_label.text = line_text

	modulate.a = 0.0 if not visible else 1.0
	visible = true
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


func _clear_visual_texts() -> void:
	if _speaker_label != null:
		_speaker_label.text = ""
	if _badge_label != null:
		_badge_label.text = ""
	if _body_label != null:
		_body_label.text = ""


func _classify_speaker(speaker: String, priority: int, is_radio: bool) -> Dictionary:
	var upper: String = speaker.to_upper()
	if is_radio or upper.contains("SABLE") or upper.contains("99.9") or upper.contains("RADIO") or upper.contains("CHAUNCEY"):
		var header: String = "SABLE // 99.9 FM RADIO FREE CHAUNCEY"
		if not upper.contains("SABLE") and not upper.contains("99.9") and not upper.is_empty():
			header = "%s // 99.9 FM" % upper
		return {
			"accent": COLOR_CYAN,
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
		var pa_header: String = "AURELIUS PA // PAL-9000" if (upper.is_empty() or upper == "AURELIUS") else ("%s // PA BROADCAST" % upper)
		return {
			"accent": COLOR_CRIMSON,
			"header": pa_header,
			"badge": "PA // PRIORITY %d" % maxi(1, priority),
		}

	return {
		"accent": COLOR_GOLD_BRIGHT,
		"header": "%s // CAMPUS COMMS" % upper,
		"badge": "COMMS",
	}


# ==============================================================================
# UI Construction & Styling (Boilermaker Gold & Obsidian)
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

	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = COLOR_OBSIDIAN
	_panel_style.border_width_left = 4
	_panel_style.border_width_top = 1
	_panel_style.border_width_right = 1
	_panel_style.border_width_bottom = 1
	_panel_style.border_color = COLOR_CRIMSON
	_panel_style.corner_radius_top_left = 3
	_panel_style.corner_radius_top_right = 3
	_panel_style.corner_radius_bottom_right = 3
	_panel_style.corner_radius_bottom_left = 3
	_panel.add_theme_stylebox_override(&"panel", _panel_style)

	_speaker_label = Label.new()
	_speaker_label.name = "SpeakerLabel"
	_speaker_label.anchor_left = 0.0
	_speaker_label.anchor_top = 0.0
	_speaker_label.anchor_right = 0.56
	_speaker_label.anchor_bottom = 0.0
	_speaker_label.offset_left = 14.0
	_speaker_label.offset_top = 6.0
	_speaker_label.offset_right = -6.0
	_speaker_label.offset_bottom = 26.0
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_label.clip_text = true
	_speaker_label.text = ""
	_style_label(_speaker_label, 12, COLOR_CRIMSON)
	_panel.add_child(_speaker_label)

	_waveform_canvas = Control.new()
	_waveform_canvas.name = "WaveformBars"
	_waveform_canvas.anchor_left = 0.56
	_waveform_canvas.anchor_top = 0.0
	_waveform_canvas.anchor_right = 0.78
	_waveform_canvas.anchor_bottom = 0.0
	_waveform_canvas.offset_left = 4.0
	_waveform_canvas.offset_top = 6.0
	_waveform_canvas.offset_right = -4.0
	_waveform_canvas.offset_bottom = 26.0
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
	_badge_label.offset_top = 6.0
	_badge_label.offset_right = -12.0
	_badge_label.offset_bottom = 26.0
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.clip_text = true
	_badge_label.text = ""
	_style_label(_badge_label, 11, COLOR_OLD_GOLD)
	_panel.add_child(_badge_label)

	_divider = ColorRect.new()
	_divider.name = "HeaderDivider"
	_divider.anchor_left = 0.0
	_divider.anchor_top = 0.0
	_divider.anchor_right = 1.0
	_divider.anchor_bottom = 0.0
	_divider.offset_left = 14.0
	_divider.offset_top = 29.0
	_divider.offset_right = -12.0
	_divider.offset_bottom = 30.0
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.color = Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.35)
	_panel.add_child(_divider)

	_body_label = Label.new()
	_body_label.name = "BroadcastBodyLabel"
	_body_label.anchor_left = 0.0
	_body_label.anchor_top = 0.0
	_body_label.anchor_right = 1.0
	_body_label.anchor_bottom = 1.0
	_body_label.offset_left = 14.0
	_body_label.offset_top = 34.0
	_body_label.offset_right = -14.0
	_body_label.offset_bottom = -8.0
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.clip_text = true
	_body_label.max_lines_visible = 2
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body_label.text = ""
	_style_label(_body_label, 14, COLOR_TEXT)
	_panel.add_child(_body_label)

	_timer_track = ColorRect.new()
	_timer_track.name = "TimerTrack"
	_timer_track.anchor_left = 0.0
	_timer_track.anchor_top = 1.0
	_timer_track.anchor_right = 1.0
	_timer_track.anchor_bottom = 1.0
	_timer_track.offset_left = 4.0
	_timer_track.offset_top = -3.0
	_timer_track.offset_right = -1.0
	_timer_track.offset_bottom = -1.0
	_timer_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_track.color = Color(1.0, 1.0, 1.0, 0.08)
	_panel.add_child(_timer_track)

	_timer_fill = ColorRect.new()
	_timer_fill.name = "TimerFill"
	_timer_fill.anchor_left = 0.0
	_timer_fill.anchor_top = 0.0
	_timer_fill.anchor_right = 1.0
	_timer_fill.anchor_bottom = 1.0
	_timer_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_fill.color = COLOR_CRIMSON
	_timer_track.add_child(_timer_fill)


func _style_label(lbl: Label, font_px: int, color: Color) -> void:
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	lbl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW)
	lbl.add_theme_constant_override(&"shadow_offset_x", 1)
	lbl.add_theme_constant_override(&"shadow_offset_y", 1)


func _apply_theme_colors(accent: Color) -> void:
	if _panel_style != null:
		_panel_style.border_color = accent
	if _divider != null:
		_divider.color = Color(accent.r, accent.g, accent.b, 0.38)
	if _timer_fill != null:
		_timer_fill.color = accent


func _update_timer_bar() -> void:
	if _timer_fill == null:
		return
	var ratio: float = clampf(_remaining_sec / maxf(0.1, _total_sec), 0.0, 1.0)
	_timer_fill.anchor_right = ratio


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

	var syllable_gate: float = 0.52 + 0.48 * sin(_wave_time * 9.5) * cos(_wave_time * 3.7)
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

	var gap: float = 2.0
	var bar_w: float = maxf(2.0, (rect_size.x - gap * float(WAVEFORM_BAR_COUNT - 1)) / float(WAVEFORM_BAR_COUNT))
	var mid_y: float = rect_size.y * 0.5
	var highlight_col: Color = COLOR_GOLD_BRIGHT if not _active_is_radio else Color(0.75, 0.96, 1.0, 1.0)

	for i: int in range(WAVEFORM_BAR_COUNT):
		var level: float = _bar_levels[i]
		var bar_h: float = maxf(2.0, rect_size.y * level)
		var x: float = float(i) * (bar_w + gap)
		var y: float = mid_y - bar_h * 0.5
		var bar_col: Color = _accent_color.lerp(highlight_col, clampf((level - 0.55) * 1.6, 0.0, 0.65))
		_waveform_canvas.draw_rect(Rect2(x, y, bar_w, bar_h), bar_col)
