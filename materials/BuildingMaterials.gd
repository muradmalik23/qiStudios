extends RefCounted
## BuildingMaterials — cached ShaderMaterials for the procedural Purdue building kit (MAP buildings worker).
## Static only, no class_name:  const BuildingMaterials := preload("res://materials/BuildingMaterials.gd")
## All shaders are fully procedural (no textures, no import step). See shaders/building_common.gdshaderinc for
## the vertex-colour contract (COLOR.b = style code, see encode_code()).

const KIND_BRICK := &"brick"
const KIND_STONE := &"stone"
const KIND_ROOF := &"roof"
const KIND_METAL := &"metal"
const KIND_WINDOW := &"window"
const KIND_CURTAIN := &"curtain"
const KIND_SIDING := &"siding"

const _SHADER_PATHS := {
	&"brick": "res://shaders/building_brick.gdshader",
	&"stone": "res://shaders/building_stone.gdshader",
	&"roof": "res://shaders/building_roof.gdshader",
	&"metal": "res://shaders/building_metal.gdshader",
	&"window": "res://shaders/building_window.gdshader",
	&"curtain": "res://shaders/building_curtain.gdshader",
	&"siding": "res://shaders/building_siding.gdshader",
}

static var _cache: Dictionary = {}
## 0 = full day (windows dark), 1 = full night (lit rooms glow). Set by WeatherTimeController via set_night_factor().
static var _night: float = 1.0


## Drives window/curtain-wall emission. Call every time-of-day update (cheap: two set_shader_parameter calls).
static func set_night_factor(f: float) -> void:
	f = clampf(f, 0.0, 1.0)
	if absf(f - _night) < 0.002 and not _cache.is_empty():
		return
	_night = f
	for k in [KIND_WINDOW, KIND_CURTAIN]:
		var m: Variant = _cache.get(k)
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("night_factor", _night)
	_apply_night_extras()


static func get_night_factor() -> float:
	return _night


## Extra (non-kit) materials whose parameter follows the night factor: [WeakRef(mat), param, day_value, night_value].
static var _night_extras: Array = []


## Registers a ShaderMaterial parameter to lerp day_value -> night_value with the night factor (e.g. legacy
## flagship window emission). Applies the current factor immediately.
static func register_night_param(mat: ShaderMaterial, param: StringName, day_value: float, night_value: float) -> void:
	if mat == null:
		return
	_night_extras.append([weakref(mat), param, day_value, night_value])
	mat.set_shader_parameter(param, lerpf(day_value, night_value, _night))


static func _apply_night_extras() -> void:
	var keep: Array = []
	for e: Array in _night_extras:
		var m: Object = (e[0] as WeakRef).get_ref()
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter(e[1], lerpf(float(e[2]), float(e[3]), _night))
			keep.append(e)
	_night_extras = keep


static func get_material(kind: StringName) -> Material:
	if _cache.has(kind):
		return _cache[kind] as Material
	var path: String = str(_SHADER_PATHS.get(kind, ""))
	var mat: Material = null
	if not path.is_empty() and ResourceLoader.exists(path):
		var sh: Shader = load(path) as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.resource_name = "Mat_building_%s" % String(kind)
			if kind == KIND_WINDOW or kind == KIND_CURTAIN:
				sm.set_shader_parameter("night_factor", _night)
			mat = sm
	if mat == null:
		var fb := StandardMaterial3D.new()
		fb.albedo_color = Color(0.6, 0.35, 0.28)
		fb.roughness = 0.9
		mat = fb
	_cache[kind] = mat
	return mat


static func clear_cache() -> void:
	_cache.clear()


## Encodes (palette idx 0..7, tint 0..1) into the COLOR.b byte used by every building_* shader.
static func encode_code(idx: int, tint: float) -> float:
	var q: int = clampi(idx, 0, 7) * 32 + clampi(int(roundf(clampf(tint, 0.0, 1.0) * 31.0)), 0, 31)
	return float(q) / 255.0


static func decode_code(b: float) -> Vector2:
	var q: int = int(roundf(b * 255.0))
	return Vector2(float(q / 32), float(q % 32) / 31.0)


## Approximate albedo (sRGB) for far-LOD colour hints — mirrors the shader palettes.
const BRICK_SRGB := [
	Color(0.56, 0.255, 0.185), Color(0.45, 0.19, 0.15), Color(0.58, 0.315, 0.225), Color(0.47, 0.30, 0.215),
	Color(0.34, 0.205, 0.175), Color(0.74, 0.62, 0.46), Color(0.84, 0.81, 0.75), Color(0.56, 0.54, 0.51),
]
const STONE_SRGB := [
	Color(0.80, 0.75, 0.64), Color(0.70, 0.69, 0.66), Color(0.52, 0.51, 0.49), Color(0.90, 0.895, 0.875),
	Color(0.78, 0.73, 0.65), Color(0.17, 0.17, 0.18), Color(0.63, 0.62, 0.59), Color(0.46, 0.34, 0.23),
]
const HOUSE_SRGB := [
	Color(0.92, 0.91, 0.88), Color(0.90, 0.85, 0.72), Color(0.91, 0.84, 0.60), Color(0.74, 0.75, 0.74),
	Color(0.55, 0.62, 0.68), Color(0.62, 0.67, 0.55), Color(0.76, 0.68, 0.55), Color(0.36, 0.45, 0.55),
	Color(0.55, 0.21, 0.17), Color(0.26, 0.36, 0.29), Color(0.30, 0.31, 0.32), Color(0.80, 0.75, 0.66),
]
const METAL_SIDING_SRGB := [
	Color(0.62, 0.64, 0.65), Color(0.72, 0.66, 0.54), Color(0.86, 0.86, 0.84), Color(0.44, 0.52, 0.60),
	Color(0.30, 0.42, 0.33), Color(0.52, 0.20, 0.16), Color(0.33, 0.27, 0.22), Color(0.55, 0.56, 0.52),
]
const CURTAIN_SRGB := [
	Color(0.18, 0.27, 0.29), Color(0.12, 0.13, 0.14), Color(0.70, 0.74, 0.70), Color(0.22, 0.18, 0.13),
	Color(0.26, 0.30, 0.36), Color(0.14, 0.15, 0.15),
]
