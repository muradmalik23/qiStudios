class_name CutsceneOverlay
extends CanvasLayer
## Editorial Cinema Cutscene Overlay (Control x GTA VI) for Protocol: Boilermaker.
## Renders smooth animated 11% matte letterbox bars, a crisp bottom-center matte
## subtitle card with speaker accent strip, a centered cinematic title / act / ending
## card with Purdue Gold hairline rule, and subtle [SPACE]/[ESC] controls hint.
## Strictly hidden (`visible = false`) when idle; zero "//" strings; zero leaked Tweens.

const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

const LETTERBOX_TARGET_RATIO: float = 0.11
const LETTERBOX_OPEN_RATE: float = 9.0
const LETTERBOX_CLOSE_RATE: float = 12.0
const CONTENT_FADE_RATE: float = 10.0

# Frozen Editorial Cinema Palette (Control x GTA VI)
const COL_LETTERBOX: Color = Color(0.031, 0.039, 0.051, 0.98)
const COL_MATTE_CHARCOAL: Color = Color(0.043, 0.051, 0.063, 0.90)     # #0B0D10
const COL_TITLE_BACKDROP: Color = Color(0.043, 0.051, 0.063, 0.72)     # #0B0D10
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

var _root: Control = null
var _top_bar: ColorRect = null
var _bottom_bar: ColorRect = null
var _shot_counter_lbl: Label = null
var _controls_hint_lbl: Label = null

var _subtitle_host: CenterContainer = null
var _subtitle_card: PanelContainer = null
var _subtitle_accent_bar: ColorRect = null
var _speaker_pip: ColorRect = null
var _speaker_lbl: Label = null
var _subtitle_lbl: Label = null

var _title_host: CenterContainer = null
var _title_panel: PanelContainer = null
var _title_super_lbl: Label = null
var _title_main_lbl: Label = null
var _title_rule: ColorRect = null
var _title_sub_lbl: Label = null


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
	_tf_script = null


func _process(delta: float) -> void:
	if not visible and not _active and not _closing:
		return
	if not is_finite(delta) or delta <= 0.0:
		return

	var dt: float = minf(delta, 0.1)
	var bar_rate: float = LETTERBOX_CLOSE_RATE if _closing else LETTERBOX_OPEN_RATE
	var bar_alpha: float = 1.0 - exp(-bar_rate * dt)
	var fade_alpha: float = 1.0 - exp(-CONTENT_FADE_RATE * dt)

	_bar_ratio = lerpf(_bar_ratio, _target_bar_ratio, bar_alpha)
	if absf(_bar_ratio - _target_bar_ratio) < 0.0005:
		_bar_ratio = _target_bar_ratio

	_subtitle_alpha = lerpf(_subtitle_alpha, _target_subtitle_alpha, fade_alpha)
	if absf(_subtitle_alpha - _target_subtitle_alpha) < 0.002:
		_subtitle_alpha = _target_subtitle_alpha

	_title_alpha = lerpf(_title_alpha, _target_title_alpha, fade_alpha)
	if absf(_title_alpha - _target_title_alpha) < 0.002:
		_title_alpha = _target_title_alpha

	_apply_layout_state()

	if _closing and _bar_ratio <= 0.001 and _subtitle_alpha <= 0.005 and _title_alpha <= 0.005:
		_closing = false
		_active = false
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
	if immediate or not is_inside_tree():
		_closing = false
		_bar_ratio = 0.0
		_subtitle_alpha = 0.0
		_title_alpha = 0.0
		_apply_layout_state()
		visible = false
		return
	_closing = true


func set_shot_presentation(shot_data: Dictionary) -> void:
	if not _ui_built:
		_load_theme_factory()
		_build_ui()

	var speaker: String = _sanitize_text(str(shot_data.get("speaker", "")).strip_edges())
	var subtitle: String = _sanitize_text(str(shot_data.get("subtitle", "")).strip_edges())
	var accent_var: Variant = shot_data.get("speaker_accent", COL_PURDUE_GOLD)
	var accent: Color = accent_var as Color if (accent_var is Color) else COL_PURDUE_GOLD

	var title_super: String = _sanitize_text(str(shot_data.get("title_super", "")).strip_edges())
	var title_main: String = _sanitize_text(str(shot_data.get("title_main", "")).strip_edges())
	var title_sub: String = _sanitize_text(str(shot_data.get("title_sub", "")).strip_edges())

	var shot_idx: int = maxi(0, int(shot_data.get("shot_index", 0)))
	var shot_count: int = maxi(1, int(shot_data.get("shot_count", 1)))

	if _shot_counter_lbl != null:
		_shot_counter_lbl.text = "SHOT %02d  ·  %02d" % [shot_idx + 1, shot_count]

	var has_subtitle: bool = not subtitle.is_empty()
	if has_subtitle:
		if _speaker_lbl != null:
			_speaker_lbl.text = speaker.to_upper() if not speaker.is_empty() else "BROADCAST"
			_speaker_lbl.add_theme_color_override(&"font_color", accent)
		if _speaker_pip != null:
			_speaker_pip.color = accent
		if _subtitle_accent_bar != null:
			_subtitle_accent_bar.color = accent
		if _subtitle_lbl != null:
			_subtitle_lbl.text = subtitle
		_target_subtitle_alpha = 1.0
		# Soft pulse-in on shot switch for clean editorial transition
		_subtitle_alpha = minf(_subtitle_alpha, 0.25)
	else:
		_target_subtitle_alpha = 0.0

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

	_apply_layout_state()


func set_skip_hint(hint_text: String) -> void:
	if _controls_hint_lbl != null:
		var clean: String = _sanitize_text(hint_text.strip_edges())
		_controls_hint_lbl.text = clean if not clean.is_empty() else DEFAULT_CONTROLS_HINT


func is_overlay_active() -> bool:
	return _active and visible


func get_letterbox_ratio() -> float:
	return _bar_ratio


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

	# 1. Top 11% Letterbox Bar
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

	# 2. Bottom 11% Letterbox Bar (hosts Shot Counter left + Controls Hint right)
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
	footer_margin.add_child(footer_row)

	_shot_counter_lbl = Label.new()
	_shot_counter_lbl.name = "ShotCounterLabel"
	_shot_counter_lbl.text = "SHOT 01  ·  01"
	_shot_counter_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shot_counter_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(_shot_counter_lbl, &"micro", 11, Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.72), false)
	footer_row.add_child(_shot_counter_lbl)

	_controls_hint_lbl = Label.new()
	_controls_hint_lbl.name = "ControlsHintLabel"
	_controls_hint_lbl.text = DEFAULT_CONTROLS_HINT
	_controls_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_controls_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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
	speaker_row.add_theme_constant_override(&"separation", 8)
	sub_vbox.add_child(speaker_row)

	var pip_align := CenterContainer.new()
	pip_align.name = "SpeakerPipAlign"
	pip_align.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_style_label(_speaker_lbl, &"mono_bold", 12, COL_PURDUE_GOLD, false)
	speaker_row.add_child(_speaker_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.name = "SubtitleBodyLabel"
	_subtitle_lbl.text = ""
	_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_lbl.custom_minimum_size = Vector2(710.0, 0.0)
	_subtitle_lbl.add_theme_constant_override(&"line_spacing", 3)
	_style_label(_subtitle_lbl, &"body_medium", 17, COL_OFF_WHITE, true)
	sub_vbox.add_child(_subtitle_lbl)


func _apply_layout_state() -> void:
	var r: float = clampf(_bar_ratio, 0.0, LETTERBOX_TARGET_RATIO)
	if _top_bar != null:
		_top_bar.anchor_bottom = r
	if _bottom_bar != null:
		_bottom_bar.anchor_top = 1.0 - r
	var hint_alpha: float = clampf(r / maxf(LETTERBOX_TARGET_RATIO, 0.001), 0.0, 1.0)
	if _controls_hint_lbl != null:
		_controls_hint_lbl.modulate = Color(1.0, 1.0, 1.0, hint_alpha)
	if _shot_counter_lbl != null:
		_shot_counter_lbl.modulate = Color(1.0, 1.0, 1.0, hint_alpha)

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
	return raw.replace("//", " · ")
