class_name MinigameModalBase
extends Control
## Shared AAA Diegetic Modal Foundation for Playable UI Minigames (M_CONTENT_NPCS).
## Mounts inside HUDRoot/OverlaySlot (PRESET_FULL_RECT, z_index = 30, visible = false)
## and works standalone via .new() under headless/Dummy drivers.
## Pure analytic-SDF chamfered smoked glass via dynamic UIThemeFactory.gd (0 screen-copy shaders).

const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"
const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const BLOCKING_MODAL_GROUP: StringName = &"blocking_ui_modal"

# Frozen Purdue Academic Noir x Tactical Cyberpunk Semantic Palette
const COL_SCRIM: Color = Color(0.012, 0.020, 0.034, 0.78)
const COL_GLASS_TOP: Color = Color(0.039, 0.063, 0.094, 0.90)
const COL_GLASS_BOT: Color = Color(0.020, 0.031, 0.051, 0.95)
const COL_SURFACE_WELL: Color = Color(0.051, 0.078, 0.122, 0.94)
const COL_SURFACE_DEEP: Color = Color(0.028, 0.044, 0.072, 0.96)
const COL_GOLD_PURDUE: Color = Color(0.847, 0.710, 0.416, 1.00)
const COL_GOLD_BRIGHT: Color = Color(0.941, 0.769, 0.318, 1.00)
const COL_GOLD_DIM: Color = Color(0.420, 0.353, 0.212, 0.88)
const COL_CYAN: Color = Color(0.306, 0.886, 1.000, 1.00)
const COL_CRIMSON: Color = Color(1.000, 0.231, 0.306, 1.00)
const COL_EMERALD: Color = Color(0.235, 0.878, 0.608, 1.00)
const COL_AMBER: Color = Color(0.965, 0.659, 0.220, 1.00)
const COL_SILVER: Color = Color(0.835, 0.875, 0.935, 1.00)
const COL_BRONZE: Color = Color(0.820, 0.545, 0.310, 1.00)
const COL_TEXT_PRIMARY: Color = Color(0.957, 0.949, 0.925, 1.00)
const COL_TEXT_MUTED: Color = Color(0.561, 0.608, 0.682, 1.00)

signal minigame_opened(minigame_id: StringName)
signal minigame_completed(minigame_id: StringName, score: int, medal: String, reward_grit: int, metadata: Dictionary)
signal minigame_closed(minigame_id: StringName)

static var _global_open_seq: int = 0

var minigame_id: StringName = &"minigame_base"
var _accent_color: Color = COL_GOLD_BRIGHT
var _paused_by_self: bool = false
var _ui_built: bool = false
var _showcase_mode: bool = false
var _modal_open_order: int = 0
var _tf: GDScript = null

var _scrim: ColorRect = null
var _center_frame: CenterContainer = null
var _main_card: PanelContainer = null
var _card_vbox: VBoxContainer = null


func _init() -> void:
	name = "MinigameModalBase"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 30
	visible = false


func _ready() -> void:
	_ensure_input_actions()
	if not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)
	visible = false
	_sync_viewport_layout()

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.connect(_sync_viewport_layout)

	if not _ui_built:
		_build_shell()
		_build_content(_card_vbox)


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)

	var was_open: bool = visible or _paused_by_self
	visible = false
	_showcase_mode = false
	if was_open:
		_restore_pause_and_mouse_on_close(true)


func _input(event: InputEvent) -> void:
	if not visible or event == null or not is_inside_tree():
		return
	if not _is_topmost_visible_modal():
		return
	if not event.is_pressed() or event.is_echo():
		return

	var is_esc: bool = (
		(InputMap.has_action(&"pause_menu") and event.is_action_pressed(&"pause_menu"))
		or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE)
	)
	if is_esc:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
		var vp_esc: Viewport = get_viewport()
		if vp_esc != null:
			vp_esc.set_input_as_handled()
		return

	if _on_modal_input(event):
		var vp_sub: Viewport = get_viewport()
		if vp_sub != null:
			vp_sub.set_input_as_handled()


# ==============================================================================
# Standard Virtual & Public Modal Interface
# ==============================================================================

func open_modal(pause_tree: bool = true) -> void:
	if not _ui_built:
		_build_shell()
		_build_content(_card_vbox)
	if is_inside_tree() and not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)

	_close_hud_full_map()
	_global_open_seq += 1
	_modal_open_order = _global_open_seq
	visible = true
	_sync_viewport_layout()

	if pause_tree and is_inside_tree() and get_tree() != null:
		if not get_tree().paused:
			get_tree().paused = true
			_paused_by_self = true
	if not _is_headless():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	minigame_opened.emit(minigame_id)


func close_modal() -> void:
	var was_open: bool = visible or _paused_by_self
	visible = false
	_showcase_mode = false
	_on_modal_closed()
	_restore_pause_and_mouse_on_close(false)
	if was_open:
		minigame_closed.emit(minigame_id)


func open_minigame(config: Dictionary = {}) -> void:
	var should_pause: bool = bool(config.get("pause_tree", true))
	_showcase_mode = false
	open_modal(should_pause)


func is_open() -> bool:
	return visible


func get_state_snapshot() -> Dictionary:
	return {
		"minigame_id": minigame_id,
		"is_open": visible,
		"showcase_mode": _showcase_mode,
		"paused_by_self": _paused_by_self,
	}


func stage_showcase_state() -> void:
	_showcase_mode = true
	open_modal(false)


func get_modal_open_order() -> int:
	return _modal_open_order


# ==============================================================================
# Subclass Hooks
# ==============================================================================

func _build_content(_root_vbox: VBoxContainer) -> void:
	pass


func _on_modal_input(_event: InputEvent) -> bool:
	return false


func _on_modal_closed() -> void:
	pass


func _get_card_size_for_viewport(vp_size: Vector2) -> Vector2:
	var w: float = clampf(vp_size.x * 0.62, 760.0, 1180.0)
	var h: float = clampf(vp_size.y * 0.72, 540.0, 800.0)
	return Vector2(w, h)


# ==============================================================================
# Shell Layout & Pause / Focus Hygiene
# ==============================================================================

func _build_shell() -> void:
	_ui_built = true
	_scrim = ColorRect.new()
	_scrim.name = "ModalScrim"
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = COL_SCRIM
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scrim)

	_center_frame = CenterContainer.new()
	_center_frame.name = "CenterFrame"
	_center_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center_frame)

	_main_card = PanelContainer.new()
	_main_card.name = "MainCard"
	_main_card.custom_minimum_size = Vector2(960.0, 640.0)
	_main_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_glass_panel(_main_card, _accent_color, {
		"chamfer_tl": 18.0,
		"chamfer_tr": 6.0,
		"chamfer_bl": 6.0,
		"chamfer_br": 18.0,
		"border_color": Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.88),
		"bg_top_color": COL_GLASS_TOP,
		"bg_bottom_color": COL_GLASS_BOT,
		"border_thickness": 1.4,
		"bracket_length": 20.0,
		"top_accent_width": 0.36,
		"scanline_strength": 0.028,
		"glow_intensity": 0.28,
		"pad_left": 24.0,
		"pad_right": 24.0,
		"pad_top": 20.0,
		"pad_bottom": 20.0,
	})
	_center_frame.add_child(_main_card)

	_card_vbox = VBoxContainer.new()
	_card_vbox.name = "CardBody"
	_card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_vbox.add_theme_constant_override("separation", 12)
	_main_card.add_child(_card_vbox)


func _sync_viewport_layout() -> void:
	if not is_inside_tree():
		return
	var p: Node = get_parent()
	var vp_rect: Rect2 = get_viewport_rect()
	if p == null or not (p is Control):
		if vp_rect.size.x > 0.0 and vp_rect.size.y > 0.0:
			set_anchors_preset(Control.PRESET_TOP_LEFT)
			position = Vector2.ZERO
			size = vp_rect.size
	if _main_card != null and vp_rect.size.x > 0.0 and vp_rect.size.y > 0.0:
		_main_card.custom_minimum_size = _get_card_size_for_viewport(vp_rect.size)


func assume_pause_ownership() -> void:
	_paused_by_self = true


func _find_other_visible_pause_owner() -> Node:
	if not is_inside_tree() or get_tree() == null:
		return null
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if is_ancestor_of(node):
			continue
		if not node.has_method(&"assume_pause_ownership"):
			continue
		if node is CanvasItem and (node as CanvasItem).visible:
			return node
	return null


func _restore_pause_and_mouse_on_close(exiting: bool) -> void:
	if _paused_by_self:
		_paused_by_self = false
		var next_owner: Node = _find_other_visible_pause_owner()
		if next_owner != null:
			next_owner.call(&"assume_pause_ownership")
		elif is_inside_tree() and get_tree() != null:
			get_tree().paused = false

	var has_sibling: bool = _has_other_visible_blocking_modal()
	if not has_sibling:
		if not exiting and not _is_headless() and not _is_title_screen_active():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		# Keep mouse visible for the underlying modal (e.g. MenusOverlay / GraphicsMenu)
		if not exiting and not _is_headless():
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if not exiting:
			_refresh_underlying_menus_overlay()


func _has_other_visible_blocking_modal() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return false
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node is CanvasItem and (node as CanvasItem).visible:
			return true
	# Also check sibling MenusOverlay / GraphicsMenu by parent lookup if group not yet added
	var p: Node = get_parent()
	if p != null and is_instance_valid(p):
		for sib: Node in p.get_children():
			if sib == self or not is_instance_valid(sib) or sib.is_queued_for_deletion():
				continue
			if sib is CanvasItem and (sib as CanvasItem).visible:
				if sib.has_method(&"is_any_open") or sib.name == "MenusOverlay" or sib.name == "GraphicsMenu":
					return true
	return false


func _is_topmost_visible_modal() -> bool:
	if not is_inside_tree() or get_tree() == null:
		return visible
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node):
			continue
		if not (node is CanvasItem) or not (node as CanvasItem).visible:
			continue
		var other_z: int = (node as CanvasItem).z_index
		if other_z > z_index:
			return false
		if other_z == z_index and node.has_method(&"get_modal_open_order"):
			if int(node.call(&"get_modal_open_order")) > _modal_open_order:
				return false
	return true


func _refresh_underlying_menus_overlay() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	for node: Node in get_tree().get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if node == self or not is_instance_valid(node):
			continue
		if node is CanvasItem and (node as CanvasItem).visible:
			if node.has_method(&"refresh_activities"):
				node.call(&"refresh_activities")
				return
	var p: Node = get_parent()
	if p != null and is_instance_valid(p):
		for sib: Node in p.get_children():
			if sib != self and is_instance_valid(sib) and sib is CanvasItem and (sib as CanvasItem).visible:
				if sib.has_method(&"refresh_activities"):
					sib.call(&"refresh_activities")
					return


func _close_hud_full_map() -> void:
	if not is_inside_tree():
		return
	var cur: Node = get_parent()
	while cur != null and is_instance_valid(cur):
		if cur.has_method(&"is_full_map_open") and cur.has_method(&"set_full_map"):
			if bool(cur.call(&"is_full_map_open")):
				cur.call(&"set_full_map", false)
			return
		cur = cur.get_parent()


func _notify_hud_refresh() -> void:
	if not is_inside_tree():
		return
	var cur: Node = get_parent()
	while cur != null and is_instance_valid(cur):
		if cur.has_method(&"refresh_from_gamestate"):
			cur.call(&"refresh_from_gamestate")
			return
		cur = cur.get_parent()


# ==============================================================================
# Audio & Reward Commit Helpers
# ==============================================================================

func _play_sfx(patch_id: StringName, vol_db: float = -4.0, pitch: float = 1.0) -> void:
	if _showcase_mode or not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		var safe_db: float = clampf(vol_db, -36.0, 6.0) if is_finite(vol_db) else -4.0
		var safe_pitch: float = clampf(pitch, 0.5, 2.0) if is_finite(pitch) else 1.0
		synth.call(&"play_sfx", patch_id, safe_db, safe_pitch)


func _commit_minigame_result(
	mg_id: StringName,
	score: int,
	medal: String,
	won: bool,
	reward_grit: int,
	streak: int = 0,
	extra: Dictionary = {}
) -> Dictionary:
	var safe_score: int = maxi(0, score)
	var safe_grit: int = maxi(0, reward_grit)
	var safe_streak: int = maxi(0, streak)
	var safe_medal: String = medal.to_lower()
	if safe_medal != "gold" and safe_medal != "silver" and safe_medal != "bronze":
		safe_medal = "none"

	var record: Dictionary = {
		"best_score": safe_score,
		"best_medal": safe_medal,
		"plays": 1,
		"wins": 1 if won else 0,
		"best_streak": safe_streak,
	}

	var gs: Node = _game_state()
	if gs != null:
		if gs.has_method(&"record_minigame_result"):
			var argc: int = _get_method_arg_count(gs, &"record_minigame_result")
			var res: Variant = null
			if argc >= 6:
				res = gs.call(&"record_minigame_result", mg_id, safe_score, safe_medal, won, safe_streak, extra)
			elif argc == 5:
				res = gs.call(&"record_minigame_result", mg_id, safe_score, safe_medal, won, safe_streak)
			else:
				res = gs.call(&"record_minigame_result", mg_id, safe_score, safe_medal, won)
			if res is Dictionary:
				record = (res as Dictionary).duplicate(true)
		if safe_grit > 0 and gs.has_method(&"add_grit_tokens"):
			gs.call(&"add_grit_tokens", safe_grit)

	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"minigame_completed"):
		bus.emit_signal(&"minigame_completed", mg_id, safe_score, safe_medal, safe_grit)

	_notify_hud_refresh()
	var payload: Dictionary = extra.duplicate(true)
	payload["won"] = won
	payload["streak"] = safe_streak
	payload["record"] = record
	minigame_completed.emit(mg_id, safe_score, safe_medal, safe_grit, payload)
	return record


# ==============================================================================
# Dynamic UIThemeFactory Styling Helpers (Zero Parse-Time Coupling)
# ==============================================================================

func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(UI_THEME_FACTORY_PATH) as GDScript
	return _tf


func _get_theme_font(role: StringName) -> Font:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"get_font"):
		var f: Variant = tf.call(&"get_font", role)
		if f is Font:
			return f as Font
	return ThemeDB.fallback_font


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		tf.call(&"apply_glass_panel", panel, accent, opts)
		return
	var pad_l: float = float(opts.get("pad_left", opts.get("pad_h", 16.0)))
	var pad_r: float = float(opts.get("pad_right", opts.get("pad_h", 16.0)))
	var pad_t: float = float(opts.get("pad_top", opts.get("pad_v", 14.0)))
	var pad_b: float = float(opts.get("pad_bottom", opts.get("pad_v", 14.0)))
	var border_col: Color = opts.get("border_color", accent) as Color if opts.get("border_color", null) is Color else accent
	var bg_col: Color = opts.get("bg_bottom_color", COL_GLASS_BOT) as Color if opts.get("bg_bottom_color", null) is Color else COL_GLASS_BOT
	var chamfer_px: int = int(opts.get("chamfer_tl", 10.0))
	var sb: StyleBoxFlat = _make_chamfered_stylebox(bg_col, border_col, 1, 3, chamfer_px, pad_l, pad_t)
	sb.content_margin_left = pad_l
	sb.content_margin_right = pad_r
	sb.content_margin_top = pad_t
	sb.content_margin_bottom = pad_b
	panel.add_theme_stylebox_override(&"panel", sb)


func _update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.80, pulse_speed: float = -1.0) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"update_glass_accent"):
		tf.call(&"update_glass_accent", panel, accent, border_alpha, pulse_speed)


func _style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", maxi(font_px, 1))
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
		lbl.add_theme_constant_override(&"shadow_offset_x", 1)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
		lbl.add_theme_constant_override(&"shadow_outline_size", 2)


func _style_button(
	btn: Button,
	accent: Color = COL_GOLD_PURDUE,
	is_active: bool = false,
	is_disabled_style: bool = false,
	font_px: int = 14
) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, is_active, is_disabled_style, font_px)
		return
	var bg: Color = Color(0.039, 0.055, 0.082, 0.65) if is_disabled_style else (Color(0.118, 0.098, 0.059, 0.96) if is_active else COL_SURFACE_WELL)
	var border: Color = COL_GOLD_DIM if is_disabled_style else (accent if is_active else Color(accent.r, accent.g, accent.b, 0.60))
	var left_w: int = 2 if is_disabled_style else (4 if is_active else 3)
	btn.add_theme_stylebox_override(&"normal", _make_chamfered_stylebox(bg, border, 1, left_w, 6, 12.0, 7.0))
	btn.add_theme_stylebox_override(&"hover", _make_chamfered_stylebox(Color(0.086, 0.118, 0.165, 0.96), accent, 1, 4, 6, 12.0, 7.0))
	btn.add_theme_stylebox_override(&"pressed", _make_chamfered_stylebox(Color(0.125, 0.105, 0.065, 0.98), accent.lightened(0.18), 1, 4, 6, 12.0, 7.0))
	btn.add_theme_stylebox_override(&"focus", _make_chamfered_stylebox(Color(0.086, 0.118, 0.165, 0.96), COL_GOLD_BRIGHT, 2, 4, 6, 12.0, 7.0))
	btn.add_theme_stylebox_override(&"disabled", _make_chamfered_stylebox(Color(0.039, 0.055, 0.082, 0.65), COL_GOLD_DIM, 1, 2, 6, 12.0, 7.0))
	btn.add_theme_font_size_override(&"font_size", maxi(font_px, 1))
	btn.add_theme_color_override(&"font_color", COL_TEXT_MUTED if is_disabled_style else (accent.lightened(0.24) if is_active else COL_TEXT_PRIMARY))
	btn.add_theme_color_override(&"font_hover_color", accent.lightened(0.32))
	btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	btn.add_theme_color_override(&"font_disabled_color", Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.62))


func _style_progress_bar(bar: ProgressBar, fill_col: Color, bg_col: Color = COL_SURFACE_WELL, chamfer_px: int = 3) -> void:
	if bar == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_progress_bar"):
		tf.call(&"style_progress_bar", bar, fill_col, bg_col, chamfer_px)
		return
	bar.show_percentage = false
	bar.add_theme_stylebox_override(&"background", _make_chamfered_stylebox(bg_col, Color(fill_col.r, fill_col.g, fill_col.b, 0.34), 1, 1, chamfer_px, 0.0, 0.0))
	bar.add_theme_stylebox_override(&"fill", _make_chamfered_stylebox(fill_col, fill_col.lightened(0.26), 0, 0, chamfer_px, 0.0, 0.0))


func _make_chamfered_stylebox(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 2,
	chamfer_px: int = 6,
	pad_h: float = 10.0,
	pad_v: float = 6.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_chamfered_stylebox"):
		var res: Variant = tf.call(&"make_chamfered_stylebox", bg, border, border_w, left_w, chamfer_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = maxi(left_w, 0)
	sb.border_width_top = maxi(border_w, 0)
	sb.border_width_right = maxi(border_w, 0)
	sb.border_width_bottom = maxi(border_w, 0)
	sb.corner_detail = 1
	var c: int = maxi(chamfer_px, 0)
	var sub_c: int = mini(c, maxi(int(c / 2), 2)) if c > 0 else 0
	sb.corner_radius_top_left = c
	sb.corner_radius_top_right = sub_c
	sb.corner_radius_bottom_left = sub_c
	sb.corner_radius_bottom_right = c
	sb.anti_aliasing = true
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _make_accent_divider(node_name: String, primary: Color, secondary: Color) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.name = node_name
	bar.add_theme_constant_override("separation", 4)
	bar.custom_minimum_size = Vector2(0.0, 2.0)

	var main_rail := ColorRect.new()
	main_rail.name = "PrimaryRail"
	main_rail.custom_minimum_size = Vector2(0.0, 2.0)
	main_rail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_rail.color = primary
	bar.add_child(main_rail)

	var tip := ColorRect.new()
	tip.name = "AccentTip"
	tip.custom_minimum_size = Vector2(56.0, 2.0)
	tip.color = secondary
	bar.add_child(tip)
	return bar


func _format_int_commas(value: int) -> String:
	var sign_str: String = "-" if value < 0 else ""
	var digits: String = str(absi(value))
	var out: String = ""
	var n: int = digits.length()
	for i: int in range(n):
		if i > 0 and ((n - i) % 3) == 0:
			out += ","
		out += digits[i]
	return sign_str + out


func _medal_color(medal: String) -> Color:
	match medal.to_lower():
		"gold":
			return COL_GOLD_BRIGHT
		"silver":
			return COL_SILVER
		"bronze":
			return COL_BRONZE
		_:
			return COL_TEXT_MUTED


# ==============================================================================
# Safe Autoload & Environment Accessors
# ==============================================================================

func _ensure_input_actions() -> void:
	if ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		var scr: Resource = ResourceLoader.load(INPUT_BOOTSTRAP_PATH)
		if scr != null and scr.has_method(&"ensure_actions"):
			scr.call(&"ensure_actions")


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


func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	if obj == null:
		return 0
	for m: Dictionary in obj.get_method_list():
		if StringName(str(m.get("name", ""))) == method_name:
			var args: Variant = m.get("args", [])
			if args is Array:
				return (args as Array).size()
	return 0


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")
