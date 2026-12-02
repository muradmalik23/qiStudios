class_name AureliusBanner
extends Control
## Campus-wide AURELIUS PA & Sable 99.9 FM Radio Free Chauncey Broadcast Banner.
## Works both mounted inside ui/HUD.tscn AND standalone (AureliusBanner.new()).
## Features priority preemption/queuing, animated 20-bar vocoder-synced waveform,
## strict empty-initial-state hygiene, and zero-NaN adversarial sanitization.

const THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

const COLOR_OBSIDIAN := Color(0.039, 0.063, 0.094, 0.84)
const COLOR_GLASS_BG_BOT := Color(0.020, 0.031, 0.051, 0.90)
const COLOR_SURFACE_WELL := Color(0.051, 0.078, 0.122, 0.92)
const COLOR_OLD_GOLD := Color(0.847, 0.710, 0.416, 1.00)
const COLOR_GOLD_BRIGHT := Color(0.941, 0.769, 0.318, 1.00)
const COLOR_CYAN := Color(0.306, 0.886, 1.000, 1.00)
const COLOR_CRIMSON := Color(1.000, 0.231, 0.306, 1.00)
const COLOR_TEXT := Color(0.957, 0.949, 0.925, 1.00)
const COLOR_TEXT_MUTED := Color(0.561, 0.608, 0.682, 1.00)
const COLOR_SHADOW := Color(0.0, 0.0, 0.0, 0.85)

const MAX_QUEUE_SIZE: int = 6
const WAVEFORM_BAR_COUNT: int = 20
const DEFAULT_WIDTH: float = 720.0
const DEFAULT_HEIGHT: float = 88.0

## Publicly readable current displayed line text (empty when hidden/idle).
var current_text: String = ""

var _tf: GDScript = null
var _tf_checked: bool = false

var _current_speaker: String = ""
var _active_priority: int = -1
var _active_is_radio: bool = false
var _is_showing: bool = false
var _remaining_sec: float = 0.0
var _total_sec: float = 1.0
var _accent_color: Color = COLOR_CRIMSON
var _wave_time: float = 0.0
var _bar_levels: PackedFloat32Array = PackedFloat32Array()
var _peak_levels: PackedFloat32Array = PackedFloat32Array()
var _queue: Array[Dictionary] = []

var _ui_built: bool = false
var _panel: Panel = null
var _panel_style: StyleBoxFlat = null
var _badge_style: StyleBoxFlat = null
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
	_peak_levels.resize(WAVEFORM_BAR_COUNT)
	for i: int in range(WAVEFORM_BAR_COUNT):
		_bar_levels[i] = 0.14
		_peak_levels[i] = 0.18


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
	if _waveform_canvas != null and is_instance_valid(_waveform_canvas):
		var cb_wf := Callable(self, &"_draw_waveform")
		if _waveform_canvas.draw.is_connected(cb_wf):
			_waveform_canvas.draw.disconnect(cb_wf)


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
	_seed_waveform_instant()

	if _speaker_label != null:
		_speaker_label.text = header_text
		_speaker_label.add_theme_color_override(&"font_color", _accent_color)
	if _badge_label != null:
		_badge_label.text = badge_text
		_badge_label.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT if not is_radio else COLOR_CYAN)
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


func _make_chamfered_stylebox(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 2,
	chamfer_px: int = 6,
	pad_h: float = 8.0,
	pad_v: float = 4.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var res: Variant = tf.call(&"make_chamfered_stylebox", bg, border, border_w, left_w, chamfer_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = left_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.border_color = border
	sb.corner_detail = 1
	sb.corner_radius_top_left = chamfer_px
	sb.corner_radius_top_right = chamfer_px
	sb.corner_radius_bottom_right = chamfer_px
	sb.corner_radius_bottom_left = chamfer_px
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		var mat: Variant = tf.call(&"apply_glass_panel", panel, accent, opts)
		if mat != null:
			_panel_style = null
			return
	_panel_style = _make_chamfered_stylebox(COLOR_GLASS_BG_BOT, accent, 1, 4, 10, 0.0, 0.0)
	panel.add_theme_stylebox_override(&"panel", _panel_style)


func _update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.86, pulse_speed: float = -1.0) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and panel.material != null:
		tf.call(&"update_glass_accent", panel, accent, border_alpha, pulse_speed)
	if _panel_style != null:
		_panel_style.border_color = Color(accent.r, accent.g, accent.b, border_alpha)


# ==============================================================================
# UI Construction & Styling (AAA Diegetic Smoked Glass + Bundled Typography)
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

	_apply_glass_panel(_panel, COLOR_CRIMSON, {
		"chamfer_tl": 14.0,
		"chamfer_tr": 14.0,
		"chamfer_bl": 8.0,
		"chamfer_br": 8.0,
		"bracket_length": 14.0,
		"top_accent_width": 0.44,
		"scanline_strength": 0.035,
		"glow_intensity": 0.28,
		"pulse_speed": 2.2,
	})

	_speaker_label = Label.new()
	_speaker_label.name = "SpeakerLabel"
	_speaker_label.anchor_left = 0.0
	_speaker_label.anchor_top = 0.0
	_speaker_label.anchor_right = 0.54
	_speaker_label.anchor_bottom = 0.0
	_speaker_label.offset_left = 16.0
	_speaker_label.offset_top = 6.0
	_speaker_label.offset_right = -6.0
	_speaker_label.offset_bottom = 27.0
	_speaker_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_label.clip_text = true
	_speaker_label.text = ""
	_style_label(_speaker_label, &"display_bold", 13, COLOR_CRIMSON)
	_panel.add_child(_speaker_label)

	_waveform_canvas = Control.new()
	_waveform_canvas.name = "WaveformBars"
	_waveform_canvas.anchor_left = 0.54
	_waveform_canvas.anchor_top = 0.0
	_waveform_canvas.anchor_right = 0.77
	_waveform_canvas.anchor_bottom = 0.0
	_waveform_canvas.offset_left = 4.0
	_waveform_canvas.offset_top = 6.0
	_waveform_canvas.offset_right = -6.0
	_waveform_canvas.offset_bottom = 27.0
	_waveform_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waveform_canvas.draw.connect(Callable(self, &"_draw_waveform"))
	_panel.add_child(_waveform_canvas)

	_badge_label = Label.new()
	_badge_label.name = "ChannelBadgeLabel"
	_badge_label.anchor_left = 0.77
	_badge_label.anchor_top = 0.0
	_badge_label.anchor_right = 1.0
	_badge_label.anchor_bottom = 0.0
	_badge_label.offset_left = 4.0
	_badge_label.offset_top = 6.0
	_badge_label.offset_right = -16.0
	_badge_label.offset_bottom = 26.0
	_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_label.clip_text = true
	_badge_label.text = ""
	_badge_style = _make_chamfered_stylebox(
		COLOR_SURFACE_WELL,
		Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.72),
		1,
		2,
		4,
		6.0,
		1.0
	)
	_badge_label.add_theme_stylebox_override(&"normal", _badge_style)
	_style_label(_badge_label, &"micro", 10, COLOR_GOLD_BRIGHT)
	_panel.add_child(_badge_label)

	_divider = ColorRect.new()
	_divider.name = "HeaderDivider"
	_divider.anchor_left = 0.0
	_divider.anchor_top = 0.0
	_divider.anchor_right = 1.0
	_divider.anchor_bottom = 0.0
	_divider.offset_left = 16.0
	_divider.offset_top = 30.0
	_divider.offset_right = -16.0
	_divider.offset_bottom = 31.0
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_divider.color = Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.40)
	_panel.add_child(_divider)

	_body_label = Label.new()
	_body_label.name = "BroadcastBodyLabel"
	_body_label.anchor_left = 0.0
	_body_label.anchor_top = 0.0
	_body_label.anchor_right = 1.0
	_body_label.anchor_bottom = 1.0
	_body_label.offset_left = 16.0
	_body_label.offset_top = 34.0
	_body_label.offset_right = -16.0
	_body_label.offset_bottom = -9.0
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.clip_text = true
	_body_label.max_lines_visible = 2
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_body_label.text = ""
	_style_label(_body_label, &"body_medium", 14, COLOR_TEXT)
	_panel.add_child(_body_label)

	_timer_track = ColorRect.new()
	_timer_track.name = "TimerTrack"
	_timer_track.anchor_left = 0.0
	_timer_track.anchor_top = 1.0
	_timer_track.anchor_right = 1.0
	_timer_track.anchor_bottom = 1.0
	_timer_track.offset_left = 16.0
	_timer_track.offset_top = -7.0
	_timer_track.offset_right = -16.0
	_timer_track.offset_bottom = -5.0
	_timer_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_track.color = Color(1.0, 1.0, 1.0, 0.12)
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


func _style_label(lbl: Label, role: StringName, font_px: int, color: Color) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null:
		tf.call(&"style_label", lbl, role, font_px, color, true)
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	lbl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW)
	lbl.add_theme_constant_override(&"shadow_offset_x", 1)
	lbl.add_theme_constant_override(&"shadow_offset_y", 1)


func _apply_theme_colors(accent: Color) -> void:
	var is_pa_alert: bool = (not _active_is_radio) and accent.is_equal_approx(COLOR_CRIMSON)
	var pulse_speed: float = 2.2 if is_pa_alert else 0.0
	_update_glass_accent(_panel, accent, 0.86, pulse_speed)
	if _badge_style != null:
		_badge_style.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	if _divider != null:
		_divider.color = Color(accent.r, accent.g, accent.b, 0.42)
	if _timer_fill != null:
		_timer_fill.color = accent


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
		var ripple: float = 0.58 + 0.34 * sin(float(i) * 0.85 + 0.6)
		var lvl: float = clampf(envelope * ripple, 0.18, 0.92)
		_bar_levels[i] = lvl
		_peak_levels[i] = minf(1.0, lvl + 0.10)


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
	var base_drive: float = clampf(syllable_gate, 0.22, 1.0)
	if vocoder_active and vocoder_amp > 0.02:
		base_drive = clampf(lerpf(base_drive * 0.55, vocoder_amp * 1.45, 0.72), 0.20, 1.0)

	var half: float = float(WAVEFORM_BAR_COUNT - 1) * 0.5
	for i: int in range(WAVEFORM_BAR_COUNT):
		var dist_norm: float = absf(float(i) - half) / maxf(1.0, half)
		var center_weight: float = 1.0 - dist_norm * 0.45
		var harmonic: float = 0.50 + 0.30 * sin(_wave_time * 13.0 + float(i) * 0.78) + 0.20 * cos(_wave_time * 7.2 - float(i) * 1.15)
		var target_h: float = clampf(base_drive * center_weight * harmonic, 0.16, 1.0)
		_bar_levels[i] = move_toward(_bar_levels[i], target_h, dt * 8.5)
		var decayed_peak: float = move_toward(_peak_levels[i], _bar_levels[i], dt * 0.58)
		_peak_levels[i] = maxf(_bar_levels[i], decayed_peak)


func _draw_waveform() -> void:
	if _waveform_canvas == null:
		return
	var rect_size: Vector2 = _waveform_canvas.size
	if rect_size.x < 8.0 or rect_size.y < 4.0:
		return

	var gap: float = 2.0
	var bar_w: float = maxf(2.0, (rect_size.x - gap * float(WAVEFORM_BAR_COUNT - 1)) / float(WAVEFORM_BAR_COUNT))
	var mid_y: float = rect_size.y * 0.5
	var usable_h: float = maxf(4.0, rect_size.y - 4.0)
	var highlight_col: Color = Color(1.0, 0.92, 0.72, 1.0) if not _active_is_radio else Color(0.84, 0.98, 1.0, 1.0)
	var peak_col: Color = Color(1.0, 0.95, 0.80, 0.96) if not _active_is_radio else Color(0.88, 0.99, 1.0, 0.96)

	# Subtle recessed center baseline.
	_waveform_canvas.draw_line(
		Vector2(0.0, mid_y),
		Vector2(rect_size.x, mid_y),
		Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.20),
		1.0
	)

	for i: int in range(WAVEFORM_BAR_COUNT):
		var level: float = clampf(_bar_levels[i], 0.08, 1.0)
		var peak: float = clampf(_peak_levels[i], level, 1.0)
		var bar_h: float = maxf(2.0, usable_h * level)
		var peak_h: float = maxf(bar_h, usable_h * peak)
		var x: float = float(i) * (bar_w + gap)
		var y: float = mid_y - bar_h * 0.5
		var bar_col: Color = _accent_color.lerp(highlight_col, clampf((level - 0.50) * 1.5, 0.0, 0.65))
		var halo_col := Color(bar_col.r, bar_col.g, bar_col.b, 0.22)

		# Soft vertical glow halo + crisp core equalizer bar.
		_waveform_canvas.draw_rect(Rect2(x - 0.5, y - 1.0, bar_w + 1.0, bar_h + 2.0), halo_col)
		_waveform_canvas.draw_rect(Rect2(x, y, bar_w, bar_h), bar_col)

		# Crisp glowing top & mirrored bottom peak-caps.
		var cap_h: float = 1.6
		var top_cap_y: float = maxf(0.5, mid_y - peak_h * 0.5 - cap_h)
		var bot_cap_y: float = minf(rect_size.y - cap_h - 0.5, mid_y + peak_h * 0.5)
		_waveform_canvas.draw_rect(Rect2(x, top_cap_y, bar_w, cap_h), peak_col)
		_waveform_canvas.draw_rect(Rect2(x, bot_cap_y, bar_w, cap_h), Color(peak_col.r, peak_col.g, peak_col.b, 0.72))
