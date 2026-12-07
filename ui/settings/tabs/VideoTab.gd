extends Control
## VIDEO tab. Owner: Settings team.
##
## Display settings (window mode, resolution, vsync) are STAGED: editing them changes nothing
## until the player presses Apply. Apply writes them to Settings (not yet saved to disk) and
## shows a 10 s "Keep these display settings?" countdown; Keep saves, Revert / Esc / timeout
## restores the previous values. Everything else (frame cap, preset, FOV, render scale,
## upscaler, brightness, motion blur) applies live like the AUDIO tab.
##
## Test hooks: countdown_seconds, stage_value(), apply_display(), keep_display(),
## revert_display(), expire_countdown(), discard_staged(), has_staged_changes(),
## is_confirm_pending(), get_staged(), select_preset(), get_row().

const ST := preload("res://ui/settings/SettingsTheme.gd")

const DISPLAY_KEYS: Array = ["window_mode", "resolution", "vsync"]
const LIVE_KEYS: Array = ["fps_cap", "preset", "fov", "render_scale", "upscaler", "brightness", "motion_blur"]
const CONFIRM_SECONDS: float = 10.0

const WINDOW_MODE_ITEMS: Array = [
	["windowed", "Windowed"],
	["borderless", "Borderless Fullscreen"],
	["exclusive", "Exclusive Fullscreen"],
]
const VSYNC_ITEMS: Array = [
	["off", "Off"],
	["on", "On"],
	["adaptive", "Adaptive"],
	["mailbox", "Mailbox (Fast)"],
]
const UPSCALER_ITEMS: Array = [
	["bilinear", "Bilinear"],
	["fsr1", "AMD FSR 1"],
	["fsr2", "AMD FSR 2"],
]
const FALLBACK_RESOLUTIONS: Array = ["native", "1280x720", "1600x900", "1920x1080", "2560x1440", "3440x1440", "3840x2160"]
const FALLBACK_FPS_CAPS: Array = [0, 30, 60, 75, 90, 120, 144, 165, 240]
const FALLBACK_PRESETS: Array = ["RTX_ULTRA", "HIGH", "LAPTOP"]
const PRESET_LABELS: Dictionary = {
	"RTX_ULTRA": "Ultra",
	"HIGH": "High",
	"LAPTOP": "Low (Laptop)",
}
const WINDOW_MODE_DESC: String = "Borderless alt-tabs instantly. Exclusive can shave input latency but flickers on alt-tab."
const RES_DESC_WINDOWED: String = "Window size. Clamped to your monitor's usable area."
const RES_DESC_FULLSCREEN: String = "Fullscreen modes always use your monitor's native resolution. Use Render Scale for performance."
const UPSCALER_DESC: String = "How the lower-resolution 3D image is scaled back up. FSR 2 is sharpest."
const UPSCALER_DESC_OFF: String = "Only used when Render Scale is below 100%."
## Near-black calibration squares (sRGB). Square 2 should be just visible.
const CALIBRATION_STEPS: Array = [0.0, 0.03, 0.06, 0.1, 0.15, 0.22]

## Test hook: seconds the Keep/Revert prompt waits before auto-reverting.
var countdown_seconds: float = CONFIRM_SECONDS

var _settings: Node = null
var _menu: Control = null
var _rows: Dictionary = {}       # key -> row dict
var _first: Control = null
var _staged: Dictionary = {}     # display key -> value shown in the UI
var _staged_dirty: bool = false  # player edited a display row since the last apply/discard
var _pending: bool = false       # applied, awaiting Keep / Revert
var _prev_display: Dictionary = {}
var _deadline_ms: int = 0
var _exiting: bool = false
var _apply_label: Label = null
var _apply_btn: Button = null
var _revert_btn: Button = null
var _confirm_layer: Control = null
var _confirm_label: Label = null
var _confirm_bar: ProgressBar = null
var _telemetry_label: Label = null
var _telemetry_accum: float = 1.0


func setup(settings: Node, menu: Control) -> void:
	_settings = settings
	_menu = menu
	_staged = _current_display()
	var body: Dictionary = ST.make_tab_body(self)
	var list: VBoxContainer = body["list"]

	# --- Display (staged) -------------------------------------------------------
	ST.section_header(list, "Display")
	_rows["window_mode"] = ST.option_row(list, "Window Mode", WINDOW_MODE_ITEMS, String(_staged["window_mode"]),
		func(id: Variant) -> void: stage_value("window_mode", String(id)), WINDOW_MODE_DESC)
	_first = _rows["window_mode"]["control"]
	_rows["resolution"] = ST.option_row(list, "Resolution", _resolution_items(), String(_staged["resolution"]),
		func(id: Variant) -> void: stage_value("resolution", String(id)), RES_DESC_WINDOWED)
	_rows["vsync"] = ST.option_row(list, "VSync", VSYNC_ITEMS, String(_staged["vsync"]),
		func(id: Variant) -> void: stage_value("vsync", String(id)),
		"Off: lowest latency, may tear. Adaptive: syncs only at full refresh. Mailbox: no tearing, low latency.")
	_build_apply_bar(list)

	# --- Performance (live) -----------------------------------------------------
	ST.section_header(list, "Performance")
	_rows["fps_cap"] = ST.option_row(list, "Frame Rate Limit", _fps_items(), int(_val("fps_cap", 0)),
		func(id: Variant) -> void:
			_put("fps_cap", int(id))
			_status("Frame rate limit: %s" % _fps_label(int(id))),
		"Caps frames per second. Lower caps reduce heat, fan noise and laptop battery drain.")
	_rows["preset"] = ST.option_row(list, "Graphics Quality", _preset_items(), String(_val("preset", "auto")),
		func(id: Variant) -> void: select_preset(String(id)),
		_preset_summary_text(String(_val("preset", "auto"))))
	_rows["render_scale"] = _slider(list, "render_scale", "Render Scale", 0.5, 1.0, 0.05, ST.fmt_percent,
		"Resolution of the 3D world. Lower = faster. HUD and menus stay sharp.", _update_dependent_states)
	_rows["upscaler"] = ST.option_row(list, "Upscaler", UPSCALER_ITEMS, String(_val("upscaler", "fsr2")),
		func(id: Variant) -> void: _put("upscaler", String(id)), UPSCALER_DESC)

	# --- Image (live) -----------------------------------------------------------
	ST.section_header(list, "Image")
	_rows["fov"] = _slider(list, "fov", "Field of View", 60.0, 120.0, 1.0, ST.fmt_deg,
		"Wider shows more of the battlefield; narrower magnifies targets.")
	_rows["brightness"] = _slider(list, "brightness", "Brightness", 0.5, 1.5, 0.01, ST.fmt_percent,
		"Previewed live on this screen.")
	_build_calibration_row(list)
	_rows["motion_blur"] = ST.toggle_row(list, "Motion Blur", bool(_val("motion_blur", false)),
		func(on: bool) -> void: _put("motion_blur", on),
		"Camera blur during fast turns. Most competitive players keep it off.")

	# --- System (read-only) -----------------------------------------------------
	ST.section_header(list, "System")
	var tel_row: Dictionary = ST._row_shell(list, "Hardware", "Detected GPU and live performance.")
	_telemetry_label = ST.make_label("", ST.FONT_DESC, ST.TEXT_MUTED)
	_telemetry_label.name = "TelemetryLabel"
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_telemetry_label.custom_minimum_size = Vector2(ST.CONTROL_WIDTH, 0)
	_telemetry_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(tel_row["right"] as HBoxContainer).add_child(_telemetry_label)
	_rows["telemetry"] = tel_row

	if _settings != null and _settings.has_signal(&"changed"):
		_settings.connect(&"changed", _on_settings_changed)
	_refresh_display_widgets()
	_update_dependent_states()
	_update_telemetry()


func _exit_tree() -> void:
	_exiting = true
	# Host/menu freed mid-countdown: restore the confirmed display values BEFORE the
	# menu's tree_exited handler saves, so an unconfirmed mode is never persisted.
	if _pending:
		_pending = false
		if _settings != null and is_instance_valid(_settings):
			for k: String in DISPLAY_KEYS:
				if _prev_display.has(k):
					_settings.call(&"set_value", "video", k, _prev_display[k], true)
		_prev_display = {}
	if _settings != null and is_instance_valid(_settings) and _settings.has_signal(&"changed"):
		if _settings.is_connected(&"changed", _on_settings_changed):
			_settings.disconnect(&"changed", _on_settings_changed)
	_close_confirm()


func _enter_tree() -> void:
	_exiting = false


# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

func _slider(list: VBoxContainer, key: String, label: String, mn: float, mx: float, step: float, fmt: Callable,
		desc: String, after: Callable = Callable()) -> Dictionary:
	var r: Dictionary = ST.slider_row(list, label, mn, mx, step, float(_val(key, mn)), fmt,
		func(v: float) -> void:
			_put(key, v, false)
			if after.is_valid():
				after.call(),
		desc,
		func(v: float) -> void: _put(key, v, true))
	# Keyboard/gamepad steps don't emit drag_ended: persist on focus loss too.
	(r["slider"] as HSlider).focus_exited.connect(func() -> void: _commit_slider(key))
	return r


func _build_apply_bar(list: VBoxContainer) -> void:
	var r: Dictionary = ST._row_shell(list, "Display settings are applied",
		"Display changes wait for Apply. You get %d seconds to keep or revert them." % int(CONFIRM_SECONDS))
	_apply_label = r["label"]
	_revert_btn = Button.new()
	_revert_btn.name = "DisplayRevertButton"
	_revert_btn.text = "Revert"
	_revert_btn.custom_minimum_size = Vector2(200, 48)
	_revert_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_revert_btn.focus_mode = Control.FOCUS_ALL
	_revert_btn.pressed.connect(func() -> void:
		discard_staged()
		_status("Display changes discarded", ST.TEXT_MUTED))
	_apply_btn = Button.new()
	_apply_btn.name = "DisplayApplyButton"
	_apply_btn.text = "Apply"
	_apply_btn.custom_minimum_size = Vector2(220, 48)
	_apply_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_btn.focus_mode = Control.FOCUS_ALL
	_apply_btn.add_theme_color_override(&"font_color", ST.GOLD_BRIGHT)
	_apply_btn.pressed.connect(func() -> void: apply_display())
	var right: HBoxContainer = r["right"]
	right.add_child(_revert_btn)
	right.add_child(_apply_btn)
	ST.wire_sounds(_revert_btn)
	ST.wire_sounds(_apply_btn)
	ST._highlight_on_focus(r, _apply_btn)
	ST._highlight_on_focus(r, _revert_btn)
	r["control"] = _apply_btn
	r["apply"] = _apply_btn
	r["revert"] = _revert_btn
	_rows["apply_bar"] = r


func _build_calibration_row(list: VBoxContainer) -> void:
	var r: Dictionary = ST._row_shell(list, "Calibration",
		"Raise brightness until square 2 is just visible while square 1 stays black.")
	var right: HBoxContainer = r["right"]
	for i: int in CALIBRATION_STEPS.size():
		var v: float = float(CALIBRATION_STEPS[i])
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(64, 48)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_stylebox_override(&"panel", ST._sb(Color(v, v, v, 1.0), Color(1, 1, 1, 0.08), 1, 4, 0, 0))
		var l := ST.make_label(str(i + 1), ST.FONT_DESC, Color(1, 1, 1, 0.18))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		box.add_child(l)
		right.add_child(box)
	_rows["calibration"] = r


func _open_confirm() -> void:
	_close_confirm()
	var host: Control = _menu if (_menu != null and is_instance_valid(_menu)) else self
	_confirm_layer = Control.new()
	_confirm_layer.name = "DisplayConfirmLayer"
	_confirm_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(_confirm_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_layer.add_child(center)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(&"panel", ST._sb(ST.BG_PANEL, ST.GOLD, 2, 10, 48, 36))
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 22)
	p.add_child(vb)
	var title := ST.make_label("KEEP THESE DISPLAY SETTINGS?", 34, ST.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var summary := ST.make_label(_display_summary(_current_display()), ST.FONT_LABEL, ST.GOLD_BRIGHT)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(summary)
	_confirm_label = ST.make_label("", ST.FONT_LABEL, ST.TEXT_MUTED)
	_confirm_label.name = "CountdownLabel"
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.custom_minimum_size = Vector2(820, 0)
	vb.add_child(_confirm_label)
	_confirm_bar = ProgressBar.new()
	_confirm_bar.min_value = 0.0
	_confirm_bar.max_value = 1.0
	_confirm_bar.value = 1.0
	_confirm_bar.show_percentage = false
	_confirm_bar.custom_minimum_size = Vector2(820, 10)
	_confirm_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_bar.add_theme_stylebox_override(&"background", ST._sb(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 4, 0, 0))
	_confirm_bar.add_theme_stylebox_override(&"fill", ST._sb(ST.GOLD, Color(0, 0, 0, 0), 0, 4, 0, 0))
	vb.add_child(_confirm_bar)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override(&"separation", 24)
	vb.add_child(hb)
	var keep := Button.new()
	keep.name = "KeepButton"
	keep.text = "Keep Changes"
	keep.custom_minimum_size = Vector2(300, 60)
	keep.focus_mode = Control.FOCUS_ALL
	keep.add_theme_color_override(&"font_color", ST.OK)
	var rev := Button.new()
	rev.name = "RevertButton"
	rev.text = "Revert  [Esc]"
	rev.custom_minimum_size = Vector2(300, 60)
	rev.focus_mode = Control.FOCUS_ALL
	hb.add_child(keep)
	hb.add_child(rev)
	ST.wire_sounds(keep)
	ST.wire_sounds(rev)
	keep.pressed.connect(func() -> void: keep_display())
	rev.pressed.connect(func() -> void: revert_display())
	# Trap keyboard/gamepad focus inside the prompt.
	for b: Button in [keep, rev]:
		var other: Button = rev if b == keep else keep
		var op: NodePath = b.get_path_to(other)
		b.focus_neighbor_left = op
		b.focus_neighbor_right = op
		b.focus_neighbor_top = b.get_path_to(b)
		b.focus_neighbor_bottom = b.get_path_to(b)
		b.focus_next = op
		b.focus_previous = op
	keep.grab_focus.call_deferred()
	_update_confirm_text()


func _close_confirm() -> void:
	if is_instance_valid(_confirm_layer):
		var p: Node = _confirm_layer.get_parent()
		# Never remove_child while the tree is tearing down (parent busy) - just free.
		if p != null and not _exiting and p.is_inside_tree() and not p.is_queued_for_deletion():
			p.remove_child(_confirm_layer)
		_confirm_layer.queue_free()
	_confirm_layer = null
	_confirm_label = null
	_confirm_bar = null


# ---------------------------------------------------------------------------
# Staged display flow (public for tests / shims)
# ---------------------------------------------------------------------------

func stage_value(key: String, value: Variant) -> void:
	if _pending or not DISPLAY_KEYS.has(key):
		return
	_staged[key] = String(value)
	_staged_dirty = true
	_refresh_display_widgets()
	_update_dependent_states()


func get_staged() -> Dictionary:
	return _staged.duplicate()


func has_staged_changes() -> bool:
	var cur: Dictionary = _current_display()
	for k: String in DISPLAY_KEYS:
		if String(_staged.get(k, cur[k])) != String(cur[k]):
			return true
	return false


func is_confirm_pending() -> bool:
	return _pending


func get_countdown_remaining() -> float:
	if not _pending:
		return 0.0
	return maxf(0.0, float(_deadline_ms - Time.get_ticks_msec()) / 1000.0)


## Applies staged display values (unsaved) and opens the Keep/Revert countdown.
func apply_display() -> bool:
	if _pending or _settings == null or not has_staged_changes():
		return false
	# Flush unrelated pending saves first so a crash during the countdown can't persist
	# an unconfirmed display mode (the confirmed values stay on disk until Keep).
	if _settings.has_method(&"has_unsaved_changes") and bool(_settings.call(&"has_unsaved_changes")):
		_settings.call(&"save_now")
	_prev_display = _current_display()
	var target: Dictionary = _staged.duplicate()
	for k: String in DISPLAY_KEYS:
		_settings.call(&"set_value", "video", k, target.get(k, _prev_display[k]), false)
	_staged = _current_display()
	_staged_dirty = false
	_pending = true
	_deadline_ms = Time.get_ticks_msec() + int(maxf(0.05, countdown_seconds) * 1000.0)
	_open_confirm()
	_refresh_display_widgets()
	_update_dependent_states()
	return true


func keep_display() -> void:
	if not _pending:
		return
	_pending = false
	_prev_display = {}
	_close_confirm()
	if _settings != null and _settings.has_method(&"save_now"):
		_settings.call(&"save_now")
	_update_dependent_states()
	_status("Display settings saved")
	_refocus(_apply_btn)


## Restores the display values from before Apply.
func revert_display(timed_out: bool = false) -> void:
	if not _pending:
		return
	_pending = false
	_close_confirm()
	if _settings != null:
		for k: String in DISPLAY_KEYS:
			if _prev_display.has(k):
				_settings.call(&"set_value", "video", k, _prev_display[k], true)
	_prev_display = {}
	_staged = _current_display()
	_staged_dirty = false
	_refresh_display_widgets()
	_update_dependent_states()
	_status("No response - previous display settings restored" if timed_out else "Display settings reverted", ST.TEXT_MUTED if not timed_out else ST.DANGER)
	_refocus(_first)


## Test hook / timer path: behaves exactly like the countdown reaching 0.
func expire_countdown() -> void:
	revert_display(true)


## Throws away staged (unapplied) display edits.
func discard_staged() -> void:
	if _pending:
		return
	_staged = _current_display()
	_staged_dirty = false
	_refresh_display_widgets()
	_update_dependent_states()


# ---------------------------------------------------------------------------
# Live settings
# ---------------------------------------------------------------------------

func select_preset(id: String) -> void:
	_put("preset", id)
	var r: Dictionary = _rows.get("preset", {})
	if not r.is_empty() and r.get("desc") != null:
		(r["desc"] as Label).text = _preset_summary_text(id)
	_status("Graphics quality: %s" % _preset_option_label(id))


func _commit_slider(key: String) -> void:
	var r: Dictionary = _rows.get(key, {})
	if r.is_empty() or _settings == null:
		return
	_put(key, (r["slider"] as HSlider).value, true)


func _on_settings_changed(section: Variant, key: Variant, _value: Variant) -> void:
	if String(section) != "video":
		return
	var k: String = String(key)
	if DISPLAY_KEYS.has(k):
		if not _staged_dirty and not _pending:
			_staged = _current_display()
			_refresh_display_widgets()
		_update_dependent_states()
	elif LIVE_KEYS.has(k):
		_refresh_live_widget(k)
		_update_dependent_states()


# ---------------------------------------------------------------------------
# Tab contract
# ---------------------------------------------------------------------------

func refresh() -> void:
	if not _staged_dirty and not _pending:
		_staged = _current_display()
	_refresh_display_widgets()
	for k: String in LIVE_KEYS:
		_refresh_live_widget(k)
	_update_dependent_states()
	_update_telemetry()


func reset_to_defaults() -> void:
	if _settings == null:
		return
	if _pending:
		revert_display()
	for k: String in LIVE_KEYS:
		_settings.call(&"reset_key", "video", k)
	# Display defaults are only STAGED: the player must Apply (and confirm) them.
	for k2: String in DISPLAY_KEYS:
		_staged[k2] = String(_settings.call(&"get_default", "video", k2))
	_staged_dirty = true
	refresh()
	if has_staged_changes():
		call_deferred(&"_status", "Default display settings staged - press Apply to use them", ST.GOLD_BRIGHT, 4.0)
	else:
		_staged_dirty = false


func handle_back() -> bool:
	if _pending:
		revert_display()
		return true
	if has_staged_changes():
		discard_staged()
		_status("Unapplied display changes discarded", ST.TEXT_MUTED)
		return true
	return false


func is_capturing() -> bool:
	return _pending


func on_menu_closing() -> void:
	if _pending:
		revert_display()
	discard_staged()
	_close_confirm()


func on_tab_shown() -> void:
	_telemetry_accum = 1.0
	_update_telemetry()


func first_focus() -> Control:
	return _first


func get_row(key: String) -> Dictionary:
	return _rows.get(key, {})


func _process(delta: float) -> void:
	if _pending:
		if Time.get_ticks_msec() >= _deadline_ms:
			expire_countdown()
		else:
			_update_confirm_text()
	if is_visible_in_tree():
		_telemetry_accum += delta
		if _telemetry_accum >= 0.5:
			_telemetry_accum = 0.0
			_update_telemetry()


# ---------------------------------------------------------------------------
# Widget sync
# ---------------------------------------------------------------------------

func _refresh_display_widgets() -> void:
	for k: String in DISPLAY_KEYS:
		var r: Dictionary = _rows.get(k, {})
		if not r.is_empty():
			ST.select_option_silent(r["option"], String(_staged.get(k, "")))


func _refresh_live_widget(k: String) -> void:
	var r: Dictionary = _rows.get(k, {})
	if r.is_empty():
		return
	match k:
		"fps_cap":
			ST.select_option_silent(r["option"], int(_val(k, 0)))
		"preset":
			ST.select_option_silent(r["option"], String(_val(k, "auto")))
			if r.get("desc") != null:
				(r["desc"] as Label).text = _preset_summary_text(String(_val(k, "auto")))
		"upscaler":
			ST.select_option_silent(r["option"], String(_val(k, "fsr2")))
		"motion_blur":
			ST.set_toggle_silent(r["button"], bool(_val(k, false)))
		"fov", "render_scale", "brightness":
			var s: HSlider = r["slider"]
			ST.set_slider_silent(s, float(_val(k, s.value)))


func _update_dependent_states() -> void:
	# Resolution only matters in windowed mode.
	var rr: Dictionary = _rows.get("resolution", {})
	if not rr.is_empty():
		var windowed: bool = String(_staged.get("window_mode", "")) == "windowed"
		var ob: OptionButton = rr["option"]
		var native_idx: int = (ob.get_meta(&"_st_ids", []) as Array).find("native")
		if native_idx >= 0:
			ob.set_item_text(native_idx, "Native (desktop)" if windowed else "Native (fullscreen)")
		ob.disabled = not windowed or _pending
		if windowed:
			ST.select_option_silent(ob, String(_staged.get("resolution", "native")))
		elif native_idx >= 0:
			ST.select_option_silent(ob, "native")
		(rr["row"] as Control).modulate.a = 1.0 if windowed else 0.6
		if rr.get("desc") != null:
			(rr["desc"] as Label).text = RES_DESC_WINDOWED if windowed else RES_DESC_FULLSCREEN
	# Upscaler only matters below 100% render scale.
	var ru: Dictionary = _rows.get("upscaler", {})
	var rs: Dictionary = _rows.get("render_scale", {})
	if not ru.is_empty():
		var scale: float = (rs["slider"] as HSlider).value if not rs.is_empty() else float(_val("render_scale", 1.0))
		var active: bool = scale < 0.999
		(ru["option"] as OptionButton).disabled = not active
		(ru["row"] as Control).modulate.a = 1.0 if active else 0.6
		if ru.get("desc") != null:
			(ru["desc"] as Label).text = UPSCALER_DESC if active else UPSCALER_DESC_OFF
	# Apply / Revert bar.
	if _apply_btn != null:
		var dirty: bool = has_staged_changes()
		_apply_btn.disabled = not dirty or _pending
		_revert_btn.disabled = not dirty or _pending
		if _pending:
			_apply_label.text = "Waiting for confirmation..."
			_apply_label.add_theme_color_override(&"font_color", ST.GOLD_BRIGHT)
		elif dirty:
			_apply_label.text = "Unapplied display changes"
			_apply_label.add_theme_color_override(&"font_color", ST.GOLD_BRIGHT)
		else:
			_apply_label.text = "Display settings are applied"
			_apply_label.add_theme_color_override(&"font_color", ST.TEXT_MUTED)


func _update_confirm_text() -> void:
	if _confirm_label == null or not is_instance_valid(_confirm_label):
		return
	var remaining: float = get_countdown_remaining()
	_confirm_label.text = "Reverting to your previous settings in %d s" % int(ceilf(remaining))
	if _confirm_bar != null and is_instance_valid(_confirm_bar):
		_confirm_bar.value = clampf(remaining / maxf(0.05, countdown_seconds), 0.0, 1.0)


func _update_telemetry() -> void:
	if _telemetry_label == null:
		return
	var adapter: String = ""
	var gpm: Node = _gpm()
	if gpm != null and gpm.has_method(&"get_detected_adapter_name"):
		adapter = str(gpm.call(&"get_detected_adapter_name")).strip_edges()
	if adapter.is_empty():
		adapter = RenderingServer.get_video_adapter_name().strip_edges()
	var headless: bool = DisplayServer.get_name() == "headless"
	if adapter.is_empty() or headless:
		adapter = "Headless / no GPU" if headless else "Unknown GPU"
	var parts: PackedStringArray = [adapter]
	var api: String = RenderingServer.get_video_adapter_api_version().strip_edges()
	if not api.is_empty() and not headless:
		parts.append("Vulkan %s" % api)
	var fps: float = Engine.get_frames_per_second()
	parts.append("%d FPS (%.1f ms)" % [int(fps), 1000.0 / maxf(1.0, fps)])
	if not headless:
		var ws: Vector2i = DisplayServer.window_get_size()
		var sc: float = float(_val("render_scale", 1.0))
		parts.append("3D %dx%d" % [int(ws.x * sc), int(ws.y * sc)])
	if gpm != null:
		var cur: Variant = gpm.get(&"current_preset_name")
		if cur != null:
			parts.append("Active: %s" % _friendly_preset(String(cur)))
	# One item per line: a single wrapped line left dangling "·" separators.
	_telemetry_label.text = "\n".join(parts)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _val(key: String, fallback: Variant) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", "video", key, fallback)


func _put(key: String, value: Variant, persist: bool = true) -> void:
	if _settings != null:
		_settings.call(&"set_value", "video", key, value, persist)


func _status(text: String, col: Color = ST.OK, seconds: float = 2.5) -> void:
	if _menu != null and is_instance_valid(_menu) and _menu.has_method(&"show_status"):
		_menu.call(&"show_status", text, col, seconds)


func _refocus(c: Control) -> void:
	if c != null and is_instance_valid(c) and c.is_inside_tree():
		c.grab_focus.call_deferred()


func _current_display() -> Dictionary:
	var out: Dictionary = {}
	for k: String in DISPLAY_KEYS:
		var fallback: String = "borderless" if k == "window_mode" else ("native" if k == "resolution" else "on")
		out[k] = String(_val(k, fallback))
	return out


func _display_summary(d: Dictionary) -> String:
	var wm: String = _item_label(WINDOW_MODE_ITEMS, String(d.get("window_mode", "")))
	var res: String = "Native" if (String(d.get("window_mode", "")) != "windowed" or String(d.get("resolution", "")) == "native") \
		else String(d.get("resolution", "")).replace("x", " x ")
	return "%s  ·  %s  ·  VSync %s" % [wm, res, _item_label(VSYNC_ITEMS, String(d.get("vsync", "")))]


static func _item_label(items: Array, id: String) -> String:
	for it: Array in items:
		if String(it[0]) == id:
			return String(it[1])
	return id.capitalize()


func _resolution_items() -> Array:
	var src: Variant = _settings.get(&"RESOLUTIONS") if _settings != null else null
	var list: Array = src if src is Array else FALLBACK_RESOLUTIONS
	var screen := Vector2i.ZERO
	if DisplayServer.get_name() != "headless":
		screen = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var items: Array = []
	for r: Variant in list:
		var id: String = String(r)
		if id == "native":
			items.append([id, "Native (desktop)"])
			continue
		var p: PackedStringArray = id.split("x")
		var text: String = id.replace("x", " x ")
		if p.size() == 2 and screen != Vector2i.ZERO and (p[0].to_int() > screen.x or p[1].to_int() > screen.y):
			text += "  (larger than display)"
		items.append([id, text])
	return items


func _fps_items() -> Array:
	var src: Variant = _settings.get(&"FPS_CAPS") if _settings != null else null
	var list: Array = src if src is Array else FALLBACK_FPS_CAPS
	var items: Array = []
	for c: Variant in list:
		items.append([int(c), _fps_label(int(c))])
	return items


static func _fps_label(cap: int) -> String:
	return "Unlimited" if cap <= 0 else "%d FPS" % cap


func _gpm() -> Node:
	if is_inside_tree():
		return get_node_or_null(^"/root/GraphicsPresetManager")
	if _settings != null and is_instance_valid(_settings) and _settings.is_inside_tree():
		return _settings.get_node_or_null(^"/root/GraphicsPresetManager")
	return null


func _preset_names() -> Array:
	var out: Array = []
	var gpm: Node = _gpm()
	if gpm != null and gpm.has_method(&"get_all_preset_names"):
		for n: Variant in gpm.call(&"get_all_preset_names"):
			out.append(String(n))
	if out.is_empty():
		out = FALLBACK_PRESETS.duplicate()
	return out


func _recommended_preset() -> String:
	var gpm: Node = _gpm()
	if gpm != null and gpm.has_method(&"detect_recommended_preset_name"):
		return String(gpm.call(&"detect_recommended_preset_name"))
	return "HIGH"


static func _friendly_preset(id: String) -> String:
	return String(PRESET_LABELS.get(id, id.capitalize()))


func _preset_items() -> Array:
	var items: Array = [["auto", "Auto (recommended: %s)" % _friendly_preset(_recommended_preset())]]
	for n: String in _preset_names():
		items.append([n, _friendly_preset(n)])
	return items


func _preset_option_label(id: String) -> String:
	if id == "auto" or id.is_empty():
		return "Auto (%s)" % _friendly_preset(_recommended_preset())
	return _friendly_preset(id)


func _preset_summary_text(id: String) -> String:
	var eff: String = _recommended_preset() if (id == "auto" or id.is_empty()) else id
	var gpm: Node = _gpm()
	var s: Dictionary = {}
	if gpm != null and gpm.has_method(&"get_preset_summary") and gpm.has_method(&"preset_from_name"):
		var idx: int = int(gpm.call(&"preset_from_name", StringName(eff)))
		if idx >= 0:
			var raw: Variant = gpm.call(&"get_preset_summary", idx)
			if raw is Dictionary:
				s = raw
	var prefix: String = "Auto picks %s for your GPU. " % _friendly_preset(eff) if (id == "auto" or id.is_empty()) else ""
	if s.is_empty():
		return prefix + "Overall lighting, shadow and effects quality."
	var gi: String = ("GI %d cascades" % int(s.get("sdfgi_cascades", 0))) if bool(s.get("sdfgi_enabled", int(s.get("sdfgi_cascades", 0)) > 0)) else "GI off"
	var fog: String = "volumetric fog" if bool(s.get("volumetric_fog", false)) else "simple fog"
	var ssr: String = ("reflections " + ("full-res" if bool(s.get("ssr_full_res", false)) else "half-res")) if bool(s.get("ssr_enabled", true)) else "reflections off"
	var ao: String = "SSAO+SSIL" if (bool(s.get("ssao", false)) and bool(s.get("ssil", false))) else ("SSAO" if bool(s.get("ssao", false)) else "no AO")
	var aa: String = str(s.get("msaa_3d", "")).replace("MSAA_", "MSAA ").replace("DISABLED", "no MSAA")
	if bool(s.get("use_taa", false)):
		aa += " + TAA"
	elif str(s.get("screen_space_aa", "")) == "FXAA":
		aa += " + FXAA"
	return prefix + "%s, %s, %s, %s, %d shadows, %s." % [gi, fog, ssr, ao, int(s.get("shadow_atlas_size", 2048)), aa]
