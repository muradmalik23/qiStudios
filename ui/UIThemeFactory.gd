extends RefCounted

## Shared AAA Diegetic UI Design System for Protocol: Boilermaker (M_GUI_AAA).
## Centralizes semantic color tokens, bundled static typography, 2x retina icon lookup,
## pure analytic-SDF chamfered smoked-glass ShaderMaterials, encrypted Professor Witt
## comm-link portrait materials, and cohesive StyleBoxFlat builders.
##
## PACKAGING INVARIANT: All .ttf, .png, and .gdshader resources are loaded strictly via
## ResourceLoader.load() (never raw filesystem byte reads) so Godot's export_filter
## bundles imported .fontdata/.ctex assets cleanly into build/ProtocolBoilermaker.exe.

# ==============================================================================
# FROZEN SEMANTIC COLOR PALETTE (Purdue Academic Noir x Tactical Cyberpunk)
# ==============================================================================
const GLASS_BG_TOP: Color = Color(0.039, 0.063, 0.094, 0.84)
const GLASS_BG_BOT: Color = Color(0.020, 0.031, 0.051, 0.90)
const SURFACE_WELL: Color = Color(0.051, 0.078, 0.122, 0.92)
const GOLD_PURDUE: Color = Color(0.847, 0.710, 0.416, 1.00)
const GOLD_BRIGHT: Color = Color(0.941, 0.769, 0.318, 1.00)
const CYAN_TACTICAL: Color = Color(0.306, 0.886, 1.000, 1.00)
const CRIMSON_ALERT: Color = Color(1.000, 0.231, 0.306, 1.00)
const EMERALD_OK: Color = Color(0.235, 0.878, 0.608, 1.00)
const TEXT_PRIMARY: Color = Color(0.957, 0.949, 0.925, 1.00)
const TEXT_MUTED: Color = Color(0.561, 0.608, 0.682, 1.00)

const COLOR_SHADOW_DEFAULT: Color = Color(0.008, 0.012, 0.020, 0.84)
const PORTRAIT_GLASS_BG: Color = Color(0.031, 0.047, 0.078, 1.00)

const SHADER_GLASS_PATH: String = "res://shaders/hud_glass_panel.gdshader"
const SHADER_PORTRAIT_PATH: String = "res://shaders/advisor_portrait_comm.gdshader"
const META_GLASS_RESIZE_BOUND: StringName = &"_ui_theme_glass_resize_bound"

const FONT_PATHS: Dictionary = {
	&"display_bold": "res://assets/fonts/ChakraPetch-Bold.ttf",
	&"display_semibold": "res://assets/fonts/ChakraPetch-SemiBold.ttf",
	&"body_medium": "res://assets/fonts/SpaceGrotesk-Medium.ttf",
	&"body_regular": "res://assets/fonts/SpaceGrotesk-Regular.ttf",
	&"mono_bold": "res://assets/fonts/JetBrainsMono-Bold.ttf",
	&"mono_regular": "res://assets/fonts/JetBrainsMono-Regular.ttf",
}

const FONT_ALIASES: Dictionary = {
	&"display": &"display_bold",
	&"ui": &"body_medium",
	&"body": &"body_regular",
	&"mono": &"mono_bold",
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

static var _font_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _white_pixel_tex: ImageTexture = null
static var _glass_shader: Shader = null
static var _portrait_shader: Shader = null


static func clear_cache() -> void:
	_font_cache.clear()
	_icon_cache.clear()
	_white_pixel_tex = null
	_glass_shader = null
	_portrait_shader = null


# ==============================================================================
# TYPOGRAPHY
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
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Font:
			var font_res: Font = loaded as Font
			if font_res is FontFile and fallback != null:
				var ff: FontFile = font_res as FontFile
				var fbs: Array[Font] = ff.fallbacks.duplicate()
				if not fbs.has(fallback):
					fbs.append(fallback)
					ff.fallbacks = fbs
			_font_cache[canonical] = font_res
			return font_res

	return fallback


# ==============================================================================
# 2X RETINA ICONS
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
# CHAMFERED SMOKED-GLASS PANELS (hud_glass_panel.gdshader)
# ==============================================================================
static func apply_glass_panel(panel: Control, accent: Color = GOLD_PURDUE, opts: Dictionary = {}) -> ShaderMaterial:
	if panel == null:
		return null

	var pad_h: float = _opt_float(opts, "pad_h", 0.0)
	var pad_v: float = _opt_float(opts, "pad_v", 0.0)
	var pad_left: float = _opt_float(opts, "pad_left", pad_h)
	var pad_right: float = _opt_float(opts, "pad_right", pad_h)
	var pad_top: float = _opt_float(opts, "pad_top", pad_v)
	var pad_bottom: float = _opt_float(opts, "pad_bottom", pad_v)

	var border_default := Color(accent.r, accent.g, accent.b, 0.78)
	var border_col: Color = _opt_color(opts, "border_color", border_default)
	var bg_top: Color = _opt_color(opts, "bg_top_color", GLASS_BG_TOP)
	var bg_bot: Color = _opt_color(opts, "bg_bottom_color", GLASS_BG_BOT)

	var shader: Shader = _get_glass_shader()
	if shader == null:
		var fallback_chamfer: int = int(roundf(_opt_float(opts, "chamfer_tl", 8.0)))
		var fallback_sb: StyleBoxFlat = make_chamfered_stylebox(
			bg_bot,
			border_col,
			1,
			2,
			fallback_chamfer,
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
	mat.set_shader_parameter(&"chamfer_tl", _opt_float(opts, "chamfer_tl", 12.0))
	mat.set_shader_parameter(&"chamfer_tr", _opt_float(opts, "chamfer_tr", 4.0))
	mat.set_shader_parameter(&"chamfer_bl", _opt_float(opts, "chamfer_bl", 4.0))
	mat.set_shader_parameter(&"chamfer_br", _opt_float(opts, "chamfer_br", 12.0))
	mat.set_shader_parameter(&"border_thickness", _opt_float(opts, "border_thickness", 1.25))
	mat.set_shader_parameter(&"bracket_length", _opt_float(opts, "bracket_length", 14.0))
	mat.set_shader_parameter(&"top_accent_width", _opt_float(opts, "top_accent_width", 0.28))
	mat.set_shader_parameter(&"scanline_strength", _opt_float(opts, "scanline_strength", 0.032))
	mat.set_shader_parameter(&"glow_intensity", _opt_float(opts, "glow_intensity", 0.22))
	mat.set_shader_parameter(&"pulse_speed", _opt_float(opts, "pulse_speed", 0.0))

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


static func update_glass_accent(panel: Control, accent: Color, border_alpha: float = 0.80, pulse_speed: float = -1.0) -> void:
	if panel == null:
		return
	var safe_alpha: float = clampf(border_alpha, 0.0, 1.0)
	var border_col := Color(accent.r, accent.g, accent.b, safe_alpha)
	if panel.material is ShaderMaterial:
		var mat: ShaderMaterial = panel.material as ShaderMaterial
		mat.set_shader_parameter(&"accent_color", accent)
		mat.set_shader_parameter(&"border_color", border_col)
		if pulse_speed >= 0.0:
			mat.set_shader_parameter(&"pulse_speed", pulse_speed)
	elif panel.has_theme_stylebox_override(&"panel"):
		var sb: StyleBox = panel.get_theme_stylebox(&"panel")
		if sb is StyleBoxFlat:
			(sb as StyleBoxFlat).border_color = border_col


# ==============================================================================
# ADVISOR PORTRAIT ENCRYPTED COMM-LINK SHADER (advisor_portrait_comm.gdshader)
# ==============================================================================
static func make_advisor_portrait_material(accent: Color = GOLD_PURDUE, profile_mode: float = 0.0) -> ShaderMaterial:
	var shader: Shader = _get_portrait_shader()
	if shader == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"accent_color", accent)
	mat.set_shader_parameter(&"glass_bg_color", PORTRAIT_GLASS_BG)
	mat.set_shader_parameter(&"profile_mode", clampf(profile_mode, 0.0, 1.0))
	mat.set_shader_parameter(&"scanline_intensity", 0.030)
	mat.set_shader_parameter(&"wall_replace_strength", 0.94)
	mat.set_shader_parameter(&"chamfer_px", 10.0)
	return mat


static func update_advisor_portrait_material(mat: ShaderMaterial, accent: Color, profile_mode: float = 0.0) -> void:
	if mat == null:
		return
	mat.set_shader_parameter(&"accent_color", accent)
	mat.set_shader_parameter(&"profile_mode", clampf(profile_mode, 0.0, 1.0))


# ==============================================================================
# CHAMFERED STYLEBOXES, BUTTONS, LABELS & PROGRESS BARS
# ==============================================================================
static func make_chamfered_stylebox(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 2,
	chamfer_px: int = 6,
	pad_h: float = 8.0,
	pad_v: float = 6.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	var safe_bw: int = maxi(border_w, 0)
	var safe_lw: int = maxi(left_w, 0)
	var safe_c: int = maxi(chamfer_px, 0)
	var sub_c: int = mini(safe_c, maxi(int(safe_c / 2), 2)) if safe_c > 0 else 0
	sb.border_width_left = safe_lw
	sb.border_width_top = safe_bw
	sb.border_width_right = safe_bw
	sb.border_width_bottom = safe_bw
	sb.corner_detail = 1
	sb.corner_radius_top_left = safe_c
	sb.corner_radius_top_right = sub_c
	sb.corner_radius_bottom_left = sub_c
	sb.corner_radius_bottom_right = safe_c
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_button(
	btn: Button,
	accent: Color = GOLD_PURDUE,
	is_active: bool = false,
	is_disabled: bool = false,
	font_px: int = 14
) -> void:
	if btn == null:
		return
	var safe_px: int = maxi(font_px, 1)
	var font_res: Font = get_font(&"display_semibold")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", safe_px)

	var normal_bg: Color = Color(
		lerpf(SURFACE_WELL.r, accent.r, 0.16),
		lerpf(SURFACE_WELL.g, accent.g, 0.16),
		lerpf(SURFACE_WELL.b, accent.b, 0.16),
		0.94
	) if is_active else Color(0.055, 0.082, 0.125, 0.90)
	var normal_border: Color = Color(accent.r, accent.g, accent.b, 0.95 if is_active else 0.52)
	var hover_bg := Color(
		lerpf(SURFACE_WELL.r, accent.r, 0.24),
		lerpf(SURFACE_WELL.g, accent.g, 0.24),
		lerpf(SURFACE_WELL.b, accent.b, 0.24),
		0.96
	)
	var hover_border := Color(accent.r, accent.g, accent.b, 1.0)
	var pressed_bg := Color(
		lerpf(SURFACE_WELL.r, accent.r, 0.34),
		lerpf(SURFACE_WELL.g, accent.g, 0.34),
		lerpf(SURFACE_WELL.b, accent.b, 0.34),
		0.98
	)
	var disabled_bg := Color(0.039, 0.055, 0.082, 0.65)
	var disabled_border := Color(TEXT_MUTED.r, TEXT_MUTED.g, TEXT_MUTED.b, 0.24)

	var normal_sb: StyleBoxFlat = make_chamfered_stylebox(
		disabled_bg if is_disabled else normal_bg,
		disabled_border if is_disabled else normal_border,
		1,
		2 if is_disabled else (4 if is_active else 3),
		7,
		12.0,
		7.0
	)
	var hover_sb: StyleBoxFlat = make_chamfered_stylebox(hover_bg, hover_border, 1, 4, 7, 12.0, 7.0)
	var pressed_sb: StyleBoxFlat = make_chamfered_stylebox(pressed_bg, accent.lightened(0.18), 1, 4, 7, 12.0, 7.0)
	var focus_sb: StyleBoxFlat = make_chamfered_stylebox(hover_bg, GOLD_BRIGHT, 2, 4, 7, 12.0, 7.0)
	var disabled_sb: StyleBoxFlat = make_chamfered_stylebox(disabled_bg, disabled_border, 1, 2, 7, 12.0, 7.0)

	btn.add_theme_stylebox_override(&"normal", normal_sb)
	btn.add_theme_stylebox_override(&"hover", hover_sb)
	btn.add_theme_stylebox_override(&"pressed", pressed_sb)
	btn.add_theme_stylebox_override(&"focus", focus_sb)
	btn.add_theme_stylebox_override(&"disabled", disabled_sb)

	var text_col: Color = TEXT_MUTED if is_disabled else (accent.lightened(0.24) if is_active else TEXT_PRIMARY)
	btn.add_theme_color_override(&"font_color", text_col)
	btn.add_theme_color_override(&"font_hover_color", accent.lightened(0.32))
	btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	btn.add_theme_color_override(&"font_focus_color", accent.lightened(0.28))
	btn.add_theme_color_override(&"font_disabled_color", Color(TEXT_MUTED.r, TEXT_MUTED.g, TEXT_MUTED.b, 0.62))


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
			rtl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW_DEFAULT)
			rtl.add_theme_constant_override(&"shadow_offset_x", 1)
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
		lbl.add_theme_color_override(&"font_shadow_color", COLOR_SHADOW_DEFAULT)
		lbl.add_theme_constant_override(&"shadow_offset_x", 1)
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
	bg_col: Color = SURFACE_WELL,
	chamfer_px: int = 3
) -> void:
	if bar == null:
		return
	bar.show_percentage = false
	var safe_c: int = maxi(chamfer_px, 0)
	var bg_border := Color(fill_col.r, fill_col.g, fill_col.b, 0.34)
	var bg_sb: StyleBoxFlat = make_chamfered_stylebox(bg_col, bg_border, 1, 1, safe_c, 0.0, 0.0)
	var fill_sb: StyleBoxFlat = make_chamfered_stylebox(fill_col, fill_col.lightened(0.26), 0, 0, safe_c, 0.0, 0.0)
	fill_sb.border_width_top = 1
	fill_sb.border_width_right = 1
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
