extends RefCounted

## Shared Editorial Minimalism UI Design System for Protocol: Boilermaker (M_REMASTER_UI).
## GTA VI x Control architectural restraint: matte frosted charcoal surfaces, crisp 1 px hairlines,
## off-white editorial typography, restrained matte Purdue Gold accent, and muted crimson alerts.
##
## PACKAGING INVARIANT: Fonts prefer ResourceLoader.load() for Godot-imported .fontdata inside
## exported builds and fall back cleanly to FontFile.load_dynamic_font() during pre-import dev runs.

# ==============================================================================
# FROZEN EDITORIAL MINIMALISM PALETTE (GTA VI x Control)
# ==============================================================================
const MATTE_BG_PRIMARY: Color = Color(0.055, 0.067, 0.086, 0.78)
const MATTE_BG_ELEVATED: Color = Color(0.071, 0.086, 0.110, 0.86)
const MATTE_BG_DEEP: Color = Color(0.043, 0.055, 0.075, 0.86)
const MATTE_BG_SUBTLE: Color = Color(0.055, 0.067, 0.086, 0.62)
const SURFACE_HOVER: Color = Color(0.118, 0.141, 0.180, 0.92)
const SCRIM_MODAL: Color = Color(0.031, 0.039, 0.055, 0.68)
const HAIRLINE_SUBTLE: Color = Color(1.000, 1.000, 1.000, 0.12)
const HAIRLINE_STRONG: Color = Color(1.000, 1.000, 1.000, 0.22)
const OFF_WHITE: Color = Color(0.953, 0.941, 0.918, 1.00)
const SLATE_MUTED: Color = Color(0.608, 0.639, 0.686, 1.00)
const STEEL_ARMOR: Color = Color(0.569, 0.635, 0.710, 1.00)
const PURDUE_GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
const GOLD_SUBTLE_FILL: Color = Color(0.812, 0.655, 0.322, 0.14)
const CRIMSON_MUTED: Color = Color(0.788, 0.275, 0.275, 1.00)
const SAGE_OK: Color = Color(0.420, 0.690, 0.565, 1.00)
const TEXT_SHADOW_SOFT: Color = Color(0.020, 0.024, 0.032, 0.76)

# ==============================================================================
# LEGACY ALIASES (Preserved for 100% backward compatibility — ZERO neon cyan!)
# ==============================================================================
const GLASS_BG_TOP: Color = Color(0.067, 0.082, 0.106, 0.78)
const GLASS_BG_BOT: Color = Color(0.055, 0.067, 0.086, 0.82)
const SURFACE_WELL: Color = MATTE_BG_DEEP
const GOLD_PURDUE: Color = PURDUE_GOLD_MATTE
const GOLD_BRIGHT: Color = Color(0.875, 0.733, 0.427, 1.00)
const CYAN_TACTICAL: Color = STEEL_ARMOR
const CRIMSON_ALERT: Color = CRIMSON_MUTED
const EMERALD_OK: Color = SAGE_OK
const TEXT_PRIMARY: Color = OFF_WHITE
const TEXT_MUTED: Color = SLATE_MUTED
const COLOR_SHADOW_DEFAULT: Color = TEXT_SHADOW_SOFT
const PORTRAIT_GLASS_BG: Color = Color(0.055, 0.067, 0.086, 1.00)

const SHADER_GLASS_PATH: String = "res://shaders/hud_glass_panel.gdshader"
const SHADER_PORTRAIT_PATH: String = "res://shaders/advisor_portrait_comm.gdshader"
const META_GLASS_RESIZE_BOUND: StringName = &"_ui_theme_glass_resize_bound"

## One typographic identity: display/body roles use Chakra Petch (same files as FeStyle / PveHUD).
## Mono roles keep IBM Plex Mono for tabular numerals.
const FONT_PATHS: Dictionary = {
	&"display_bold": "res://ui/frontend/fonts/ChakraPetch-Bold.ttf",
	&"display_semibold": "res://ui/frontend/fonts/ChakraPetch-SemiBold.ttf",
	&"body_medium": "res://ui/frontend/fonts/ChakraPetch-Medium.ttf",
	&"body_regular": "res://ui/frontend/fonts/ChakraPetch-Regular.ttf",
	&"mono_bold": "res://assets/fonts/IBMPlexMono-Bold.ttf",
	&"mono_regular": "res://assets/fonts/IBMPlexMono-Regular.ttf",
}

const FONT_ALIASES: Dictionary = {
	&"display": &"display_bold",
	&"heading": &"display_bold",
	&"ui": &"body_medium",
	&"body": &"body_regular",
	&"caption": &"body_regular",
	&"mono": &"mono_bold",
	&"numeral": &"mono_bold",
}

const ICON_PATHS: Dictionary = {
	# Weapons (canonical GameState IDs + short/explicit aliases)
	&"coil_nailer_2k1": "res://assets/textures/ui/icon_weapon_coil_nailer.png",
	&"weapon_coil_nailer": "res://assets/textures/ui/icon_weapon_coil_nailer.png",
	&"icon_weapon_coil_nailer": "res://assets/textures/ui/icon_weapon_coil_nailer.png",
	&"cryo_scatter_12": "res://assets/textures/ui/icon_weapon_cryo_scatter.png",
	&"weapon_cryo_scatter": "res://assets/textures/ui/icon_weapon_cryo_scatter.png",
	&"icon_weapon_cryo_scatter": "res://assets/textures/ui/icon_weapon_cryo_scatter.png",
	&"zucrow_carbine": "res://assets/textures/ui/icon_weapon_zucrow_carbine.png",
	&"weapon_zucrow_carbine": "res://assets/textures/ui/icon_weapon_zucrow_carbine.png",
	&"icon_weapon_zucrow_carbine": "res://assets/textures/ui/icon_weapon_zucrow_carbine.png",
	&"lorentz_railgun": "res://assets/textures/ui/icon_weapon_lorentz_railgun.png",
	&"weapon_lorentz_railgun": "res://assets/textures/ui/icon_weapon_lorentz_railgun.png",
	&"icon_weapon_lorentz_railgun": "res://assets/textures/ui/icon_weapon_lorentz_railgun.png",
	# Quickhacks
	&"hack_short_circuit": "res://assets/textures/ui/icon_hack_short_circuit.png",
	&"icon_hack_short_circuit": "res://assets/textures/ui/icon_hack_short_circuit.png",
	&"hack_optic_blind": "res://assets/textures/ui/icon_hack_optic_blind.png",
	&"icon_hack_optic_blind": "res://assets/textures/ui/icon_hack_optic_blind.png",
	&"hack_iff_frenzy": "res://assets/textures/ui/icon_hack_iff_frenzy.png",
	&"icon_hack_iff_frenzy": "res://assets/textures/ui/icon_hack_iff_frenzy.png",
	&"hack_can_hijack": "res://assets/textures/ui/icon_hack_can_hijack.png",
	&"icon_hack_can_hijack": "res://assets/textures/ui/icon_hack_can_hijack.png",
	# Grenades
	&"grenade_emp": "res://assets/textures/ui/icon_grenade_emp.png",
	&"icon_grenade_emp": "res://assets/textures/ui/icon_grenade_emp.png",
	&"grenade_thermite": "res://assets/textures/ui/icon_grenade_thermite.png",
	&"icon_grenade_thermite": "res://assets/textures/ui/icon_grenade_thermite.png",
	# Heat Stars
	&"star_filled": "res://assets/textures/ui/icon_star_filled.png",
	&"icon_star_filled": "res://assets/textures/ui/icon_star_filled.png",
	&"star_empty": "res://assets/textures/ui/icon_star_empty.png",
	&"icon_star_empty": "res://assets/textures/ui/icon_star_empty.png",
	# Vitals / Boss / Mentor
	&"vital_hp": "res://assets/textures/ui/icon_vital_hp.png",
	&"icon_vital_hp": "res://assets/textures/ui/icon_vital_hp.png",
	&"vital_armor": "res://assets/textures/ui/icon_vital_armor.png",
	&"icon_vital_armor": "res://assets/textures/ui/icon_vital_armor.png",
	&"boss_crown": "res://assets/textures/ui/icon_boss_crown.png",
	&"icon_boss_crown": "res://assets/textures/ui/icon_boss_crown.png",
	&"mentor_witt": "res://assets/textures/ui/icon_mentor_witt.png",
	&"icon_mentor_witt": "res://assets/textures/ui/icon_mentor_witt.png",
}

# Exact 5 static cache variables verified by Tier-5 T5_03.
static var _font_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _white_pixel_tex: ImageTexture = null
static var _glass_shader: Shader = null
static var _portrait_shader: Shader = null


static func clear_cache() -> void:
	for key: Variant in _font_cache.keys():
		var cached: Variant = _font_cache[key]
		if cached is FontFile:
			(cached as FontFile).fallbacks = []
		elif cached is FontVariation:
			(cached as FontVariation).base_font = null
	_font_cache.clear()
	_icon_cache.clear()
	_white_pixel_tex = null
	_glass_shader = null
	_portrait_shader = null


# ==============================================================================
# TYPOGRAPHY (Space Grotesk + Inter + IBM Plex Mono, Pre-Import Safe)
# ==============================================================================
static func get_font(role: StringName = &"body") -> Font:
	var canonical: StringName = role
	if FONT_ALIASES.has(canonical):
		canonical = FONT_ALIASES[canonical] as StringName

	if canonical == &"micro":
		if _font_cache.has(&"micro"):
			var cached_micro: Font = _font_cache[&"micro"] as Font
			if cached_micro != null:
				return cached_micro
		var base_mono: Font = get_font(&"mono_regular")
		var micro_var := FontVariation.new()
		micro_var.base_font = base_mono
		micro_var.spacing_glyph = 1
		_font_cache[&"micro"] = micro_var
		return micro_var

	if not FONT_PATHS.has(canonical):
		canonical = &"body_regular"

	if _font_cache.has(canonical):
		var cached_font: Font = _font_cache[canonical] as Font
		if cached_font != null:
			return cached_font

	var path: String = String(FONT_PATHS[canonical])
	var fallback: Font = ThemeDB.fallback_font
	var font_res: Font = null

	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Font:
			font_res = loaded as Font

	if font_res == null and FileAccess.file_exists(path):
		var ff := FontFile.new()
		if ff.load_dynamic_font(path) == OK:
			font_res = ff

	if font_res != null:
		_font_cache[canonical] = font_res
		if font_res is FontFile:
			var ff_res: FontFile = font_res as FontFile
			var fbs: Array[Font] = ff_res.fallbacks.duplicate()
			# Attach Inter-Regular fallback on SpaceGrotesk & IBMPlexMono so U+2605/U+2606 stars render cleanly.
			if canonical != &"body_regular" and canonical != &"body_medium":
				var inter_fb: Font = get_font(&"body_regular")
				if inter_fb != null and inter_fb != ff_res and not fbs.has(inter_fb):
					fbs.append(inter_fb)
			if fallback != null and fallback != ff_res and not fbs.has(fallback):
				fbs.append(fallback)
			ff_res.fallbacks = fbs
		return font_res

	return fallback


# ==============================================================================
# 2X RETINA MONOCHROME SILHOUETTE ICONS
# ==============================================================================
static func get_icon(icon_id: StringName) -> Texture2D:
	if not ICON_PATHS.has(icon_id):
		return null
	var path: String = String(ICON_PATHS[icon_id])
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			var tex: Texture2D = loaded as Texture2D
			_icon_cache[path] = tex
			return tex
	return null


# ==============================================================================
# EDITORIAL MATTE CHARCOAL PANELS (hud_glass_panel.gdshader)
# ==============================================================================
static func apply_glass_panel(panel: Control, accent: Color = PURDUE_GOLD_MATTE, opts: Dictionary = {}) -> ShaderMaterial:
	if panel == null:
		return null

	var pad_h: float = _opt_float(opts, "pad_h", 0.0)
	var pad_v: float = _opt_float(opts, "pad_v", 0.0)
	var pad_left: float = _opt_float(opts, "pad_left", pad_h)
	var pad_right: float = _opt_float(opts, "pad_right", pad_h)
	var pad_top: float = _opt_float(opts, "pad_top", pad_v)
	var pad_bottom: float = _opt_float(opts, "pad_bottom", pad_v)

	var bg_top: Color = _opt_color(opts, "bg_top", _opt_color(opts, "bg_top_color", GLASS_BG_TOP))
	var bg_bot: Color = _opt_color(opts, "bg_bot", _opt_color(opts, "bg_bottom_color", GLASS_BG_BOT))
	var border_col: Color = _opt_color(opts, "border_color", HAIRLINE_SUBTLE)
	var border_w: float = _opt_float(opts, "border_thickness", 1.0)
	var radius_px: float = clampf(_opt_float(opts, "corner_radius", 2.0), 0.0, 16.0)
	var left_accent_w: float = clampf(_opt_float(opts, "left_accent_width", 0.0), 0.0, 6.0)
	var top_accent_w: float = clampf(_opt_float(opts, "top_accent_width", 0.0), 0.0, 1.0)

	var shader: Shader = _get_glass_shader()
	if shader == null:
		var fallback_sb: StyleBoxFlat = make_editorial_panel_stylebox(
			bg_bot,
			border_col,
			accent if left_accent_w > 0.1 else Color(0.0, 0.0, 0.0, 0.0),
			int(roundf(left_accent_w)),
			int(roundf(radius_px)),
			pad_left,
			pad_top
		)
		fallback_sb.content_margin_right = pad_right
		fallback_sb.content_margin_bottom = pad_bottom
		panel.add_theme_stylebox_override(&"panel", fallback_sb)
		return null

	# Bind 1x1 white StyleBoxTexture so Godot 4.6 emits clean [0, 1]^2 quad UVs
	# without adding any extra child Control nodes to the scene tree.
	var sb_tex := StyleBoxTexture.new()
	sb_tex.texture = _get_white_pixel_texture()
	sb_tex.texture_margin_left = 0.0
	sb_tex.texture_margin_top = 0.0
	sb_tex.texture_margin_right = 0.0
	sb_tex.texture_margin_bottom = 0.0
	sb_tex.content_margin_left = pad_left
	sb_tex.content_margin_right = pad_right
	sb_tex.content_margin_top = pad_top
	sb_tex.content_margin_bottom = pad_bottom
	panel.add_theme_stylebox_override(&"panel", sb_tex)

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"bg_top_color", bg_top)
	mat.set_shader_parameter(&"bg_bottom_color", bg_bot)
	mat.set_shader_parameter(&"border_color", border_col)
	mat.set_shader_parameter(&"accent_color", accent)
	mat.set_shader_parameter(&"corner_radius", radius_px)
	mat.set_shader_parameter(&"left_accent_width", left_accent_w)
	mat.set_shader_parameter(&"border_thickness", clampf(border_w, 0.5, 4.0))
	mat.set_shader_parameter(&"top_accent_width", top_accent_w)
	# Force all legacy chamfer / bracket / scanline / glow / pulse effects off.
	mat.set_shader_parameter(&"chamfer_tl", 0.0)
	mat.set_shader_parameter(&"chamfer_tr", 0.0)
	mat.set_shader_parameter(&"chamfer_bl", 0.0)
	mat.set_shader_parameter(&"chamfer_br", 0.0)
	mat.set_shader_parameter(&"bracket_length", 0.0)
	mat.set_shader_parameter(&"scanline_strength", 0.0)
	mat.set_shader_parameter(&"glow_intensity", 0.0)
	mat.set_shader_parameter(&"pulse_speed", 0.0)

	panel.material = mat
	_sync_glass_panel_size(panel)

	var weak_panel: WeakRef = weakref(panel)
	var sync_cb: Callable = func() -> void:
		var ref_obj: Object = weak_panel.get_ref()
		if ref_obj is Control:
			_sync_glass_panel_size(ref_obj as Control)

	if not panel.has_meta(META_GLASS_RESIZE_BOUND):
		panel.set_meta(META_GLASS_RESIZE_BOUND, true)
		panel.resized.connect(sync_cb)

	sync_cb.call_deferred()
	return mat


static func update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.12, _pulse_speed: float = -1.0) -> void:
	if panel == null:
		return
	var safe_alpha: float = clampf(border_alpha, 0.0, 0.28)
	var border_col: Color = HAIRLINE_SUBTLE if border_alpha >= 0.40 else Color(accent.r, accent.g, accent.b, safe_alpha)
	if panel.material is ShaderMaterial:
		var mat: ShaderMaterial = panel.material as ShaderMaterial
		mat.set_shader_parameter(&"accent_color", accent)
		mat.set_shader_parameter(&"border_color", border_col)
		mat.set_shader_parameter(&"pulse_speed", 0.0)
	elif panel.has_theme_stylebox_override(&"panel"):
		var sb: StyleBox = panel.get_theme_stylebox(&"panel")
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).border_color = border_col


# ==============================================================================
# EDITORIAL STUDIO PORTRAIT SHADER (advisor_portrait_comm.gdshader)
# ==============================================================================
static func make_advisor_portrait_material(accent: Color = PURDUE_GOLD_MATTE, profile_mode: float = 0.0) -> ShaderMaterial:
	var shader: Shader = _get_portrait_shader()
	if shader == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"accent_color", accent)
	mat.set_shader_parameter(&"glass_bg_color", PORTRAIT_GLASS_BG)
	mat.set_shader_parameter(&"profile_mode", clampf(profile_mode, 0.0, 1.0))
	mat.set_shader_parameter(&"scanline_intensity", 0.0)
	mat.set_shader_parameter(&"wall_replace_strength", 0.0)
	mat.set_shader_parameter(&"chamfer_px", 2.0)
	mat.set_shader_parameter(&"vignette_strength", 0.32)
	mat.set_shader_parameter(&"hairline_color", Color(1.0, 1.0, 1.0, 0.14))
	return mat


static func update_advisor_portrait_material(mat: ShaderMaterial, accent: Color, profile_mode: float = 0.0) -> void:
	if mat == null:
		return
	mat.set_shader_parameter(&"accent_color", accent)
	mat.set_shader_parameter(&"profile_mode", clampf(profile_mode, 0.0, 1.0))
	mat.set_shader_parameter(&"scanline_intensity", 0.0)
	mat.set_shader_parameter(&"wall_replace_strength", 0.0)
	mat.set_shader_parameter(&"chamfer_px", 2.0)


# ==============================================================================
# NEW EDITORIAL MINIMALISM HELPERS (Frozen Cross-Worker Contract)
# ==============================================================================
static func apply_frameless_panel(panel: Control) -> void:
	if panel == null:
		return
	panel.material = null
	var empty_sb := StyleBoxEmpty.new()
	panel.add_theme_stylebox_override(&"panel", empty_sb)


static func make_editorial_panel_stylebox(
	bg: Color = MATTE_BG_PRIMARY,
	border: Color = HAIRLINE_SUBTLE,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 10.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	var safe_r: int = clampi(radius_px, 0, 8)
	var use_left_accent: bool = left_w > 0 and left_accent.a > 0.005
	if use_left_accent:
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
	else:
		sb.border_color = Color(0.0, 0.0, 0.0, 0.0)
		sb.border_width_left = 0
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	sb.corner_detail = 4
	sb.corner_radius_top_left = safe_r
	sb.corner_radius_top_right = safe_r
	sb.corner_radius_bottom_left = safe_r
	sb.corner_radius_bottom_right = safe_r
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_hairline_divider(
	node_name: String = "HairlineDivider",
	col: Color = HAIRLINE_SUBTLE,
	thickness: float = 1.0,
	vertical: bool = false
) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = node_name if not node_name.is_empty() else "HairlineDivider"
	rect.color = col
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe_t: float = clampf(thickness, 1.0, 4.0) if is_finite(thickness) else 1.0
	if vertical:
		rect.custom_minimum_size = Vector2(safe_t, 0.0)
		rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		rect.custom_minimum_size = Vector2(0.0, safe_t)
		rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rect


static func style_floating_label(lbl: Control, role: StringName, font_px: int, color: Color) -> void:
	if lbl == null:
		return
	style_label(lbl, role, font_px, color, true)
	var floating_shadow := Color(0.012, 0.015, 0.024, 0.88)
	var safe_px: int = maxi(font_px, 1)
	var outline_sz: int = 1 if safe_px <= 12 else (2 if safe_px <= 18 else 3)
	lbl.add_theme_color_override(&"font_shadow_color", floating_shadow)
	lbl.add_theme_constant_override(&"shadow_offset_x", 1)
	lbl.add_theme_constant_override(&"shadow_offset_y", 1)
	lbl.add_theme_constant_override(&"shadow_outline_size", outline_sz)


static func sanitize_editorial_text(text: String) -> String:
	if text.is_empty() or not text.contains("//"):
		return text
	var out: String = ""
	var n: int = text.length()
	var i: int = 0
	while i < n:
		if i + 1 < n and text[i] == "/" and text[i + 1] == "/":
			# Preserve URI scheme delimiters (res://, user://, http://, https://, etc.).
			if i > 0 and text[i - 1] == ":":
				out += "//"
				i += 2
				continue
			while out.ends_with(" "):
				out = out.left(out.length() - 1)
			i += 2
			while i < n and text[i] == " ":
				i += 1
			out += "  \u00b7  "
		else:
			out += text[i]
			i += 1
	return out


# ==============================================================================
# ARCHITECTURAL STYLEBOXES, BUTTONS, LABELS & PROGRESS BARS
# ==============================================================================
static func make_chamfered_stylebox(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 2,
	chamfer_px: int = 2,
	pad_h: float = 8.0,
	pad_v: float = 6.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	var safe_bw: int = clampi(border_w, 0, 2)
	var safe_lw: int = clampi(left_w, 0, 3)
	var safe_r: int = mini(maxi(chamfer_px, 0), 3)
	sb.border_width_left = safe_lw
	sb.border_width_top = safe_bw
	sb.border_width_right = safe_bw
	sb.border_width_bottom = safe_bw
	sb.corner_detail = 4
	sb.corner_radius_top_left = safe_r
	sb.corner_radius_top_right = safe_r
	sb.corner_radius_bottom_left = safe_r
	sb.corner_radius_bottom_right = safe_r
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_button(
	btn: Button,
	accent: Color = PURDUE_GOLD_MATTE,
	is_active: bool = false,
	is_disabled: bool = false,
	font_px: int = 14
) -> void:
	if btn == null:
		return
	var safe_px: int = maxi(font_px, 1)
	var font_res: Font = get_font(&"body_medium")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", safe_px)

	var active_bg := Color(
		lerpf(MATTE_BG_ELEVATED.r, accent.r, 0.14),
		lerpf(MATTE_BG_ELEVATED.g, accent.g, 0.14),
		lerpf(MATTE_BG_ELEVATED.b, accent.b, 0.14),
		0.92
	)
	var pressed_bg := Color(
		lerpf(SURFACE_HOVER.r, accent.r, 0.18),
		lerpf(SURFACE_HOVER.g, accent.g, 0.18),
		lerpf(SURFACE_HOVER.b, accent.b, 0.18),
		0.96
	)
	var disabled_bg := Color(MATTE_BG_SUBTLE.r, MATTE_BG_SUBTLE.g, MATTE_BG_SUBTLE.b, 0.56)
	var disabled_border := Color(1.0, 1.0, 1.0, 0.06)

	var normal_sb: StyleBoxFlat
	if is_disabled:
		normal_sb = make_editorial_panel_stylebox(disabled_bg, disabled_border, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 8.0)
	elif is_active:
		normal_sb = make_editorial_panel_stylebox(active_bg, HAIRLINE_SUBTLE, accent, 2, 2, 14.0, 8.0)
	else:
		normal_sb = make_editorial_panel_stylebox(MATTE_BG_ELEVATED, HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 8.0)

	var hover_sb: StyleBoxFlat = make_editorial_panel_stylebox(
		SURFACE_HOVER,
		HAIRLINE_STRONG,
		accent if is_active else Color(0.0, 0.0, 0.0, 0.0),
		2 if is_active else 0,
		2,
		14.0,
		8.0
	)
	var pressed_sb: StyleBoxFlat = make_editorial_panel_stylebox(pressed_bg, HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0)
	var focus_sb: StyleBoxFlat = make_editorial_panel_stylebox(SURFACE_HOVER, HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0)
	var disabled_sb: StyleBoxFlat = make_editorial_panel_stylebox(disabled_bg, disabled_border, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 8.0)

	btn.add_theme_stylebox_override(&"normal", normal_sb)
	btn.add_theme_stylebox_override(&"hover", hover_sb)
	btn.add_theme_stylebox_override(&"pressed", pressed_sb)
	btn.add_theme_stylebox_override(&"focus", focus_sb)
	btn.add_theme_stylebox_override(&"disabled", disabled_sb)

	var text_col: Color = Color(SLATE_MUTED.r, SLATE_MUTED.g, SLATE_MUTED.b, 0.58) if is_disabled else OFF_WHITE
	btn.add_theme_color_override(&"font_color", text_col)
	btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.992, 0.976, 1.0))
	btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_color_override(&"font_focus_color", OFF_WHITE)
	btn.add_theme_color_override(&"font_disabled_color", Color(SLATE_MUTED.r, SLATE_MUTED.g, SLATE_MUTED.b, 0.55))


static func style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var safe_px: int = maxi(font_px, 1)
	var font_res: Font = get_font(role)

	if lbl is RichTextLabel:
		var rtl: RichTextLabel = lbl as RichTextLabel
		if font_res != null:
			rtl.add_theme_font_override(&"normal_font", font_res)
		var bold_font: Font = get_font(&"display_bold")
		if bold_font != null:
			rtl.add_theme_font_override(&"bold_font", bold_font)
		var mono_font: Font = get_font(&"mono_regular")
		if mono_font != null:
			rtl.add_theme_font_override(&"mono_font", mono_font)
		rtl.add_theme_font_size_override(&"normal_font_size", safe_px)
		rtl.add_theme_font_size_override(&"bold_font_size", safe_px)
		rtl.add_theme_font_size_override(&"mono_font_size", safe_px)
		rtl.add_theme_color_override(&"default_color", color)
		if shadow:
			rtl.add_theme_color_override(&"font_shadow_color", TEXT_SHADOW_SOFT)
			rtl.add_theme_constant_override(&"shadow_offset_x", 0)
			rtl.add_theme_constant_override(&"shadow_offset_y", 1)
			rtl.add_theme_constant_override(&"shadow_outline_size", 2)
		else:
			rtl.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))
			rtl.add_theme_constant_override(&"shadow_offset_x", 0)
			rtl.add_theme_constant_override(&"shadow_offset_y", 0)
			rtl.add_theme_constant_override(&"shadow_outline_size", 0)
		return

	if font_res != null:
		lbl.add_theme_font_override(&"font", font_res)
	lbl.add_theme_font_size_override(&"font_size", safe_px)
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", TEXT_SHADOW_SOFT)
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 1)
		lbl.add_theme_constant_override(&"shadow_outline_size", 2)
	else:
		lbl.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 0)
		lbl.add_theme_constant_override(&"shadow_outline_size", 0)


static func style_progress_bar(
	bar: ProgressBar,
	fill_col: Color,
	bg_col: Color = MATTE_BG_DEEP,
	chamfer_px: int = 1
) -> void:
	if bar == null:
		return
	bar.show_percentage = false
	var safe_r: int = mini(maxi(chamfer_px, 0), 2)
	var bg_sb: StyleBoxFlat = make_editorial_panel_stylebox(bg_col, Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, safe_r, 0.0, 0.0)
	var fill_sb: StyleBoxFlat = make_editorial_panel_stylebox(fill_col, Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, safe_r, 0.0, 0.0)
	bar.add_theme_stylebox_override(&"background", bg_sb)
	bar.add_theme_stylebox_override(&"fill", fill_sb)


# ==============================================================================
# INTERNAL HELPERS
# ==============================================================================
static func _get_white_pixel_texture() -> ImageTexture:
	if _white_pixel_tex == null:
		var img: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color(1.0, 1.0, 1.0, 1.0))
		_white_pixel_tex = ImageTexture.create_from_image(img)
	return _white_pixel_tex


static func _get_glass_shader() -> Shader:
	if _glass_shader == null and ResourceLoader.exists(SHADER_GLASS_PATH):
		var loaded: Resource = ResourceLoader.load(SHADER_GLASS_PATH)
		if loaded is Shader:
			_glass_shader = loaded as Shader
	return _glass_shader


static func _get_portrait_shader() -> Shader:
	if _portrait_shader == null and ResourceLoader.exists(SHADER_PORTRAIT_PATH):
		var loaded: Resource = ResourceLoader.load(SHADER_PORTRAIT_PATH)
		if loaded is Shader:
			_portrait_shader = loaded as Shader
	return _portrait_shader


static func _sync_glass_panel_size(panel: Control) -> void:
	if panel == null or not (panel.material is ShaderMaterial):
		return
	var sz: Vector2 = panel.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = panel.custom_minimum_size
	var mat: ShaderMaterial = panel.material as ShaderMaterial
	if sz.x > 1.0 and sz.y > 1.0:
		mat.set_shader_parameter(&"panel_size", sz)
	else:
		mat.set_shader_parameter(&"panel_size", Vector2.ZERO)


static func _opt_float(opts: Dictionary, key: String, fallback: float) -> float:
	if opts.has(key):
		var val: Variant = opts[key]
		if val is float or val is int:
			var fval: float = float(val)
			if is_finite(fval):
				return fval
	return fallback


static func _opt_color(opts: Dictionary, key: String, fallback: Color) -> Color:
	if opts.has(key):
		var val: Variant = opts[key]
		if val is Color:
			return val as Color
	return fallback
