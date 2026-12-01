extends Control
## Runtime Graphics Preset Switcher & Live GPU Telemetry Overlay ([F2]).
## Supports standalone modal mounting (TitleScreen / HUD OverlaySlot / Node3D test sandbox)
## and embedded mounting inside MenusOverlay's Pause tab without [F2] hotkey conflicts.
## Uses verified Godot 4.6.3-stable Performance & RenderingServer telemetry APIs.

const SchemasScript = preload("res://core/Schemas.gd")

const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"

const PRESET_RTX_ULTRA: StringName = &"RTX_ULTRA"
const PRESET_HIGH: StringName = &"HIGH"
const PRESET_LAPTOP: StringName = &"LAPTOP"
const PRESET_ORDER: Array[StringName] = [
	&"RTX_ULTRA",
	&"HIGH",
	&"LAPTOP",
]

const BYTES_PER_MIB: float = 1048576.0
const VRAM_BUDGET_MB: float = 2800.0
const TARGET_FPS_ULTRA: float = 110.0

# Purdue Boilermaker Gold & Obsidian Cyberpunk Noir Palette
const COL_OBSIDIAN_BG: Color = Color(0.04, 0.05, 0.07, 0.94)
const COL_CARD_BG: Color = Color(0.07, 0.09, 0.13, 0.95)
const COL_CARD_ACTIVE_BG: Color = Color(0.14, 0.12, 0.07, 0.98)
const COL_CARD_HOVER_BG: Color = Color(0.11, 0.13, 0.18, 0.98)
const COL_SCRIM: Color = Color(0.02, 0.03, 0.05, 0.76)
const COL_GOLD_BRIGHT: Color = Color(0.88, 0.71, 0.30, 1.0)
const COL_GOLD_OLD: Color = Color(0.81, 0.73, 0.57, 1.0)
const COL_GOLD_DIM: Color = Color(0.36, 0.31, 0.21, 0.90)
const COL_CYAN: Color = Color(0.13, 0.83, 0.93, 1.0)
const COL_CRIMSON: Color = Color(0.88, 0.11, 0.28, 1.0)
const COL_OK_GREEN: Color = Color(0.24, 0.86, 0.52, 1.0)
const COL_TEXT_PRIMARY: Color = Color(0.95, 0.96, 0.98, 1.0)
const COL_TEXT_MUTED: Color = Color(0.68, 0.73, 0.80, 1.0)

signal preset_selected(preset_name: StringName)
signal menu_opened()
signal menu_closed()

var handle_f2_hotkey: bool = true
var manage_pause_and_mouse: bool = true
var embedded_mode: bool = false
var telemetry_refresh_interval_sec: float = 0.25

var _peak_vram_mb: float = 0.0
var _telemetry_timer: float = 0.0
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _ui_built: bool = false

# UI node references
var _scrim_rect: ColorRect = null
var _adapter_value_lbl: Label = null
var _preset_value_lbl: Label = null
var _fps_value_lbl: Label = null
var _vram_value_lbl: Label = null
var _mem_split_value_lbl: Label = null
var _draw_calls_value_lbl: Label = null
var _summary_label: Label = null
var _status_label: Label = null
var _preset_buttons: Dictionary = {}  # StringName -> Button
var _auto_detect_btn: Button = null
var _close_btn: Button = null


func _init() -> void:
	name = "GraphicsMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 25
	visible = false


func _ready() -> void:
	_ensure_input_actions()
	if embedded_mode:
		z_index = 0
		mouse_filter = Control.MOUSE_FILTER_PASS
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(480.0, 320.0)
		visible = true
	else:
		z_index = 25
		mouse_filter = Control.MOUSE_FILTER_STOP
		visible = false

	_sync_standalone_rect()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.connect(_sync_standalone_rect)

	if not _ui_built:
		_build_ui()

	_connect_event_bus()
	_refresh_preset_selection_ui()
	refresh_telemetry()


func _exit_tree() -> void:
	_disconnect_event_bus()
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.disconnect(_sync_standalone_rect)


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	_sample_peak_vram()
	if not visible:
		return
	_telemetry_timer += delta
	if _telemetry_timer >= maxf(0.05, telemetry_refresh_interval_sec):
		_telemetry_timer = 0.0
		refresh_telemetry()


func _unhandled_input(event: InputEvent) -> void:
	if event == null or not is_inside_tree():
		return
	if not event.is_pressed() or event.is_echo():
		return

	if handle_f2_hotkey:
		var is_f2: bool = (
			(InputMap.has_action(&"graphics_menu") and event.is_action_pressed(&"graphics_menu"))
			or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_F2)
		)
		if is_f2:
			toggle_menu()
			var vp_f2: Viewport = get_viewport()
			if vp_f2 != null:
				vp_f2.set_input_as_handled()
			return

	if visible and not embedded_mode:
		var is_esc: bool = (
			(InputMap.has_action(&"pause_menu") and event.is_action_pressed(&"pause_menu"))
			or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE)
		)
		if is_esc:
			close_menu()
			var vp_esc: Viewport = get_viewport()
			if vp_esc != null:
				vp_esc.set_input_as_handled()


# ==============================================================================
# Public API
# ==============================================================================

func open_menu() -> void:
	if not _ui_built and is_inside_tree():
		_build_ui()
	if not embedded_mode:
		if not visible and not _is_headless():
			_prev_mouse_mode = Input.get_mouse_mode()
		visible = true
		_sync_standalone_rect()
		if manage_pause_and_mouse and not _is_headless():
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		visible = true
	_telemetry_timer = 0.0
	_refresh_preset_selection_ui()
	refresh_telemetry()
	menu_opened.emit()


func close_menu() -> void:
	if embedded_mode:
		return
	if not visible:
		return
	visible = false
	if (
		manage_pause_and_mouse
		and not _is_headless()
		and is_inside_tree()
		and get_tree() != null
		and not get_tree().paused
		and not _is_title_screen_active()
		and not _is_sibling_overlay_open()
	):
		Input.set_mouse_mode(_prev_mouse_mode)
	menu_closed.emit()


func toggle_menu() -> void:
	if embedded_mode:
		return
	if visible:
		close_menu()
	else:
		open_menu()


func is_open() -> bool:
	return visible


func select_preset(preset_name: StringName) -> bool:
	var canonical: StringName = _normalize_preset_name(preset_name)
	if canonical == &"":
		_set_status("Unsupported graphics preset: %s" % String(preset_name), COL_CRIMSON)
		_play_ui_sfx(&"hack_error")
		return false

	var gpm: Node = _graphics_preset_manager()
	var applied: bool = false
	if gpm != null:
		if gpm.has_method(&"apply_preset_by_name"):
			applied = bool(gpm.call(&"apply_preset_by_name", canonical))
		elif gpm.has_method(&"set_preset"):
			applied = bool(gpm.call(&"set_preset", canonical))
	else:
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"set_graphics_preset"):
			gs.call(&"set_graphics_preset", canonical)
			applied = true

	if applied:
		_play_ui_sfx(&"sfx_ui_click")
		_set_status("Active graphics profile switched to %s." % String(canonical), COL_GOLD_BRIGHT)
		_refresh_preset_selection_ui()
		refresh_telemetry()
		preset_selected.emit(canonical)
	else:
		_play_ui_sfx(&"hack_error")
		_set_status("Failed to apply preset %s." % String(canonical), COL_CRIMSON)
	return applied


func apply_recommended_preset() -> bool:
	var rec_name: StringName = _get_recommended_preset_name()
	var ok: bool = select_preset(rec_name)
	if ok:
		_set_status("Auto-detected hardware profile applied: %s." % String(rec_name), COL_CYAN)
	return ok


func refresh_telemetry() -> void:
	var snap: Dictionary = get_telemetry_snapshot()
	if not _ui_built:
		return

	var adapter_str: String = str(snap.get("adapter_name", "Vulkan 1.3 Adapter"))
	var active_str: String = str(snap.get("preset", PRESET_HIGH))
	var rec_str: String = String(_get_recommended_preset_name())
	var fps_val: float = float(snap.get("fps", 0.0))
	var vram_used: float = float(snap.get("vram_used_mb", 0.0))
	var vram_peak: float = float(snap.get("vram_peak_mb", 0.0))
	var vram_budget: float = float(snap.get("vram_budget_mb", VRAM_BUDGET_MB))
	var tex_mb: float = float(snap.get("texture_mem_mb", 0.0))
	var buf_mb: float = float(snap.get("buffer_mem_mb", 0.0))
	var draw_calls: int = int(snap.get("draw_calls", 0))
	var primitives: int = int(snap.get("primitives", 0))

	if _adapter_value_lbl != null:
		_adapter_value_lbl.text = adapter_str
	if _preset_value_lbl != null:
		_preset_value_lbl.text = "%s  (REC: %s)" % [active_str, rec_str]
	if _fps_value_lbl != null:
		_fps_value_lbl.text = "%.1f FPS  (Target >= %.0f)" % [fps_val, TARGET_FPS_ULTRA]
		if fps_val >= TARGET_FPS_ULTRA or bool(snap.get("is_headless", false)):
			_fps_value_lbl.add_theme_color_override("font_color", COL_OK_GREEN)
		elif fps_val >= 60.0:
			_fps_value_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
		else:
			_fps_value_lbl.add_theme_color_override("font_color", COL_CRIMSON)
	if _vram_value_lbl != null:
		_vram_value_lbl.text = "%.1f / %.0f MB  (Peak %.1f MB)" % [vram_used, vram_budget, vram_peak]
		if vram_peak <= vram_budget:
			_vram_value_lbl.add_theme_color_override("font_color", COL_CYAN)
		else:
			_vram_value_lbl.add_theme_color_override("font_color", COL_CRIMSON)
	if _mem_split_value_lbl != null:
		_mem_split_value_lbl.text = "Tex %.1f MB  |  Buf %.1f MB" % [tex_mb, buf_mb]
	if _draw_calls_value_lbl != null:
		_draw_calls_value_lbl.text = "%d draws  |  %d prims" % [draw_calls, primitives]


func get_telemetry_snapshot() -> Dictionary:
	var gpm: Node = _graphics_preset_manager()
	var is_headless: bool = _is_headless()
	if gpm != null and gpm.has_method(&"is_headless_or_dummy"):
		is_headless = bool(gpm.call(&"is_headless_or_dummy"))

	var adapter: String = ""
	if gpm != null and gpm.has_method(&"get_detected_adapter_name"):
		adapter = str(gpm.call(&"get_detected_adapter_name")).strip_edges()
	else:
		adapter = RenderingServer.get_video_adapter_name().strip_edges()

	if adapter.is_empty():
		adapter = "Headless / Dummy Renderer" if is_headless else "Vulkan 1.3 Forward+ Adapter"

	var fps: float = Engine.get_frames_per_second()
	if not is_finite(fps) or fps < 0.0:
		fps = 0.0

	# Verified Godot 4.6.3-stable Performance & RenderingServer VRAM monitors with session peak tracking.
	var perf_vram_bytes: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var rs_vram_bytes: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	if not is_finite(perf_vram_bytes) or perf_vram_bytes < 0.0:
		perf_vram_bytes = 0.0
	if not is_finite(rs_vram_bytes) or rs_vram_bytes < 0.0:
		rs_vram_bytes = 0.0
	var vram_bytes: float = maxf(perf_vram_bytes, rs_vram_bytes)

	var tex_bytes: float = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var buf_bytes: float = Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
	var draw_calls_raw: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims_raw: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)

	var vram_mb: float = maxf(0.0, vram_bytes / BYTES_PER_MIB) if is_finite(vram_bytes) else 0.0
	var tex_mb: float = maxf(0.0, tex_bytes / BYTES_PER_MIB) if is_finite(tex_bytes) else 0.0
	var buf_mb: float = maxf(0.0, buf_bytes / BYTES_PER_MIB) if is_finite(buf_bytes) else 0.0
	_peak_vram_mb = maxf(_peak_vram_mb, vram_mb)

	var draw_calls: int = maxi(0, int(draw_calls_raw)) if is_finite(draw_calls_raw) else 0
	var primitives: int = maxi(0, int(prims_raw)) if is_finite(prims_raw) else 0

	var active_preset: StringName = _get_active_preset_name()

	return {
		"adapter_name": adapter,
		"is_headless": is_headless,
		"fps": fps,
		"vram_used_mb": vram_mb,
		"vram_peak_mb": _peak_vram_mb,
		"vram_budget_mb": VRAM_BUDGET_MB,
		"texture_mem_mb": tex_mb,
		"buffer_mem_mb": buf_mb,
		"draw_calls": draw_calls,
		"primitives": primitives,
		"preset": active_preset,
	}


# ==============================================================================
# UI Construction
# ==============================================================================

func _build_ui() -> void:
	_ui_built = true
	var root_vbox: VBoxContainer = null

	if embedded_mode:
		var inner_panel := PanelContainer.new()
		inner_panel.name = "EmbeddedGraphicsPanel"
		inner_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var emb_sb: StyleBoxFlat = _make_stylebox(COL_CARD_BG, COL_GOLD_DIM, 1, 6, 14)
		emb_sb.content_margin_top = 12.0
		emb_sb.content_margin_bottom = 12.0
		inner_panel.add_theme_stylebox_override("panel", emb_sb)
		add_child(inner_panel)

		root_vbox = VBoxContainer.new()
		root_vbox.name = "GraphicsVBox"
		root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		root_vbox.add_theme_constant_override("separation", 6)
		inner_panel.add_child(root_vbox)
	else:
		_scrim_rect = ColorRect.new()
		_scrim_rect.name = "ModalScrim"
		_scrim_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_scrim_rect.color = COL_SCRIM
		_scrim_rect.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_scrim_rect)

		var center := CenterContainer.new()
		center.name = "CenterFrame"
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(center)

		var card := PanelContainer.new()
		card.name = "GraphicsCard"
		card.custom_minimum_size = Vector2(740.0, 560.0)
		card.add_theme_stylebox_override("panel", _make_stylebox(COL_OBSIDIAN_BG, COL_GOLD_BRIGHT, 2, 6, 22))
		center.add_child(card)

		root_vbox = VBoxContainer.new()
		root_vbox.name = "GraphicsVBox"
		root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		root_vbox.add_theme_constant_override("separation", 12)
		card.add_child(root_vbox)

	# Header bar
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(header_row)

	var title_lbl := Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.text = "GRAPHICS PRESETS & GPU TELEMETRY [F2]"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 20 if not embedded_mode else 16)
	title_lbl.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	header_row.add_child(title_lbl)

	var badge_lbl := Label.new()
	badge_lbl.name = "RendererBadge"
	badge_lbl.text = "VULKAN 1.3 FORWARD+"
	badge_lbl.add_theme_font_size_override("font_size", 12)
	badge_lbl.add_theme_color_override("font_color", COL_CYAN)
	header_row.add_child(badge_lbl)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 2.0)
	divider.color = COL_GOLD_DIM
	root_vbox.add_child(divider)

	# Telemetry readout box
	var tele_panel := PanelContainer.new()
	tele_panel.name = "TelemetryPanel"
	tele_panel.add_theme_stylebox_override("panel", _make_stylebox(COL_CARD_BG, COL_GOLD_DIM, 1, 4, 8 if embedded_mode else 10))
	root_vbox.add_child(tele_panel)

	var tele_grid := GridContainer.new()
	tele_grid.name = "TelemetryGrid"
	tele_grid.columns = 2
	tele_grid.add_theme_constant_override("h_separation", 16)
	tele_grid.add_theme_constant_override("v_separation", 4 if embedded_mode else 6)
	tele_panel.add_child(tele_grid)

	_adapter_value_lbl = _add_telemetry_row(tele_grid, "GPU ADAPTER", "Detecting...")
	_preset_value_lbl = _add_telemetry_row(tele_grid, "ACTIVE PRESET", "HIGH")
	_fps_value_lbl = _add_telemetry_row(tele_grid, "FRAME RATE", "0.0 FPS")
	_vram_value_lbl = _add_telemetry_row(tele_grid, "VRAM USAGE", "0.0 / 2800 MB")
	_mem_split_value_lbl = _add_telemetry_row(tele_grid, "TEXTURE / BUFFER", "Tex 0.0 MB | Buf 0.0 MB")
	_draw_calls_value_lbl = _add_telemetry_row(tele_grid, "RENDER PASSES", "0 draws | 0 prims")

	# Preset buttons section
	var presets_title := Label.new()
	presets_title.text = "RUNTIME QUALITY PROFILES (INSTANT SWITCH)"
	presets_title.add_theme_font_size_override("font_size", 12 if embedded_mode else 13)
	presets_title.add_theme_color_override("font_color", COL_GOLD_OLD)
	root_vbox.add_child(presets_title)

	var preset_specs: Array[Dictionary] = [
		{
			"id": PRESET_RTX_ULTRA,
			"name": "RtxUltraButton",
			"title": "RTX_ULTRA",
			"desc": "6-Cascade SDFGI • 128³ Froxel Fog • Full-Res Hi-Z SSR • SSAO + SSIL • 8192² Shadows • AgX",
		},
		{
			"id": PRESET_HIGH,
			"name": "HighButton",
			"title": "HIGH",
			"desc": "4-Cascade SDFGI • 96³ Volumetric Fog • Half-Res SSR • SSAO • 4096² Shadows • AgX",
		},
		{
			"id": PRESET_LAPTOP,
			"name": "LaptopButton",
			"title": "LAPTOP",
			"desc": "Direct Lighting + Analytical Fog • 2048² Shadows • No SDFGI/SSR • Mobile Thermal Profile • AgX",
		},
	]

	var preset_box := VBoxContainer.new()
	preset_box.name = "PresetButtonsVBox"
	preset_box.add_theme_constant_override("separation", 6 if embedded_mode else 8)
	root_vbox.add_child(preset_box)

	for spec: Dictionary in preset_specs:
		var pid: StringName = spec["id"] as StringName
		var btn := Button.new()
		btn.name = str(spec["name"])
		btn.text = "%s  —  %s" % [str(spec["title"]), str(spec["desc"])]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = embedded_mode
		btn.custom_minimum_size = Vector2(0.0, 44.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 14 if not embedded_mode else 12)
		btn.pressed.connect(_on_preset_button_pressed.bind(pid))
		preset_box.add_child(btn)
		_preset_buttons[pid] = btn

	# Feature summary readout
	var summary_panel := PanelContainer.new()
	summary_panel.name = "FeatureSummaryPanel"
	summary_panel.add_theme_stylebox_override("panel", _make_stylebox(Color(0.05, 0.06, 0.09, 0.90), COL_GOLD_DIM, 1, 4, 8 if embedded_mode else 10))
	root_vbox.add_child(summary_panel)

	_summary_label = Label.new()
	_summary_label.name = "FeatureSummaryLabel"
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.add_theme_font_size_override("font_size", 11 if embedded_mode else 12)
	_summary_label.add_theme_color_override("font_color", COL_TEXT_MUTED)
	summary_panel.add_child(_summary_label)

	# Status feedback line
	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Select a preset for immediate runtime Forward+ pipeline reconfiguration."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 11 if embedded_mode else 12)
	_status_label.add_theme_color_override("font_color", COL_GOLD_OLD)
	root_vbox.add_child(_status_label)

	# Action row
	var action_row := HBoxContainer.new()
	action_row.name = "ActionRow"
	action_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(action_row)

	_auto_detect_btn = Button.new()
	_auto_detect_btn.name = "AutoDetectButton"
	_auto_detect_btn.text = "AUTO-DETECT RECOMMENDED"
	_auto_detect_btn.custom_minimum_size = Vector2(220.0, 34.0 if embedded_mode else 38.0)
	_auto_detect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_auto_detect_btn, false, COL_CYAN)
	_auto_detect_btn.pressed.connect(_on_auto_detect_pressed)
	action_row.add_child(_auto_detect_btn)

	if not embedded_mode:
		_close_btn = Button.new()
		_close_btn.name = "CloseButton"
		_close_btn.text = "CLOSE [ESC / F2]"
		_close_btn.custom_minimum_size = Vector2(180.0, 38.0)
		_style_button(_close_btn, false, COL_GOLD_OLD)
		_close_btn.pressed.connect(close_menu)
		action_row.add_child(_close_btn)


func _add_telemetry_row(grid: GridContainer, key_text: String, initial_val: String) -> Label:
	var key_lbl := Label.new()
	key_lbl.text = key_text
	key_lbl.add_theme_font_size_override("font_size", 12)
	key_lbl.add_theme_color_override("font_color", COL_TEXT_MUTED)
	grid.add_child(key_lbl)

	var val_lbl := Label.new()
	val_lbl.text = initial_val
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", COL_TEXT_PRIMARY)
	grid.add_child(val_lbl)
	return val_lbl


func _refresh_preset_selection_ui() -> void:
	if not _ui_built:
		return
	var active_name: StringName = _get_active_preset_name()
	for pid: StringName in PRESET_ORDER:
		if not _preset_buttons.has(pid):
			continue
		var btn: Button = _preset_buttons[pid] as Button
		var is_active: bool = (pid == active_name)
		_style_button(btn, is_active, COL_GOLD_BRIGHT)

	if _summary_label != null:
		_summary_label.text = _format_preset_summary(active_name)


func _format_preset_summary(preset_name: StringName) -> String:
	var gpm: Node = _graphics_preset_manager()
	var summary: Dictionary = {}
	if gpm != null and gpm.has_method(&"get_preset_summary"):
		var idx: int = -1
		if gpm.has_method(&"preset_from_name"):
			idx = int(gpm.call(&"preset_from_name", preset_name))
		var raw: Variant = gpm.call(&"get_preset_summary", idx)
		if raw is Dictionary:
			summary = raw as Dictionary

	if summary.is_empty():
		return "Profile: %s | AgX Tonemapper | Forward+ Clustered" % String(preset_name)

	var sdfgi_casc: int = int(summary.get("sdfgi_cascades", 0))
	var vol_fog: bool = bool(summary.get("volumetric_fog", false))
	var vol_size: int = int(summary.get("volumetric_fog_size", 0))
	var ssr_on: bool = bool(summary.get("ssr_enabled", false))
	var ssr_full: bool = bool(summary.get("ssr_full_res", false))
	var ssao_on: bool = bool(summary.get("ssao", false))
	var ssil_on: bool = bool(summary.get("ssil", false))
	var shadow_sz: int = int(summary.get("shadow_atlas_size", 2048))
	var msaa_txt: String = str(summary.get("msaa_3d", "DISABLED"))
	var taa_on: bool = bool(summary.get("use_taa", false))

	var sdfgi_txt: String = ("%d Cascades" % sdfgi_casc) if sdfgi_casc > 0 else "Off"
	var fog_txt: String = ("Froxel %d³" % vol_size) if vol_fog else "Analytical"
	var ssr_txt: String = ("Full-Res" if ssr_full else "Half-Res") if ssr_on else "Off"
	var ao_txt: String = "SSAO+SSIL" if (ssao_on and ssil_on) else ("SSAO" if ssao_on else "Off")
	var aa_txt: String = ("%s + TAA" % msaa_txt) if taa_on else msaa_txt
	return "SDFGI: %s  |  Fog: %s  |  SSR: %s  |  GI/AO: %s  |  Shadows: %d²  |  AA: %s" % [
		sdfgi_txt, fog_txt, ssr_txt, ao_txt, shadow_sz, aa_txt
	]


# ==============================================================================
# Callbacks & Helpers
# ==============================================================================

func _on_preset_button_pressed(preset_name: StringName) -> void:
	select_preset(preset_name)


func _on_auto_detect_pressed() -> void:
	apply_recommended_preset()


func _on_graphics_preset_changed(_preset_name: StringName) -> void:
	_refresh_preset_selection_ui()
	refresh_telemetry()


func _sample_peak_vram() -> void:
	var perf_b: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var rs_b: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	var cur_b: float = maxf(
		perf_b if is_finite(perf_b) and perf_b > 0.0 else 0.0,
		rs_b if is_finite(rs_b) and rs_b > 0.0 else 0.0
	)
	_peak_vram_mb = maxf(_peak_vram_mb, cur_b / BYTES_PER_MIB)


func _sync_standalone_rect() -> void:
	if embedded_mode or not is_inside_tree():
		return
	var p: Node = get_parent()
	if p == null or not (p is Control):
		var vp_rect: Rect2 = get_viewport_rect()
		if vp_rect.size.x > 0.0 and vp_rect.size.y > 0.0:
			set_anchors_preset(Control.PRESET_TOP_LEFT)
			position = Vector2.ZERO
			size = vp_rect.size


func _set_status(msg: String, color: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)


func _normalize_preset_name(raw: StringName) -> StringName:
	var upper: String = String(raw).strip_edges().to_upper()
	match upper:
		"RTX_ULTRA":
			return PRESET_RTX_ULTRA
		"HIGH":
			return PRESET_HIGH
		"LAPTOP":
			return PRESET_LAPTOP
		_:
			return &""


func _get_active_preset_name() -> StringName:
	var gpm: Node = _graphics_preset_manager()
	if gpm != null:
		if gpm.has_method(&"get_preset_name"):
			var pn: Variant = gpm.call(&"get_preset_name")
			if pn is StringName and pn != &"":
				return pn as StringName
		var cur: Variant = gpm.get("current_preset_name")
		if cur is StringName and cur != &"":
			return cur as StringName
	var gs: Node = _game_state()
	if gs != null:
		var gsp: Variant = gs.get("graphics_preset")
		if gsp is StringName and gsp != &"":
			return gsp as StringName
	return PRESET_HIGH


func _get_recommended_preset_name() -> StringName:
	var gpm: Node = _graphics_preset_manager()
	if gpm != null and gpm.has_method(&"detect_recommended_preset_name"):
		var rec: Variant = gpm.call(&"detect_recommended_preset_name")
		if rec is StringName and rec != &"":
			return rec as StringName
	return PRESET_HIGH


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower() == "headless" or RenderingServer.get_rendering_device() == null


func _is_title_screen_active() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	var cur: Node = get_tree().current_scene
	if cur == null:
		return false
	if cur.name == "TitleScreen":
		return true
	var scr: Variant = cur.get_script()
	if scr is Script and (scr as Script).resource_path.ends_with("TitleScreen.gd"):
		return true
	return false


func _is_sibling_overlay_open() -> bool:
	if not is_inside_tree():
		return false
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	for sib: Node in parent_node.get_children():
		if sib == self:
			continue
		if sib.name == "MenusOverlay" and sib.has_method(&"is_open"):
			if bool(sib.call(&"is_open")):
				return true
	return false


func _ensure_input_actions() -> void:
	if ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		var scr: Resource = load(INPUT_BOOTSTRAP_PATH)
		if scr != null and scr.has_method(&"ensure_actions"):
			scr.call(&"ensure_actions")


func _connect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"graphics_preset_changed"):
		if not bus.is_connected(&"graphics_preset_changed", _on_graphics_preset_changed):
			bus.connect(&"graphics_preset_changed", _on_graphics_preset_changed)


func _disconnect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"graphics_preset_changed"):
		if bus.is_connected(&"graphics_preset_changed", _on_graphics_preset_changed):
			bus.disconnect(&"graphics_preset_changed", _on_graphics_preset_changed)


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _graphics_preset_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GraphicsPresetManager")


func _play_ui_sfx(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, -6.0, 1.0)


func _style_button(btn: Button, is_active: bool, accent: Color) -> void:
	var bg: Color = COL_CARD_ACTIVE_BG if is_active else COL_CARD_BG
	var border: Color = accent if is_active else COL_GOLD_DIM
	var bw: int = 2 if is_active else 1
	btn.add_theme_stylebox_override("normal", _make_stylebox(bg, border, bw, 4, 10))
	btn.add_theme_stylebox_override("hover", _make_stylebox(COL_CARD_HOVER_BG, accent, 2, 4, 10))
	btn.add_theme_stylebox_override("pressed", _make_stylebox(COL_CARD_ACTIVE_BG, accent, 2, 4, 10))
	btn.add_theme_stylebox_override("focus", _make_stylebox(bg, accent, 2, 4, 10))
	btn.add_theme_color_override("font_color", COL_GOLD_BRIGHT if is_active else COL_TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", COL_GOLD_BRIGHT)
	btn.add_theme_color_override("font_pressed_color", COL_GOLD_BRIGHT)


func _make_stylebox(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad)
	sb.content_margin_right = float(pad)
	sb.content_margin_top = float(pad)
	sb.content_margin_bottom = float(pad)
	return sb
