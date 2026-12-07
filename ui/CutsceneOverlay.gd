class_name CutsceneOverlay
extends CanvasLayer
## BOILER DOWN cinematic overlay (Cinematics team, Worker C).
##
## Contract API (cinematics_contract.md):
##   show_letterbox(on, dur)                animated 2.39:1 bars
##   show_subtitle(speaker_name, text, dur) speaker tag (Witt gold / AURELIUS red) + drop-shadowed line;
##                                          respects Settings audio.subtitles + accessibility.subtitle_size
##   clear_subtitle()
##   show_title_card(title, subtitle, dur)  bold BOILER DOWN card with scale + kerning-in animation
##   set_skip_hint_visible(on)              "Hold SPACE to skip"
##   set_skip_progress(x)                   0..1 radial hold ring
##   set_skip_votes(votes, needed)          "Skip votes 1/3"
##   fade_to_black(dur) / fade_from_black(dur)
## All animation is driven from _process with plain lerps (no Tweens) so it is deterministic and works
## headless. Nothing here reads input or touches gameplay.

const OVERLAY_LAYER: int = 90
const CINEMA_RATIO: float = 2.39

const COL_BAR: Color = Color(0.0, 0.0, 0.0, 1.0)
const COL_GOLD: Color = Color(0.812, 0.725, 0.569, 1.0)        # Purdue "Boilermaker Gold" #CFB991
const COL_GOLD_DEEP: Color = Color(0.761, 0.557, 0.055, 1.0)   # Purdue "Old Gold" #C28E0E
const COL_RED: Color = Color(0.886, 0.180, 0.161, 1.0)         # AURELIUS red
const COL_TEXT: Color = Color(0.965, 0.955, 0.935, 1.0)
const COL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.85)
const COL_HINT: Color = Color(0.92, 0.92, 0.90, 0.85)

const BASE_SUBTITLE_PX: int = 30
const BASE_SPEAKER_PX: int = 20
const TITLE_PX: int = 120
const TITLE_SUB_PX: int = 26
const TITLE_IN_SEC: float = 0.32       # scale + kerning slam-in
const TITLE_ALPHA_IN_SEC: float = 0.14 # fully opaque well inside 0.4 s
const TITLE_OUT_SEC: float = 0.45
const TITLE_BAND_ALPHA: float = 0.72
const COL_TITLE_FILL: Color = Color(0.855, 0.667, 0.0, 1.0)    # #DAAA00 rich gold (lower half)
const COL_TITLE_HI: Color = Color(0.812, 0.725, 0.569, 1.0)    # #CFB991 cream-gold highlight (upper half)
const COL_TITLE_OUTLINE: Color = Color(0.07, 0.05, 0.02, 1.0)
const SUBTITLE_FADE_RATE: float = 9.0
const RESET_LETTERBOX_SEC: float = 0.5  # bars tween off at cutscene teardown

## Optional overrides for speaker colours (upper-case substring -> Color).
var speaker_colors: Dictionary = {
	"AURELIUS": COL_RED,
	"WITT": COL_GOLD,
}

# --- state (read by tests) ---
var _letterbox_on: bool = false
var _letterbox_amount: float = 0.0      # 0 = no bars, 1 = full 2.39:1
var _letterbox_rate: float = 1.0 / 0.6
var _fade_alpha: float = 0.0
var _fade_target: float = 0.0
var _fade_rate: float = 1.0 / 0.4
var _subtitle_speaker: String = ""
var _subtitle_text: String = ""
var _subtitle_left: float = 0.0          # >0: auto clear countdown
var _subtitle_alpha: float = 0.0
var _subtitle_wanted: bool = false
var _title_text: String = ""
var _title_sub: String = ""
var _title_time: float = -1.0            # <0 = no title card
var _title_dur: float = 0.0
var _skip_visible: bool = false
var _skip_progress: float = 0.0
var _skip_votes: int = 0
var _skip_needed: int = 0
var _skip_hint_text: String = "Hold SPACE to skip"
var _layout_dirty: bool = true           # skip hint text/votes changed -> re-layout next advance()

# --- nodes ---
var _root: Control
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _fade: ColorRect
var _sub_box: VBoxContainer
var _sub_bg: Panel
var _speaker_label: Label
var _subtitle_label: Label
var _title_root: Control
var _title_band: TextureRect
var _title_rule_top: ColorRect
var _title_rule_bottom: ColorRect
var _title_text_root: Control    # scaled group: base label + clipped highlight
var _title_hi_clip: Control
var _title_hi_label: Label
var _title_blocks_subtitle: bool = false
var _title_label: Label
var _title_sub_label: Label
var _title_font: FontVariation
var _skip_box: HBoxContainer
var _skip_ring: Control
var _skip_label: Label
var _votes_label: Label


func _init() -> void:
	layer = OVERLAY_LAYER
	name = "CutsceneOverlay"
	_build_ui()


func _ready() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"settings_changed"):
		var cb := Callable(self, &"_on_settings_changed")
		if not bus.is_connected(&"settings_changed", cb):
			bus.connect(&"settings_changed", cb)
	_apply_subtitle_size()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	_layout()


func _on_viewport_size_changed() -> void:
	_layout()


func _exit_tree() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"settings_changed"):
		var cb := Callable(self, &"_on_settings_changed")
		if bus.is_connected(&"settings_changed", cb):
			bus.disconnect(&"settings_changed", cb)


func _process(delta: float) -> void:
	advance(delta)


# =====================================================================================
# Public contract API
# =====================================================================================

func show_letterbox(on: bool, dur: float = 0.6) -> void:
	_letterbox_on = on
	if on:
		visible = true
	if dur <= 0.0:
		_letterbox_amount = 1.0 if on else 0.0
		_letterbox_rate = 1000.0
	else:
		_letterbox_rate = 1.0 / dur
	_layout()


func show_subtitle(speaker_name: String, text: String, dur: float = 0.0) -> void:
	_subtitle_speaker = speaker_name.strip_edges()
	_subtitle_text = _sanitize(text)
	_subtitle_left = dur
	if not subtitles_enabled():
		_subtitle_wanted = false
		_sub_box.visible = false
		return
	visible = true
	_subtitle_wanted = _subtitle_text != ""
	_speaker_label.text = _subtitle_speaker.to_upper()
	_speaker_label.visible = _subtitle_speaker != ""
	_speaker_label.add_theme_color_override(&"font_color", get_speaker_color(_subtitle_speaker))
	_subtitle_label.text = _subtitle_text
	_apply_subtitle_size()
	_sub_box.visible = _subtitle_wanted
	_layout()


func clear_subtitle() -> void:
	_subtitle_wanted = false
	_subtitle_left = 0.0
	_subtitle_text = ""
	_subtitle_speaker = ""


func show_title_card(title: String, subtitle: String = "", dur: float = 2.5) -> void:
	visible = true
	_title_text = title
	_title_sub = subtitle
	_title_dur = maxf(dur, TITLE_IN_SEC + TITLE_OUT_SEC)
	_title_time = 0.0
	_title_label.text = title.to_upper()
	_title_hi_label.text = _title_label.text
	_title_sub_label.text = subtitle
	_title_sub_label.visible = subtitle != ""
	_title_root.visible = true
	_update_title(0.0)
	_layout()


func set_skip_hint_visible(on: bool) -> void:
	_skip_visible = on
	if on:
		visible = true
	_skip_box.visible = on
	_layout_dirty = true
	if not on:
		_skip_progress = 0.0
		_skip_ring.queue_redraw()


func set_skip_hint_text(text: String) -> void:
	_skip_hint_text = text
	_skip_label.text = text
	_layout_dirty = true


func set_skip_progress(x: float) -> void:
	var nx := clampf(x, 0.0, 1.0)
	if not is_equal_approx(nx, _skip_progress):
		_skip_progress = nx
		_skip_ring.queue_redraw()


func set_skip_votes(votes: int, needed: int) -> void:
	_skip_votes = maxi(votes, 0)
	_skip_needed = maxi(needed, 0)
	_votes_label.visible = _skip_needed > 1 or _skip_votes > 0
	_votes_label.text = "Skip votes %d/%d" % [_skip_votes, _skip_needed]
	_layout_dirty = true


func fade_to_black(dur: float = 0.4) -> void:
	visible = true
	_fade_target = 1.0
	_set_fade_rate(dur)


func fade_from_black(dur: float = 0.4) -> void:
	_fade_target = 0.0
	_set_fade_rate(dur)


## Cutscene teardown: subtitles/title/skip UI vanish; the letterbox bars tween off (RESET_LETTERBOX_SEC)
## unless `immediate`, which snaps everything (incl. bars) off at once.
func reset_overlay(immediate: bool = false) -> void:
	_letterbox_on = false
	if immediate:
		_letterbox_amount = 0.0
	else:
		_letterbox_rate = 1.0 / RESET_LETTERBOX_SEC
	_fade_alpha = 0.0
	_fade_target = 0.0
	clear_subtitle()
	_subtitle_alpha = 0.0
	_sub_box.visible = false
	if _sub_bg != null:
		_sub_bg.visible = false
	_title_time = -1.0
	_title_root.visible = false
	set_skip_hint_visible(false)
	set_skip_votes(0, 0)
	_layout()


## Advance all animations by `delta` seconds (called from _process; tests may call it directly).
func advance(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	var prev_lb := _letterbox_amount
	var prev_fade := _fade_alpha
	var prev_sub := _subtitle_alpha
	var title_was_active := _title_time >= 0.0
	# Letterbox
	var lb_target := 1.0 if _letterbox_on else 0.0
	_letterbox_amount = move_toward(_letterbox_amount, lb_target, _letterbox_rate * dt)
	# Fade
	_fade_alpha = move_toward(_fade_alpha, _fade_target, _fade_rate * dt)
	# Subtitle auto-clear + fade
	if _subtitle_wanted and _subtitle_left > 0.0:
		_subtitle_left -= dt
		if _subtitle_left <= 0.0:
			clear_subtitle()
	# While the title card is up, subtitles move below its band; if there is no room they hide.
	var sub_target := 1.0 if _subtitle_wanted and not (_title_time >= 0.0 and _title_blocks_subtitle) else 0.0
	_subtitle_alpha = move_toward(_subtitle_alpha, sub_target, SUBTITLE_FADE_RATE * dt)
	_sub_box.visible = _subtitle_alpha > 0.001
	_sub_box.modulate.a = _subtitle_alpha
	# Title card
	if _title_time >= 0.0:
		_title_time += dt
		if _title_time >= _title_dur:
			_title_time = -1.0
			_title_root.visible = false
		else:
			_update_title(_title_time)
	# Re-layout only when something animated moved (viewport resizes call _layout via size_changed).
	if title_was_active or _title_time >= 0.0 or _layout_dirty or prev_lb != _letterbox_amount \
			or prev_fade != _fade_alpha or prev_sub != _subtitle_alpha:
		_layout()


# =====================================================================================
# Queries (tests / director)
# =====================================================================================

func subtitles_enabled() -> bool:
	return bool(_setting(&"audio", &"subtitles", true))


func get_subtitle_scale() -> float:
	var raw: Variant = _setting(&"accessibility", &"subtitle_size", 1.0)
	if raw is String or raw is StringName:
		# Settings presets: use Settings.get_subtitle_font_px() (22/28/36/46 px at the 1440p base viewport).
		var spx := _settings_subtitle_px()
		if spx > 0:
			return clampf(float(spx) / float(BASE_SUBTITLE_PX), 0.5, 3.0)
		match String(raw).to_lower():
			"small", "s":
				return 0.8
			"large", "l":
				return 1.25
			"xl", "extra_large", "huge", "x-large":
				return 1.55
			_:
				return 1.0
	if raw is float or raw is int:
		var f := float(raw)
		if f <= 0.0:
			return 1.0
		if f <= 4.0:
			return clampf(f, 0.5, 3.0)          # multiplier
		return clampf(f / float(BASE_SUBTITLE_PX), 0.5, 3.0)   # pixel size
	return 1.0


func get_speaker_color(speaker_name: String) -> Color:
	var up := speaker_name.to_upper()
	for key in speaker_colors.keys():
		if up.contains(String(key)):
			return speaker_colors[key]
	return COL_TEXT


func get_letterbox_amount() -> float:
	return _letterbox_amount


func is_letterbox_on() -> bool:
	return _letterbox_on


func get_letterbox_bar_height() -> float:
	return _bar_top.size.y


func get_subtitle_text() -> String:
	return _subtitle_text if _subtitle_wanted else ""


func get_speaker_text() -> String:
	return _subtitle_speaker if _subtitle_wanted else ""


func is_subtitle_visible() -> bool:
	return _subtitle_wanted and subtitles_enabled()


func get_subtitle_font_size() -> int:
	return _subtitle_label.get_theme_font_size(&"font_size")


func is_title_card_visible() -> bool:
	return _title_time >= 0.0


func get_title_text() -> String:
	return _title_text if _title_time >= 0.0 else ""


## Effective opacity of the title card (0 when hidden).
func get_title_alpha() -> float:
	return _title_root.modulate.a if _title_time >= 0.0 and _title_root.visible else 0.0


## Screen rect of the title band (empty when hidden).
func get_title_rect() -> Rect2:
	if _title_time < 0.0:
		return Rect2()
	return Rect2(_title_band.position, _title_band.size)


## Screen rect of the subtitle block (empty when not drawn).
func get_subtitle_rect() -> Rect2:
	if not _sub_box.visible or _sub_box.modulate.a <= 0.001:
		return Rect2()
	return Rect2(_sub_box.position, _sub_box.size)


func is_skip_hint_visible() -> bool:
	return _skip_visible


func get_skip_progress() -> float:
	return _skip_progress


func get_skip_votes_text() -> String:
	return _votes_label.text if _votes_label.visible else ""


func get_fade_alpha() -> float:
	return _fade_alpha


func is_overlay_active() -> bool:
	return _letterbox_on or _letterbox_amount > 0.0 or _fade_alpha > 0.0 or _subtitle_wanted or _title_time >= 0.0 or _skip_visible


# =====================================================================================
# Thin compatibility shims for the pre-rewrite director API (guarded has_method callers).
# =====================================================================================

func show_cutscene(animate: bool = true) -> void:
	show_letterbox(true, 0.6 if animate else 0.0)


func hide_cutscene(immediate: bool = false) -> void:
	if immediate:
		reset_overlay(true)
	else:
		show_letterbox(false, 0.45)
		clear_subtitle()
		set_skip_hint_visible(false)


func update_sub_cue(sub_data: Dictionary) -> void:
	var t := String(sub_data.get("subtitle", sub_data.get("text", "")))
	if t == "":
		clear_subtitle()
	else:
		show_subtitle(String(sub_data.get("speaker", sub_data.get("speaker_name", ""))), t, float(sub_data.get("dur", 0.0)))


func set_shot_presentation(shot_data: Dictionary) -> void:
	update_sub_cue(shot_data)


func get_letterbox_ratio() -> float:
	return _letterbox_amount


# =====================================================================================
# Internals
# =====================================================================================

func _setting(section: StringName, key: StringName, fallback: Variant) -> Variant:
	var s: Node = null
	if is_inside_tree():
		s = get_node_or_null("/root/Settings")
	else:
		var ml := Engine.get_main_loop()
		if ml is SceneTree:
			s = (ml as SceneTree).root.get_node_or_null("Settings")
	if s == null or not s.has_method(&"get_value"):
		return fallback
	var v: Variant = s.call(&"get_value", section, key, fallback)
	return fallback if v == null else v


func _settings_node() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/Settings")
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Settings")
	return null


## Settings.get_subtitle_font_px() when available (0 otherwise).
func _settings_subtitle_px() -> int:
	var s := _settings_node()
	if s == null or not s.has_method(&"get_subtitle_font_px"):
		return 0
	return int(s.call(&"get_subtitle_font_px"))


func subtitle_background_enabled() -> bool:
	return bool(_setting(&"accessibility", &"subtitle_background", true))


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if String(section) == "accessibility" and String(key) == "subtitle_background":
		_layout_dirty = true
	if String(section) == "accessibility" and String(key) == "subtitle_size":
		_apply_subtitle_size()
	elif String(section) == "audio" and String(key) == "subtitles":
		if not subtitles_enabled():
			_subtitle_wanted = false
			_sub_box.visible = false


func _set_fade_rate(dur: float) -> void:
	if dur <= 0.0:
		_fade_alpha = _fade_target
		_fade_rate = 1000.0
	else:
		_fade_rate = 1.0 / dur


func _sanitize(raw: String) -> String:
	var t := raw.strip_edges()
	t = t.replace("\t", " ")
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t


func _viewport_size() -> Vector2:
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			var r := vp.get_visible_rect().size
			if r.x > 1.0 and r.y > 1.0:
				return r
	return Vector2(1920.0, 1080.0)


func _ease_out_cubic(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - c, 3.0)


func _ease_in_out(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _update_title(t: float) -> void:
	# Opacity snaps in fast (fully opaque by TITLE_ALPHA_IN_SEC) and holds at 1.0 until the out-fade.
	var a_in := _ease_out_cubic(t / TITLE_ALPHA_IN_SEC)
	var out_start := _title_dur - TITLE_OUT_SEC
	var a_out := 1.0
	if t > out_start:
		a_out = 1.0 - _ease_in_out((t - out_start) / TITLE_OUT_SEC)
	var alpha := clampf(a_in * a_out, 0.0, 1.0)
	_title_root.modulate.a = alpha
	# Scale 1.22 -> 1.0 and kerning 34 px -> 6 px in TITLE_IN_SEC (letters slam together),
	# then a barely-perceptible push during the hold.
	var k_in := _ease_out_cubic(t / TITLE_IN_SEC)
	var s := lerpf(1.22, 1.0, k_in) + 0.025 * clampf((t - TITLE_IN_SEC) / maxf(_title_dur, 0.01), 0.0, 1.0)
	_title_text_root.scale = Vector2(s, s)
	var spacing := int(round(lerpf(34.0, 6.0, k_in)))
	_title_font.spacing_glyph = spacing
	# Impact flash: brightness spike as the letters land, decaying over ~0.3 s.
	var f := 0.0
	if t >= TITLE_IN_SEC * 0.8:
		f = exp(-(t - TITLE_IN_SEC * 0.8) * 11.0)
	var b := 1.0 + 0.85 * f
	_title_label.self_modulate = Color(b, b, b, 1.0)
	_title_hi_label.self_modulate = Color(b, b, b, 1.0)
	# Gold rules wipe outward from the centre right on impact.
	var rule_w := _ease_out_cubic((t - TITLE_IN_SEC * 0.6) / 0.3)
	_title_rule_top.scale.x = rule_w
	_title_rule_bottom.scale.x = rule_w
	_title_sub_label.modulate.a = _ease_out_cubic((t - TITLE_IN_SEC) / 0.25)


func _apply_subtitle_size() -> void:
	if _subtitle_label == null:
		return
	var k := get_subtitle_scale()
	_subtitle_label.add_theme_font_size_override(&"font_size", int(round(BASE_SUBTITLE_PX * k)))
	_speaker_label.add_theme_font_size_override(&"font_size", int(round(BASE_SPEAKER_PX * k)))


## Fits the backing box to the visible subtitle text (only when the setting is on).
func _layout_sub_bg() -> void:
	if _sub_bg == null:
		return
	var on := subtitle_background_enabled() and _sub_box.visible and _sub_box.modulate.a > 0.001
	_sub_bg.visible = on
	if not on:
		return
	var font: Font = _subtitle_label.get_theme_font(&"font")
	var px := _subtitle_label.get_theme_font_size(&"font_size")
	var text_w := _sub_box.size.x
	if font != null and _subtitle_label.get_line_count() <= 1:
		text_w = minf(text_w, font.get_string_size(_subtitle_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	if _speaker_label.visible and font != null:
		var spx := _speaker_label.get_theme_font_size(&"font_size")
		text_w = maxf(text_w, font.get_string_size(_speaker_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, spx).x)
	var pad := Vector2(px * 0.8, px * 0.3)
	var w := minf(text_w, _sub_box.size.x) + pad.x * 2.0
	_sub_bg.position = Vector2(_sub_box.position.x + (_sub_box.size.x - w) * 0.5, _sub_box.position.y - pad.y)
	_sub_bg.size = Vector2(w, _sub_box.size.y + pad.y * 2.0)
	_sub_bg.modulate.a = _sub_box.modulate.a


func _layout() -> void:
	if _root == null:
		return
	_layout_dirty = false
	var vs := _viewport_size()
	_root.size = vs
	var full_bar := maxf(0.0, (vs.y - vs.x / CINEMA_RATIO) * 0.5)
	full_bar = maxf(full_bar, vs.y * 0.06)   # keep visible bars even on ultrawide
	var h := full_bar * _ease_in_out(_letterbox_amount)
	_bar_top.position = Vector2.ZERO
	_bar_top.size = Vector2(vs.x, h)
	_bar_bottom.position = Vector2(0.0, vs.y - h)
	_bar_bottom.size = Vector2(vs.x, h)
	_bar_top.visible = h > 0.5
	_bar_bottom.visible = h > 0.5
	_fade.size = vs
	_fade.color = Color(0, 0, 0, _fade_alpha)
	_fade.visible = _fade_alpha > 0.001
	# Subtitles sit just above the bottom bar (or 8% from the bottom without bars).
	var sub_w := vs.x * 0.72
	_subtitle_label.custom_minimum_size = Vector2(sub_w, 0.0)
	_sub_box.size = Vector2(sub_w, 0.0)
	_sub_box.reset_size()
	var bottom_margin := maxf(full_bar * _ease_in_out(_letterbox_amount), vs.y * 0.08) + vs.y * 0.025
	_sub_box.position = Vector2((vs.x - sub_w) * 0.5, vs.y - bottom_margin - _sub_box.size.y)
	_layout_sub_bg()
	# Title card centred.
	_title_root.size = vs
	var band_h := TITLE_PX * 2.3
	_title_band.position = Vector2(0.0, vs.y * 0.5 - band_h * 0.5)
	_title_band.size = Vector2(vs.x, band_h)
	var rule_w := vs.x * 0.46
	_title_rule_top.size = Vector2(rule_w, 3.0)
	_title_rule_top.pivot_offset = Vector2(rule_w * 0.5, 1.5)
	_title_rule_top.position = Vector2((vs.x - rule_w) * 0.5, _title_band.position.y + band_h * 0.12)
	_title_rule_bottom.size = Vector2(rule_w, 3.0)
	_title_rule_bottom.pivot_offset = Vector2(rule_w * 0.5, 1.5)
	_title_rule_bottom.position = Vector2((vs.x - rule_w) * 0.5, _title_band.position.y + band_h * 0.88 - 3.0)
	var lab_size := Vector2(vs.x, TITLE_PX * 1.3)
	_title_text_root.size = lab_size
	_title_text_root.pivot_offset = lab_size * 0.5
	_title_text_root.position = Vector2(0.0, vs.y * 0.5 - lab_size.y * 0.5 - (14.0 if _title_sub != "" else 0.0))
	_title_label.position = Vector2.ZERO
	_title_label.size = lab_size
	# Highlight clip covers the upper half of the glyphs (cap-height centred on the label).
	_title_hi_clip.position = Vector2.ZERO
	_title_hi_clip.size = Vector2(lab_size.x, lab_size.y * 0.5 - TITLE_PX * 0.04)
	_title_hi_label.position = Vector2.ZERO
	_title_hi_label.size = lab_size
	_title_sub_label.size = Vector2(vs.x, TITLE_SUB_PX * 1.6)
	_title_sub_label.position = Vector2(0.0, _title_text_root.position.y + lab_size.y - 8.0)
	# Keep subtitles clear of the title band: push them below it, or hide them if there is no room.
	_title_blocks_subtitle = false
	if _title_time >= 0.0:
		var band_bottom := _title_band.position.y + band_h + vs.y * 0.01
		if _sub_box.position.y < band_bottom:
			var bottom_limit := vs.y - full_bar * _ease_in_out(_letterbox_amount)
			if band_bottom + _sub_box.size.y <= bottom_limit:
				_sub_box.position.y = band_bottom
			else:
				_title_blocks_subtitle = true
		_layout_sub_bg()
	# Skip hint bottom-right, inside the bottom bar area.
	_skip_box.reset_size()
	var sb := _skip_box.size
	var pad := vs.y * 0.03
	_skip_box.position = Vector2(vs.x - sb.x - vs.x * 0.03, vs.y - sb.y - pad)


func _make_label(px: int, color: Color, outline: int, weight: StringName = &"medium") -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override(&"font", _project_font(weight))
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_shadow_color", COL_SHADOW)
	l.add_theme_constant_override(&"shadow_offset_x", 2)
	l.add_theme_constant_override(&"shadow_offset_y", 3)
	l.add_theme_constant_override(&"shadow_outline_size", 6)
	if outline > 0:
		l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override(&"outline_size", outline)
	return l


const FE_STYLE_PATH := "res://ui/frontend/FeStyle.gd"
static var _font_cache: Dictionary = {}

## Project UI font (Chakra Petch via FeStyle.font(weight)); Godot's fallback font if FeStyle is unavailable.
static func _project_font(weight: StringName) -> Font:
	if _font_cache.has(weight):
		return _font_cache[weight]
	var f: Font = null
	if ResourceLoader.exists(FE_STYLE_PATH):
		var s: Script = load(FE_STYLE_PATH) as Script
		if s != null:
			var v: Variant = s.call(&"font", weight)
			if v is Font:
				f = v
	if f == null:
		f = ThemeDB.fallback_font
	_font_cache[weight] = f
	return f


static func _has_project_font() -> bool:
	return _project_font(&"bold") != ThemeDB.fallback_font


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_bar_top = ColorRect.new()
	_bar_top.name = "BarTop"
	_bar_top.color = COL_BAR
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar_top)
	_bar_bottom = ColorRect.new()
	_bar_bottom.name = "BarBottom"
	_bar_bottom.color = COL_BAR
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar_bottom)

	# Subtitles
	_sub_box = VBoxContainer.new()
	_sub_box.name = "Subtitles"
	_sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_box.alignment = BoxContainer.ALIGNMENT_END
	_sub_box.add_theme_constant_override(&"separation", 2)
	_sub_box.visible = false
	# Backing box (Settings accessibility/subtitle_background), drawn behind the text and fitted to it.
	_sub_bg = Panel.new()
	_sub_bg.name = "SubtitleBackground"
	_sub_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sbf := StyleBoxFlat.new()
	sbf.bg_color = Color(0.0, 0.0, 0.0, 0.62)
	sbf.set_corner_radius_all(6)
	_sub_bg.add_theme_stylebox_override(&"panel", sbf)
	_sub_bg.visible = false
	_root.add_child(_sub_bg)
	_root.add_child(_sub_box)
	_speaker_label = _make_label(BASE_SPEAKER_PX, COL_GOLD, 4, &"bold")
	_speaker_label.name = "Speaker"
	_speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speaker_label.uppercase = true
	_sub_box.add_child(_speaker_label)
	_subtitle_label = _make_label(BASE_SUBTITLE_PX, COL_TEXT, 5)
	_subtitle_label.name = "Line"
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_box.add_child(_subtitle_label)

	# Title card
	_title_root = Control.new()
	_title_root.name = "TitleCard"
	_title_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.visible = false
	_root.add_child(_title_root)
	# Dark band with soft top/bottom falloff (vignette-style) so the gold reads over any shot.
	_title_band = TextureRect.new()
	_title_band.name = "Band"
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	grad.colors = PackedColorArray([
		Color(0, 0, 0, 0.0), Color(0, 0, 0, TITLE_BAND_ALPHA),
		Color(0, 0, 0, TITLE_BAND_ALPHA), Color(0, 0, 0, 0.0)])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 4
	gtex.height = 64
	gtex.fill_from = Vector2(0.0, 0.0)
	gtex.fill_to = Vector2(0.0, 1.0)
	_title_band.texture = gtex
	_title_band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_band.stretch_mode = TextureRect.STRETCH_SCALE
	_title_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(_title_band)
	_title_rule_top = ColorRect.new()
	_title_rule_top.color = COL_TITLE_FILL
	_title_rule_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(_title_rule_top)
	_title_rule_bottom = ColorRect.new()
	_title_rule_bottom.color = COL_TITLE_FILL
	_title_rule_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(_title_rule_bottom)
	_title_font = FontVariation.new()
	_title_font.base_font = _project_font(&"bold")
	# Chakra Petch Bold is already heavy; only the fallback font needs strong synthetic emboldening.
	_title_font.variation_embolden = 0.35 if _has_project_font() else 1.2
	_title_font.spacing_glyph = 6
	_title_text_root = Control.new()
	_title_text_root.name = "TitleText"
	_title_text_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_root.add_child(_title_text_root)
	# Base: solid rich gold, heavy dark outline, soft wide drop shadow.
	_title_label = _make_label(TITLE_PX, COL_TITLE_FILL, 16)
	_title_label.name = "Title"
	_title_label.add_theme_font_override(&"font", _title_font)
	_title_label.add_theme_color_override(&"font_outline_color", COL_TITLE_OUTLINE)
	_title_label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	_title_label.add_theme_constant_override(&"shadow_offset_x", 0)
	_title_label.add_theme_constant_override(&"shadow_offset_y", 8)
	_title_label.add_theme_constant_override(&"shadow_outline_size", 22)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_text_root.add_child(_title_label)
	# Highlight: same glyphs in cream-gold, clipped to the upper half (two-tone metallic read).
	_title_hi_clip = Control.new()
	_title_hi_clip.name = "Highlight"
	_title_hi_clip.clip_contents = true
	_title_hi_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_text_root.add_child(_title_hi_clip)
	_title_hi_label = Label.new()
	_title_hi_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_hi_label.add_theme_font_size_override(&"font_size", TITLE_PX)
	_title_hi_label.add_theme_font_override(&"font", _title_font)
	_title_hi_label.add_theme_color_override(&"font_color", COL_TITLE_HI)
	_title_hi_label.add_theme_constant_override(&"outline_size", 0)
	_title_hi_label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0))
	_title_hi_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_hi_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_hi_clip.add_child(_title_hi_label)
	var sub_font := FontVariation.new()
	sub_font.base_font = _project_font(&"medium")
	sub_font.variation_embolden = 0.0 if _has_project_font() else 0.4
	sub_font.spacing_glyph = 5
	_title_sub_label = _make_label(TITLE_SUB_PX, COL_TEXT, 4)
	_title_sub_label.name = "Subtitle"
	_title_sub_label.add_theme_font_override(&"font", sub_font)
	_title_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_sub_label.uppercase = true
	_title_root.add_child(_title_sub_label)

	# Skip hint: [ring] Hold SPACE to skip   Skip votes 1/3
	_skip_box = HBoxContainer.new()
	_skip_box.name = "SkipHint"
	_skip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_box.add_theme_constant_override(&"separation", 10)
	_skip_box.visible = false
	_root.add_child(_skip_box)
	_skip_ring = Control.new()
	_skip_ring.name = "Ring"
	_skip_ring.custom_minimum_size = Vector2(26, 26)
	_skip_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_ring.draw.connect(_draw_skip_ring)
	_skip_box.add_child(_skip_ring)
	_skip_label = _make_label(18, COL_HINT, 3)
	_skip_label.name = "Label"
	_skip_label.text = _skip_hint_text
	_skip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_skip_box.add_child(_skip_label)
	_votes_label = _make_label(18, COL_GOLD, 3)
	_votes_label.name = "Votes"
	_votes_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_votes_label.visible = false
	_skip_box.add_child(_votes_label)

	# Fade on top of everything.
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	_root.add_child(_fade)


func _draw_skip_ring() -> void:
	var c := _skip_ring.size * 0.5
	var r := minf(c.x, c.y) - 2.0
	_skip_ring.draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.25), 3.0, true)
	if _skip_progress > 0.001:
		var start := -PI * 0.5
		_skip_ring.draw_arc(c, r, start, start + TAU * _skip_progress, 40, COL_GOLD, 3.5, true)
	# key glyph dot
	_skip_ring.draw_circle(c, 3.0, COL_GOLD if _skip_progress >= 1.0 else Color(1, 1, 1, 0.6))
