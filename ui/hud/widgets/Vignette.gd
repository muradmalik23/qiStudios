extends "res://ui/hud/widgets/HudWidget.gd"
## Screen-edge feedback, drawn under everything:
##  - low-health red vignette: fades in below 35 % hp and beats like a heart (lub-dub) below 20 %
##  - downed: a heavier dark-red tint with a slow breathing pulse
##  - flash(amount): a quick red edge flash on taking damage
##  - shield break: a blue edge flash when shield goes from >0 to 0
## The textures are procedural GradientTexture2D (radial), built in code, so nothing is imported. The center stays clear.
## Honors HS colorblind (via HS.sem) and settings.reduce_shake (no pulsing, static tint, softer flashes).

var _soft: GradientTexture2D = null    # wide falloff (low hp / downed)
var _edge: GradientTexture2D = null    # tight edge band (flashes)
var _dark: GradientTexture2D = null    # neutral darkening falloff
var _rim: GradientTexture2D = null     # outer blood rim
var _hp_ratio := 1.0
var _life := 0
var _prev_shield := -1.0
var _flash := 0.0
var _shield_flash := 0.0
var _low := 0.0            # smoothed low-hp intensity 0..1
var _down := 0.0           # smoothed downed intensity 0..1
var _reduce := false

func _ready() -> void:
	_soft = _make_tex([0.0, 0.58, 0.84, 1.0], [0.0, 0.0, 0.6, 1.0])
	_edge = _make_tex([0.0, 0.68, 0.9, 1.0], [0.0, 0.0, 0.55, 1.0])
	_dark = _make_tex([0.0, 0.5, 0.8, 1.0], [0.0, 0.0, 0.5, 1.0])      # broad, gentle darkening
	_rim = _make_tex([0.0, 0.78, 0.92, 1.0], [0.0, 0.0, 0.72, 1.0])     # blood rim, outer ~20 %
	_build_desat()
	on_settings_changed()

const DESAT_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount = 0.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(mix(c, vec3(l), amount), 1.0);
}
"""
const DESAT_MAX := 0.6
var _desat: ColorRect = null     # null => shader unavailable, fall back to the grey veil

## Downed-only screen desaturation. Child rect drawn BEHIND this widget's own _draw (show_behind_parent),
## so it desaturates only the 3D scene, never the vignette or any HUD widget. Falls back to the veil when
## headless / no renderer screen texture / the shader fails to compile (no uniforms reported).
func _build_desat() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rm := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	if rm == "" or rm == "dummy":
		return
	var sh := Shader.new()
	sh.code = DESAT_SHADER
	var ok := false
	for u in sh.get_shader_uniform_list():
		if str(u.get("name", "")) == "amount":
			ok = true
	if not ok:
		return
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var cr := ColorRect.new()
	cr.name = "Desat"
	cr.material = mat
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cr.show_behind_parent = true
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cr.visible = false
	add_child(cr)
	_desat = cr

func _update_desat() -> void:
	if _desat == null:
		return
	var amt := DESAT_MAX * _down
	_desat.visible = amt > 0.001
	if _desat.visible:
		(_desat.material as ShaderMaterial).set_shader_parameter(&"amount", amt)

func _make_tex(offs: Array, alphas: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	var cols := PackedColorArray()
	for a in alphas:
		cols.append(Color(1, 1, 1, float(a)))
	g.colors = cols
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.width = 256
	tx.height = 256
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.02, 0.5)     # edge-midpoints ~0.98, corners clamp to full
	return tx

func on_settings_changed() -> void:
	if hud != null:
		var st = hud.get("settings")
		if st is Dictionary:
			_reduce = bool(st.get("reduce_shake", false))
	queue_redraw()

func flash(amount: float = 10.0) -> void:
	_flash = clampf(maxf(_flash, 0.35 + amount / 50.0), 0.0, 1.0)
	queue_redraw()

func apply_state(s: Dictionary) -> void:
	var mx := maxf(1.0, float(s.get("max_hp", 100.0)))
	_hp_ratio = clampf(float(s.get("hp", mx)) / mx, 0.0, 1.0)
	_life = int(s.get("life", 0))
	var sh := float(s.get("shield", 0.0))
	if _prev_shield > 0.0 and sh <= 0.0 and _life == 0:
		_shield_flash = 1.0
	_prev_shield = sh

func _process(delta: float) -> void:
	super(delta)
	var target_low := 0.0
	if _life == 0 and _hp_ratio < 0.35:
		target_low = clampf((0.35 - _hp_ratio) / 0.3, 0.0, 1.0)
		target_low = 0.35 + 0.65 * target_low
	var target_down := 1.0 if _life == 1 else 0.0
	var moving := false
	var nl := move_toward(_low, target_low, delta * 2.5)
	var nd := move_toward(_down, target_down, delta * 3.0)
	if nl != _low or nd != _down:
		moving = true
	_low = nl
	_down = nd
	_update_desat()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * (2.2 if _reduce else 3.5))
		moving = true
	if _shield_flash > 0.0:
		_shield_flash = maxf(0.0, _shield_flash - delta * 2.6)
		moving = true
	if moving or _low > 0.0 or _down > 0.0:
		queue_redraw()

## Heartbeat envelope (lub-dub) in 0..1.
func _beat(period: float) -> float:
	var p := fmod(_t, period) / period
	return exp(-pow((p - 0.04) / 0.05, 2.0)) + 0.65 * exp(-pow((p - 0.24) / 0.06, 2.0))

func _draw() -> void:
	if _soft == null:
		return
	var r := Rect2(Vector2.ZERO, size)
	var red := HS.sem(&"damage")
	# Deep, desaturated blood tone derived from the semantic damage color (so colorblind palettes carry through).
	# Approx Color(0.35, 0, 0.02) for the default red. Darken first, then rim, so it never reads as a pink wash over bright sky.
	var blood := Color(red.r * 0.36, red.g * 0.03, red.b * 0.06)
	if _down > 0.0:
		var breathe := 0.0 if _reduce else 0.06 * sin(_t * 2.2)
		# mostly darkening + a neutral grey veil (reads as desaturation) + a heavy blood rim
		draw_rect(r, Color(0.0, 0.0, 0.0, 0.2 * _down))
		if _desat == null:
			draw_rect(r, Color(0.16, 0.15, 0.15, 0.14 * _down))   # fallback veil when the desat shader is unavailable
		draw_texture_rect(_dark, r, false, Color(0.0, 0.0, 0.0, 0.7 * _down))
		var bl := blood.get_luminance()
		var dblood := blood.lerp(Color(bl, bl, bl), 0.25)          # downed rim ~25 % less saturated
		draw_texture_rect(_rim, r, false, Color(dblood.r, dblood.g, dblood.b, (0.82 + breathe) * _down))
	if _low > 0.0:
		var a := 0.62 * _low
		if _hp_ratio < 0.2 and _life == 0 and not _reduce:
			var period := lerpf(0.62, 0.95, clampf(_hp_ratio / 0.2, 0.0, 1.0))
			a += 0.3 * _beat(period) * _low
		elif _reduce and _hp_ratio < 0.2:
			a += 0.12
		a = clampf(a, 0.0, 1.0)
		# darkened edges, then blood rim concentrated in the outer ~20 %
		draw_texture_rect(_dark, r, false, Color(0.0, 0.0, 0.0, minf(1.0, 0.8 * a + 0.1)))
		draw_texture_rect(_rim, r, false, Color(blood.r, blood.g, blood.b, minf(1.0, a * 1.45)))
	if _flash > 0.0:
		var fa := _flash * (0.45 if _reduce else 0.75)
		var fc := Color(red.r * 0.55, red.g * 0.03, red.b * 0.06)
		draw_texture_rect(_edge, r, false, Color(fc.r, fc.g, fc.b, fa))
	if _shield_flash > 0.0:
		var sc := HS.sem(&"shield")
		var e := _shield_flash
		draw_texture_rect(_edge, r, false, Color(sc.r, sc.g, sc.b, e * (0.4 if _reduce else 0.7)))
