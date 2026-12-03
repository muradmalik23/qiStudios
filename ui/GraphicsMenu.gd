extends Control
## Runtime Graphics Preset Switcher & Live GPU Telemetry Overlay ([F2]).
## Supports standalone modal mounting (TitleScreen / HUD OverlaySlot / Node3D test sandbox)
## and embedded mounting inside MenusOverlay's Pause tab without [F2] hotkey conflicts.
## Uses verified Godot 4.6.3-stable Performance & RenderingServer telemetry APIs.

const SchemasScript = preload("res://core/Schemas.gd")

const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

const PRESET_RTX_ULTRA: StringName = &"RTX_ULTRA"
const PRESET_HIGH: StringName = &"HIGH"
const PRESET_LAPTOP: StringName = &"LAPTOP"
const PRESET_ORDER: Array[StringName] = [
	&"RTX_ULTRA",
	&"HIGH",
	&"LAPTOP",
]

const BYTES_PER_MIB: float = 1048576.0
const VRAM_BUDGET_MB: float = 4096.0
const TARGET_FPS_ULTRA: float = 110.0

# Frozen Editorial Minimalism Palette (Control x GTA VI — UIThemeFactory.gd)
const COL_MATTE_PRIMARY: Color = Color(0.055, 0.067, 0.086, 0.78)
const COL_MATTE_ELEVATED: Color = Color(0.071, 0.086, 0.110, 0.86)
const COL_MATTE_DEEP: Color = Color(0.043, 0.055, 0.075, 0.86)
const COL_SURFACE_HOVER: Color = Color(0.118, 0.141, 0.180, 0.92)
const COL_SCRIM: Color = Color(0.031, 0.039, 0.055, 0.68)
const COL_HAIRLINE_SUBTLE: Color = Color(1.000, 1.000, 1.000, 0.12)
const COL_HAIRLINE_STRONG: Color = Color(1.000, 1.000, 1.000, 0.22)
const COL_GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
const COL_GOLD_SUBTLE_FILL: Color = Color(0.812, 0.655, 0.322, 0.14)
const COL_CRIMSON: Color = Color(0.788, 0.275, 0.275, 1.00)
const COL_SAGE_OK: Color = Color(0.420, 0.690, 0.565, 1.00)
const COL_OFF_WHITE: Color = Color(0.953, 0.941, 0.918, 1.00)
const COL_SLATE_MUTED: Color = Color(0.608, 0.639, 0.686, 1.00)

signal preset_selected(preset_name: StringName)
signal menu_opened()
signal menu_closed()

var handle_f2_hotkey: bool = true
var manage_pause_and_mouse: bool = true
var embedded_mode: bool = false
var telemetry_refresh_interval_sec: float = 0.25

var _peak_vram_mb: float = 0.0
var _telemetry_timer: float = 0.0
var _ema_frame_delta: float = 0.0
var _ema_sample_count: int = 0
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _suspended_weapon_rig: WeakRef = null
var _prev_weapon_combat_enabled: bool = true
var _ui_built: bool = false
var _tf: GDScript = null

# UI node references
var _scrim_rect: ColorRect = null
var _card: PanelContainer = null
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


func _enter_tree() -> void:
	if not is_node_ready() and not _ui_built:
		return
	_sync_standalone_rect()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.connect(_sync_standalone_rect)
	_connect_event_bus()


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
	_restore_player_combat()
	_disconnect_event_bus()
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_standalone_rect):
		vp.size_changed.disconnect(_sync_standalone_rect)


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not is_inside_tree():
		return
	if not _is_headless() and delta >= 0.0005 and delta <= 0.20:
		if _ema_sample_count == 0:
			_ema_frame_delta = delta
		else:
			_ema_frame_delta = lerpf(_ema_frame_delta, delta, 0.16)
		_ema_sample_count = mini(_ema_sample_count + 1, 1000)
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
		if not _is_title_screen_active():
			_suspend_player_combat()
		if manage_pause_and_mouse and not _is_headless():
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		visible = true
	_telemetry_timer = 0.0
	_ema_frame_delta = 0.0
	_ema_sample_count = 0
	_refresh_preset_selection_ui()
	refresh_telemetry()
	menu_opened.emit()


func close_menu() -> void:
	if embedded_mode:
		return
	if not visible:
		return
	visible = false
	_restore_player_combat()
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
		_set_status("Active graphics profile switched to %s." % String(canonical), COL_GOLD_MATTE)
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
		_set_status("Auto-detected hardware profile applied: %s." % String(rec_name), COL_SAGE_OK)
	return ok


func refresh_telemetry() -> void:
	var snap: Dictionary = get_telemetry_snapshot()
	if not _ui_built:
		return

	var adapter_str: String = str(snap.get("adapter_name", "Vulkan Forward+ Adapter"))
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
		_preset_value_lbl.text = "%s  (Recommended: %s)" % [active_str, rec_str]
	if _fps_value_lbl != null:
		_fps_value_lbl.text = "%.1f FPS  (Target >= %.0f)" % [fps_val, TARGET_FPS_ULTRA]
		if fps_val >= TARGET_FPS_ULTRA or bool(snap.get("is_headless", false)):
			_fps_value_lbl.add_theme_color_override("font_color", COL_SAGE_OK)
		elif fps_val >= 60.0:
			_fps_value_lbl.add_theme_color_override("font_color", COL_GOLD_MATTE)
		else:
			_fps_value_lbl.add_theme_color_override("font_color", COL_CRIMSON)
	if _vram_value_lbl != null:
		_vram_value_lbl.text = "%.1f / %.0f MB  (Peak %.1f MB)" % [vram_used, vram_budget, vram_peak]
		if vram_peak <= vram_budget:
			_vram_value_lbl.add_theme_color_override("font_color", COL_OFF_WHITE)
		else:
			_vram_value_lbl.add_theme_color_override("font_color", COL_CRIMSON)
	if _mem_split_value_lbl != null:
		_mem_split_value_lbl.text = "Tex %.1f MB  ·  Buf %.1f MB" % [tex_mb, buf_mb]
	if _draw_calls_value_lbl != null:
		_draw_calls_value_lbl.text = "%d draws  ·  %d prims" % [draw_calls, primitives]


func _get_vulkan_renderer_badge() -> String:
	var api_ver: String = RenderingServer.get_video_adapter_api_version().strip_edges()
	if not api_ver.is_empty() and not _is_headless():
		return "VULKAN %s FORWARD+" % api_ver
	return "VULKAN FORWARD+"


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
		adapter = "Headless / Dummy Renderer" if is_headless else "Vulkan Forward+ Adapter"

	var fps: float = Engine.get_frames_per_second()
	if not is_headless and _ema_sample_count >= 4 and is_finite(_ema_frame_delta) and _ema_frame_delta > 0.0001:
		fps = 1.0 / _ema_frame_delta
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
		_apply_glass_panel(inner_panel, COL_GOLD_MATTE, {
			"bg_top": COL_MATTE_PRIMARY,
			"bg_bot": COL_MATTE_DEEP,
			"border_color": COL_HAIRLINE_SUBTLE,
			"border_thickness": 1.0,
			"corner_radius": 2.0,
			"left_accent_width": 2.0,
			"pad_left": 18.0,
			"pad_right": 18.0,
			"pad_top": 14.0,
			"pad_bottom": 14.0,
		})
		add_child(inner_panel)
		_card = inner_panel

		root_vbox = VBoxContainer.new()
		root_vbox.name = "GraphicsVBox"
		root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		root_vbox.add_theme_constant_override("separation", 8)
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
		card.custom_minimum_size = Vector2(_compute_standalone_card_width(), 540.0)
		_apply_glass_panel(card, COL_GOLD_MATTE, {
			"bg_top": COL_MATTE_PRIMARY,
			"bg_bot": COL_MATTE_DEEP,
			"border_color": COL_HAIRLINE_SUBTLE,
			"border_thickness": 1.0,
			"corner_radius": 2.0,
			"left_accent_width": 2.0,
			"pad_left": 28.0,
			"pad_right": 28.0,
			"pad_top": 24.0,
			"pad_bottom": 24.0,
		})
		center.add_child(card)
		_card = card

		root_vbox = VBoxContainer.new()
		root_vbox.name = "GraphicsVBox"
		root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
		root_vbox.add_theme_constant_override("separation", 12)
		card.add_child(root_vbox)

	# Editorial header bar (no neon pill box)
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header_row)

	var title_lbl := Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.text = "GRAPHICS PRESETS"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(title_lbl, &"display_bold", 15 if embedded_mode else 20, COL_OFF_WHITE, false)
	header_row.add_child(title_lbl)

	var badge_lbl := Label.new()
	badge_lbl.name = "RendererBadge"
	badge_lbl.text = _get_vulkan_renderer_badge()
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(badge_lbl, &"micro", 11, COL_SLATE_MUTED, false)
	header_row.add_child(badge_lbl)

	root_vbox.add_child(_make_hairline_divider("GraphicsHeaderDivider"))

	# Recessed matte telemetry table
	var tele_panel := PanelContainer.new()
	tele_panel.name = "TelemetryPanel"
	tele_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(
			COL_MATTE_DEEP,
			COL_HAIRLINE_SUBTLE,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			2,
			12.0 if embedded_mode else 16.0,
			8.0 if embedded_mode else 12.0
		)
	)
	root_vbox.add_child(tele_panel)

	var tele_grid := GridContainer.new()
	tele_grid.name = "TelemetryGrid"
	tele_grid.columns = 2
	tele_grid.add_theme_constant_override("h_separation", 20)
	tele_grid.add_theme_constant_override("v_separation", 4 if embedded_mode else 6)
	tele_panel.add_child(tele_grid)

	_adapter_value_lbl = _add_telemetry_row(tele_grid, "GPU ADAPTER", "Detecting...")
	_preset_value_lbl = _add_telemetry_row(tele_grid, "ACTIVE PRESET", "HIGH")
	_fps_value_lbl = _add_telemetry_row(tele_grid, "FRAME RATE", "0.0 FPS")
	_vram_value_lbl = _add_telemetry_row(tele_grid, "VRAM USAGE", "0.0 / 4096 MB")
	_mem_split_value_lbl = _add_telemetry_row(tele_grid, "TEXTURE / BUFFER", "Tex 0.0 MB  ·  Buf 0.0 MB")
	_draw_calls_value_lbl = _add_telemetry_row(tele_grid, "RENDER PASSES", "0 draws  ·  0 prims")

	# Preset buttons section
	var presets_title := Label.new()
	presets_title.text = "RUNTIME QUALITY PROFILES"
	_style_label(presets_title, &"micro", 11, COL_SLATE_MUTED, false)
	root_vbox.add_child(presets_title)

	var preset_specs: Array[Dictionary] = [
		{
			"id": PRESET_RTX_ULTRA,
			"name": "RtxUltraButton",
			"title": "RTX_ULTRA",
			"desc": "6-Cascade SDFGI  ·  64³ Froxel Fog  ·  Full-Res SSR  ·  SSAO + SSIL  ·  4096² Shadows  ·  AgX",
		},
		{
			"id": PRESET_HIGH,
			"name": "HighButton",
			"title": "HIGH",
			"desc": "4-Cascade SDFGI  ·  64³ Volumetric Fog  ·  Half-Res SSR  ·  SSAO  ·  4096² Shadows  ·  AgX",
		},
		{
			"id": PRESET_LAPTOP,
			"name": "LaptopButton",
			"title": "LAPTOP",
			"desc": "Direct Lighting  ·  Analytical Fog  ·  2048² Shadows  ·  Thermal Efficiency  ·  AgX",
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
		btn.text = "%s\n%s" % [str(spec["title"]), str(spec["desc"])]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.clip_text = false
		btn.custom_minimum_size = Vector2(0.0, 50.0 if embedded_mode else 56.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_preset_button_pressed.bind(pid))
		preset_box.add_child(btn)
		_preset_buttons[pid] = btn

	# Feature summary readout
	var summary_panel := PanelContainer.new()
	summary_panel.name = "FeatureSummaryPanel"
	summary_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(
			COL_MATTE_DEEP,
			COL_HAIRLINE_SUBTLE,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			2,
			12.0 if embedded_mode else 14.0,
			8.0 if embedded_mode else 10.0
		)
	)
	root_vbox.add_child(summary_panel)

	_summary_label = Label.new()
	_summary_label.name = "FeatureSummaryLabel"
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_summary_label, &"mono_regular", 11 if embedded_mode else 12, COL_SLATE_MUTED, false)
	summary_panel.add_child(_summary_label)

	# Status feedback line
	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Select a preset for immediate runtime Forward+ pipeline reconfiguration."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_status_label, &"body_regular", 11 if embedded_mode else 12, COL_SLATE_MUTED, false)
	root_vbox.add_child(_status_label)

	# Action row
	var action_row := HBoxContainer.new()
	action_row.name = "ActionRow"
	action_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(action_row)

	_auto_detect_btn = Button.new()
	_auto_detect_btn.name = "AutoDetectButton"
	_auto_detect_btn.text = "AUTO-DETECT RECOMMENDED"
	_auto_detect_btn.custom_minimum_size = Vector2(220.0, 36.0 if embedded_mode else 40.0)
	_auto_detect_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_auto_detect_btn, false, COL_GOLD_MATTE, 13 if embedded_mode else 14)
	_auto_detect_btn.pressed.connect(_on_auto_detect_pressed)
	action_row.add_child(_auto_detect_btn)

	if not embedded_mode:
		_close_btn = Button.new()
		_close_btn.name = "CloseButton"
		_close_btn.text = "CLOSE  [ESC / F2]"
		_close_btn.custom_minimum_size = Vector2(180.0, 40.0)
		_style_button(_close_btn, false, COL_GOLD_MATTE, 14)
		_close_btn.pressed.connect(close_menu)
		action_row.add_child(_close_btn)


func _add_telemetry_row(grid: GridContainer, key_text: String, initial_val: String) -> Label:
	var key_lbl := Label.new()
	key_lbl.text = key_text
	_style_label(key_lbl, &"micro", 11, COL_SLATE_MUTED, false)
	grid.add_child(key_lbl)

	var val_lbl := Label.new()
	val_lbl.text = initial_val
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(val_lbl, &"mono_bold", 12 if embedded_mode else 13, COL_OFF_WHITE, false)
	grid.add_child(val_lbl)
	return val_lbl


func _refresh_preset_selection_ui() -> void:
	if not _ui_built:
		return
	var active_name: StringName = _get_active_preset_name()
	var btn_font_px: int = 12 if embedded_mode else 13
	for pid: StringName in PRESET_ORDER:
		if not _preset_buttons.has(pid):
			continue
		var btn: Button = _preset_buttons[pid] as Button
		var is_active: bool = (pid == active_name)
		_style_button(btn, is_active, COL_GOLD_MATTE, btn_font_px)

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
		return "Profile: %s  ·  AgX Tonemapper  ·  Forward+ Clustered" % String(preset_name)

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
	return "SDFGI: %s  ·  Fog: %s  ·  SSR: %s  ·  GI/AO: %s  ·  Shadows: %d²  ·  AA: %s" % [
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


func _compute_standalone_card_width() -> float:
	if is_inside_tree():
		var vp_rect: Rect2 = get_viewport_rect()
		if vp_rect.size.x > 0.0:
			return clampf(vp_rect.size.x * 0.48, 760.0, 880.0)
	return 820.0


func _sync_standalone_rect() -> void:
	if embedded_mode or not is_inside_tree():
		return
	var p: Node = get_parent()
	var vp_rect: Rect2 = get_viewport_rect()
	if p == null or not (p is Control):
		if vp_rect.size.x > 0.0 and vp_rect.size.y > 0.0:
			set_anchors_preset(Control.PRESET_TOP_LEFT)
			position = Vector2.ZERO
			size = vp_rect.size
	if _card != null and vp_rect.size.x > 0.0:
		_card.custom_minimum_size.x = clampf(vp_rect.size.x * 0.48, 760.0, 880.0)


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


func _find_player_weapon_rig() -> Node:
	if not is_inside_tree() or get_tree() == null:
		return null
	for player_node: Node in get_tree().get_nodes_in_group(&"player"):
		if not is_instance_valid(player_node):
			continue
		var direct_rig: Node = player_node.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig")
		if is_instance_valid(direct_rig) and direct_rig.has_method(&"set_combat_enabled"):
			return direct_rig
		var found_rig: Node = player_node.find_child("WeaponRig", true, false)
		if is_instance_valid(found_rig) and found_rig.has_method(&"set_combat_enabled"):
			return found_rig
	return null


func _suspend_player_combat() -> void:
	if embedded_mode or _suspended_weapon_rig != null:
		return
	var rig: Node = _find_player_weapon_rig()
	if rig == null:
		return
	_prev_weapon_combat_enabled = bool(rig.get("combat_enabled")) if ("combat_enabled" in rig) else true
	_suspended_weapon_rig = weakref(rig)
	rig.call(&"set_combat_enabled", false)


func _restore_player_combat() -> void:
	if _suspended_weapon_rig == null:
		return
	var rig_var: Variant = _suspended_weapon_rig.get_ref()
	var restore_flag: bool = _prev_weapon_combat_enabled
	_suspended_weapon_rig = null
	_prev_weapon_combat_enabled = true
	if is_instance_valid(rig_var) and rig_var is Node:
		var rig_node: Node = rig_var as Node
		if rig_node.has_method(&"set_combat_enabled"):
			rig_node.call(&"set_combat_enabled", restore_flag)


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


func _make_hairline_divider(node_name: String) -> ColorRect:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_hairline_divider"):
		var res: Variant = tf.call(&"make_hairline_divider", node_name, COL_HAIRLINE_SUBTLE, 1.0, false)
		if res is ColorRect:
			return res as ColorRect
	var rect := ColorRect.new()
	rect.name = node_name
	rect.color = COL_HAIRLINE_SUBTLE
	rect.custom_minimum_size = Vector2(0.0, 1.0)
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(UI_THEME_FACTORY_PATH) as GDScript
	return _tf


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		tf.call(&"apply_glass_panel", panel, accent, opts)
		return
	var pad_l: float = float(opts.get("pad_left", opts.get("pad_h", 18.0)))
	var pad_r: float = float(opts.get("pad_right", opts.get("pad_h", 18.0)))
	var pad_t: float = float(opts.get("pad_top", opts.get("pad_v", 16.0)))
	var pad_b: float = float(opts.get("pad_bottom", opts.get("pad_v", 16.0)))
	var border_col: Color = opts.get("border_color", COL_HAIRLINE_SUBTLE) as Color if opts.get("border_color", null) is Color else COL_HAIRLINE_SUBTLE
	var bg_col: Color = opts.get("bg_bot", COL_MATTE_DEEP) as Color if opts.get("bg_bot", null) is Color else COL_MATTE_DEEP
	var left_w: int = int(roundf(float(opts.get("left_accent_width", 0.0))))
	var sb: StyleBoxFlat = _make_editorial_box(bg_col, border_col, accent if left_w > 0 else Color(0, 0, 0, 0), left_w, 2, pad_l, pad_t)
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	panel.add_theme_stylebox_override(&"panel", sb)


func _style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", Color(0.020, 0.024, 0.032, 0.76))
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
		lbl.add_theme_constant_override(&"shadow_outline_size", 2)


func _style_button(btn: Button, is_active: bool, accent: Color, font_px: int = 14) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, is_active, false, font_px)
		return
	var bg: Color = COL_GOLD_SUBTLE_FILL if is_active else COL_MATTE_ELEVATED
	btn.add_theme_stylebox_override(&"normal", _make_editorial_box(bg, COL_HAIRLINE_SUBTLE, accent if is_active else Color(0, 0, 0, 0), 2 if is_active else 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent if is_active else Color(0, 0, 0, 0), 2 if is_active else 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_box(COL_GOLD_SUBTLE_FILL, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_font_size_override(&"font_size", font_px)
	btn.add_theme_color_override(&"font_color", COL_OFF_WHITE)
	btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.992, 0.976, 1.0))
	btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_focus_color", COL_OFF_WHITE)


func _make_editorial_box(
	bg: Color,
	border: Color,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 8.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_editorial_panel_stylebox"):
		var res: Variant = tf.call(&"make_editorial_panel_stylebox", bg, border, left_accent, left_w, radius_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if left_w > 0 and left_accent.a > 0.005:
		sb.border_color = left_accent
		sb.border_width_left = maxi(left_w, 1)
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	elif border.a > 0.005:
		sb.border_color = border
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.corner_detail = 4
	sb.set_corner_radius_all(clampi(radius_px, 0, 8))
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb
