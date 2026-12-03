class_name MaterialLibrary
extends RefCounted

## Shared static material factory, shader cache, and runtime shader validator
## for Protocol: Boilermaker — The Bell Tower Singularity (Godot 4.6.3 Forward+).
##
## Owns cached ShaderMaterial variants across all 7 custom .gdshader files and
## all 11 architectural PBR accent StandardMaterial3D definitions. Every
## StandardMaterial3D explicitly disables vertex_color_use_as_albedo so
## ArchPrimitives 4-channel vertex data (R=AO, G=Weather, B=Corruption, A=SubID)
## never corrupts surface albedo or alpha.

const SHADER_PURDUE_BRICK: String = "res://shaders/purdue_brick.gdshader"
const SHADER_INDIANA_LIMESTONE: String = "res://shaders/indiana_limestone.gdshader"
const SHADER_WET_ASPHALT: String = "res://shaders/wet_asphalt.gdshader"
const SHADER_CYBER_CORRUPTION: String = "res://shaders/cyber_corruption.gdshader"
const SHADER_HOLOGRAM_UI: String = "res://shaders/hologram_ui.gdshader"
const SHADER_VOLUMETRIC_BEAM: String = "res://shaders/volumetric_beam.gdshader"
const SHADER_TACTICAL_VISOR_POSTFX: String = "res://shaders/tactical_visor_postfx.gdshader"
const SHADER_STORM_SKY: String = "res://shaders/storm_sky.gdshader"

# Standalone AAA visual shaders (strictly OUTSIDE get_shader_paths() & _get_shader_validation_specs()!)
const SHADER_INTERIOR_WINDOW: String = "res://shaders/interior_window.gdshader"
const SHADER_WET_CONCRETE_PAVER: String = "res://shaders/wet_concrete_paver.gdshader"
const SHADER_WET_CAMPUS_TURF: String = "res://shaders/wet_campus_turf.gdshader"
const SHADER_ROAD_MARKINGS_DECAL: String = "res://shaders/road_markings_decal.gdshader"
const SHADER_CONTACT_AO_SHADOW: String = "res://shaders/contact_ao_shadow.gdshader"
const SHADER_FOLIAGE_CANOPY: String = "res://shaders/foliage_canopy.gdshader"
const SHADER_VEHICLE_CLEARCOAT_RAIN: String = "res://shaders/vehicle_clearcoat_rain.gdshader"
const SHADER_COCKPIT_WINDSHIELD_RAIN: String = "res://shaders/cockpit_windshield_rain.gdshader"
const SHADER_PEDESTRIAN_WET_FABRIC: String = "res://shaders/pedestrian_wet_fabric.gdshader"
const SHADER_PEDESTRIAN_SKIN_WRAP: String = "res://shaders/pedestrian_skin_wrap.gdshader"

# Optional imported texture atlases (always guarded for pre-import headless safety)
const TEX_CAMPUS_INTERIOR_ATLAS: String = "res://assets/textures/pbr_detail/campus_interior_atlas.png"
const TEX_OAK_LEAF_ALBEDO: String = "res://assets/textures/foliage/oak_leaf_atlas_albedo.png"
const TEX_OAK_LEAF_NORMAL: String = "res://assets/textures/foliage/oak_leaf_atlas_normal.png"
const TEX_OAK_LEAF_ROUGHNESS: String = "res://assets/textures/foliage/oak_leaf_atlas_roughness.png"

# Optional CC0 Rainy Blue-Hour Overcast Dusk 360-degree HDRIs (SCOPE.md §3.1)
const TEX_SKY_BLUE_HOUR_4K: String = "res://assets/textures/sky/west_lafayette_blue_hour_dusk_4k.hdr"
const TEX_SKY_BLUE_HOUR_2K: String = "res://assets/textures/sky/west_lafayette_blue_hour_dusk_2k.hdr"

# Canonical 9 CC0 Photogrammetry PBR Texture Sets (SCOPE.md §3.1)
const _CC0_PBR_SET_SPECS: Dictionary = {
	&"purdue_brick": {
		"albedo": "res://assets/textures/cc0_photogrammetry/purdue_brick/purdue_brick_albedo.jpg",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/purdue_brick/purdue_brick_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/purdue_brick/purdue_brick_arm.png",
	},
	&"indiana_limestone": {
		"albedo": "res://assets/textures/cc0_photogrammetry/indiana_limestone/indiana_limestone_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/indiana_limestone/indiana_limestone_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/indiana_limestone/indiana_limestone_arm.png",
	},
	&"wet_asphalt": {
		"albedo": "res://assets/textures/cc0_photogrammetry/wet_asphalt/wet_asphalt_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/wet_asphalt/wet_asphalt_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/wet_asphalt/wet_asphalt_arm.png",
	},
	&"campus_concrete_paver": {
		"albedo": "res://assets/textures/cc0_photogrammetry/campus_concrete_paver/campus_concrete_paver_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/campus_concrete_paver/campus_concrete_paver_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/campus_concrete_paver/campus_concrete_paver_arm.png",
	},
	&"campus_turf": {
		"albedo": "res://assets/textures/cc0_photogrammetry/campus_turf/campus_turf_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/campus_turf/campus_turf_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/campus_turf/campus_turf_arm.png",
	},
	&"brushed_metal": {
		"albedo": "res://assets/textures/cc0_photogrammetry/brushed_metal/brushed_metal_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/brushed_metal/brushed_metal_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/brushed_metal/brushed_metal_arm.png",
	},
	&"painted_steel": {
		"albedo": "res://assets/textures/cc0_photogrammetry/painted_steel/painted_steel_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/painted_steel/painted_steel_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/painted_steel/painted_steel_arm.png",
	},
	&"weathered_timber": {
		"albedo": "res://assets/textures/cc0_photogrammetry/weathered_timber/weathered_timber_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/weathered_timber/weathered_timber_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/weathered_timber/weathered_timber_arm.png",
	},
	&"worn_leather": {
		"albedo": "res://assets/textures/cc0_photogrammetry/worn_leather/worn_leather_albedo.png",
		"normal_gl": "res://assets/textures/cc0_photogrammetry/worn_leather/worn_leather_normal_gl.png",
		"arm": "res://assets/textures/cc0_photogrammetry/worn_leather/worn_leather_arm.png",
	},
}

# Static caches store strictly Resource / RefCounted objects (never Nodes).
static var _shader_cache: Dictionary = {}
static var _material_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}
static var _current_tex_lod_bias: float = 0.0


# =============================================================================
# Registry, Cache Management & Shader Validation
# =============================================================================

static func get_shader_paths() -> Dictionary:
	return {
		&"purdue_brick": SHADER_PURDUE_BRICK,
		&"indiana_limestone": SHADER_INDIANA_LIMESTONE,
		&"wet_asphalt": SHADER_WET_ASPHALT,
		&"cyber_corruption": SHADER_CYBER_CORRUPTION,
		&"hologram_ui": SHADER_HOLOGRAM_UI,
		&"volumetric_beam": SHADER_VOLUMETRIC_BEAM,
		&"tactical_visor_postfx": SHADER_TACTICAL_VISOR_POSTFX,
	}


static func clear_cache() -> void:
	_material_cache.clear()
	_shader_cache.clear()
	_texture_cache.clear()
	_current_tex_lod_bias = 0.0


static func get_all_cached_materials() -> Dictionary:
	return _material_cache.duplicate(false)


static func get_cc0_pbr_texture_set(set_id: StringName) -> Dictionary:
	var norm_key: String = String(set_id).strip_edges().to_lower()
	if norm_key.is_empty():
		return {}
	var key_sn: StringName = StringName(norm_key)
	if not _CC0_PBR_SET_SPECS.has(key_sn):
		return {}

	var spec: Dictionary = _CC0_PBR_SET_SPECS[key_sn] as Dictionary
	var albedo_tex: Texture2D = _load_optional_texture(
		StringName("tex:cc0:%s:albedo" % norm_key),
		str(spec["albedo"])
	)
	var normal_tex: Texture2D = _load_optional_texture(
		StringName("tex:cc0:%s:normal_gl" % norm_key),
		str(spec["normal_gl"])
	)
	var arm_tex: Texture2D = _load_optional_texture(
		StringName("tex:cc0:%s:arm" % norm_key),
		str(spec["arm"])
	)
	if albedo_tex == null or normal_tex == null or arm_tex == null:
		return {}

	return {
		"albedo": albedo_tex,
		"normal_gl": normal_tex,
		"arm": arm_tex,
	}


static func apply_graphics_preset_lod(preset_name: StringName) -> void:
	var norm_preset: String = String(preset_name).strip_edges().to_upper()
	match norm_preset:
		"RTX_ULTRA":
			_current_tex_lod_bias = 0.0
		"HIGH":
			_current_tex_lod_bias = 0.35
		"LAPTOP":
			_current_tex_lod_bias = 1.25
		_:
			_current_tex_lod_bias = 0.0

	for key_var: Variant in _material_cache.keys():
		var key_str: String = String(key_var)
		if (
			key_str.begins_with("purdue_brick:")
			or key_str.begins_with("indiana_limestone:")
			or key_str.begins_with("wet_asphalt:")
			or key_str.begins_with("wet_concrete_paver:")
			or key_str.begins_with("wet_campus_turf:")
		):
			var mat_val: Variant = _material_cache[key_var]
			if mat_val is ShaderMaterial:
				(mat_val as ShaderMaterial).set_shader_parameter(&"tex_lod_bias", _current_tex_lod_bias)


static func validate_all_shaders() -> Dictionary:
	var globals_report: Dictionary = {}
	var shaders_report: Dictionary = {}
	var all_errors: Array[String] = []
	var globals_all_ok: bool = true

	# 1. Validate all 4 project.godot [shader_globals] via ProjectSettings ONLY
	# (never call editor-only RenderingServer.global_shader_parameter_get*()).
	var global_specs: Array[Dictionary] = [
		{"name": &"global_rain_wetness", "type": "float", "vtype": TYPE_FLOAT},
		{"name": &"global_corruption_pulse", "type": "float", "vtype": TYPE_FLOAT},
		{"name": &"global_panopticon_origin", "type": "vec3", "vtype": TYPE_VECTOR3},
		{"name": &"global_emp_wave", "type": "vec4", "vtype": TYPE_VECTOR4},
	]

	for gspec: Dictionary in global_specs:
		var gname: StringName = gspec["name"] as StringName
		var expected_type: String = str(gspec["type"])
		var expected_vtype: int = int(gspec["vtype"])
		var setting_path: String = "shader_globals/" + String(gname)
		var registered: bool = ProjectSettings.has_setting(setting_path)
		var actual_type: String = ""
		var default_value: Variant = null
		var g_ok: bool = false

		if not registered:
			all_errors.append("Missing ProjectSettings shader global: %s" % setting_path)
		else:
			var raw_setting: Variant = ProjectSettings.get_setting(setting_path)
			if raw_setting is Dictionary:
				var setting_dict: Dictionary = raw_setting as Dictionary
				actual_type = str(setting_dict.get("type", ""))
				default_value = setting_dict.get("value", null)
				var has_val_key: bool = setting_dict.has("value")
				var type_ok: bool = (actual_type == expected_type)
				var val_type: int = typeof(default_value)
				var val_ok: bool = has_val_key and (
					val_type == expected_vtype
					or (expected_vtype == TYPE_FLOAT and val_type == TYPE_INT)
				)
				g_ok = type_ok and val_ok
				if not type_ok:
					all_errors.append(
						"Shader global '%s' type mismatch: expected '%s', got '%s'"
						% [String(gname), expected_type, actual_type]
					)
				if not val_ok:
					all_errors.append(
						"Shader global '%s' value type mismatch: expected Variant.Type %d, got %d"
						% [String(gname), expected_vtype, val_type]
					)
			else:
				all_errors.append(
					"Shader global '%s' setting is not a Dictionary (type=%d)"
					% [String(gname), typeof(raw_setting)]
				)

		if not g_ok:
			globals_all_ok = false

		globals_report[gname] = {
			"ok": g_ok,
			"registered": registered,
			"expected_type": expected_type,
			"actual_type": actual_type,
			"default_value": default_value,
		}

	# 2. Validate all 7 real .gdshader files with ZERO side effects on caches.
	# On Vulkan (get_rendering_device() != null), also verify non-null typed
	# defaults via RenderingServer.shader_get_parameter_default().
	var defaults_checked: bool = (RenderingServer.get_rendering_device() != null)
	var shader_specs: Array[Dictionary] = _get_shader_validation_specs()
	var passed_count: int = 0
	var total_count: int = shader_specs.size()

	for spec: Dictionary in shader_specs:
		var shader_id: StringName = spec["id"] as StringName
		var path: String = str(spec["path"])
		var expected_shader_type: String = str(spec["shader_type"])
		var expected_mode: int = int(spec["mode"])
		var expected_uniforms: Dictionary = spec["uniforms"] as Dictionary
		var expected_samplers: Array = spec["samplers"] as Array
		var expected_globals: Array = spec["globals"] as Array

		var loaded: bool = false
		var rid_valid: bool = false
		var uniform_count: int = 0
		var missing_uniforms: Array[String] = []
		var type_mismatches: Array[String] = []
		var missing_samplers: Array[String] = []
		var missing_globals: Array[String] = []
		var s_errors: Array[String] = []

		if not ResourceLoader.exists(path):
			s_errors.append("Shader file does not exist: %s" % path)
		else:
			var res: Resource = ResourceLoader.load(path)
			if not (res is Shader):
				s_errors.append("Resource failed to load as Shader: %s" % path)
			else:
				loaded = true
				var shader: Shader = res as Shader
				var code: String = shader.code
				if code.strip_edges().is_empty():
					s_errors.append("Shader source code is empty: %s" % path)

				var rid: RID = shader.get_rid()
				rid_valid = rid.is_valid()
				if not rid_valid:
					s_errors.append("Shader RID is invalid: %s" % path)

				var actual_mode: int = shader.get_mode()
				if actual_mode != expected_mode:
					s_errors.append(
						"Shader mode mismatch for %s: expected %d, got %d"
						% [path, expected_mode, actual_mode]
					)

				# Check uncommented shader_type declaration.
				var stripped_code: String = _strip_shader_comments(code)
				var re_type: RegEx = RegEx.new()
				re_type.compile("\\bshader_type\\s+" + expected_shader_type + "\\s*;")
				if re_type.search(stripped_code) == null:
					s_errors.append(
						"Missing uncommented 'shader_type %s;' declaration in %s"
						% [expected_shader_type, path]
					)

				# Verify temporary ShaderMaterial binding without polluting _material_cache.
				var temp_mat: ShaderMaterial = ShaderMaterial.new()
				temp_mat.shader = shader
				if temp_mat.shader != shader:
					s_errors.append("Temporary ShaderMaterial failed to bind shader: %s" % path)

				# Reflect local user uniforms (engine-bound samplers & globals excluded by Godot).
				var raw_uniforms: Array = shader.get_shader_uniform_list(false)
				if raw_uniforms.is_empty() and rid_valid:
					raw_uniforms = RenderingServer.get_shader_parameter_list(rid)

				var reflected_types: Dictionary = {}
				for entry_var: Variant in raw_uniforms:
					if entry_var is Dictionary:
						var entry: Dictionary = entry_var as Dictionary
						var uname: String = str(entry.get("name", ""))
						if not uname.is_empty():
							reflected_types[uname] = int(entry.get("type", TYPE_NIL))

				uniform_count = reflected_types.size()
				if uniform_count != expected_uniforms.size():
					s_errors.append(
						"Uniform count mismatch for %s: expected %d, reflected %d"
						% [path, expected_uniforms.size(), uniform_count]
					)

				for req_name_var: Variant in expected_uniforms.keys():
					var req_name: String = str(req_name_var)
					var req_type: int = int(expected_uniforms[req_name_var])
					if not reflected_types.has(req_name):
						missing_uniforms.append(req_name)
						s_errors.append("Missing uniform '%s' in %s" % [req_name, path])
					else:
						var got_type: int = int(reflected_types[req_name])
						if got_type != req_type:
							var mismatch_msg: String = "%s(expected=%d,got=%d)" % [req_name, req_type, got_type]
							type_mismatches.append(mismatch_msg)
							s_errors.append("Uniform type mismatch in %s: %s" % [path, mismatch_msg])
						elif defaults_checked and rid_valid:
							var def_val: Variant = RenderingServer.shader_get_parameter_default(
								rid,
								StringName(req_name)
							)
							var null_allowed: bool = (req_type == TYPE_OBJECT)
							var bad_default: bool = (
								(def_val == null and not null_allowed)
								or (def_val != null and typeof(def_val) != req_type)
							)
							if bad_default:
								var def_msg: String = (
									"Vulkan default mismatch for '%s' in %s: expected Variant.Type %d, got %d"
									% [req_name, path, req_type, typeof(def_val)]
								)
								type_mismatches.append("%s(default_type=%d)" % [req_name, typeof(def_val)])
								s_errors.append(def_msg)

				for got_name_var: Variant in reflected_types.keys():
					var got_name: String = str(got_name_var)
					if not expected_uniforms.has(got_name):
						s_errors.append("Unexpected extra uniform '%s' in %s" % [got_name, path])

				# Verify uncommented engine-bound hint sampler declarations.
				for samp_var: Variant in expected_samplers:
					if samp_var is Dictionary:
						var samp: Dictionary = samp_var as Dictionary
						var s_name: String = str(samp["name"])
						var s_hint: String = str(samp["hint"])
						var re_samp: RegEx = RegEx.new()
						re_samp.compile(
							"\\buniform\\s+sampler2D\\s+" + s_name + "\\s*:[^;]*\\b" + s_hint + "\\b[^;]*;"
						)
						if re_samp.search(stripped_code) == null:
							missing_samplers.append(s_name)
							s_errors.append(
								"Missing uncommented sampler '%s' (%s) in %s"
								% [s_name, s_hint, path]
							)

				# Verify uncommented global uniform declarations and cross-check ProjectSettings.
				for g_req_var: Variant in expected_globals:
					var g_req: String = str(g_req_var)
					var g_req_sn: StringName = StringName(g_req)
					var re_glob: RegEx = RegEx.new()
					re_glob.compile("\\bglobal\\s+uniform\\s+[A-Za-z0-9_]+\\s+" + g_req + "\\s*;")
					var declared_in_code: bool = (re_glob.search(stripped_code) != null)
					var reg_ok: bool = false
					if globals_report.has(g_req_sn):
						var g_entry: Dictionary = globals_report[g_req_sn] as Dictionary
						reg_ok = bool(g_entry.get("ok", false))
					if not declared_in_code or not reg_ok:
						missing_globals.append(g_req)
						if not declared_in_code:
							s_errors.append(
								"Missing uncommented 'global uniform ... %s;' in %s"
								% [g_req, path]
							)
						if not reg_ok:
							s_errors.append(
								"Referenced global uniform '%s' in %s is invalid or unregistered in ProjectSettings"
								% [g_req, path]
							)

		var s_ok: bool = (
			loaded
			and rid_valid
			and missing_uniforms.is_empty()
			and type_mismatches.is_empty()
			and missing_samplers.is_empty()
			and missing_globals.is_empty()
			and s_errors.is_empty()
		)
		if s_ok:
			passed_count += 1
		else:
			for err_msg: String in s_errors:
				all_errors.append("[%s] %s" % [String(shader_id), err_msg])

		shaders_report[shader_id] = {
			"ok": s_ok,
			"path": path,
			"shader_type": expected_shader_type,
			"loaded": loaded,
			"rid_valid": rid_valid,
			"uniform_count": uniform_count,
			"expected_uniform_count": expected_uniforms.size(),
			"missing_uniforms": missing_uniforms,
			"type_mismatches": type_mismatches,
			"missing_samplers": missing_samplers,
			"missing_globals": missing_globals,
			"errors": s_errors,
		}

	var all_ok: bool = (passed_count == total_count) and globals_all_ok and all_errors.is_empty()
	return {
		"ok": all_ok,
		"passed": passed_count,
		"total": total_count,
		"defaults_checked": defaults_checked,
		"shaders": shaders_report,
		"globals": globals_report,
		"errors": all_errors,
	}


# =============================================================================
# Custom ShaderMaterial Factories (Cached)
# =============================================================================

static func get_purdue_brick(variant: StringName = &"default") -> ShaderMaterial:
	var raw_norm: String = String(variant).strip_edges().to_lower()
	var canonical: String = "default"
	match raw_norm:
		"weathered", "corrupted", "tunnel", "bell_tower", "dark":
			canonical = raw_norm
		_:
			canonical = "default"

	var cache_key: StringName = StringName("purdue_brick:" + canonical)
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {}
	match canonical:
		"weathered":
			params = {
				&"brick_color_a": Color(0.465, 0.155, 0.118, 1.0),
				&"brick_color_b": Color(0.335, 0.108, 0.084, 1.0),
				&"clinker_color": Color(0.150, 0.078, 0.070, 1.0),
				&"mortar_color": Color(0.540, 0.515, 0.470, 1.0),
				&"brick_size": Vector2(0.215, 0.068),
				&"mortar_thickness": 0.013,
				&"bevel_width": 0.010,
				&"normal_strength": 1.95,
				&"soot_intensity": 0.42,
			}
		"corrupted":
			params = {
				&"brick_color_a": Color(0.360, 0.115, 0.095, 1.0),
				&"brick_color_b": Color(0.245, 0.078, 0.068, 1.0),
				&"clinker_color": Color(0.110, 0.052, 0.050, 1.0),
				&"mortar_color": Color(0.340, 0.315, 0.295, 1.0),
				&"brick_size": Vector2(0.215, 0.068),
				&"mortar_thickness": 0.012,
				&"bevel_width": 0.009,
				&"normal_strength": 2.05,
				&"soot_intensity": 0.48,
			}
		"tunnel":
			params = {
				&"brick_color_a": Color(0.490, 0.195, 0.145, 1.0),
				&"brick_color_b": Color(0.365, 0.138, 0.102, 1.0),
				&"clinker_color": Color(0.180, 0.092, 0.078, 1.0),
				&"mortar_color": Color(0.585, 0.555, 0.505, 1.0),
				&"brick_size": Vector2(0.230, 0.074),
				&"mortar_thickness": 0.013,
				&"bevel_width": 0.010,
				&"normal_strength": 1.85,
				&"soot_intensity": 0.26,
			}
		"bell_tower":
			params = {
				&"brick_color_a": Color(0.620, 0.210, 0.148, 1.0),
				&"brick_color_b": Color(0.460, 0.142, 0.100, 1.0),
				&"clinker_color": Color(0.215, 0.100, 0.082, 1.0),
				&"mortar_color": Color(0.545, 0.518, 0.472, 1.0),
				&"brick_size": Vector2(0.220, 0.070),
				&"mortar_thickness": 0.011,
				&"bevel_width": 0.009,
				&"normal_strength": 1.95,
				&"soot_intensity": 0.44,
			}
		"dark":
			params = {
				&"brick_color_a": Color(0.34, 0.16, 0.135, 1.0),
				&"brick_color_b": Color(0.24, 0.115, 0.10, 1.0),
				&"clinker_color": Color(0.115, 0.068, 0.064, 1.0),
				&"mortar_color": Color(0.420, 0.405, 0.388, 1.0),
				&"brick_size": Vector2(0.225, 0.065),
				&"mortar_thickness": 0.009,
				&"bevel_width": 0.006,
				&"normal_strength": 1.45,
				&"soot_intensity": 0.50,
			}
		_:
			params = {
				&"brick_color_a": Color(0.545, 0.180, 0.133, 1.0),
				&"brick_color_b": Color(0.412, 0.125, 0.094, 1.0),
				&"clinker_color": Color(0.195, 0.095, 0.082, 1.0),
				&"mortar_color": Color(0.595, 0.570, 0.522, 1.0),
				&"brick_size": Vector2(0.215, 0.068),
				&"mortar_thickness": 0.011,
				&"bevel_width": 0.008,
				&"normal_strength": 1.65,
				&"soot_intensity": 0.45,
			}

	var mat: ShaderMaterial = _build_shader_material(SHADER_PURDUE_BRICK, params)
	_bind_photogrammetry_uniforms(mat, &"purdue_brick", 1.50)
	_material_cache[cache_key] = mat
	return mat


static func get_indiana_limestone(variant: StringName = &"default") -> ShaderMaterial:
	var raw_norm: String = String(variant).strip_edges().to_lower()
	var canonical: String = "default"
	match raw_norm:
		"weathered", "trim", "fountain", "portico":
			canonical = raw_norm
		_:
			canonical = "default"

	var cache_key: StringName = StringName("indiana_limestone:" + canonical)
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {}
	match canonical:
		"weathered":
			params = {
				&"limestone_light": Color(0.750, 0.718, 0.652, 1.0),
				&"limestone_warm": Color(0.635, 0.595, 0.528, 1.0),
				&"grime_color": Color(0.135, 0.130, 0.118, 1.0),
				&"block_size": Vector2(0.82, 0.40),
				&"joint_width": 0.007,
				&"bump_scale": 1.60,
			}
		"trim":
			params = {
				&"limestone_light": Color(0.905, 0.872, 0.805, 1.0),
				&"limestone_warm": Color(0.798, 0.755, 0.678, 1.0),
				&"grime_color": Color(0.195, 0.188, 0.175, 1.0),
				&"block_size": Vector2(0.54, 0.26),
				&"joint_width": 0.004,
				&"bump_scale": 1.25,
			}
		"fountain":
			params = {
				&"limestone_light": Color(0.810, 0.835, 0.855, 1.0),
				&"limestone_warm": Color(0.695, 0.728, 0.752, 1.0),
				&"grime_color": Color(0.155, 0.188, 0.220, 1.0),
				&"block_size": Vector2(1.20, 0.58),
				&"joint_width": 0.006,
				&"bump_scale": 1.45,
			}
		"portico":
			params = {
				&"limestone_light": Color(0.910, 0.875, 0.802, 1.0),
				&"limestone_warm": Color(0.805, 0.760, 0.678, 1.0),
				&"grime_color": Color(0.190, 0.182, 0.168, 1.0),
				&"block_size": Vector2(1.05, 0.52),
				&"joint_width": 0.0035,
				&"bump_scale": 1.15,
			}
		_:
			params = {
				&"limestone_light": Color(0.865, 0.832, 0.765, 1.0),
				&"limestone_warm": Color(0.760, 0.715, 0.635, 1.0),
				&"grime_color": Color(0.175, 0.168, 0.155, 1.0),
				&"block_size": Vector2(0.86, 0.42),
				&"joint_width": 0.005,
				&"bump_scale": 1.35,
			}

	var mat: ShaderMaterial = _build_shader_material(SHADER_INDIANA_LIMESTONE, params)
	_bind_photogrammetry_uniforms(mat, &"indiana_limestone", 3.50)
	_material_cache[cache_key] = mat
	return mat


static func get_wet_asphalt(
	enable_lanes: bool = true,
	road_lanes: float = 2.0,
	puddle_coverage: float = 0.58
) -> ShaderMaterial:
	var safe_lanes: float = clampf(road_lanes if is_finite(road_lanes) else 2.0, 1.0, 4.0)
	var safe_puddle: float = clampf(puddle_coverage if is_finite(puddle_coverage) else 0.58, 0.0, 1.0)
	var q_lanes: int = int(roundf(safe_lanes * 100.0))
	var q_puddle: int = int(roundf(safe_puddle * 100.0))
	var final_lanes: float = float(q_lanes) / 100.0
	var final_puddle: float = float(q_puddle) / 100.0

	var cache_key: StringName = StringName(
		"wet_asphalt:%d:%d:%d" % [1 if enable_lanes else 0, q_lanes, q_puddle]
	)
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {
		&"asphalt_base": Color(0.285, 0.295, 0.315, 1.0),
		&"yellow_paint": Color(0.920, 0.660, 0.095, 1.0),
		&"white_paint": Color(0.860, 0.875, 0.890, 1.0),
		&"puddle_coverage": final_puddle,
		&"enable_lane_markings": enable_lanes,
		&"road_lanes": final_lanes,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_WET_ASPHALT, params)
	_bind_photogrammetry_uniforms(mat, &"wet_asphalt", 3.60)
	_material_cache[cache_key] = mat
	return mat


static func get_cyber_corruption(
	corruption_level: float = 0.75,
	emission_energy: float = 2.8
) -> ShaderMaterial:
	var safe_level: float = clampf(corruption_level if is_finite(corruption_level) else 0.75, 0.0, 1.0)
	var safe_energy: float = clampf(emission_energy if is_finite(emission_energy) else 2.8, 1.0, 14.0)
	var q_level: int = int(roundf(safe_level * 100.0))
	var q_energy: int = int(roundf(safe_energy * 10.0))
	var final_level: float = float(q_level) / 100.0
	var base_energy: float = float(q_energy) / 10.0
	var final_energy: float = 1.0 + clampf(base_energy - 1.0, 0.0, 13.0) * 0.24

	var cache_key: StringName = StringName("cyber_corruption:%d:%d" % [q_level, q_energy])
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {
		&"chassis_albedo": Color(0.11, 0.12, 0.14, 1.0),
		&"gold_emission": Color(0.95, 0.72, 0.34, 1.0),
		&"crimson_emission": Color(0.92, 0.22, 0.22, 1.0),
		&"corruption_level": final_level,
		&"emission_energy": final_energy,
		&"vertex_pulse_amp": 0.028,
		&"circuit_scale": 6.0,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_CYBER_CORRUPTION, params)
	_material_cache[cache_key] = mat
	return mat


static func get_hologram_gold() -> ShaderMaterial:
	var cache_key: StringName = &"hologram_ui:gold"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {
		&"holo_primary": Color(0.92, 0.74, 0.34, 0.64),
		&"holo_secondary": Color(0.36, 0.78, 0.88, 0.64),
		&"fresnel_power": 2.6,
		&"scanline_density": 85.0,
		&"glitch_rate": 0.22,
		&"contact_glow_width": 0.45,
		&"hdr_boost": 1.45,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_HOLOGRAM_UI, params)
	_material_cache[cache_key] = mat
	return mat


static func get_hologram_cyan() -> ShaderMaterial:
	var cache_key: StringName = &"hologram_ui:cyan"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {
		&"holo_primary": Color(0.34, 0.78, 0.88, 0.62),
		&"holo_secondary": Color(0.90, 0.76, 0.38, 0.62),
		&"fresnel_power": 2.4,
		&"scanline_density": 95.0,
		&"glitch_rate": 0.18,
		&"contact_glow_width": 0.45,
		&"hdr_boost": 1.40,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_HOLOGRAM_UI, params)
	_material_cache[cache_key] = mat
	return mat


static func get_hologram_crimson() -> ShaderMaterial:
	var cache_key: StringName = &"hologram_ui:crimson"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {
		&"holo_primary": Color(0.90, 0.26, 0.30, 0.68),
		&"holo_secondary": Color(0.90, 0.62, 0.30, 0.68),
		&"fresnel_power": 2.2,
		&"scanline_density": 110.0,
		&"glitch_rate": 0.40,
		&"contact_glow_width": 0.55,
		&"hdr_boost": 1.55,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_HOLOGRAM_UI, params)
	_material_cache[cache_key] = mat
	return mat


static func get_hologram_ui(variant: StringName = &"gold") -> ShaderMaterial:
	var raw_norm: String = String(variant).strip_edges().to_lower()
	match raw_norm:
		"cyan", "side_op", "sable", "hack":
			return get_hologram_cyan()
		"crimson", "alert", "aurelius", "barrier", "red":
			return get_hologram_crimson()
		_:
			return get_hologram_gold()


static func get_volumetric_beam(is_alert: bool = false) -> ShaderMaterial:
	var cache_key: StringName = &"volumetric_beam:alert" if is_alert else &"volumetric_beam:patrol"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {}
	if is_alert:
		params = {
			&"beam_color": Color(0.96, 0.24, 0.26, 0.22),
			&"beam_energy": 1.85,
			&"edge_softness": 3.0,
			&"near_camera_fade": 2.5,
			&"soft_depth_fade": 1.6,
		}
	else:
		params = {
			&"beam_color": Color(0.94, 0.84, 0.62, 0.16),
			&"beam_energy": 1.55,
			&"edge_softness": 3.4,
			&"near_camera_fade": 2.5,
			&"soft_depth_fade": 1.6,
		}

	var mat: ShaderMaterial = _build_shader_material(SHADER_VOLUMETRIC_BEAM, params)
	_material_cache[cache_key] = mat
	return mat


static func get_tactical_visor_postfx() -> ShaderMaterial:
	var cache_key: StringName = &"tactical_visor_postfx:default"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	var params: Dictionary = {
		&"damage_trauma": 0.0,
		&"hack_mode_blend": 0.0,
		&"emp_screen_uv": Vector2(0.5, 0.5),
		&"emp_progress": 0.0,
		&"hack_tint_gold": Color(1.00, 0.74, 0.16, 1.0),
		&"hack_tint_cyan": Color(0.12, 0.88, 0.96, 1.0),
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_TACTICAL_VISOR_POSTFX, params)
	_material_cache[cache_key] = mat
	return mat


static func get_storm_sky_material() -> ShaderMaterial:
	var cache_key: StringName = &"storm_sky:default"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		if cached.shader == null and ResourceLoader.exists(SHADER_STORM_SKY):
			var late_shader: Shader = _load_shader(SHADER_STORM_SKY)
			if late_shader != null:
				cached.shader = late_shader
		return cached

	var mat: ShaderMaterial = ShaderMaterial.new()
	if ResourceLoader.exists(SHADER_STORM_SKY):
		var shader: Shader = _load_shader(SHADER_STORM_SKY)
		if shader != null:
			mat.shader = shader

	var hdri_tex: Texture2D = null
	if _current_tex_lod_bias >= 1.0:
		hdri_tex = _load_optional_texture(&"tex:sky:blue_hour_2k", TEX_SKY_BLUE_HOUR_2K)
		if hdri_tex == null:
			hdri_tex = _load_optional_texture(&"tex:sky:blue_hour_4k", TEX_SKY_BLUE_HOUR_4K)
	else:
		hdri_tex = _load_optional_texture(&"tex:sky:blue_hour_4k", TEX_SKY_BLUE_HOUR_4K)
		if hdri_tex == null:
			hdri_tex = _load_optional_texture(&"tex:sky:blue_hour_2k", TEX_SKY_BLUE_HOUR_2K)

	var params: Dictionary = {
		&"zenith_color": Color(0.105, 0.155, 0.255, 1.0),
		&"horizon_color": Color(0.285, 0.345, 0.435, 1.0),
		&"city_glow_color": Color(0.68, 0.50, 0.34, 1.0),
		&"cloud_dark_color": Color(0.145, 0.185, 0.255, 1.0),
		&"cloud_lit_color": Color(0.38, 0.45, 0.56, 1.0),
		&"moon_dir": Vector3(-0.42, 0.61, 0.67),
		&"moon_color": Color(0.80, 0.87, 0.96, 1.0),
		&"cloud_coverage": 0.78,
		&"cloud_speed": 0.016,
		&"city_glow_intensity": 0.28,
		&"lightning_flash": 0.0,
		&"heat_crimson_tint": 0.0,
		&"sky_energy": 1.05,
		&"use_hdri": hdri_tex != null,
		&"hdri_exposure": 0.56,
		&"hdri_rotation": 0.35,
		&"hdri_tint": Color(0.76, 0.87, 1.04, 1.0),
		&"hdri_ibl_boost": 1.35,
		&"cloud_drift_overlay": 0.22,
	}
	if hdri_tex != null:
		params[&"hdri_tex"] = hdri_tex
	for key_var: Variant in params.keys():
		mat.set_shader_parameter(StringName(str(key_var)), params[key_var])

	_material_cache[cache_key] = mat
	return mat


static func get_atmosphere_particle_material(variant: StringName = &"rain") -> Material:
	var raw_norm: String = String(variant).strip_edges().to_lower()
	var canonical: String = "rain"
	match raw_norm:
		"rain", "splash", "cryo", "steam":
			canonical = raw_norm
		_:
			canonical = "rain"

	var cache_key: StringName = StringName("atmo_particle:" + canonical)
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = _build_atmosphere_particle_texture(canonical)

	match canonical:
		"splash":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.albedo_color = Color(0.76, 0.88, 1.00, 0.42)
			mat.proximity_fade_enabled = true
			mat.proximity_fade_distance = 0.18
		"cryo":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.albedo_color = Color(0.64, 0.90, 1.00, 0.30)
			mat.roughness = 0.92
			mat.metallic = 0.0
			mat.metallic_specular = 0.18
			mat.emission_enabled = true
			mat.emission = Color(0.24, 0.78, 0.98, 1.0)
			mat.emission_energy_multiplier = 0.62
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
			mat.proximity_fade_enabled = true
			mat.proximity_fade_distance = 1.4
		"steam":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.albedo_color = Color(0.78, 0.82, 0.88, 0.32)
			mat.roughness = 0.96
			mat.metallic = 0.0
			mat.metallic_specular = 0.12
			mat.emission_enabled = true
			mat.emission = Color(0.24, 0.27, 0.34, 1.0)
			mat.emission_energy_multiplier = 0.24
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
			mat.proximity_fade_enabled = true
			mat.proximity_fade_distance = 1.2
		_:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			mat.albedo_color = Color(0.68, 0.82, 0.98, 0.44)
			mat.proximity_fade_enabled = true
			mat.proximity_fade_distance = 0.25

	_material_cache[cache_key] = mat
	return mat


# =============================================================================
# Architectural PBR Accent Materials (Cached StandardMaterial3D)
# =============================================================================

static func get_dark_metal() -> StandardMaterial3D:
	var cache_key: StringName = &"std:dark_metal"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	var cc0_set: Dictionary = get_cc0_pbr_texture_set(&"painted_steel")
	if not cc0_set.is_empty():
		var arm_tex: Texture2D = cc0_set["arm"] as Texture2D
		mat.albedo_color = Color(0.82, 0.86, 0.94, 1.0)
		mat.albedo_texture = cc0_set["albedo"] as Texture2D
		mat.metallic = 0.85
		mat.metallic_texture = arm_tex
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		mat.roughness = 1.0
		mat.roughness_texture = arm_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.normal_enabled = true
		mat.normal_texture = cc0_set["normal_gl"] as Texture2D
		mat.normal_scale = 0.72
		mat.ao_enabled = true
		mat.ao_texture = arm_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.metallic_specular = 0.55
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.16
		mat.clearcoat_roughness = 0.24
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		var tex_set: Dictionary = _get_or_build_dark_metal_textures()
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.albedo_texture = tex_set["albedo"] as Texture2D
		mat.metallic = 0.86
		mat.roughness = 1.0
		mat.roughness_texture = tex_set["roughness"] as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.normal_enabled = true
		mat.normal_texture = tex_set["normal"] as Texture2D
		mat.normal_scale = 0.34
		mat.metallic_specular = 0.55
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.18
		mat.clearcoat_roughness = 0.24
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(1.2, 1.2, 1.2)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[cache_key] = mat
	return mat


static func get_bronze_gold_metal() -> StandardMaterial3D:
	var cache_key: StringName = &"std:bronze_gold_metal"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	var cc0_set: Dictionary = get_cc0_pbr_texture_set(&"brushed_metal")
	if not cc0_set.is_empty():
		var arm_tex: Texture2D = cc0_set["arm"] as Texture2D
		mat.albedo_color = Color(0.84, 0.68, 0.38, 1.0)
		mat.albedo_texture = cc0_set["albedo"] as Texture2D
		mat.metallic = 0.90
		mat.metallic_texture = arm_tex
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		mat.roughness = 0.72
		mat.roughness_texture = arm_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.normal_enabled = true
		mat.normal_texture = cc0_set["normal_gl"] as Texture2D
		mat.normal_scale = 0.45
		mat.ao_enabled = true
		mat.ao_texture = arm_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.metallic_specular = 0.60
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.24
		mat.clearcoat_roughness = 0.20
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		var tex_set: Dictionary = _get_or_build_bronze_gold_textures()
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.albedo_texture = tex_set["albedo"] as Texture2D
		mat.metallic = 0.90
		mat.roughness = 1.0
		mat.roughness_texture = tex_set["roughness"] as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.normal_enabled = true
		mat.normal_texture = tex_set["normal"] as Texture2D
		mat.normal_scale = 0.32
		mat.metallic_specular = 0.60
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.28
		mat.clearcoat_roughness = 0.18
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[cache_key] = mat
	return mat


static func get_glass_atrium(emissive_interior: bool = true) -> StandardMaterial3D:
	var cache_key: StringName = &"std:glass_atrium:1" if emissive_interior else &"std:glass_atrium:0"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.15
	mat.roughness = 0.08
	mat.metallic_specular = 0.75
	mat.rim_enabled = true
	mat.rim = 0.25
	mat.rim_tint = 0.4
	if emissive_interior:
		mat.albedo_color = Color(0.18, 0.28, 0.36, 0.44)
		mat.emission_enabled = true
		mat.emission = Color(0.86, 0.72, 0.48, 1.0)
		mat.emission_energy_multiplier = 0.38
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	else:
		mat.albedo_color = Color(0.08, 0.13, 0.19, 0.62)
		mat.emission_enabled = false
	_material_cache[cache_key] = mat
	return mat


static func _get_campus_interior_atlas() -> Texture2D:
	return _load_optional_texture(&"tex:campus_interior_atlas", TEX_CAMPUS_INTERIOR_ATLAS)


static func get_window_lit(warm_gold: bool = true) -> Material:
	var cache_key: StringName = &"interior_window:warm" if warm_gold else &"interior_window:cool"
	var cached: Material = _get_cached_material(cache_key)
	if cached != null:
		return cached

	if ResourceLoader.exists(SHADER_INTERIOR_WINDOW):
		var shader: Shader = _load_shader(SHADER_INTERIOR_WINDOW)
		if shader != null:
			var atlas_tex: Texture2D = _get_campus_interior_atlas()
			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = shader
			if atlas_tex != null:
				smat.set_shader_parameter(&"room_atlas", atlas_tex)
			smat.set_shader_parameter(&"use_atlas", atlas_tex != null)
			smat.set_shader_parameter(&"use_world_grid", false)
			smat.set_shader_parameter(&"room_size_m", Vector3(3.95, 3.55, 3.25))
			smat.set_shader_parameter(&"room_offset_m", Vector2(0.55, 0.16))
			smat.set_shader_parameter(&"sub_mullion_strength", 0.0)
			smat.set_shader_parameter(&"glass_roughness", 0.065)
			smat.set_shader_parameter(&"glass_reflection_boost", 0.95)
			smat.set_shader_parameter(&"rain_streak_strength", 0.65)
			if warm_gold:
				smat.set_shader_parameter(&"lit_probability", 0.44)
				smat.set_shader_parameter(&"dim_probability", 0.16)
				smat.set_shader_parameter(&"cool_lab_bias", 0.12)
				smat.set_shader_parameter(&"emission_scale", 0.94)
				smat.set_shader_parameter(&"blinds_probability", 0.44)
			else:
				smat.set_shader_parameter(&"lit_probability", 0.38)
				smat.set_shader_parameter(&"dim_probability", 0.14)
				smat.set_shader_parameter(&"cool_lab_bias", 0.78)
				smat.set_shader_parameter(&"emission_scale", 0.80)
				smat.set_shader_parameter(&"blinds_probability", 0.35)
			_material_cache[cache_key] = smat
			return smat

	var mat: StandardMaterial3D = _new_standard_material()
	mat.metallic = 0.08
	mat.roughness = 0.08
	mat.metallic_specular = 0.78
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	if warm_gold:
		mat.albedo_color = Color(0.84, 0.70, 0.48, 1.0)
		mat.emission = Color(0.94, 0.72, 0.42, 1.0)
		mat.emission_energy_multiplier = 0.82
	else:
		mat.albedo_color = Color(0.74, 0.80, 0.85, 1.0)
		mat.emission = Color(0.72, 0.80, 0.86, 1.0)
		mat.emission_energy_multiplier = 0.68
	_material_cache[cache_key] = mat
	return mat


static func get_window_dark() -> Material:
	var cache_key: StringName = &"interior_window:dark"
	var cached: Material = _get_cached_material(cache_key)
	if cached != null:
		return cached

	if ResourceLoader.exists(SHADER_INTERIOR_WINDOW):
		var shader: Shader = _load_shader(SHADER_INTERIOR_WINDOW)
		if shader != null:
			var atlas_tex: Texture2D = _get_campus_interior_atlas()
			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = shader
			if atlas_tex != null:
				smat.set_shader_parameter(&"room_atlas", atlas_tex)
			smat.set_shader_parameter(&"use_atlas", atlas_tex != null)
			smat.set_shader_parameter(&"use_world_grid", false)
			smat.set_shader_parameter(&"room_size_m", Vector3(3.60, 3.60, 3.00))
			smat.set_shader_parameter(&"room_offset_m", Vector2(0.42, 0.14))
			smat.set_shader_parameter(&"lit_probability", 0.06)
			smat.set_shader_parameter(&"dim_probability", 0.10)
			smat.set_shader_parameter(&"cool_lab_bias", 0.0)
			smat.set_shader_parameter(&"emission_scale", 0.55)
			smat.set_shader_parameter(&"blinds_probability", 0.0)
			smat.set_shader_parameter(&"sub_mullion_strength", 0.82)
			smat.set_shader_parameter(&"sub_mullion_grid", Vector2(2.0, 4.0))
			smat.set_shader_parameter(&"glass_roughness", 0.055)
			smat.set_shader_parameter(&"glass_reflection_boost", 1.15)
			smat.set_shader_parameter(&"rain_streak_strength", 0.65)
			_material_cache[cache_key] = smat
			return smat

	var fallback: StandardMaterial3D = _new_standard_material()
	fallback.albedo_color = Color(0.035, 0.042, 0.055, 1.0)
	fallback.metallic = 0.12
	fallback.roughness = 0.08
	fallback.metallic_specular = 0.65
	_material_cache[cache_key] = fallback
	return fallback


static func get_window_skyline() -> Material:
	var cache_key: StringName = &"interior_window:skyline"
	var cached: Material = _get_cached_material(cache_key)
	if cached != null:
		return cached

	if ResourceLoader.exists(SHADER_INTERIOR_WINDOW):
		var shader: Shader = _load_shader(SHADER_INTERIOR_WINDOW)
		if shader != null:
			var atlas_tex: Texture2D = _get_campus_interior_atlas()
			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = shader
			if atlas_tex != null:
				smat.set_shader_parameter(&"room_atlas", atlas_tex)
			smat.set_shader_parameter(&"use_atlas", atlas_tex != null)
			smat.set_shader_parameter(&"use_world_grid", true)
			smat.set_shader_parameter(&"room_size_m", Vector3(4.0, 3.8, 3.4))
			smat.set_shader_parameter(&"room_offset_m", Vector2(0.0, 0.0))
			smat.set_shader_parameter(&"lit_probability", 0.30)
			smat.set_shader_parameter(&"dim_probability", 0.15)
			smat.set_shader_parameter(&"cool_lab_bias", 0.14)
			smat.set_shader_parameter(&"emission_scale", 0.72)
			smat.set_shader_parameter(&"blinds_probability", 0.25)
			smat.set_shader_parameter(&"sub_mullion_strength", 0.78)
			smat.set_shader_parameter(&"sub_mullion_grid", Vector2(1.0, 1.0))
			smat.set_shader_parameter(&"glass_roughness", 0.08)
			smat.set_shader_parameter(&"glass_reflection_boost", 0.65)
			smat.set_shader_parameter(&"rain_streak_strength", 0.0)
			_material_cache[cache_key] = smat
			return smat

	var fallback: StandardMaterial3D = _new_standard_material()
	fallback.albedo_color = Color(0.06, 0.075, 0.10, 1.0)
	fallback.roughness = 0.24
	_material_cache[cache_key] = fallback
	return fallback


static func get_sidewalk_concrete() -> Material:
	var cache_key: StringName = &"wet_concrete_paver:default"
	var cached: Material = _get_cached_material(cache_key)
	if cached != null:
		return cached

	if ResourceLoader.exists(SHADER_WET_CONCRETE_PAVER):
		var shader: Shader = _load_shader(SHADER_WET_CONCRETE_PAVER)
		if shader != null:
			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = shader
			smat.set_shader_parameter(&"noise_lut", _get_or_build_shared_noise_lut())
			smat.set_shader_parameter(&"concrete_light", Color(0.325, 0.332, 0.348, 1.0))
			smat.set_shader_parameter(&"concrete_dark", Color(0.225, 0.232, 0.246, 1.0))
			smat.set_shader_parameter(&"tar_crack_color", Color(0.055, 0.058, 0.064, 1.0))
			smat.set_shader_parameter(&"grime_color", Color(0.072, 0.076, 0.068, 1.0))
			smat.set_shader_parameter(&"slab_size", 1.80)
			smat.set_shader_parameter(&"normal_strength", 1.25)
			_bind_photogrammetry_uniforms(smat, &"campus_concrete_paver", 3.60)
			_material_cache[cache_key] = smat
			return smat

	var mat: StandardMaterial3D = _new_standard_material()
	mat.albedo_color = Color(0.24, 0.245, 0.258, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.56
	mat.metallic_specular = 0.52
	_material_cache[cache_key] = mat
	return mat


static func get_grass_turf() -> Material:
	var cache_key: StringName = &"wet_campus_turf:default"
	var cached: Material = _get_cached_material(cache_key)
	if cached != null:
		return cached

	if ResourceLoader.exists(SHADER_WET_CAMPUS_TURF):
		var shader: Shader = _load_shader(SHADER_WET_CAMPUS_TURF)
		if shader != null:
			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = shader
			smat.set_shader_parameter(&"noise_lut", _get_or_build_shared_noise_lut())
			smat.set_shader_parameter(&"turf_base", Color(0.092, 0.158, 0.084, 1.0))
			smat.set_shader_parameter(&"turf_lush", Color(0.136, 0.224, 0.108, 1.0))
			smat.set_shader_parameter(&"mud_color", Color(0.076, 0.062, 0.048, 1.0))
			smat.set_shader_parameter(&"normal_strength", 1.05)
			_bind_photogrammetry_uniforms(smat, &"campus_turf", 2.60)
			_material_cache[cache_key] = smat
			return smat

	var mat: StandardMaterial3D = _new_standard_material()
	mat.albedo_color = Color(0.11, 0.18, 0.10, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.72
	mat.metallic_specular = 0.32
	_material_cache[cache_key] = mat
	return mat


static func get_road_markings_decal() -> ShaderMaterial:
	var cache_key: StringName = &"road_markings_decal:default"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	if not ResourceLoader.exists(SHADER_ROAD_MARKINGS_DECAL):
		return null
	var params: Dictionary = {
		&"paint_color": Color(0.84, 0.85, 0.86, 1.0),
		&"puddle_coverage": 0.58,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_ROAD_MARKINGS_DECAL, params)
	_material_cache[cache_key] = mat
	return mat


static func get_contact_ao_shadow() -> ShaderMaterial:
	var cache_key: StringName = &"contact_ao_shadow:default"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	if not ResourceLoader.exists(SHADER_CONTACT_AO_SHADOW):
		return null
	var params: Dictionary = {
		&"default_ao": Vector4(0.86, 0.14, 0.68, 0.0),
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_CONTACT_AO_SHADOW, params)
	_material_cache[cache_key] = mat
	return mat


static func get_foliage_canopy(is_shrub: bool = false) -> ShaderMaterial:
	var cache_key: StringName = &"foliage_canopy:shrub" if is_shrub else &"foliage_canopy:tree"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	if not ResourceLoader.exists(SHADER_FOLIAGE_CANOPY):
		return null
	var shader: Shader = _load_shader(SHADER_FOLIAGE_CANOPY)
	if shader == null:
		return null

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader

	var leaf_alb: Texture2D = _load_optional_texture(&"tex:oak_leaf_atlas_albedo", TEX_OAK_LEAF_ALBEDO)
	var leaf_nrm: Texture2D = _load_optional_texture(&"tex:oak_leaf_atlas_normal", TEX_OAK_LEAF_NORMAL)
	var leaf_rgh: Texture2D = _load_optional_texture(&"tex:oak_leaf_atlas_roughness", TEX_OAK_LEAF_ROUGHNESS)
	if leaf_alb != null:
		mat.set_shader_parameter(&"leaf_albedo_tex", leaf_alb)
	if leaf_nrm != null:
		mat.set_shader_parameter(&"leaf_normal_tex", leaf_nrm)
	if leaf_rgh != null:
		mat.set_shader_parameter(&"leaf_roughness_tex", leaf_rgh)

	mat.set_shader_parameter(&"tint_color", Color(0.92, 0.96, 0.90, 1.0))
	mat.set_shader_parameter(&"backlight_tint", Color(0.42, 0.50, 0.24, 1.0))
	mat.set_shader_parameter(&"dry_roughness_scale", 1.08)
	mat.set_shader_parameter(&"wet_roughness_min", 0.50)
	mat.set_shader_parameter(&"wet_darken", 0.80)
	mat.set_shader_parameter(&"wind_speed", 1.45)
	if is_shrub:
		mat.set_shader_parameter(&"alpha_scissor", 0.44)
		mat.set_shader_parameter(&"alpha_aa_edge", 0.22)
		mat.set_shader_parameter(&"mip_alpha_boost", 0.20)
		mat.set_shader_parameter(&"normal_depth", 0.40)
		mat.set_shader_parameter(&"backlight_strength", 0.52)
		mat.set_shader_parameter(&"wind_strength", 0.010)
		mat.set_shader_parameter(&"sway_height_start", 0.50)
		mat.set_shader_parameter(&"sway_height_end", 1.25)
	else:
		mat.set_shader_parameter(&"alpha_scissor", 0.46)
		mat.set_shader_parameter(&"alpha_aa_edge", 0.24)
		mat.set_shader_parameter(&"mip_alpha_boost", 0.24)
		mat.set_shader_parameter(&"normal_depth", 0.38)
		mat.set_shader_parameter(&"backlight_strength", 0.68)
		mat.set_shader_parameter(&"wind_strength", 0.026)
		mat.set_shader_parameter(&"sway_height_start", 2.60)
		mat.set_shader_parameter(&"sway_height_end", 7.80)

	mat.set_meta(&"m_aaa_foliage_bound", true)
	_material_cache[cache_key] = mat
	return mat


static func get_vehicle_clearcoat_rain(
	paint_key: StringName,
	rocker_min_y: float = 0.20,
	rocker_max_y: float = 0.62,
	grime_strength: float = 0.58,
	unique_instance: bool = false
) -> ShaderMaterial:
	if not ResourceLoader.exists(SHADER_VEHICLE_CLEARCOAT_RAIN):
		return null

	var norm_key: String = String(paint_key).strip_edges().to_lower()
	var safe_rmin: float = clampf(rocker_min_y if is_finite(rocker_min_y) else 0.20, -1.0, 2.0)
	var safe_rmax: float = clampf(rocker_max_y if is_finite(rocker_max_y) else 0.62, safe_rmin + 0.05, 3.0)
	var safe_grime: float = clampf(grime_strength if is_finite(grime_strength) else 0.58, 0.0, 1.0)

	var q_min: int = int(roundf(safe_rmin * 100.0))
	var q_max: int = int(roundf(safe_rmax * 100.0))
	var q_grime: int = int(roundf(safe_grime * 100.0))
	var cache_key: StringName = StringName("vehicle_clearcoat:%s:%d:%d:%d" % [norm_key, q_min, q_max, q_grime])
	if not unique_instance:
		var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
		if cached != null:
			return cached

	var base_alb := Color(0.036, 0.042, 0.054, 1.0)
	var flake_col := Color(0.38, 0.46, 0.58, 1.0)
	var metal_v: float = 0.62
	var rough_v: float = 0.24
	var coat_v: float = 0.94
	var coat_r: float = 0.045
	var flake_v: float = 0.38
	var use_inst_tint: bool = false

	match norm_key:
		"mat_pupd_white", "pupd_white", "body_white":
			base_alb = Color(0.76, 0.79, 0.83, 1.0)
			flake_col = Color(0.86, 0.90, 0.96, 1.0)
			metal_v = 0.14
			rough_v = 0.20
			coat_v = 0.96
			coat_r = 0.042
			flake_v = 0.22
		"mat_turf_green", "turf_green":
			base_alb = Color(0.048, 0.145, 0.072, 1.0)
			flake_col = Color(0.24, 0.58, 0.32, 1.0)
			metal_v = 0.38
			rough_v = 0.25
			coat_v = 0.90
			coat_r = 0.055
			flake_v = 0.32
		"mat_spin_orange", "spin_orange":
			base_alb = Color(0.78, 0.22, 0.045, 1.0)
			flake_col = Color(1.00, 0.58, 0.24, 1.0)
			metal_v = 0.32
			rough_v = 0.22
			coat_v = 0.92
			coat_r = 0.050
			flake_v = 0.34
		"mat_cryo_tank_cyan", "cryo_tank_cyan":
			base_alb = Color(0.065, 0.28, 0.42, 1.0)
			flake_col = Color(0.45, 0.80, 0.95, 1.0)
			metal_v = 0.48
			rough_v = 0.24
			coat_v = 0.88
			coat_r = 0.060
			flake_v = 0.28
		"prop_parked_sedan", "parked_sedan":
			base_alb = Color(0.85, 0.85, 0.85, 1.0)
			flake_col = Color(0.55, 0.62, 0.72, 1.0)
			metal_v = 0.56
			rough_v = 0.24
			coat_v = 0.92
			coat_r = 0.050
			flake_v = 0.30
			use_inst_tint = true
		"body_gold":
			base_alb = Color(0.46, 0.36, 0.18, 1.0)
			flake_col = Color(0.86, 0.74, 0.42, 1.0)
			metal_v = 0.68
			rough_v = 0.22
			coat_v = 0.92
			coat_r = 0.048
			flake_v = 0.36
		"body_slate":
			base_alb = Color(0.11, 0.14, 0.19, 1.0)
			flake_col = Color(0.42, 0.50, 0.62, 1.0)
			metal_v = 0.56
			rough_v = 0.24
			coat_v = 0.92
			coat_r = 0.048
			flake_v = 0.32
		"body_silver":
			base_alb = Color(0.44, 0.48, 0.54, 1.0)
			flake_col = Color(0.82, 0.86, 0.92, 1.0)
			metal_v = 0.72
			rough_v = 0.20
			coat_v = 0.94
			coat_r = 0.044
			flake_v = 0.38
		_:
			# Mat_obsidian_carbon / body_obsidian / default midnight metallic lacquer
			base_alb = Color(0.036, 0.042, 0.054, 1.0)
			flake_col = Color(0.38, 0.46, 0.58, 1.0)
			metal_v = 0.62
			rough_v = 0.24
			coat_v = 0.94
			coat_r = 0.045
			flake_v = 0.38

	var params: Dictionary = {
		&"base_albedo": base_alb,
		&"flake_tint": flake_col,
		&"base_metallic": metal_v,
		&"base_roughness": rough_v,
		&"clearcoat_strength": coat_v,
		&"clearcoat_rough": coat_r,
		&"flake_strength": flake_v,
		&"rain_bead_strength": 1.0,
		&"rocker_y_min": float(q_min) / 100.0,
		&"rocker_y_max": float(q_max) / 100.0,
		&"rocker_grime_strength": float(q_grime) / 100.0,
		&"cockpit_ssr_damp": 0.0,
		&"use_instance_color_tint": use_inst_tint,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_VEHICLE_CLEARCOAT_RAIN, params)
	if not unique_instance:
		_material_cache[cache_key] = mat
	return mat


static func get_cockpit_windshield_rain(
	vehicle_spec_id: StringName,
	is_tinted_side: bool = false
) -> ShaderMaterial:
	if not ResourceLoader.exists(SHADER_COCKPIT_WINDSHIELD_RAIN):
		return null

	var spec_norm: String = String(vehicle_spec_id).strip_edges().to_lower()
	var cabin_center := Vector3(0.0, 1.88, -0.55)
	var driver_sight := Vector2(0.48, 2.22)
	var glass_tint := Color(0.06, 0.09, 0.13, 0.085)

	if spec_norm.contains("boilermaker") or spec_norm.contains("special"):
		cabin_center = Vector3(0.0, 2.05, -0.55)
		driver_sight = Vector2(0.48, 2.22)
		glass_tint = Color(0.06, 0.09, 0.13, 0.085)
	elif spec_norm.contains("interceptor") or spec_norm.contains("pupd"):
		cabin_center = Vector3(0.0, 0.88, -0.22)
		driver_sight = Vector2(0.40, 1.14)
		glass_tint = Color(0.05, 0.08, 0.12, 0.095)
	elif spec_norm.contains("gator") or spec_norm.contains("starship"):
		cabin_center = Vector3(0.0, 1.12, -0.10)
		driver_sight = Vector2(0.34, 1.24)
		glass_tint = Color(0.06, 0.09, 0.13, 0.085)

	# Always return a per-vehicle unique ShaderMaterial so vehicle_speed_mps updates cleanly per vehicle.
	var params: Dictionary = {
		&"glass_tint": glass_tint,
		&"exterior_glass_color": Color(0.024, 0.032, 0.044, 1.0),
		&"warm_glint_color": Color(1.00, 0.78, 0.46, 1.0),
		&"cool_glint_color": Color(0.76, 0.88, 1.00, 1.0),
		&"cabin_center_local": cabin_center,
		&"driver_sight_xy": driver_sight,
		&"rain_density": 1.0,
		&"trail_speed": 0.42,
		&"glint_intensity": 1.15,
		&"vehicle_speed_mps": 0.0,
		&"is_tinted_side_glass": 1.0 if is_tinted_side else 0.0,
	}
	return _build_shader_material(SHADER_COCKPIT_WINDSHIELD_RAIN, params)


static func get_pedestrian_wet_fabric(
	is_umbrella: bool = false,
	is_dark_gear: bool = false
) -> ShaderMaterial:
	var cache_key: StringName = StringName(
		"pedestrian_wet_fabric:%d:%d" % [1 if is_umbrella else 0, 1 if is_dark_gear else 0]
	)
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	if not ResourceLoader.exists(SHADER_PEDESTRIAN_WET_FABRIC):
		return null

	var params: Dictionary = {}
	if is_dark_gear:
		params = {
			&"base_tint": Color(0.11, 0.125, 0.15, 1.0),
			&"use_vertex_color": false,
			&"base_roughness": 0.84,
			&"wet_roughness": 0.58,
			&"clearcoat_strength": 0.14,
			&"fabric_grain_scale": 175.0,
		}
	elif is_umbrella:
		params = {
			&"base_tint": Color(1.0, 1.0, 1.0, 1.0),
			&"use_vertex_color": true,
			&"base_roughness": 0.68,
			&"wet_roughness": 0.48,
			&"clearcoat_strength": 0.20,
			&"fabric_grain_scale": 190.0,
		}
	else:
		params = {
			&"base_tint": Color(1.0, 1.0, 1.0, 1.0),
			&"use_vertex_color": true,
			&"base_roughness": 0.82,
			&"wet_roughness": 0.58,
			&"clearcoat_strength": 0.16,
			&"fabric_grain_scale": 165.0,
		}

	var mat: ShaderMaterial = _build_shader_material(SHADER_PEDESTRIAN_WET_FABRIC, params)
	_material_cache[cache_key] = mat
	return mat


static func get_pedestrian_skin_wrap() -> ShaderMaterial:
	var cache_key: StringName = &"pedestrian_skin_wrap:default"
	var cached: ShaderMaterial = _get_cached_shader_material(cache_key)
	if cached != null:
		return cached

	if not ResourceLoader.exists(SHADER_PEDESTRIAN_SKIN_WRAP):
		return null
	var params: Dictionary = {
		&"skin_albedo": Color(0.64, 0.46, 0.37, 1.0),
		&"sss_scatter_color": Color(0.48, 0.14, 0.07, 1.0),
		&"wrap_amount": 0.42,
		&"sss_band_strength": 0.32,
		&"skin_roughness": 0.62,
	}
	var mat: ShaderMaterial = _build_shader_material(SHADER_PEDESTRIAN_SKIN_WRAP, params)
	_material_cache[cache_key] = mat
	return mat


static func _proc_hash2i(ix: int, iy: int, seed_val: int) -> float:
	var n: int = (ix * 374761393 + iy * 668265263 + seed_val * 2147483647) & 0x7FFFFFFF
	n = (n ^ (n >> 13)) * 1274126177
	n = (n ^ (n >> 16)) & 0x7FFFFFFF
	return float(n) / 2147483647.0


static func _tile_value_noise(u: float, v: float, period: int, seed_val: int) -> float:
	return _tile_value_noise_xy(u, v, period, period, seed_val)


static func _tile_value_noise_xy(u: float, v: float, period_x: int, period_y: int, seed_val: int) -> float:
	var fx: float = u * float(period_x)
	var fy: float = v * float(period_y)
	var x0: int = int(floor(fx)) % period_x
	var y0: int = int(floor(fy)) % period_y
	if x0 < 0:
		x0 += period_x
	if y0 < 0:
		y0 += period_y
	var x1: int = (x0 + 1) % period_x
	var y1: int = (y0 + 1) % period_y
	var tx: float = fx - floor(fx)
	var ty: float = fy - floor(fy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var v00: float = _proc_hash2i(x0, y0, seed_val)
	var v10: float = _proc_hash2i(x1, y0, seed_val)
	var v01: float = _proc_hash2i(x0, y1, seed_val)
	var v11: float = _proc_hash2i(x1, y1, seed_val)
	return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), ty)


static func _get_or_build_shared_noise_lut() -> Texture2D:
	var tkey: StringName = &"tex:shared_weather_noise_lut"
	if _texture_cache.has(tkey):
		return _texture_cache[tkey] as Texture2D

	const SIZE: int = 256
	var inv_s: float = 1.0 / float(SIZE)
	var bytes := PackedByteArray()
	bytes.resize(SIZE * SIZE * 4)

	for py: int in range(SIZE):
		var v: float = float(py) * inv_s
		for px: int in range(SIZE):
			var u: float = float(px) * inv_s
			var ch_r: float = _tile_value_noise(u, v, 4, 37) * 0.65 + _tile_value_noise(u, v, 8, 73) * 0.35
			var ch_g: float = _tile_value_noise(u, v, 6, 53) * 0.58 + _tile_value_noise(u, v, 12, 97) * 0.42
			var ch_b: float = _tile_value_noise(u, v, 8, 131) * 0.60 + _tile_value_noise(u, v, 16, 193) * 0.40
			var ch_a: float = _tile_value_noise(u, v, 32, 211) * 0.55 + _tile_value_noise(u, v, 64, 277) * 0.45

			var off: int = (py * SIZE + px) * 4
			bytes[off] = clampi(int(round(ch_r * 255.0)), 0, 255)
			bytes[off + 1] = clampi(int(round(ch_g * 255.0)), 0, 255)
			bytes[off + 2] = clampi(int(round(ch_b * 255.0)), 0, 255)
			bytes[off + 3] = clampi(int(round(ch_a * 255.0)), 0, 255)

	var img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_texture_cache[tkey] = tex
	return tex


static func _build_normal_bytes_from_heights(heights: PackedFloat32Array, size: int, strength: float) -> PackedByteArray:
	var norm_bytes := PackedByteArray()
	norm_bytes.resize(size * size * 3)
	for py: int in range(size):
		var ym: int = (py - 1 + size) % size
		var yp: int = (py + 1) % size
		for px: int in range(size):
			var xm: int = (px - 1 + size) % size
			var xp: int = (px + 1) % size
			var dhx: float = (heights[py * size + xp] - heights[py * size + xm]) * strength
			var dhy: float = (heights[yp * size + px] - heights[ym * size + px]) * strength
			# OpenGL +Y up normal convention (Godot 4 standard)
			var nvec: Vector3 = Vector3(-dhx, dhy, 1.0).normalized()
			var off: int = (py * size + px) * 3
			norm_bytes[off] = clampi(int(round((nvec.x * 0.5 + 0.5) * 255.0)), 0, 255)
			norm_bytes[off + 1] = clampi(int(round((nvec.y * 0.5 + 0.5) * 255.0)), 0, 255)
			norm_bytes[off + 2] = clampi(int(round((nvec.z * 0.5 + 0.5) * 255.0)), 0, 255)
	return norm_bytes


static func _get_or_build_dark_metal_textures() -> Dictionary:
	var tkey: StringName = &"tex:pbr_dark_metal_256"
	if _texture_cache.has(tkey):
		return _texture_cache[tkey] as Dictionary

	const SIZE: int = 256
	var inv_s: float = 1.0 / float(SIZE)
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(SIZE * SIZE)

	for py: int in range(SIZE):
		var v: float = float(py) * inv_s
		for px: int in range(SIZE):
			var u: float = float(px) * inv_s
			var brush_a: float = _tile_value_noise_xy(u, v, 8, 64, 307)
			var brush_b: float = _tile_value_noise_xy(u, v, 16, 128, 353)
			var brush: float = brush_a * 0.62 + brush_b * 0.38
			var oxid: float = _tile_value_noise(u, v, 4, 401) * 0.60 + _tile_value_noise(u, v, 10, 449) * 0.40
			var pit: float = _tile_value_noise(u, v, 32, 503)

			var base_lum: float = clampf(0.165 + (brush - 0.5) * 0.048 - (oxid - 0.5) * 0.042 + (pit - 0.5) * 0.018, 0.13, 0.21)
			var r_col: float = clampf(base_lum * (0.94 + oxid * 0.06), 0.11, 0.22)
			var g_col: float = clampf(base_lum * 1.00, 0.12, 0.23)
			var b_col: float = clampf(base_lum * (1.12 - oxid * 0.07), 0.13, 0.25)

			var rough_v: float = clampf(0.32 + (oxid - 0.5) * 0.18 - (brush - 0.5) * 0.12 + (pit - 0.5) * 0.06, 0.22, 0.46)

			var idx: int = py * SIZE + px
			heights[idx] = brush * 0.65 + pit * 0.25 - oxid * 0.15
			var off3: int = idx * 3
			alb_bytes[off3] = clampi(int(round(r_col * 255.0)), 0, 255)
			alb_bytes[off3 + 1] = clampi(int(round(g_col * 255.0)), 0, 255)
			alb_bytes[off3 + 2] = clampi(int(round(b_col * 255.0)), 0, 255)
			rough_bytes[idx] = clampi(int(round(rough_v * 255.0)), 0, 255)

	var norm_bytes: PackedByteArray = _build_normal_bytes_from_heights(heights, SIZE, 1.9)
	var alb_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	alb_img.generate_mipmaps()
	var rough_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, rough_bytes)
	rough_img.generate_mipmaps()
	var norm_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, norm_bytes)
	norm_img.generate_mipmaps()

	var result: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb_img),
		"roughness": ImageTexture.create_from_image(rough_img),
		"normal": ImageTexture.create_from_image(norm_img),
	}
	_texture_cache[tkey] = result
	return result


static func _get_or_build_bronze_gold_textures() -> Dictionary:
	var tkey: StringName = &"tex:pbr_bronze_gold_256"
	if _texture_cache.has(tkey):
		return _texture_cache[tkey] as Dictionary

	const SIZE: int = 256
	var inv_s: float = 1.0 / float(SIZE)
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(SIZE * SIZE)

	for py: int in range(SIZE):
		var v: float = float(py) * inv_s
		for px: int in range(SIZE):
			var u: float = float(px) * inv_s
			var brush: float = _tile_value_noise_xy(u, v, 10, 72, 557) * 0.60 + _tile_value_noise_xy(u, v, 24, 96, 601) * 0.40
			var hammer: float = _tile_value_noise(u, v, 12, 643) * 0.55 + _tile_value_noise(u, v, 24, 683) * 0.45
			var patina_n: float = _tile_value_noise(u, v, 5, 727) * 0.62 + _tile_value_noise(u, v, 11, 769) * 0.38
			var patina: float = smoothstep(0.56, 0.84, patina_n)

			# Aged Purdue Old Gold (#CEB888) burnished grain blended toward dark umber/verdigris crevice patina
			var shade: float = 0.90 + (brush - 0.5) * 0.18 + (hammer - 0.5) * 0.10
			var r_col: float = lerpf(0.808 * shade, 0.31, patina * 0.62)
			var g_col: float = lerpf(0.722 * shade, 0.34, patina * 0.54)
			var b_col: float = lerpf(0.533 * shade, 0.28, patina * 0.48)

			var rough_v: float = clampf(0.22 + patina * 0.14 - (brush - 0.5) * 0.10 + (hammer - 0.5) * 0.05, 0.16, 0.38)

			var idx: int = py * SIZE + px
			heights[idx] = brush * 0.52 + hammer * 0.38 - patina * 0.20
			var off3: int = idx * 3
			alb_bytes[off3] = clampi(int(round(clampf(r_col, 0.10, 0.95) * 255.0)), 0, 255)
			alb_bytes[off3 + 1] = clampi(int(round(clampf(g_col, 0.10, 0.90) * 255.0)), 0, 255)
			alb_bytes[off3 + 2] = clampi(int(round(clampf(b_col, 0.08, 0.78) * 255.0)), 0, 255)
			rough_bytes[idx] = clampi(int(round(rough_v * 255.0)), 0, 255)

	var norm_bytes: PackedByteArray = _build_normal_bytes_from_heights(heights, SIZE, 1.8)
	var alb_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	alb_img.generate_mipmaps()
	var rough_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, rough_bytes)
	rough_img.generate_mipmaps()
	var norm_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, norm_bytes)
	norm_img.generate_mipmaps()

	var result: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb_img),
		"roughness": ImageTexture.create_from_image(rough_img),
		"normal": ImageTexture.create_from_image(norm_img),
	}
	_texture_cache[tkey] = result
	return result


static func _get_or_build_bark_wood_textures() -> Dictionary:
	var tkey: StringName = &"tex:pbr_bark_wood_256"
	if _texture_cache.has(tkey):
		return _texture_cache[tkey] as Dictionary

	const SIZE: int = 256
	var inv_s: float = 1.0 / float(SIZE)
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(SIZE * SIZE * 3)
	var rough_bytes := PackedByteArray()
	rough_bytes.resize(SIZE * SIZE)

	for py: int in range(SIZE):
		var v: float = float(py) * inv_s
		for px: int in range(SIZE):
			var u: float = float(px) * inv_s
			var warp: float = (_tile_value_noise_xy(u, v, 6, 4, 811) - 0.5) * 0.08
			var u_w: float = fposmod(u + warp, 1.0)
			var fissure_a: float = _tile_value_noise_xy(u_w, v, 24, 6, 853)
			var fissure_b: float = _tile_value_noise_xy(u_w, v, 48, 12, 887)
			var ridge_a: float = 1.0 - absf(fissure_a * 2.0 - 1.0)
			var ridge_b: float = 1.0 - absf(fissure_b * 2.0 - 1.0)
			var plate: float = clampf(ridge_a * 0.62 + ridge_b * 0.38, 0.0, 1.0)
			var damp_moss: float = smoothstep(0.62, 0.88, _tile_value_noise(u, v, 8, 937)) * (1.0 - plate)

			var r_col: float = lerpf(0.115, 0.285, plate) * (1.0 - damp_moss * 0.35)
			var g_col: float = lerpf(0.092, 0.228, plate) * (1.0 + damp_moss * 0.14)
			var b_col: float = lerpf(0.072, 0.180, plate) * (1.0 - damp_moss * 0.28)
			var rough_v: float = clampf(lerpf(0.88, 0.58, plate) - damp_moss * 0.06, 0.56, 0.88)

			var idx: int = py * SIZE + px
			heights[idx] = plate * 0.82 + fissure_b * 0.18
			var off3: int = idx * 3
			alb_bytes[off3] = clampi(int(round(clampf(r_col, 0.05, 0.40) * 255.0)), 0, 255)
			alb_bytes[off3 + 1] = clampi(int(round(clampf(g_col, 0.04, 0.34) * 255.0)), 0, 255)
			alb_bytes[off3 + 2] = clampi(int(round(clampf(b_col, 0.03, 0.28) * 255.0)), 0, 255)
			rough_bytes[idx] = clampi(int(round(rough_v * 255.0)), 0, 255)

	var norm_bytes: PackedByteArray = _build_normal_bytes_from_heights(heights, SIZE, 2.8)
	var alb_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, alb_bytes)
	alb_img.generate_mipmaps()
	var rough_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, rough_bytes)
	rough_img.generate_mipmaps()
	var norm_img: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, norm_bytes)
	norm_img.generate_mipmaps()

	var result: Dictionary = {
		"albedo": ImageTexture.create_from_image(alb_img),
		"roughness": ImageTexture.create_from_image(rough_img),
		"normal": ImageTexture.create_from_image(norm_img),
	}
	_texture_cache[tkey] = result
	return result


static func get_foliage() -> StandardMaterial3D:
	var cache_key: StringName = &"std:foliage"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	mat.albedo_color = Color(0.16, 0.24, 0.15, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.68
	mat.metallic_specular = 0.30
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material_cache[cache_key] = mat
	return mat


static func get_bark_wood() -> StandardMaterial3D:
	var cache_key: StringName = &"std:bark_wood"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	var cc0_set: Dictionary = get_cc0_pbr_texture_set(&"weathered_timber")
	if not cc0_set.is_empty():
		var arm_tex: Texture2D = cc0_set["arm"] as Texture2D
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.albedo_texture = cc0_set["albedo"] as Texture2D
		mat.metallic = 0.0
		mat.roughness = 1.0
		mat.roughness_texture = arm_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.normal_enabled = true
		mat.normal_texture = cc0_set["normal_gl"] as Texture2D
		mat.normal_scale = 0.85
		mat.ao_enabled = true
		mat.ao_texture = arm_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.metallic_specular = 0.25
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		var tex_set: Dictionary = _get_or_build_bark_wood_textures()
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.albedo_texture = tex_set["albedo"] as Texture2D
		mat.metallic = 0.0
		mat.roughness = 1.0
		mat.roughness_texture = tex_set["roughness"] as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.normal_enabled = true
		mat.normal_texture = tex_set["normal"] as Texture2D
		mat.normal_scale = 0.65
		mat.metallic_specular = 0.25
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(1.0, 0.5, 1.0)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[cache_key] = mat
	return mat


static func get_worn_leather() -> StandardMaterial3D:
	var cache_key: StringName = &"std:worn_leather"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	var cc0_set: Dictionary = get_cc0_pbr_texture_set(&"worn_leather")
	if not cc0_set.is_empty():
		var arm_tex: Texture2D = cc0_set["arm"] as Texture2D
		mat.albedo_color = Color(0.92, 0.88, 0.84, 1.0)
		mat.albedo_texture = cc0_set["albedo"] as Texture2D
		mat.metallic = 0.0
		mat.roughness = 1.0
		mat.roughness_texture = arm_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.normal_enabled = true
		mat.normal_texture = cc0_set["normal_gl"] as Texture2D
		mat.normal_scale = 0.70
		mat.ao_enabled = true
		mat.ao_texture = arm_tex
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.metallic_specular = 0.36
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.85, 0.85, 0.85)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		mat.albedo_color = Color(0.24, 0.14, 0.08, 1.0)
		mat.metallic = 0.0
		mat.roughness = 0.66
		mat.metallic_specular = 0.34
	_material_cache[cache_key] = mat
	return mat


static func get_cryo_ice() -> StandardMaterial3D:
	var cache_key: StringName = &"std:cryo_ice"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	mat.albedo_color = Color(0.62, 0.88, 0.98, 0.86)
	mat.metallic = 0.05
	mat.roughness = 0.14
	mat.metallic_specular = 0.80
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.70
	mat.clearcoat_roughness = 0.08
	mat.rim_enabled = true
	mat.rim = 0.45
	mat.rim_tint = 0.2
	mat.emission_enabled = true
	mat.emission = Color(0.48, 0.76, 0.90, 1.0)
	mat.emission_energy_multiplier = 0.32
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	_material_cache[cache_key] = mat
	return mat


static func get_clock_face_glow() -> StandardMaterial3D:
	var cache_key: StringName = &"std:clock_face_glow"
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var mat: StandardMaterial3D = _new_standard_material()
	mat.albedo_color = Color(0.92, 0.85, 0.68, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.20
	mat.metallic_specular = 0.50
	mat.emission_enabled = true
	mat.emission = Color(0.94, 0.80, 0.52, 1.0)
	mat.emission_energy_multiplier = 1.25
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	_material_cache[cache_key] = mat
	return mat


static func get_emissive_accent(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var safe_r: float = clampf(color.r if is_finite(color.r) else 0.0, 0.0, 1.0)
	var safe_g: float = clampf(color.g if is_finite(color.g) else 0.0, 0.0, 1.0)
	var safe_b: float = clampf(color.b if is_finite(color.b) else 0.0, 0.0, 1.0)
	var safe_energy: float = clampf(energy if is_finite(energy) else 2.0, 0.0, 20.0)

	var rq: int = int(roundf(safe_r * 255.0))
	var gq: int = int(roundf(safe_g * 255.0))
	var bq: int = int(roundf(safe_b * 255.0))
	var eq: int = int(roundf(safe_energy * 10.0))

	var cache_key: StringName = StringName("std:emissive:%d:%d:%d:%d" % [rq, gq, bq, eq])
	var cached: StandardMaterial3D = _get_cached_standard_material(cache_key)
	if cached != null:
		return cached

	var q_color: Color = Color(float(rq) / 255.0, float(gq) / 255.0, float(bq) / 255.0, 1.0)
	var q_energy: float = float(eq) / 10.0
	var cal_energy: float = q_energy if q_energy <= 1.2 else minf(1.2 + (q_energy - 1.2) * 0.22, 3.2)
	var cal_color: Color = q_color
	if q_energy > 2.0:
		var lum: float = q_color.r * 0.2126 + q_color.g * 0.7152 + q_color.b * 0.0722
		cal_color = q_color.lerp(Color(lum, lum, lum, 1.0), 0.14)

	var mat: StandardMaterial3D = _new_standard_material()
	mat.albedo_color = cal_color
	mat.metallic = 0.08
	mat.roughness = 0.22
	mat.metallic_specular = 0.50
	mat.emission_enabled = true
	mat.emission = cal_color
	mat.emission_energy_multiplier = cal_energy
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	_material_cache[cache_key] = mat
	return mat


# =============================================================================
# Generic Material Lookup (Strictly Additive E2E-Compatibility Dispatcher)
# =============================================================================

static func get_material(material_id: Variant) -> Material:
	if typeof(material_id) != TYPE_STRING and typeof(material_id) != TYPE_STRING_NAME:
		return null

	var key: String = String(material_id).strip_edges().to_lower()
	if key.is_empty():
		return null

	match key:
		"purdue_brick", "brick", "purdue_brick:default", "purdue_brick_default":
			return get_purdue_brick(&"default")
		"purdue_brick:weathered", "purdue_brick_weathered":
			return get_purdue_brick(&"weathered")
		"purdue_brick:corrupted", "purdue_brick_corrupted":
			return get_purdue_brick(&"corrupted")
		"purdue_brick:tunnel", "purdue_brick_tunnel":
			return get_purdue_brick(&"tunnel")
		"purdue_brick:bell_tower", "purdue_brick_bell_tower":
			return get_purdue_brick(&"bell_tower")
		"purdue_brick:dark", "purdue_brick_dark":
			return get_purdue_brick(&"dark")

		"indiana_limestone", "limestone", "indiana_limestone:default", "indiana_limestone_default":
			return get_indiana_limestone(&"default")
		"indiana_limestone:weathered", "indiana_limestone_weathered":
			return get_indiana_limestone(&"weathered")
		"indiana_limestone:trim", "indiana_limestone_trim":
			return get_indiana_limestone(&"trim")
		"indiana_limestone:fountain", "indiana_limestone_fountain":
			return get_indiana_limestone(&"fountain")
		"indiana_limestone:portico", "indiana_limestone_portico":
			return get_indiana_limestone(&"portico")

		"wet_asphalt", "asphalt", "wet_asphalt:default", "wet_asphalt_default":
			return get_wet_asphalt()
		"wet_asphalt_plaza", "wet_asphalt:plaza":
			return get_wet_asphalt(false, 2.0, 0.58)

		"cyber_corruption", "corruption", "cyber_corruption:default", "cyber_corruption_default":
			return get_cyber_corruption()

		"hologram_ui", "hologram", "hologram_gold", "hologram_ui:gold", "hologram_ui_gold":
			return get_hologram_gold()
		"hologram_cyan", "hologram_ui:cyan", "hologram_ui_cyan":
			return get_hologram_cyan()
		"hologram_crimson", "hologram_ui:crimson", "hologram_ui_crimson":
			return get_hologram_crimson()

		"volumetric_beam", "beam", "volumetric_beam:patrol", "volumetric_beam_patrol":
			return get_volumetric_beam(false)
		"volumetric_beam_alert", "volumetric_beam:alert", "beam_alert":
			return get_volumetric_beam(true)

		"tactical_visor_postfx", "tactical_visor", "visor", "tactical_visor_postfx:default":
			return get_tactical_visor_postfx()

		"storm_sky", "storm_sky:default":
			return get_storm_sky_material()

		"atmo_rain", "atmosphere:rain", "atmo_particle:rain":
			return get_atmosphere_particle_material(&"rain")
		"atmo_splash", "atmosphere:splash", "atmo_particle:splash":
			return get_atmosphere_particle_material(&"splash")
		"atmo_cryo", "atmosphere:cryo", "atmo_particle:cryo":
			return get_atmosphere_particle_material(&"cryo")
		"atmo_steam", "atmosphere:steam", "atmo_particle:steam":
			return get_atmosphere_particle_material(&"steam")

		"dark_metal", "std:dark_metal":
			return get_dark_metal()
		"bronze_gold_metal", "bronze_gold", "std:bronze_gold_metal":
			return get_bronze_gold_metal()
		"glass_atrium", "std:glass_atrium", "std:glass_atrium:1":
			return get_glass_atrium(true)
		"glass_atrium_dark", "std:glass_atrium:0":
			return get_glass_atrium(false)
		"window_lit", "window_lit_warm", "interior_window", "std:window_lit", "std:window_lit:1":
			return get_window_lit(true)
		"window_lit_cool", "std:window_lit:0":
			return get_window_lit(false)
		"window_dark", "interior_window:dark":
			return get_window_dark()
		"window_skyline", "interior_window:skyline":
			return get_window_skyline()
		"sidewalk_concrete", "concrete", "wet_concrete_paver", "std:sidewalk_concrete":
			return get_sidewalk_concrete()
		"grass_turf", "grass", "wet_campus_turf", "std:grass_turf":
			return get_grass_turf()
		"road_markings_decal", "road_markings":
			return get_road_markings_decal()
		"contact_ao_shadow", "contact_ao":
			return get_contact_ao_shadow()
		"foliage_canopy", "foliage_canopy:tree":
			return get_foliage_canopy(false)
		"foliage_canopy_shrub", "foliage_canopy:shrub":
			return get_foliage_canopy(true)
		"pedestrian_wet_fabric", "pedestrian_raincoat":
			return get_pedestrian_wet_fabric(false, false)
		"pedestrian_umbrella":
			return get_pedestrian_wet_fabric(true, false)
		"pedestrian_dark_gear":
			return get_pedestrian_wet_fabric(false, true)
		"pedestrian_skin_wrap", "pedestrian_skin":
			return get_pedestrian_skin_wrap()
		"foliage", "std:foliage":
			return get_foliage()
		"bark_wood", "bark", "std:bark_wood":
			return get_bark_wood()
		"worn_leather", "leather", "std:worn_leather":
			return get_worn_leather()
		"cryo_ice", "std:cryo_ice":
			return get_cryo_ice()
		"clock_face_glow", "std:clock_face_glow":
			return get_clock_face_glow()
		_:
			return null


# =============================================================================
# Internal Helpers
# =============================================================================

static func _load_shader(shader_path: String) -> Shader:
	if _shader_cache.has(shader_path):
		var cached_val: Variant = _shader_cache[shader_path]
		if cached_val is Shader:
			return cached_val as Shader

	if not ResourceLoader.exists(shader_path):
		push_error("MaterialLibrary: Shader resource not found at '%s'" % shader_path)
		return null

	var loaded: Resource = ResourceLoader.load(shader_path)
	if loaded is Shader:
		var shader: Shader = loaded as Shader
		_shader_cache[shader_path] = shader
		return shader

	push_error("MaterialLibrary: Resource at '%s' is not a Shader" % shader_path)
	return null


static func _build_shader_material(shader_path: String, params: Dictionary) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	var shader: Shader = _load_shader(shader_path)
	if shader != null:
		mat.shader = shader
	for key_var: Variant in params.keys():
		mat.set_shader_parameter(StringName(str(key_var)), params[key_var])
	return mat


static func _get_cached_material(cache_key: StringName) -> Material:
	if _material_cache.has(cache_key):
		var val: Variant = _material_cache[cache_key]
		if val is Material:
			return val as Material
	return null


static func _get_cached_shader_material(cache_key: StringName) -> ShaderMaterial:
	if _material_cache.has(cache_key):
		var val: Variant = _material_cache[cache_key]
		if val is ShaderMaterial:
			return val as ShaderMaterial
	return null


static func _get_cached_standard_material(cache_key: StringName) -> StandardMaterial3D:
	if _material_cache.has(cache_key):
		var val: Variant = _material_cache[cache_key]
		if val is StandardMaterial3D:
			return val as StandardMaterial3D
	return null


static func _bind_photogrammetry_uniforms(mat: ShaderMaterial, set_id: StringName, tile_m: float) -> void:
	if mat == null:
		return
	mat.set_shader_parameter(&"tex_tile_m", tile_m)
	mat.set_shader_parameter(&"tex_lod_bias", _current_tex_lod_bias)
	var tex_set: Dictionary = get_cc0_pbr_texture_set(set_id)
	var alb: Texture2D = tex_set.get("albedo", null) as Texture2D
	var nrm: Texture2D = tex_set.get("normal_gl", null) as Texture2D
	var arm: Texture2D = tex_set.get("arm", null) as Texture2D
	if alb != null and nrm != null and arm != null:
		mat.set_shader_parameter(&"albedo_tex", alb)
		mat.set_shader_parameter(&"normal_tex", nrm)
		mat.set_shader_parameter(&"arm_tex", arm)
		mat.set_shader_parameter(&"use_photogrammetry", true)
	else:
		mat.set_shader_parameter(&"use_photogrammetry", false)


static func _has_valid_imported_texture_artifact(res_path: String) -> bool:
	var import_path: String = res_path + ".import"
	if not FileAccess.file_exists(import_path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(import_path) != OK:
		return false
	var dest_files_var: Variant = cfg.get_value("deps", "dest_files", [])
	if dest_files_var is Array:
		var dest_files: Array = dest_files_var as Array
		if not dest_files.is_empty():
			for df_var: Variant in dest_files:
				var df: String = str(df_var)
				if not df.is_empty() and FileAccess.file_exists(df):
					return true
			return false
	if cfg.has_section("remap"):
		for rkey: String in cfg.get_section_keys("remap"):
			if rkey == "path" or rkey.begins_with("path."):
				var mapped: String = str(cfg.get_value("remap", rkey, ""))
				if not mapped.is_empty() and FileAccess.file_exists(mapped):
					return true
	return false


static func _load_optional_texture(cache_key: StringName, res_path: String) -> Texture2D:
	if _texture_cache.has(cache_key):
		var cached_val: Variant = _texture_cache[cache_key]
		return cached_val as Texture2D if cached_val is Texture2D else null
	var tex: Texture2D = null
	var can_load: bool = ResourceLoader.exists(res_path) and (
		OS.has_feature("standalone") or _has_valid_imported_texture_artifact(res_path)
	)
	if can_load:
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			tex = res as Texture2D
	_texture_cache[cache_key] = tex
	return tex


static func _new_standard_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.vertex_color_is_srgb = false
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return mat


static func _build_atmosphere_particle_texture(canonical: String) -> GradientTexture2D:
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.use_hdr = false

	var grad: Gradient = Gradient.new()
	match canonical:
		"splash":
			tex.width = 64
			tex.height = 64
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(0.5, 0.0)
			grad.offsets = PackedFloat32Array([0.0, 0.24, 0.56, 0.78, 1.0])
			grad.colors = PackedColorArray([
				Color(1.0, 1.0, 1.0, 0.72),
				Color(1.0, 1.0, 1.0, 0.20),
				Color(1.0, 1.0, 1.0, 0.88),
				Color(1.0, 1.0, 1.0, 0.28),
				Color(1.0, 1.0, 1.0, 0.0),
			])
		"cryo":
			tex.width = 64
			tex.height = 64
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(0.5, 0.0)
			grad.offsets = PackedFloat32Array([0.0, 0.35, 0.70, 1.0])
			grad.colors = PackedColorArray([
				Color(1.0, 1.0, 1.0, 0.92),
				Color(1.0, 1.0, 1.0, 0.58),
				Color(1.0, 1.0, 1.0, 0.18),
				Color(1.0, 1.0, 1.0, 0.0),
			])
		"steam":
			tex.width = 64
			tex.height = 64
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(0.5, 0.0)
			grad.offsets = PackedFloat32Array([0.0, 0.40, 0.74, 1.0])
			grad.colors = PackedColorArray([
				Color(1.0, 1.0, 1.0, 0.85),
				Color(1.0, 1.0, 1.0, 0.48),
				Color(1.0, 1.0, 1.0, 0.14),
				Color(1.0, 1.0, 1.0, 0.0),
			])
		_:
			# Elongated raindrop streak: luminous leading drop head tapering smoothly upward
			tex.width = 32
			tex.height = 64
			tex.fill_from = Vector2(0.5, 0.65)
			tex.fill_to = Vector2(0.5, 0.04)
			grad.offsets = PackedFloat32Array([0.0, 0.28, 0.66, 1.0])
			grad.colors = PackedColorArray([
				Color(1.0, 1.0, 1.0, 1.0),
				Color(1.0, 1.0, 1.0, 0.68),
				Color(1.0, 1.0, 1.0, 0.22),
				Color(1.0, 1.0, 1.0, 0.0),
			])

	tex.gradient = grad
	return tex


static func _strip_shader_comments(code: String) -> String:
	var out: PackedStringArray = PackedStringArray()
	var n: int = code.length()
	var i: int = 0
	var in_line_comment: bool = false
	var in_block_comment: bool = false

	while i < n:
		var ch: String = code.substr(i, 1)
		if in_line_comment:
			if ch == "\n":
				in_line_comment = false
				out.append("\n")
			else:
				out.append(" ")
			i += 1
		elif in_block_comment:
			if ch == "*" and i + 1 < n and code.substr(i + 1, 1) == "/":
				in_block_comment = false
				out.append("  ")
				i += 2
			else:
				out.append("\n" if ch == "\n" else " ")
				i += 1
		else:
			if ch == "/" and i + 1 < n:
				var nxt: String = code.substr(i + 1, 1)
				if nxt == "/":
					in_line_comment = true
					out.append("  ")
					i += 2
					continue
				if nxt == "*":
					in_block_comment = true
					out.append("  ")
					i += 2
					continue
			out.append(ch)
			i += 1

	return "".join(out)


static func _get_shader_validation_specs() -> Array[Dictionary]:
	return [
		{
			"id": &"purdue_brick",
			"path": SHADER_PURDUE_BRICK,
			"shader_type": "spatial",
			"mode": Shader.MODE_SPATIAL,
			"uniforms": {
				"brick_color_a": TYPE_COLOR,
				"brick_color_b": TYPE_COLOR,
				"clinker_color": TYPE_COLOR,
				"mortar_color": TYPE_COLOR,
				"brick_size": TYPE_VECTOR2,
				"mortar_thickness": TYPE_FLOAT,
				"bevel_width": TYPE_FLOAT,
				"normal_strength": TYPE_FLOAT,
				"soot_intensity": TYPE_FLOAT,
				"albedo_tex": TYPE_OBJECT,
				"normal_tex": TYPE_OBJECT,
				"arm_tex": TYPE_OBJECT,
				"use_photogrammetry": TYPE_BOOL,
				"tex_tile_m": TYPE_FLOAT,
				"tex_lod_bias": TYPE_FLOAT,
			},
			"samplers": [],
			"globals": ["global_rain_wetness"],
		},
		{
			"id": &"indiana_limestone",
			"path": SHADER_INDIANA_LIMESTONE,
			"shader_type": "spatial",
			"mode": Shader.MODE_SPATIAL,
			"uniforms": {
				"limestone_light": TYPE_COLOR,
				"limestone_warm": TYPE_COLOR,
				"grime_color": TYPE_COLOR,
				"block_size": TYPE_VECTOR2,
				"joint_width": TYPE_FLOAT,
				"bump_scale": TYPE_FLOAT,
				"albedo_tex": TYPE_OBJECT,
				"normal_tex": TYPE_OBJECT,
				"arm_tex": TYPE_OBJECT,
				"use_photogrammetry": TYPE_BOOL,
				"tex_tile_m": TYPE_FLOAT,
				"tex_lod_bias": TYPE_FLOAT,
			},
			"samplers": [],
			"globals": ["global_rain_wetness"],
		},
		{
			"id": &"wet_asphalt",
			"path": SHADER_WET_ASPHALT,
			"shader_type": "spatial",
			"mode": Shader.MODE_SPATIAL,
			"uniforms": {
				"asphalt_base": TYPE_COLOR,
				"yellow_paint": TYPE_COLOR,
				"white_paint": TYPE_COLOR,
				"puddle_coverage": TYPE_FLOAT,
				"enable_lane_markings": TYPE_BOOL,
				"road_lanes": TYPE_FLOAT,
				"albedo_tex": TYPE_OBJECT,
				"normal_tex": TYPE_OBJECT,
				"arm_tex": TYPE_OBJECT,
				"use_photogrammetry": TYPE_BOOL,
				"tex_tile_m": TYPE_FLOAT,
				"tex_lod_bias": TYPE_FLOAT,
			},
			"samplers": [],
			"globals": ["global_rain_wetness"],
		},
		{
			"id": &"cyber_corruption",
			"path": SHADER_CYBER_CORRUPTION,
			"shader_type": "spatial",
			"mode": Shader.MODE_SPATIAL,
			"uniforms": {
				"chassis_albedo": TYPE_COLOR,
				"gold_emission": TYPE_COLOR,
				"crimson_emission": TYPE_COLOR,
				"corruption_level": TYPE_FLOAT,
				"emission_energy": TYPE_FLOAT,
				"vertex_pulse_amp": TYPE_FLOAT,
				"circuit_scale": TYPE_FLOAT,
			},
			"samplers": [],
			"globals": ["global_corruption_pulse", "global_emp_wave"],
		},
		{
			"id": &"hologram_ui",
			"path": SHADER_HOLOGRAM_UI,
			"shader_type": "spatial",
			"mode": Shader.MODE_SPATIAL,
			"uniforms": {
				"holo_primary": TYPE_COLOR,
				"holo_secondary": TYPE_COLOR,
				"fresnel_power": TYPE_FLOAT,
				"scanline_density": TYPE_FLOAT,
				"glitch_rate": TYPE_FLOAT,
				"contact_glow_width": TYPE_FLOAT,
				"hdr_boost": TYPE_FLOAT,
			},
			"samplers": [
				{"name": "depth_texture", "hint": "hint_depth_texture"},
			],
			"globals": [],
		},
		{
			"id": &"volumetric_beam",
			"path": SHADER_VOLUMETRIC_BEAM,
			"shader_type": "spatial",
			"mode": Shader.MODE_SPATIAL,
			"uniforms": {
				"beam_color": TYPE_COLOR,
				"beam_energy": TYPE_FLOAT,
				"edge_softness": TYPE_FLOAT,
				"near_camera_fade": TYPE_FLOAT,
				"soft_depth_fade": TYPE_FLOAT,
			},
			"samplers": [
				{"name": "depth_texture", "hint": "hint_depth_texture"},
			],
			"globals": [],
		},
		{
			"id": &"tactical_visor_postfx",
			"path": SHADER_TACTICAL_VISOR_POSTFX,
			"shader_type": "canvas_item",
			"mode": Shader.MODE_CANVAS_ITEM,
			"uniforms": {
				"damage_trauma": TYPE_FLOAT,
				"hack_mode_blend": TYPE_FLOAT,
				"emp_screen_uv": TYPE_VECTOR2,
				"emp_progress": TYPE_FLOAT,
				"hack_tint_gold": TYPE_COLOR,
				"hack_tint_cyan": TYPE_COLOR,
			},
			"samplers": [
				{"name": "screen_tex", "hint": "hint_screen_texture"},
			],
			"globals": [],
		},
	]
