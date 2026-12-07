extends Node3D
## Generic cosmetic world marker (client-side only, no gameplay): translucent sky-beam + pulsing ground
## ring with an optional progress arc + an optional billboard label "LABEL  123 m".
## Refactored from the legacy WaypointBeacon3D sky-pillar look (same Fresnel/taper beam shader).
## No class_name: `const MatchMarker3D := preload("res://gameplay/match/MatchMarker3D.gd")`.
##
##   var m := MatchMarker3D.new(); parent.add_child(m)
##   m.configure(&"obj_1", &"objective", Vector3(10, 0, -40), "Hack the Sentry")
##   m.set_progress(0.4)   # arc on the ring
##   m.set_active(false)   # dimmed (e.g. captured stop shown for reference)
##
## Kinds: objective | rest_stop | boss | extract | raid | hub | squirrel (unknown kinds fall back to objective).
## Cheap: one ShaderMaterial + mesh per kind shared by every marker (per-marker values are instance
## uniforms), label text only rebuilt when the integer distance changes, no per-frame allocation.

const RING_LIFT_M: float = 0.12
const PROXIMITY_FADE_MIN_M: float = 3.0
const PROXIMITY_FADE_MAX_M: float = 8.0
const LABEL_REFRESH_SEC: float = 0.1

## Per-kind look. color, beam height/radius, ring radius, pulse speed, flash rate (0 = steady), label height.
const KINDS: Dictionary = {
	&"objective": {"color": Color(0.8118, 0.7255, 0.5686), "h": 95.0, "r": 0.55, "ring": 1.6, "pulse": 1.35, "flash": 0.0, "alpha": 0.26, "label_h": 3.2},
	&"rest_stop": {"color": Color(0.22, 0.86, 0.66), "h": 60.0, "r": 0.5, "ring": 2.2, "pulse": 0.9, "flash": 0.0, "alpha": 0.22, "label_h": 3.4},
	&"boss": {"color": Color(1.0, 0.16, 0.14), "h": 140.0, "r": 0.9, "ring": 4.0, "pulse": 3.6, "flash": 0.0, "alpha": 0.32, "label_h": 5.0},
	&"extract": {"color": Color(1.0, 0.95, 0.80), "h": 220.0, "r": 1.0, "ring": 5.0, "pulse": 1.8, "flash": 0.0, "alpha": 0.34, "label_h": 5.0},
	&"raid": {"color": Color(1.0, 0.52, 0.10), "h": 90.0, "r": 0.65, "ring": 2.6, "pulse": 2.6, "flash": 2.2, "alpha": 0.30, "label_h": 3.6},
	&"hub": {"color": Color(0.96, 0.86, 0.62), "h": 70.0, "r": 0.6, "ring": 3.0, "pulse": 0.7, "flash": 0.0, "alpha": 0.16, "label_h": 3.4},
	&"squirrel": {"color": Color(0.30, 0.92, 1.0), "h": 7.0, "r": 0.16, "ring": 0.6, "pulse": 2.2, "flash": 0.0, "alpha": 0.40, "label_h": 1.4},
}

const _BEAM_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 beam_color : source_color = vec4(0.812, 0.725, 0.569, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.24;
uniform float pulse_speed : hint_range(0.0, 8.0) = 1.35;
uniform float flash_rate : hint_range(0.0, 8.0) = 0.0;
instance uniform float proximity_alpha : hint_range(0.0, 1.0) = 1.0;
instance uniform float active_mul : hint_range(0.0, 1.0) = 1.0;
instance uniform vec4 tint_override : source_color = vec4(0.0, 0.0, 0.0, 0.0);

void fragment() {
	float v = clamp(1.0 - UV.y, 0.0, 1.0);
	float vert_fade = smoothstep(0.0, 0.04, v) * pow(1.0 - v, 1.55);
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fresnel_core = pow(ndv, 1.55);
	float shimmer = 0.84 + 0.16 * sin(v * 26.0 - TIME * pulse_speed * 2.2);
	float flash = flash_rate > 0.0 ? (0.45 + 0.55 * step(0.5, fract(TIME * flash_rate))) : 1.0;
	float alpha = base_alpha * vert_fade * fresnel_core * shimmer * proximity_alpha * active_mul * flash;
	vec3 col = mix(beam_color.rgb, tint_override.rgb, tint_override.a);
	ALBEDO = col * (0.95 + 0.25 * (1.0 - v));
	ALPHA = clamp(alpha, 0.0, 0.55);
}
"""

## Flat quad ring: outer breathing band, expanding ripple, and a clockwise progress arc (from north).
const _RING_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 ring_color : source_color = vec4(0.812, 0.725, 0.569, 1.0);
uniform float pulse_speed : hint_range(0.0, 8.0) = 1.35;
uniform float flash_rate : hint_range(0.0, 8.0) = 0.0;
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform float proximity_alpha : hint_range(0.0, 1.0) = 1.0;
instance uniform float active_mul : hint_range(0.0, 1.0) = 1.0;
instance uniform vec4 tint_override : source_color = vec4(0.0, 0.0, 0.0, 0.0);

float band(float r, float a, float b, float soft) {
	return smoothstep(a - soft, a, r) * (1.0 - smoothstep(b, b + soft, r));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float t = TIME * pulse_speed;
	float breathe = 0.5 + 0.5 * sin(t * 1.8);
	float outer = band(r, 0.84, 0.95, 0.03) * (0.42 + 0.18 * breathe);
	float phase = fract(t * 0.4);
	float rr = mix(0.25, 0.95, phase);
	float ripple = band(r, rr - 0.035, rr + 0.035, 0.02) * sin(phase * 3.14159) * (1.0 - phase) * 0.7;
	float ang = atan(p.x, -p.y);
	float a01 = fract(ang / 6.28318 + 1.0);
	float arc_mask = progress > 0.001 ? step(a01, progress) : 0.0;
	float arc_track = band(r, 0.66, 0.76, 0.02);
	float arc = arc_track * (0.12 + 0.88 * arc_mask);
	arc *= progress > 0.001 ? 1.0 : 0.0;
	float flash = flash_rate > 0.0 ? (0.45 + 0.55 * step(0.5, fract(TIME * flash_rate))) : 1.0;
	float a = (outer + ripple + arc * 0.95) * mix(0.45, 1.0, proximity_alpha) * active_mul * flash;
	vec3 col = mix(ring_color.rgb, tint_override.rgb, tint_override.a);
	ALBEDO = mix(col, vec3(1.0), arc * arc_mask * 0.35);
	ALPHA = clamp(a, 0.0, 0.9);
}
"""

static var _beam_shader: Shader = null
static var _ring_shader: Shader = null
static var _beam_mats: Dictionary = {}   # kind -> ShaderMaterial
static var _ring_mats: Dictionary = {}
static var _beam_meshes: Dictionary = {} # kind -> CylinderMesh
static var _ring_mesh: PlaneMesh = null

var marker_id: StringName = &""
var kind: StringName = &"objective"
var label_text: String = ""
var progress: float = 0.0
var active: bool = true
var show_label: bool = true
var show_distance: bool = true
var color_override: Color = Color(0, 0, 0, 0)

var _beam: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _label: Label3D = null
var _last_dist_m: int = -1
var _label_accum: float = 0.0
var _last_prox: float = -1.0
var _camera_override: Node3D = null  ## tests: distance reference instead of the viewport camera


func _ready() -> void:
	_ensure_nodes()
	_apply_kind()


## id, kind (see KINDS), world position (ground point), label ("" hides the label).
func configure(p_id: StringName, p_kind: StringName, p_pos: Vector3, p_label: String = "") -> void:
	marker_id = p_id
	var k: StringName = StringName(p_kind)
	kind = k if KINDS.has(k) else &"objective"
	label_text = p_label
	if p_pos.is_finite():
		if is_inside_tree():
			global_position = p_pos
		else:
			position = p_pos
	_ensure_nodes()
	_apply_kind()
	_last_dist_m = -1
	_refresh_label(true)


func set_world_position(p_pos: Vector3) -> void:
	if not p_pos.is_finite():
		return
	if is_inside_tree():
		global_position = p_pos
	else:
		position = p_pos


func set_label(text: String) -> void:
	if text == label_text:
		return
	label_text = text
	_last_dist_m = -1
	_refresh_label(true)


func set_progress(p: float) -> void:
	var np: float = clampf(p, 0.0, 1.0) if is_finite(p) else 0.0
	if is_equal_approx(np, progress):
		return
	progress = np
	if _ring != null:
		_ring.set_instance_shader_parameter(&"progress", progress)


func set_active(on: bool) -> void:
	active = on
	var mul: float = 1.0 if on else 0.35
	if _beam != null:
		_beam.set_instance_shader_parameter(&"active_mul", mul)
	if _ring != null:
		_ring.set_instance_shader_parameter(&"active_mul", mul)
	if _label != null:
		_label.modulate.a = 1.0 if on else 0.55


## Optional colour override (alpha = blend amount); Color(0,0,0,0) restores the kind colour.
func set_color_override(c: Color) -> void:
	color_override = c
	if _beam != null:
		_beam.set_instance_shader_parameter(&"tint_override", c)
	if _ring != null:
		_ring.set_instance_shader_parameter(&"tint_override", c)
	if _label != null:
		_label.modulate = Color(get_color().r, get_color().g, get_color().b, _label.modulate.a)


func get_color() -> Color:
	var base: Color = (KINDS.get(kind, KINDS[&"objective"]) as Dictionary)["color"]
	if color_override.a > 0.0:
		return base.lerp(Color(color_override.r, color_override.g, color_override.b, 1.0), color_override.a)
	return base


func get_beam_height() -> float:
	return float((KINDS.get(kind, KINDS[&"objective"]) as Dictionary)["h"])


func get_label_node() -> Label3D:
	return _label


func get_proximity_alpha() -> float:
	return _last_prox


func set_reference_node(n: Node3D) -> void:
	_camera_override = n


static func kind_color(k: StringName) -> Color:
	return (KINDS.get(k, KINDS[&"objective"]) as Dictionary)["color"]


func _process(delta: float) -> void:
	if not visible:
		return
	var ref: Vector3 = Vector3.INF
	if _camera_override != null and is_instance_valid(_camera_override):
		ref = _camera_override.global_position
	else:
		var vp: Viewport = get_viewport()
		var cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if cam != null:
			ref = cam.global_position
	if ref == Vector3.INF:
		return
	var here: Vector3 = global_position
	var dxz: float = Vector2(ref.x - here.x, ref.z - here.z).length()
	var prox: float = smoothstep(PROXIMITY_FADE_MIN_M, PROXIMITY_FADE_MAX_M, dxz)
	if absf(prox - _last_prox) > 0.01:
		_last_prox = prox
		if _beam != null:
			_beam.set_instance_shader_parameter(&"proximity_alpha", prox)
		if _ring != null:
			_ring.set_instance_shader_parameter(&"proximity_alpha", prox)
	_label_accum += delta
	if _label_accum >= LABEL_REFRESH_SEC:
		_label_accum = 0.0
		var d3: int = int(round(ref.distance_to(here)))
		if d3 != _last_dist_m:
			_last_dist_m = d3
			_refresh_label(false)


# ---- build ----------------------------------------------------------------
func _ensure_nodes() -> void:
	if _beam == null:
		_beam = MeshInstance3D.new()
		_beam.name = "Beam"
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_beam)
	if _ring == null:
		_ring = MeshInstance3D.new()
		_ring.name = "Ring"
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_ring.position = Vector3(0.0, RING_LIFT_M, 0.0)
		add_child(_ring)
	if _label == null:
		_label = Label3D.new()
		_label.name = "Label"
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.fixed_size = true
		_label.pixel_size = 0.0011
		_label.font_size = 22
		_label.outline_size = 8
		_label.outline_modulate = Color(0.04, 0.04, 0.05, 0.85)
		_label.render_priority = 10
		_label.outline_render_priority = 9
		_label.double_sided = true
		_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_label)


func _apply_kind() -> void:
	if _beam == null:
		return
	var spec: Dictionary = KINDS.get(kind, KINDS[&"objective"])
	_beam.mesh = _get_beam_mesh(kind)
	_beam.material_override = _get_beam_mat(kind)
	var h: float = float(spec["h"])
	_beam.position = Vector3(0.0, h * 0.5, 0.0)
	_ring.mesh = _get_ring_mesh()
	_ring.material_override = _get_ring_mat(kind)
	var rs: float = float(spec["ring"])
	_ring.scale = Vector3(rs, 1.0, rs)
	_ring.set_instance_shader_parameter(&"progress", progress)
	_label.position = Vector3(0.0, float(spec["label_h"]), 0.0)
	var c: Color = get_color()
	_label.modulate = Color(c.r, c.g, c.b, 1.0 if active else 0.55)
	_label.font_size = 18 if kind == &"squirrel" else 22
	set_active(active)
	set_color_override(color_override)


func _refresh_label(_force: bool) -> void:
	if _label == null:
		return
	if not show_label or label_text.is_empty():
		_label.visible = false
		return
	_label.visible = true
	if show_distance and _last_dist_m >= 0:
		_label.text = "%s\n%d m" % [label_text, _last_dist_m]
	else:
		_label.text = label_text


static func _get_beam_mesh(k: StringName) -> Mesh:
	if _beam_meshes.has(k):
		return _beam_meshes[k]
	var spec: Dictionary = KINDS.get(k, KINDS[&"objective"])
	var cyl := CylinderMesh.new()
	var r: float = float(spec["r"])
	cyl.top_radius = r * 0.8
	cyl.bottom_radius = r
	cyl.height = float(spec["h"])
	cyl.radial_segments = 16 if k == &"squirrel" else 24
	cyl.rings = 4
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beam_meshes[k] = cyl
	return cyl


static func _get_ring_mesh() -> Mesh:
	if _ring_mesh == null:
		_ring_mesh = PlaneMesh.new()
		_ring_mesh.size = Vector2(2.0, 2.0)
	return _ring_mesh


static func _get_beam_mat(k: StringName) -> ShaderMaterial:
	if _beam_mats.has(k):
		return _beam_mats[k]
	if _beam_shader == null:
		_beam_shader = Shader.new()
		_beam_shader.code = _BEAM_SHADER_CODE
	var spec: Dictionary = KINDS.get(k, KINDS[&"objective"])
	var m := ShaderMaterial.new()
	m.shader = _beam_shader
	m.set_shader_parameter(&"beam_color", spec["color"])
	m.set_shader_parameter(&"base_alpha", float(spec["alpha"]))
	m.set_shader_parameter(&"pulse_speed", float(spec["pulse"]))
	m.set_shader_parameter(&"flash_rate", float(spec["flash"]))
	_beam_mats[k] = m
	return m


static func _get_ring_mat(k: StringName) -> ShaderMaterial:
	if _ring_mats.has(k):
		return _ring_mats[k]
	if _ring_shader == null:
		_ring_shader = Shader.new()
		_ring_shader.code = _RING_SHADER_CODE
	var spec: Dictionary = KINDS.get(k, KINDS[&"objective"])
	var m := ShaderMaterial.new()
	m.shader = _ring_shader
	m.set_shader_parameter(&"ring_color", spec["color"])
	m.set_shader_parameter(&"pulse_speed", float(spec["pulse"]))
	m.set_shader_parameter(&"flash_rate", float(spec["flash"]))
	_ring_mats[k] = m
	return m
