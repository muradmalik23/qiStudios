class_name CutsceneOverlay
extends CanvasLayer
## Editorial Cinema Cutscene Overlay (Control x GTA VI) for Protocol: Boilermaker.
## Renders smooth animated 11% matte letterbox bars, a subtle cross-fade black curtain,
## top-left act/location banner, bottom-bar shot progress pips, a crisp bottom-center matte
## subtitle card with speaker accent strip and comm-frequency badge pill, a centered cinematic
## title / act / ending card with Purdue Gold hairline rule, and subtle [SPACE]/[ESC] controls hint.
## Strictly hidden (`visible = false`) when idle; zero middot violations; zero leaked Tweens.

const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

const LETTERBOX_TARGET_RATIO: float = 0.11
const LETTERBOX_OPEN_RATE: float = 9.0
const LETTERBOX_CLOSE_RATE: float = 12.0
const CONTENT_FADE_RATE: float = 10.0
const CURTAIN_FADE_RATE: float = 16.0
const SHOT_PIP_POOL_SIZE: int = 20

# Frozen Editorial Cinema Palette (Control x GTA VI)
const COL_CURTAIN: Color = Color(0.020, 0.024, 0.031, 1.00)
const COL_LETTERBOX: Color = Color(0.031, 0.039, 0.051, 0.98)
const COL_MATTE_CHARCOAL: Color = Color(0.043, 0.051, 0.063, 0.90)     # #0B0D10
const COL_TITLE_BACKDROP: Color = Color(0.043, 0.051, 0.063, 0.72)     # #0B0D10
const COL_COMM_BADGE_BG: Color = Color(0.075, 0.088, 0.110, 0.92)
const COL_HAIRLINE: Color = Color(1.000, 1.000, 1.000, 0.13)
const COL_OFF_WHITE: Color = Color(0.953, 0.941, 0.918, 1.00)          # #F3F0EA
const COL_WARM_SUB: Color = Color(0.847, 0.824, 0.776, 0.96)
const COL_SLATE_MUTED: Color = Color(0.608, 0.639, 0.686, 0.90)
const COL_PURDUE_GOLD: Color = Color(0.812, 0.655, 0.322, 1.00)        # #CFA752
const COL_CRIMSON: Color = Color(0.851, 0.282, 0.231, 1.00)            # #D9483B
const COL_SHADOW: Color = Color(0.012, 0.016, 0.024, 0.88)

const DEFAULT_CONTROLS_HINT: String = "[SPACE] Advance  ·  [ESC] Skip Cutscene"

var _tf_script: Script = null
var _ui_built: bool = false

var _active: bool = false
var _closing: bool = false
var _bar_ratio: float = 0.0
var _target_bar_ratio: float = 0.0
var _subtitle_alpha: float = 0.0
var _target_subtitle_alpha: float = 0.0
var _title_alpha: float = 0.0
var _target_title_alpha: float = 0.0

var _curtain_alpha: float = 0.0
var _target_curtain_alpha: float = 0.0
var _curtain_dip_hold_sec: float = 0.0
var _curtain_dip_active: bool = false

var _active_speaker: String = ""
var _active_raw_comm_badge: String = ""
var _active_speaker_accent: Color = COL_PURDUE_GOLD

var _root: Control = null
var _curtain_rect: ColorRect = null
var _top_bar: ColorRect = null
var _header_act_row: HBoxContainer = null
var _act_pip: ColorRect = null
var _act_banner_lbl: Label = null

var _bottom_bar: ColorRect = null
var _shot_counter_lbl: Label = null
var _pips_hbox: HBoxContainer = null
var _shot_pips: Array[ColorRect] = []
var _controls_hint_lbl: Label = null

var _subtitle_host: CenterContainer = null
var _subtitle_card: PanelContainer = null
var _subtitle_accent_bar: ColorRect = null
var _speaker_pip: ColorRect = null
var _speaker_lbl: Label = null
var _comm_badge_panel: PanelContainer = null
var _comm_badge_style: StyleBoxFlat = null
var _comm_freq_lbl: Label = null
var _subtitle_lbl: Label = null

var _title_host: CenterContainer = null
var _title_panel: PanelContainer = null
var _title_super_lbl: Label = null
var _title_main_lbl: Label = null
var _title_rule: ColorRect = null
var _title_sub_lbl: Label = null


func _init() -> void:
	layer = 95
	visible = false


func _ready() -> void:
	layer = 95
	visible = false
	_load_theme_factory()
	_build_ui()
	_apply_layout_state()


func _exit_tree() -> void:
	_active = false
	_closing = false
	_bar_ratio = 0.0
	_target_bar_ratio = 0.0
	_subtitle_alpha = 0.0
	_target_subtitle_alpha = 0.0
	_title_alpha = 0.0
	_target_title_alpha = 0.0
	_curtain_alpha = 0.0
	_target_curtain_alpha = 0.0
	_curtain_dip_hold_sec = 0.0
	_curtain_dip_active = false
	if is_instance_valid(_curtain_rect):
		_curtain_rect.visible = false
		_curtain_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_tf_script = null


func _process(delta: float) -> void:
	var has_curtain_motion: bool = _curtain_dip_active or absf(_curtain_alpha - _target_curtain_alpha) > 0.0005
	if not visible and not _active and not _closing and not has_curtain_motion:
		return
	if not is_finite(delta) or delta <= 0.0:
		return

	var dt: float = minf(delta, 0.1)
	var bar_rate: float = LETTERBOX_CLOSE_RATE if _closing else LETTERBOX_OPEN_RATE
	var bar_alpha: float = 1.0 - exp(-bar_rate * dt)
	var fade_alpha: float = 1.0 - exp(-CONTENT_FADE_RATE * dt)
	var curtain_step: float = 1.0 - exp(-CURTAIN_FADE_RATE * dt)

	_bar_ratio = lerpf(_bar_ratio, _target_bar_ratio, bar_alpha)
	if absf(_bar_ratio - _target_bar_ratio) < 0.0005:
		_bar_ratio = _target_bar_ratio

	_subtitle_alpha = lerpf(_subtitle_alpha, _target_subtitle_alpha, fade_alpha)
	if absf(_subtitle_alpha - _target_subtitle_alpha) < 0.002:
		_subtitle_alpha = _target_subtitle_alpha

	_title_alpha = lerpf(_title_alpha, _target_title_alpha, fade_alpha)
	if absf(_title_alpha - _target_title_alpha) < 0.002:
		_title_alpha = _target_title_alpha

	if _curtain_dip_active:
		if absf(_curtain_alpha - _target_curtain_alpha) > 0.0001:
			_curtain_alpha = lerpf(_curtain_alpha, _target_curtain_alpha, curtain_step)
			if absf(_curtain_alpha - _target_curtain_alpha) <= 0.02:
				_curtain_alpha = _target_curtain_alpha
				if _curtain_dip_hold_sec <= 0.0:
					_curtain_dip_active = false
					_target_curtain_alpha = 0.0
		else:
			_curtain_dip_hold_sec -= dt
			if _curtain_dip_hold_sec <= 0.0:
				_curtain_dip_hold_sec = 0.0
				_curtain_dip_active = false
				_target_curtain_alpha = 0.0
	else:
		_curtain_alpha = lerpf(_curtain_alpha, _target_curtain_alpha, curtain_step)
		if absf(_curtain_alpha - _target_curtain_alpha) < 0.002:
			_curtain_alpha = _target_curtain_alpha

	_apply_layout_state()

	if _closing and _bar_ratio <= 0.001 and _subtitle_alpha <= 0.005 and _title_alpha <= 0.005 and _curtain_alpha <= 0.005:
		_curtain_alpha = 0.0
		_closing = false
		_active = false
		_apply_layout_state()
		visible = false


# ==============================================================================
# Public Presentation API
# ==============================================================================

func show_cutscene(animate: bool = true) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()
	_active = true
	_closing = false
	visible = true
	_target_bar_ratio = LETTERBOX_TARGET_RATIO
	if not animate:
		_bar_ratio = LETTERBOX_TARGET_RATIO
	_apply_layout_state()


func hide_cutscene(immediate: bool = false) -> void:
	_active = false
	_target_bar_ratio = 0.0
	_target_subtitle_alpha = 0.0
	_target_title_alpha = 0.0
	_target_curtain_alpha = 0.0
	_curtain_dip_hold_sec = 0.0
	_curtain_dip_active = false
	if immediate or not is_inside_tree():
		_closing = false
		_bar_ratio = 0.0
		_subtitle_alpha = 0.0
		_title_alpha = 0.0
		_curtain_alpha = 0.0
		_apply_layout_state()
		visible = false
		return
	_closing = true


func set_curtain_alpha(target_a: float, immediate: bool = false) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()
	var safe_a: float = clampf(target_a, 0.0, 1.0) if is_finite(target_a) else 0.0
	_curtain_dip_active = false
	_curtain_dip_hold_sec = 0.0
	_target_curtain_alpha = safe_a
	if immediate:
		_curtain_alpha = _target_curtain_alpha
	_apply_layout_state()


func trigger_curtain_dip(peak_alpha: float = 0.92, hold_sec: float = 0.14) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()
	var safe_peak: float = clampf(peak_alpha, 0.0, 1.0) if is_finite(peak_alpha) else 0.92
	var safe_hold: float = maxf(0.0, hold_sec) if is_finite(hold_sec) else 0.14
	if safe_peak <= 0.004:
		_curtain_dip_active = false
		_curtain_dip_hold_sec = 0.0
		_target_curtain_alpha = 0.0
		_apply_layout_state()
		return
	_target_curtain_alpha = safe_peak
	_curtain_dip_hold_sec = safe_hold
	_curtain_dip_active = true
	_apply_layout_state()


func get_curtain_alpha() -> float:
	return _curtain_alpha


func set_shot_presentation(shot_data: Dictionary) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()

	var speaker: String = _sanitize_text(str(shot_data.get("speaker", "")).strip_edges())
	var subtitle: String = _sanitize_text(str(shot_data.get("subtitle", "")).strip_edges())
	var raw_comm_badge: String = str(shot_data.get("comm_badge", "")).strip_edges()
	var accent: Color = _resolve_safe_color(shot_data.get("speaker_accent", COL_PURDUE_GOLD), COL_PURDUE_GOLD)

	_active_speaker = speaker
	_active_raw_comm_badge = raw_comm_badge
	_active_speaker_accent = accent

	var title_super: String = _sanitize_text(str(shot_data.get("title_super", "")).strip_edges())
	var title_main: String = _sanitize_text(str(shot_data.get("title_main", "")).strip_edges())
	var title_sub: String = _sanitize_text(str(shot_data.get("title_sub", "")).strip_edges())

	var act_label: String = _sanitize_text(str(shot_data.get("act_label", "")).strip_edges()).to_upper()
	var location_tag: String = _sanitize_text(str(shot_data.get("location_tag", "")).strip_edges()).to_upper()
	var banner_parts: PackedStringArray = PackedStringArray()
	if not act_label.is_empty():
		banner_parts.append(act_label)
	if not location_tag.is_empty():
		banner_parts.append(location_tag)
	var banner_text: String = "  ·  ".join(banner_parts)
	if _act_banner_lbl != null:
		_act_banner_lbl.text = banner_text
	if _header_act_row != null:
		_header_act_row.visible = not banner_text.is_empty()

	var shot_idx: int = maxi(0, _safe_int(shot_data.get("shot_index", 0), 0))
	var shot_count: int = maxi(1, _safe_int(shot_data.get("shot_count", 1), 1))

	if _shot_counter_lbl != null:
		_shot_counter_lbl.text = "SHOT %02d  ·  %02d" % [shot_idx + 1, shot_count]
	_update_shot_pips(shot_idx, shot_count)

	_apply_speaker_and_subtitle(speaker, subtitle, raw_comm_badge, accent, 0.25)

	var has_title: bool = (not title_main.is_empty()) or (not title_super.is_empty())
	if has_title:
		if _title_super_lbl != null:
			_title_super_lbl.text = title_super.to_upper()
			_title_super_lbl.visible = not title_super.is_empty()
		if _title_main_lbl != null:
			_title_main_lbl.text = title_main.to_upper()
			_title_main_lbl.visible = not title_main.is_empty()
		if _title_rule != null:
			_title_rule.visible = not title_main.is_empty()
			_title_rule.color = accent if accent != COL_CRIMSON else COL_PURDUE_GOLD
		if _title_sub_lbl != null:
			_title_sub_lbl.text = title_sub.to_upper()
			_title_sub_lbl.visible = not title_sub.is_empty()
		_target_title_alpha = 1.0
		_title_alpha = minf(_title_alpha, 0.20)
	else:
		_target_title_alpha = 0.0

	var act_trans: bool = bool(shot_data.get("act_transition", false))
	var curtain_var: Variant = shot_data.get("curtain_fade", null)
	if act_trans:
		trigger_curtain_dip(0.92, 0.12)
	elif curtain_var is bool:
		if bool(curtain_var):
			trigger_curtain_dip(0.92, 0.12)
		elif not _curtain_dip_active:
			_target_curtain_alpha = 0.0
	elif (curtain_var is float or curtain_var is int) and is_finite(float(curtain_var)) and float(curtain_var) >= 0.0:
		set_curtain_alpha(float(curtain_var), false)

	_apply_layout_state()


func update_sub_cue(sub_data: Dictionary) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()

	var speaker: String = _active_speaker
	var raw_comm_badge: String = _active_raw_comm_badge
	if sub_data.has("speaker"):
		speaker = _sanitize_text(str(sub_data.get("speaker", "")).strip_edges())
		_active_speaker = speaker
		if not sub_data.has("comm_badge"):
			raw_comm_badge = ""
			_active_raw_comm_badge = ""
	if sub_data.has("comm_badge"):
		raw_comm_badge = str(sub_data.get("comm_badge", "")).strip_edges()
		_active_raw_comm_badge = raw_comm_badge

	var subtitle: String = _sanitize_text(str(sub_data.get("subtitle", "")).strip_edges())
	var accent: Color = _resolve_safe_color(sub_data.get("speaker_accent", _active_speaker_accent), _active_speaker_accent)
	_active_speaker_accent = accent

	_apply_speaker_and_subtitle(speaker, subtitle, raw_comm_badge, accent, 0.50)
	_apply_layout_state()


func set_skip_hint(hint_text: String) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()
	if _controls_hint_lbl != null:
		var clean: String = _sanitize_text(hint_text.strip_edges())
		_controls_hint_lbl.text = clean if not clean.is_empty() else DEFAULT_CONTROLS_HINT


func is_overlay_active() -> bool:
	return _active and visible


func get_letterbox_ratio() -> float:
	return _bar_ratio


func get_comm_badge_text() -> String:
	if _comm_freq_lbl != null and _comm_badge_panel != null and _comm_badge_panel.visible:
		return _comm_freq_lbl.text
	return ""


func get_act_banner_text() -> String:
	if _act_banner_lbl != null and _header_act_row != null and _header_act_row.visible:
		return _act_banner_lbl.text
	return ""


func get_visible_pip_count() -> int:
	var count: int = 0
	for pip: ColorRect in _shot_pips:
		if is_instance_valid(pip) and pip.visible:
			count += 1
	return count


func get_subtitle_text() -> String:
	return _subtitle_lbl.text if _subtitle_lbl != null else ""


func get_speaker_text() -> String:
	return _speaker_lbl.text if _speaker_lbl != null else ""


# ==============================================================================
# Internal Presentation Helpers
# ==============================================================================

func _apply_speaker_and_subtitle(
	speaker: String,
	subtitle: String,
	raw_comm_badge: String,
	accent: Color,
	pulse_cap: float
) -> void:
	var has_subtitle: bool = not subtitle.is_empty()
	if has_subtitle:
		if _speaker_lbl != null:
			_speaker_lbl.text = speaker.to_upper() if not speaker.is_empty() else "BROADCAST"
			_speaker_lbl.add_theme_color_override(&"font_color", accent)
		if _speaker_pip != null:
			_speaker_pip.color = accent
		if _subtitle_accent_bar != null:
			_subtitle_accent_bar.color = accent

		var badge_text: String = _resolve_comm_badge(raw_comm_badge, speaker)
		if _comm_badge_style != null:
			_comm_badge_style.border_color = Color(accent.r, accent.g, accent.b, 0.42)
		if _comm_freq_lbl != null:
			_comm_freq_lbl.text = badge_text
			_comm_freq_lbl.add_theme_color_override(&"font_color", Color(COL_WARM_SUB.r, COL_WARM_SUB.g, COL_WARM_SUB.b, 0.92))
		if _comm_badge_panel != null:
			_comm_badge_panel.visible = not badge_text.is_empty()

		if _subtitle_lbl != null:
			_subtitle_lbl.text = subtitle
		_target_subtitle_alpha = 1.0
		# Soft pulse-in on shot or intra-shot sub-cue switch for clean editorial transition
		_subtitle_alpha = minf(_subtitle_alpha, pulse_cap)
	else:
		_target_subtitle_alpha = 0.0


func _update_shot_pips(shot_idx: int, shot_count: int) -> void:
	if _shot_pips.is_empty():
		return
	var pool_size: int = _shot_pips.size()
	var vis_count: int = clampi(shot_count, 1, pool_size)
	var clamped_idx: int = clampi(shot_idx, 0, vis_count - 1)
	var completed_col := Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.65)
	var upcoming_col := Color(1.0, 1.0, 1.0, 0.16)

	for i: int in range(pool_size):
		var pip: ColorRect = _shot_pips[i]
		if not is_instance_valid(pip):
			continue
		pip.visible = (i < vis_count)
		if i == clamped_idx:
			pip.custom_minimum_size = Vector2(18.0, 3.0)
			pip.color = COL_PURDUE_GOLD
		elif i < clamped_idx:
			pip.custom_minimum_size = Vector2(8.0, 2.0)
			pip.color = completed_col
		else:
			pip.custom_minimum_size = Vector2(8.0, 2.0)
			pip.color = upcoming_col


func _resolve_comm_badge(raw_badge: String, speaker_text: String) -> String:
	var clean_raw: String = _sanitize_text(raw_badge.strip_edges())
	if not clean_raw.is_empty():
		return clean_raw.to_upper()

	var spk_upper: String = _sanitize_text(speaker_text).to_upper()
	if spk_upper.contains("WITT"):
		return "CH 103.5 MHz"
	if spk_upper.contains("AURELIUS"):
		return "PA-9000"
	if spk_upper.contains("ELENA") or spk_upper.contains("VANCE"):
		return "W9YB 146.94"
	if spk_upper.contains("TORQUE") or spk_upper.contains("KOWSKI"):
		return "SHOP-COMM"
	if spk_upper.contains("SABLE") or spk_upper.contains("99.9"):
		return "99.9 FM"
	if spk_upper.contains("PETE") or spk_upper.contains("WARDEN"):
		return "WARDEN-PA"
	if spk_upper.contains("MAYA") or spk_upper.contains("BOILER-0"):
		return "LOCAL MIC"
	return ""


func _safe_int(val: Variant, fallback: int) -> int:
	if val is int:
		return val
	if val is float:
		var fval: float = float(val)
		return int(fval) if is_finite(fval) else fallback
	if val is String:
		var sval: String = (val as String).strip_edges()
		if sval.is_valid_int():
			return sval.to_int()
	return fallback


func _resolve_safe_color(val: Variant, fallback: Color) -> Color:
	if val is Color:
		var c: Color = val as Color
		if is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a):
			return c
	return fallback


# ==============================================================================
# UI Construction & Theme Helpers
# ==============================================================================

func _load_theme_factory() -> void:
	if _tf_script != null:
		return
	if ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		var loaded: Resource = ResourceLoader.load(UI_THEME_FACTORY_PATH)
		if loaded is Script:
			_tf_script = loaded as Script


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	_root = Control.new()
	_root.name = "CutsceneRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 0. Subtle Cross-Fade Black Curtain (behind letterbox bars, title card, and subtitle card)
	_curtain_rect = ColorRect.new()
	_curtain_rect.name = "CrossFadeCurtain"
	_curtain_rect.color = COL_CURTAIN
	_curtain_rect.z_index = -1
	_curtain_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_rect.visible = false
	_root.add_child(_curtain_rect)

	# 1. Top 11% Letterbox Bar (hosts Act / Chapter Banner top-left)
	_top_bar = ColorRect.new()
	_top_bar.name = "TopLetterboxBar"
	_top_bar.color = COL_LETTERBOX
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_bottom = 0.0
	_root.add_child(_top_bar)

	var top_hairline := ColorRect.new()
	top_hairline.name = "TopLetterboxHairline"
	top_hairline.color = COL_HAIRLINE
	top_hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hairline.anchor_left = 0.0
	top_hairline.anchor_top = 1.0
	top_hairline.anchor_right = 1.0
	top_hairline.anchor_bottom = 1.0
	top_hairline.offset_top = -1.0
	top_hairline.offset_bottom = 0.0
	_top_bar.add_child(top_hairline)

	var header_margin := MarginContainer.new()
	header_margin.name = "HeaderActMargin"
	header_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_margin.add_theme_constant_override(&"margin_left", 40)
	header_margin.add_theme_constant_override(&"margin_right", 40)
	header_margin.add_theme_constant_override(&"margin_top", 8)
	header_margin.add_theme_constant_override(&"margin_bottom", 8)
	_top_bar.add_child(header_margin)

	_header_act_row = HBoxContainer.new()
	_header_act_row.name = "HeaderActRow"
	_header_act_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_act_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_header_act_row.add_theme_constant_override(&"separation", 8)
	_header_act_row.visible = false
	header_margin.add_child(_header_act_row)

	var act_pip_align := CenterContainer.new()
	act_pip_align.name = "HeaderActPipAlign"
	act_pip_align.mouse_filter = Control.MOUSE_FILTER_IGNORE
	act_pip_align.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_header_act_row.add_child(act_pip_align)

	_act_pip = ColorRect.new()
	_act_pip.name = "HeaderActPip"
	_act_pip.color = COL_PURDUE_GOLD
	_act_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_act_pip.custom_minimum_size = Vector2(5.0, 5.0)
	act_pip_align.add_child(_act_pip)

	_act_banner_lbl = Label.new()
	_act_banner_lbl.name = "ActBannerLabel"
	_act_banner_lbl.text = ""
	_act_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_act_banner_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_label(_act_banner_lbl, &"micro", 11, Color(COL_OFF_WHITE.r, COL_OFF_WHITE.g, COL_OFF_WHITE.b, 0.84), false)
	_header_act_row.add_child(_act_banner_lbl)

	# 2. Bottom 11% Letterbox Bar (hosts Shot Counter + Progress Pips left, Controls Hint right)
	_bottom_bar = ColorRect.new()
	_bottom_bar.name = "BottomLetterboxBar"
	_bottom_bar.color = COL_LETTERBOX
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_bar.anchor_left = 0.0
	_bottom_bar.anchor_top = 1.0
	_bottom_bar.anchor_right = 1.0
	_bottom_bar.anchor_bottom = 1.0
	_root.add_child(_bottom_bar)

	var bot_hairline := ColorRect.new()
	bot_hairline.name = "BottomLetterboxHairline"
	bot_hairline.color = COL_HAIRLINE
	bot_hairline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_hairline.anchor_left = 0.0
	bot_hairline.anchor_top = 0.0
	bot_hairline.anchor_right = 1.0
	bot_hairline.anchor_bottom = 0.0
	bot_hairline.offset_top = 0.0
	bot_hairline.offset_bottom = 1.0
	_bottom_bar.add_child(bot_hairline)

	var footer_margin := MarginContainer.new()
	footer_margin.name = "FooterHintMargin"
	footer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	footer_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_margin.add_theme_constant_override(&"margin_left", 40)
	footer_margin.add_theme_constant_override(&"margin_right", 40)
	footer_margin.add_theme_constant_override(&"margin_top", 8)
	footer_margin.add_theme_constant_override(&"margin_bottom", 8)
	_bottom_bar.add_child(footer_margin)

	var footer_row := HBoxContainer.new()
	footer_row.name = "FooterHintRow"
	footer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	footer_row.add_theme_constant_override(&"separation", 14)
	footer_margin.add_child(footer_row)

	_shot_counter_lbl = Label.new()
	_shot_counter_lbl.name = "ShotCounterLabel"
	_shot_counter_lbl.text = "SHOT 01  ·  01"
	_shot_counter_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shot_counter_lbl.size_flags_horizontal = 0
	_shot_counter_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_label(_shot_counter_lbl, &"micro", 11, Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.72), false)
	footer_row.add_child(_shot_counter_lbl)

	var pips_center := CenterContainer.new()
	pips_center.name = "ShotPipsCenter"
	pips_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	footer_row.add_child(pips_center)

	_pips_hbox = HBoxContainer.new()
	_pips_hbox.name = "ShotPipsRow"
	_pips_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pips_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_pips_hbox.add_theme_constant_override(&"separation", 5)
	pips_center.add_child(_pips_hbox)

	_shot_pips.clear()
	for i: int in range(SHOT_PIP_POOL_SIZE):
		var pip := ColorRect.new()
		pip.name = "ShotPip%02d" % i
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.custom_minimum_size = Vector2(8.0, 2.0)
		pip.color = Color(1.0, 1.0, 1.0, 0.16)
		pip.visible = false
		_pips_hbox.add_child(pip)
		_shot_pips.append(pip)
	_update_shot_pips(0, 1)

	var footer_spacer := Control.new()
	footer_spacer.name = "FooterSpacer"
	footer_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(footer_spacer)

	_controls_hint_lbl = Label.new()
	_controls_hint_lbl.name = "ControlsHintLabel"
	_controls_hint_lbl.text = DEFAULT_CONTROLS_HINT
	_controls_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_controls_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_controls_hint_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_label(_controls_hint_lbl, &"mono_regular", 11, COL_SLATE_MUTED, false)
	footer_row.add_child(_controls_hint_lbl)

	# 3. Center Cinematic Title / Act / Ending Card
	_title_host = CenterContainer.new()
	_title_host.name = "TitleCardCenter"
	_title_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_host.anchor_left = 0.08
	_title_host.anchor_top = 0.22
	_title_host.anchor_right = 0.92
	_title_host.anchor_bottom = 0.66
	_title_host.visible = false
	_root.add_child(_title_host)

	_title_panel = PanelContainer.new()
	_title_panel.name = "TitleCardPanel"
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_panel.custom_minimum_size = Vector2(540.0, 0.0)
	_title_panel.add_theme_stylebox_override(&"panel", _make_matte_stylebox(COL_TITLE_BACKDROP, COL_HAIRLINE, 2, 42.0, 26.0))
	_title_host.add_child(_title_panel)

	var title_vbox := VBoxContainer.new()
	title_vbox.name = "TitleCardVBox"
	title_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	title_vbox.add_theme_constant_override(&"separation", 10)
	_title_panel.add_child(title_vbox)

	_title_super_lbl = Label.new()
	_title_super_lbl.name = "TitleSuperLabel"
	_title_super_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_title_super_lbl, &"micro", 12, COL_PURDUE_GOLD, true)
	title_vbox.add_child(_title_super_lbl)

	_title_main_lbl = Label.new()
	_title_main_lbl.name = "TitleMainLabel"
	_title_main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_main_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_main_lbl.custom_minimum_size = Vector2(460.0, 0.0)
	_style_label(_title_main_lbl, &"display_bold", 44, COL_OFF_WHITE, true)
	title_vbox.add_child(_title_main_lbl)

	var rule_center := CenterContainer.new()
	rule_center.name = "TitleRuleCenter"
	rule_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_vbox.add_child(rule_center)

	_title_rule = ColorRect.new()
	_title_rule.name = "TitleGoldRule"
	_title_rule.color = COL_PURDUE_GOLD
	_title_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_rule.custom_minimum_size = Vector2(148.0, 2.0)
	rule_center.add_child(_title_rule)

	_title_sub_lbl = Label.new()
	_title_sub_lbl.name = "TitleSubLabel"
	_title_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_sub_lbl.custom_minimum_size = Vector2(460.0, 0.0)
	_style_label(_title_sub_lbl, &"display_semibold", 15, COL_WARM_SUB, true)
	title_vbox.add_child(_title_sub_lbl)

	# 4. Bottom-Center Matte Subtitle Card (sits cleanly above the 11% bottom bar)
	_subtitle_host = CenterContainer.new()
	_subtitle_host.name = "SubtitleCenter"
	_subtitle_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_host.anchor_left = 0.08
	_subtitle_host.anchor_top = 0.72
	_subtitle_host.anchor_right = 0.92
	_subtitle_host.anchor_bottom = 0.875
	_subtitle_host.visible = false
	_root.add_child(_subtitle_host)

	_subtitle_card = PanelContainer.new()
	_subtitle_card.name = "SubtitleCard"
	_subtitle_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_card.custom_minimum_size = Vector2(760.0, 0.0)
	_subtitle_card.add_theme_stylebox_override(&"panel", _make_matte_stylebox(COL_MATTE_CHARCOAL, COL_HAIRLINE, 2, 0.0, 0.0))
	_subtitle_host.add_child(_subtitle_card)

	var sub_hbox := HBoxContainer.new()
	sub_hbox.name = "SubtitleCardHBox"
	sub_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_hbox.add_theme_constant_override(&"separation", 0)
	_subtitle_card.add_child(sub_hbox)

	_subtitle_accent_bar = ColorRect.new()
	_subtitle_accent_bar.name = "SubtitleAccentBar"
	_subtitle_accent_bar.color = COL_PURDUE_GOLD
	_subtitle_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_accent_bar.custom_minimum_size = Vector2(3.0, 0.0)
	_subtitle_accent_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sub_hbox.add_child(_subtitle_accent_bar)

	var sub_pad := MarginContainer.new()
	sub_pad.name = "SubtitleContentPad"
	sub_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_pad.add_theme_constant_override(&"margin_left", 20)
	sub_pad.add_theme_constant_override(&"margin_right", 22)
	sub_pad.add_theme_constant_override(&"margin_top", 12)
	sub_pad.add_theme_constant_override(&"margin_bottom", 14)
	sub_hbox.add_child(sub_pad)

	var sub_vbox := VBoxContainer.new()
	sub_vbox.name = "SubtitleTextVBox"
	sub_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_vbox.add_theme_constant_override(&"separation", 6)
	sub_pad.add_child(sub_vbox)

	var speaker_row := HBoxContainer.new()
	speaker_row.name = "SpeakerRow"
	speaker_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speaker_row.add_theme_constant_override(&"separation", 10)
	sub_vbox.add_child(speaker_row)

	var pip_align := CenterContainer.new()
	pip_align.name = "SpeakerPipAlign"
	pip_align.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pip_align.size_flags_vertical = Control.SIZE_EXPAND_FILL
	speaker_row.add_child(pip_align)

	_speaker_pip = ColorRect.new()
	_speaker_pip.name = "SpeakerPip"
	_speaker_pip.color = COL_PURDUE_GOLD
	_speaker_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_pip.custom_minimum_size = Vector2(6.0, 6.0)
	pip_align.add_child(_speaker_pip)

	_speaker_lbl = Label.new()
	_speaker_lbl.name = "SpeakerBadgeLabel"
	_speaker_lbl.text = "AURELIUS  ·  CAMPUS AI"
	_speaker_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_speaker_lbl, &"mono_bold", 12, COL_PURDUE_GOLD, false)
	speaker_row.add_child(_speaker_lbl)

	_comm_badge_style = _make_matte_stylebox(
		COL_COMM_BADGE_BG,
		Color(COL_PURDUE_GOLD.r, COL_PURDUE_GOLD.g, COL_PURDUE_GOLD.b, 0.42),
		2,
		7.0,
		2.0
	)
	_comm_badge_panel = PanelContainer.new()
	_comm_badge_panel.name = "CommBadgePill"
	_comm_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_comm_badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_comm_badge_panel.add_theme_stylebox_override(&"panel", _comm_badge_style)
	_comm_badge_panel.visible = false
	speaker_row.add_child(_comm_badge_panel)

	_comm_freq_lbl = Label.new()
	_comm_freq_lbl.name = "CommFreqLabel"
	_comm_freq_lbl.text = ""
	_comm_freq_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_comm_freq_lbl, &"mono_regular", 10, Color(COL_WARM_SUB.r, COL_WARM_SUB.g, COL_WARM_SUB.b, 0.92), false)
	_comm_badge_panel.add_child(_comm_freq_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.name = "SubtitleBodyLabel"
	_subtitle_lbl.text = ""
	_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_lbl.custom_minimum_size = Vector2(710.0, 0.0)
	_subtitle_lbl.add_theme_constant_override(&"line_spacing", 3)
	_style_label(_subtitle_lbl, &"body_medium", 17, COL_OFF_WHITE, true)
	sub_vbox.add_child(_subtitle_lbl)


func _apply_layout_state() -> void:
	if _curtain_rect != null:
		var ca: float = clampf(_curtain_alpha, 0.0, 1.0)
		_curtain_rect.visible = ca > 0.004
		_curtain_rect.modulate = Color(1.0, 1.0, 1.0, ca)

	var r: float = clampf(_bar_ratio, 0.0, LETTERBOX_TARGET_RATIO)
	if _top_bar != null:
		_top_bar.anchor_bottom = r
	if _bottom_bar != null:
		_bottom_bar.anchor_top = 1.0 - r
	var hint_alpha: float = clampf(r / maxf(LETTERBOX_TARGET_RATIO, 0.001), 0.0, 1.0)
	if _header_act_row != null:
		_header_act_row.modulate = Color(1.0, 1.0, 1.0, hint_alpha)
	if _controls_hint_lbl != null:
		_controls_hint_lbl.modulate = Color(1.0, 1.0, 1.0, hint_alpha)
	if _shot_counter_lbl != null:
		_shot_counter_lbl.modulate = Color(1.0, 1.0, 1.0, hint_alpha)
	if _pips_hbox != null:
		_pips_hbox.modulate = Color(1.0, 1.0, 1.0, hint_alpha)

	if _subtitle_host != null:
		_subtitle_host.visible = _subtitle_alpha > 0.008
		_subtitle_host.modulate = Color(1.0, 1.0, 1.0, clampf(_subtitle_alpha, 0.0, 1.0))

	if _title_host != null:
		_title_host.visible = _title_alpha > 0.008
		_title_host.modulate = Color(1.0, 1.0, 1.0, clampf(_title_alpha, 0.0, 1.0))


func _make_matte_stylebox(
	bg: Color,
	border: Color,
	radius_px: int,
	pad_h: float,
	pad_v: float
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(clampi(radius_px, 0, 8))
	sb.corner_detail = 4
	sb.anti_aliasing = true
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _style_label(lbl: Label, role: StringName, font_px: int, color: Color, with_shadow: bool) -> void:
	if lbl == null:
		return
	if _tf_script != null and _tf_script.has_method(&"style_label"):
		_tf_script.call(&"style_label", lbl, role, font_px, color, with_shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", maxi(font_px, 1))
	lbl.add_theme_color_override(&"font_color", color)
	if with_shadow:
		lbl.add_theme_color_override(&"font_shadow_color", COL_SHADOW)
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
		lbl.add_theme_constant_override(&"shadow_outline_size", 2)


func _sanitize_text(raw: String) -> String:
	if raw.is_empty():
		return ""
	if _tf_script != null and _tf_script.has_method(&"sanitize_editorial_text"):
		return str(_tf_script.call(&"sanitize_editorial_text", raw))
	var legacy_sep: String = "/" + "/"
	return raw.replace(legacy_sep, "  ·  ")
