extends Control
## LEGACY SHIM — the old F2 "Graphics Preset" overlay is retired. Owner: Settings team.
##
## All video/graphics options now live in SETTINGS → VIDEO (ui/settings/tabs/VideoTab.gd).
## This script keeps the old public API so existing mounts keep working:
##   - TitleScreen / HUDController (standalone): open_menu()/toggle_menu()/F2 open the shared
##     Settings menu on the VIDEO tab via `Settings.open_menu()`; `visible` mirrors "open".
##   - MenusOverlay pause column (embedded_mode = true): a compact quick-preset card with live
##     telemetry and an "Open Video Settings" button.
## Preset changes go through `Settings.set_value("video", "preset", ...)` so they persist.
##
## Public API (unchanged): signals preset_selected/menu_opened/menu_closed; vars handle_f2_hotkey,
## manage_pause_and_mouse, embedded_mode, telemetry_refresh_interval_sec; open_menu(), close_menu(),
## toggle_menu(), is_open(), select_preset(name), apply_recommended_preset(), refresh_telemetry(),
## get_telemetry_snapshot().

const PRESET_RTX_ULTRA: StringName = &"RTX_ULTRA"
const PRESET_HIGH: StringName = &"HIGH"
const PRESET_LAPTOP: StringName = &"LAPTOP"
const PRESET_ORDER: Array[StringName] = [&"RTX_ULTRA", &"HIGH", &"LAPTOP"]
const PRESET_LABELS: Dictionary = {&"RTX_ULTRA": "Ultra", &"HIGH": "High", &"LAPTOP": "Low (Laptop)"}

const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const BYTES_PER_MIB: float = 1048576.0
const VRAM_BUDGET_MB: float = 4096.0
const TARGET_FPS_ULTRA: float = 110.0

const COL_GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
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

var _settings_menu: Control = null
var _syncing_visibility: bool = false
var _peak_vram_mb: float = 0.0
var _telemetry_timer: float = 0.0
var _suspended_weapon_rig: WeakRef = null
var _prev_weapon_combat_enabled: bool = true
var _ui_built: bool = false
var _info_label: Label = null
var _status_label: Label = null
var _preset_buttons: Dictionary = {}  # StringName -> Button (&"auto" included)


func _init() -> void:
	name = "GraphicsMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	_ensure_input_actions()
	if embedded_mode:
		mouse_filter = Control.MOUSE_FILTER_PASS
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(480.0, 240.0)
		_build_embedded_ui()
		_set_visible_silent(true)
	else:
		# Standalone: draws nothing itself; never blocks clicks.
		set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		size = Vector2.ZERO
		_set_visible_silent(false)
	_connect_event_bus()
	refresh_telemetry()


func _exit_tree() -> void:
	_restore_player_combat()
	_disconnect_event_bus()


func _notification(what: int) -> void:
	# Legacy callers toggle `visible` directly (TitleScreen fallback paths): mirror into the menu.
	if what != NOTIFICATION_VISIBILITY_CHANGED or _syncing_visibility or embedded_mode or not is_inside_tree():
		return
	if visible and not is_open():
		open_menu.call_deferred()
	elif not visible and is_open():
		close_menu.call_deferred()


func _process(delta: float) -> void:
	if not embedded_mode or not is_visible_in_tree():
		return
	_telemetry_timer += delta
	if _telemetry_timer >= maxf(0.05, telemetry_refresh_interval_sec):
		_telemetry_timer = 0.0
		refresh_telemetry()


func _unhandled_input(event: InputEvent) -> void:
	if embedded_mode or not handle_f2_hotkey or event == null or not is_inside_tree():
		return
	if not event.is_pressed() or event.is_echo():
		return
	var is_f2: bool = (
		(InputMap.has_action(&"graphics_menu") and event.is_action_pressed(&"graphics_menu"))
		or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_F2)
	)
	if is_f2:
		toggle_menu()
		get_viewport().set_input_as_handled()


# ==============================================================================
# Public API
# ==============================================================================

func open_menu() -> void:
	if embedded_mode:
		_set_visible_silent(true)
		refresh_telemetry()
		menu_opened.emit()
		return
	var menu: Control = _open_settings_video()
	if menu == null:
		_set_visible_silent(false)
		return
	_set_visible_silent(true)
	if not _is_title_screen_active():
		_suspend_player_combat()
	menu_opened.emit()


func close_menu() -> void:
	if embedded_mode:
		return
	if is_open():
		var st: Node = _settings_node()
		if st != null and st.has_method(&"close_menu") and st.call(&"get_menu") == _settings_menu:
			st.call(&"close_menu")  # emits closed -> _on_settings_menu_closed
		elif is_instance_valid(_settings_menu) and _settings_menu.has_method(&"close"):
			_settings_menu.call(&"close")
		if is_open():
			_on_settings_menu_closed()
		return
	if visible:
		_set_visible_silent(false)
		_restore_player_combat()
		menu_closed.emit()


func toggle_menu() -> void:
	if embedded_mode:
		return
	if is_open():
		close_menu()
	else:
		open_menu()


func is_open() -> bool:
	if embedded_mode:
		return visible
	return is_instance_valid(_settings_menu) and _settings_menu.is_inside_tree() and not _settings_menu.is_queued_for_deletion()


## Accepts a preset name (StringName/String, case-insensitive) or a
## GraphicsPresetManager.Preset int.
func select_preset(preset_name: Variant) -> bool:
	if preset_name is int:
		var gpm_i: Node = _graphics_preset_manager()
		if gpm_i != null and gpm_i.has_method(&"get_preset_name"):
			preset_name = gpm_i.call(&"get_preset_name", int(preset_name))
		else:
			var fallback: Array = [&"RTX_ULTRA", &"HIGH", &"LAPTOP"]
			preset_name = fallback[int(preset_name)] if int(preset_name) >= 0 and int(preset_name) < 3 else &""
	var canonical: StringName = _normalize_preset_name(StringName(str(preset_name)))
	if canonical == &"":
		_set_status("Unsupported graphics preset: %s" % String(preset_name), COL_CRIMSON)
		return false
	var st: Node = _settings_node()
	if st != null and st.has_method(&"set_value"):
		st.call(&"set_value", "video", "preset", String(canonical))
	var gpm: Node = _graphics_preset_manager()
	if gpm != null and StringName(str(gpm.get(&"current_preset_name"))) != canonical:
		if gpm.has_method(&"set_preset"):
			gpm.call(&"set_preset", canonical)
	var applied: bool = gpm == null or StringName(str(gpm.get(&"current_preset_name"))) == canonical
	if gpm == null and st == null:
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"set_graphics_preset"):
			gs.call(&"set_graphics_preset", canonical)
		else:
			applied = false
	if applied:
		_set_status("Graphics quality: %s" % _friendly(canonical), COL_GOLD_MATTE)
		preset_selected.emit(canonical)
	else:
		_set_status("Failed to apply preset %s." % String(canonical), COL_CRIMSON)
	_refresh_embedded()
	return applied


## "Auto-detect": stores preset = auto so the recommended preset follows the hardware.
func apply_recommended_preset() -> bool:
	var rec: StringName = _get_recommended_preset_name()
	var st: Node = _settings_node()
	if st != null and st.has_method(&"set_value"):
		st.call(&"set_value", "video", "preset", "auto")
		var gpm: Node = _graphics_preset_manager()
		if gpm != null and StringName(str(gpm.get(&"current_preset_name"))) != rec and gpm.has_method(&"set_preset"):
			gpm.call(&"set_preset", rec)
		_set_status("Auto quality: %s" % _friendly(rec), COL_SAGE_OK)
		preset_selected.emit(rec)
		_refresh_embedded()
		return true
	return select_preset(rec)


func refresh_telemetry() -> void:
	var snap: Dictionary = get_telemetry_snapshot()
	if not _ui_built or _info_label == null:
		return
	var stored: String = _stored_preset()
	var active: StringName = StringName(str(snap.get("preset", PRESET_HIGH)))
	var mode_txt: String = ("Auto → %s" % _friendly(active)) if stored == "auto" else _friendly(active)
	_info_label.text = "Quality: %s   ·   %s\n%.0f FPS   ·   VRAM %.0f MB" % [
		mode_txt, str(snap.get("adapter_name", "")), float(snap.get("fps", 0.0)), float(snap.get("vram_used_mb", 0.0))]
	_refresh_embedded()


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
	if not is_finite(fps) or fps < 0.0:
		fps = 0.0
	var vram_b: float = maxf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)))
	var tex_b: float = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var buf_b: float = Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
	var vram_mb: float = maxf(0.0, vram_b / BYTES_PER_MIB) if is_finite(vram_b) else 0.0
	_peak_vram_mb = maxf(_peak_vram_mb, vram_mb)
	var dc: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var pr: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	return {
		"adapter_name": adapter,
		"is_headless": is_headless,
		"fps": fps,
		"vram_used_mb": vram_mb,
		"vram_peak_mb": _peak_vram_mb,
		"vram_budget_mb": VRAM_BUDGET_MB,
		"texture_mem_mb": maxf(0.0, tex_b / BYTES_PER_MIB) if is_finite(tex_b) else 0.0,
		"buffer_mem_mb": maxf(0.0, buf_b / BYTES_PER_MIB) if is_finite(buf_b) else 0.0,
		"draw_calls": maxi(0, int(dc)) if is_finite(dc) else 0,
		"primitives": maxi(0, int(pr)) if is_finite(pr) else 0,
		"preset": _get_active_preset_name(),
	}


## The Settings menu this shim opened (null when closed). For tests.
func get_settings_menu() -> Control:
	return _settings_menu if is_open() else null


# ==============================================================================
# Settings menu bridge
# ==============================================================================

func _settings_node() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Settings")


func _open_settings_video() -> Control:
	var st: Node = _settings_node()
	if st == null or not st.has_method(&"open_menu"):
		push_warning("GraphicsMenu: /root/Settings unavailable; cannot open video settings")
		return null
	var m: Variant = st.call(&"open_menu", null)
	if not (m is Control):
		return null
	var menu: Control = m
	if menu.has_method(&"open_tab"):
		menu.call(&"open_tab", &"video")
	if menu != _settings_menu:
		_settings_menu = menu
		var cb := Callable(self, &"_on_settings_menu_closed")
		if menu.has_signal(&"closed") and not menu.is_connected(&"closed", cb):
			menu.connect(&"closed", cb)
		if not menu.tree_exiting.is_connected(cb):
			menu.tree_exiting.connect(cb)
	return menu


func _on_settings_menu_closed() -> void:
	if _settings_menu == null:
		return
	var m: Control = _settings_menu
	_settings_menu = null
	if is_instance_valid(m):
		var cb := Callable(self, &"_on_settings_menu_closed")
		if m.has_signal(&"closed") and m.is_connected(&"closed", cb):
			m.disconnect(&"closed", cb)
		if m.tree_exiting.is_connected(cb):
			m.tree_exiting.disconnect(cb)
	_restore_player_combat()
	if not embedded_mode:
		_set_visible_silent(false)
	menu_closed.emit()


func _set_visible_silent(v: bool) -> void:
	_syncing_visibility = true
	visible = v
	_syncing_visibility = false


# ==============================================================================
# Embedded (pause menu) card
# ==============================================================================

func _build_embedded_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	var panel := PanelContainer.new()
	panel.name = "EmbeddedCard"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.067, 0.086, 0.78)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override(&"panel", sb)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 12)
	panel.add_child(vb)
	var title := Label.new()
	title.text = "GRAPHICS QUALITY"
	title.add_theme_font_size_override(&"font_size", 18)
	title.add_theme_color_override(&"font_color", COL_GOLD_MATTE)
	vb.add_child(title)
	_info_label = Label.new()
	_info_label.name = "InfoLabel"
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.add_theme_font_size_override(&"font_size", 14)
	_info_label.add_theme_color_override(&"font_color", COL_OFF_WHITE)
	vb.add_child(_info_label)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 8)
	grid.add_theme_constant_override(&"v_separation", 8)
	vb.add_child(grid)
	var ids: Array[StringName] = [&"auto"]
	ids.append_array(_all_preset_names())
	for pid: StringName in ids:
		var b := Button.new()
		b.name = "Preset_%s" % String(pid)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override(&"font_size", 14)
		b.text = ("Auto (%s)" % _friendly(_get_recommended_preset_name())) if pid == &"auto" else _friendly(pid)
		var id: StringName = pid
		b.pressed.connect(func() -> void:
			if id == &"auto":
				apply_recommended_preset()
			else:
				select_preset(id))
		grid.add_child(b)
		_preset_buttons[pid] = b
	var open_btn := Button.new()
	open_btn.name = "OpenVideoSettings"
	open_btn.text = "All Video Settings…"
	open_btn.focus_mode = Control.FOCUS_ALL
	open_btn.custom_minimum_size = Vector2(0, 44)
	open_btn.add_theme_font_size_override(&"font_size", 15)
	open_btn.add_theme_color_override(&"font_color", COL_GOLD_MATTE)
	open_btn.pressed.connect(func() -> void: _open_settings_video())
	vb.add_child(open_btn)
	var hint := Label.new()
	hint.text = "Display mode, resolution, FOV, render scale and brightness are in Settings → Video."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override(&"font_size", 12)
	hint.add_theme_color_override(&"font_color", COL_SLATE_MUTED)
	vb.add_child(hint)
	_status_label = Label.new()
	_status_label.add_theme_font_size_override(&"font_size", 12)
	_status_label.add_theme_color_override(&"font_color", COL_SAGE_OK)
	vb.add_child(_status_label)


func _refresh_embedded() -> void:
	if not _ui_built:
		return
	var stored: String = _stored_preset()
	var active: StringName = _get_active_preset_name()
	for pid: Variant in _preset_buttons.keys():
		var b: Button = _preset_buttons[pid]
		var on: bool = (stored == "auto") if pid == &"auto" else (stored != "auto" and pid == active)
		b.set_pressed_no_signal(on)
		b.add_theme_color_override(&"font_color", COL_GOLD_MATTE if on else COL_OFF_WHITE)


func _set_status(msg: String, color: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override(&"font_color", color)


# ==============================================================================
# Helpers
# ==============================================================================

func _all_preset_names() -> Array[StringName]:
	var gpm: Node = _graphics_preset_manager()
	var out: Array[StringName] = []
	if gpm != null and gpm.has_method(&"get_all_preset_names"):
		for n: Variant in gpm.call(&"get_all_preset_names"):
			out.append(StringName(str(n)))
	if out.is_empty():
		out.assign(PRESET_ORDER)
	return out


func _friendly(pid: StringName) -> String:
	return String(PRESET_LABELS.get(pid, String(pid).capitalize()))


func _stored_preset() -> String:
	var st: Node = _settings_node()
	if st != null and st.has_method(&"get_value"):
		return String(st.call(&"get_value", "video", "preset", "auto"))
	return ""


func _normalize_preset_name(raw: StringName) -> StringName:
	var upper: String = String(raw).strip_edges().to_upper()
	for n: StringName in _all_preset_names():
		if String(n).to_upper() == upper:
			return n
	return &""


func _get_active_preset_name() -> StringName:
	var gpm: Node = _graphics_preset_manager()
	if gpm != null:
		var cur: Variant = gpm.get(&"current_preset_name")
		if cur != null and str(cur) != "":
			return StringName(str(cur))
	var gs: Node = _game_state()
	if gs != null:
		var gsp: Variant = gs.get(&"graphics_preset")
		if gsp != null and str(gsp) != "":
			return StringName(str(gsp))
	return PRESET_HIGH


func _get_recommended_preset_name() -> StringName:
	var gpm: Node = _graphics_preset_manager()
	if gpm != null and gpm.has_method(&"detect_recommended_preset_name"):
		var rec: Variant = gpm.call(&"detect_recommended_preset_name")
		if rec != null and str(rec) != "":
			return StringName(str(rec))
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
	return scr is Script and (scr as Script).resource_path.ends_with("TitleScreen.gd")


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
	if is_instance_valid(rig_var) and rig_var is Node and (rig_var as Node).has_method(&"set_combat_enabled"):
		(rig_var as Node).call(&"set_combat_enabled", restore_flag)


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


func _on_graphics_preset_changed(_preset_name: Variant = null) -> void:
	refresh_telemetry()


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/GameState")


func _graphics_preset_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/GraphicsPresetManager")
