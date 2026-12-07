extends Node
## Runtime Graphics Preset Manager (Autoload #3).
## Manages GPU adapter auto-detection, live RTX_ULTRA / HIGH / LAPTOP switching
## across WorldEnvironment, Environment, DirectionalLight3D, RenderingServer, and
## Viewport settings, plus the canonical West Lafayette cyberpunk noir night-storm
## Environment builder (procedural storm_sky.gdshader, AgX noir grading, 6-cascade
## SDFGI, 64^3 Froxel Volumetric Fog, Hi-Z SSR, Medium SSAO + Low SSIL) for Godot 4.6.3
## Vulkan 1.3+ Forward+.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] GraphicsPresetManager).

const SchemasScript = preload("res://core/Schemas.gd")
const GameStateScript = preload("res://autoload/GameState.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")

const _STORM_SKY_SHADER_PATH: String = "res://shaders/storm_sky.gdshader"
const _BLUE_HOUR_HDRI_4K_PATH: String = "res://assets/textures/sky/west_lafayette_blue_hour_dusk_4k.hdr"
const _BLUE_HOUR_HDRI_2K_PATH: String = "res://assets/textures/sky/west_lafayette_blue_hour_dusk_2k.hdr"
const _FILMIC_LUT_PATH: String = "res://assets/textures/luts/wet_night_filmic_lut_33.png"
const _FILMIC_LUT_SIZE: int = 33

const _FILMIC_LENS_OVERLAY_SHADER_CODE: String = """shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float vignette_strength : hint_range(0.0, 0.30) = 0.095;
uniform float grain_strength : hint_range(0.0, 0.08) = 0.015;

float _hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float aspect_x = max(SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 1e-6), 1e-6);
	vec2 centered = (SCREEN_UV - vec2(0.5)) * vec2(aspect_x, 1.0);
	float r2 = dot(centered, centered);

	// 1. Subtle anamorphic-inspired optical corner vignette (0% center, <= 9.5% outer corners)
	float vig = smoothstep(0.36, 1.38, r2) * clamp(vignette_strength, 0.0, 0.30);
	vec3 vig_col = vec3(0.024, 0.032, 0.048);

	// 2. 24 fps photochemical 35mm monochrome micro-grain (kills residual 8-bit fog/sky banding)
	float frame_id = floor(TIME * 24.0);
	vec2 px = floor(FRAGCOORD.xy);
	float n1 = _hash12(px + vec2(frame_id * 17.31, frame_id * 31.73));
	float n2 = _hash12(px + vec2(frame_id * 43.19 + 11.7, frame_id * 19.87 + 5.3));
	float tri_noise = (n1 + n2) - 1.0;
	float grain_a = abs(tri_noise) * clamp(grain_strength, 0.0, 0.08) * (1.0 - vig * 0.45);
	vec3 grain_col = (tri_noise >= 0.0) ? vec3(0.84, 0.86, 0.90) : vec3(0.02, 0.03, 0.05);

	float out_a = clamp(vig + grain_a * (1.0 - vig), 0.0, 0.20);
	float grain_share = grain_a * (1.0 - vig) / max(out_a, 1e-5);
	vec3 out_rgb = mix(vig_col, grain_col, clamp(grain_share, 0.0, 1.0));
	COLOR = vec4(out_rgb, out_a);
}
"""

enum Preset {
	RTX_ULTRA,
	HIGH,
	LAPTOP,
}

const PRESET_RTX_ULTRA: StringName = SchemasScript.PRESET_RTX_ULTRA
const PRESET_HIGH: StringName = SchemasScript.PRESET_HIGH
const PRESET_LAPTOP: StringName = SchemasScript.PRESET_LAPTOP

const _SOFTWARE_ADAPTER_TOKENS: PackedStringArray = [
	"dummy",
	"llvmpipe",
	"swiftshader",
	"lavapipe",
	"basic render",
	"microsoft basic",
	"software",
	"warp",
]

const _MOBILE_DISCRETE_EXCLUSION_TOKENS: PackedStringArray = [
	"laptop",
	"mobile",
	"max-q",
]

const _ULTRA_DESKTOP_GPU_TOKENS: PackedStringArray = [
	"rtx 3070",
	"rtx 3080",
	"rtx 3090",
	"rtx 4070",
	"rtx 4080",
	"rtx 4090",
	"rtx 5070",
	"rtx 5080",
	"rtx 5090",
	"rtx a4500",
	"rtx a5000",
	"rtx a6000",
	"rx 6800",
	"rx 6900",
	"rx 6950",
	"rx 7800",
	"rx 7900",
	"rx 9070",
]

const _LAPTOP_IGPU_TOKENS: PackedStringArray = [
	"intel",
	"arc(",
	"arc ",
	"140v",
	"130v",
	"iris",
	"uhd",
	"hd graphics",
	"vega",
	"radeon(tm) graphics",
	"radeon graphics",
	"680m",
	"780m",
	"880m",
	"890m",
	"apple m",
	"adreno",
	"mali",
	"powervr",
	"integrated",
]

const _GLOW_LEVELS_ULTRA: PackedFloat32Array = [0.0, 0.55, 0.48, 0.34, 0.18, 0.08, 0.03]
const _GLOW_LEVELS_HIGH: PackedFloat32Array = [0.0, 0.52, 0.36, 0.20, 0.08, 0.0, 0.0]
const _GLOW_LEVELS_LAPTOP: PackedFloat32Array = [0.0, 0.45, 0.26, 0.10, 0.0, 0.0, 0.0]

var current_preset: Preset = Preset.RTX_ULTRA
var current_preset_name: StringName = PRESET_RTX_ULTRA
var detected_adapter_name: String = ""

var _world_env_ref: WeakRef = null
var _sun_light_ref: WeakRef = null
var _filmic_lut_3d: Texture3D = null
var _blue_hour_hdri_4k_tex: Texture2D = null
var _blue_hour_hdri_2k_tex: Texture2D = null
var _filmic_lens_layer: CanvasLayer = null
var _filmic_lens_rect: ColorRect = null
var _filmic_lens_mat: ShaderMaterial = null
var _filmic_lens_shader: Shader = null

var world_environment: WorldEnvironment:
	get:
		if _world_env_ref == null:
			return null
		var obj: Variant = _world_env_ref.get_ref()
		if obj == null or not is_instance_valid(obj):
			_world_env_ref = null
			return null
		return obj as WorldEnvironment
	set(value):
		if value != null and is_instance_valid(value):
			_world_env_ref = weakref(value)
		else:
			_world_env_ref = null

var directional_light: DirectionalLight3D:
	get:
		if _sun_light_ref == null:
			return null
		var obj: Variant = _sun_light_ref.get_ref()
		if obj == null or not is_instance_valid(obj):
			_sun_light_ref = null
			return null
		return obj as DirectionalLight3D
	set(value):
		if value != null and is_instance_valid(value):
			_sun_light_ref = weakref(value)
		else:
			_sun_light_ref = null


func _ready() -> void:
	current_preset = detect_recommended_preset()
	current_preset_name = get_preset_name(current_preset)
	_apply_rendering_server_settings(current_preset)
	_apply_viewport_settings(current_preset)
	_sync_material_library_preset_lod(current_preset)
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.graphics_preset = current_preset_name


func _exit_tree() -> void:
	var active_we: WorldEnvironment = world_environment
	if active_we != null and active_we.environment != null:
		active_we.environment.adjustment_color_correction = null
		if active_we.environment.sky != null and active_we.environment.sky.sky_material is ShaderMaterial:
			var smat: ShaderMaterial = active_we.environment.sky.sky_material as ShaderMaterial
			if smat.shader != null and smat.shader.resource_path == _STORM_SKY_SHADER_PATH:
				smat.set_shader_parameter(&"hdri_tex", null)
	_world_env_ref = null
	_sun_light_ref = null
	_destroy_filmic_lens_overlay()
	_filmic_lut_3d = null
	_blue_hour_hdri_4k_tex = null
	_blue_hour_hdri_2k_tex = null


func _query_video_adapter_name() -> String:
	return RenderingServer.get_video_adapter_name()


func is_headless_or_dummy() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	if RenderingServer.get_rendering_device() == null:
		return true
	var adapter: String = _query_video_adapter_name().strip_edges().to_lower()
	return _is_software_or_dummy_adapter(adapter)


func detect_preset_for_adapter(adapter_name: String) -> Preset:
	var lower: String = adapter_name.strip_edges().to_lower()
	if _is_software_or_dummy_adapter(lower):
		return Preset.LAPTOP

	var is_mobile_variant: bool = false
	for excl: String in _MOBILE_DISCRETE_EXCLUSION_TOKENS:
		if lower.contains(excl):
			is_mobile_variant = true
			break

	if not is_mobile_variant:
		for ultra_token: String in _ULTRA_DESKTOP_GPU_TOKENS:
			if lower.contains(ultra_token):
				return Preset.RTX_ULTRA

	for igpu_token: String in _LAPTOP_IGPU_TOKENS:
		if lower.contains(igpu_token):
			return Preset.LAPTOP

	return Preset.HIGH


func detect_recommended_preset(adapter_name: Variant = null) -> Preset:
	if adapter_name != null:
		if adapter_name is String or adapter_name is StringName:
			return detect_preset_for_adapter(String(adapter_name))
		return Preset.LAPTOP

	detected_adapter_name = _query_video_adapter_name()
	if is_headless_or_dummy():
		return Preset.LAPTOP

	var classified: Preset = detect_preset_for_adapter(detected_adapter_name)
	if classified != Preset.RTX_ULTRA:
		var adapter_type: int = RenderingServer.get_video_adapter_type()
		if (
			adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
			or adapter_type == RenderingDevice.DEVICE_TYPE_CPU
			or adapter_type == RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU
		):
			return Preset.LAPTOP
	return classified


func detect_recommended_preset_name(adapter_name: Variant = null) -> StringName:
	return get_preset_name(detect_recommended_preset(adapter_name))


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState") as GameStateScript


func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


func apply_preset(preset: Preset) -> void:
	var resolved: Preset = _sanitize_preset(preset)
	current_preset = resolved
	current_preset_name = get_preset_name(current_preset)

	_apply_rendering_server_settings(current_preset)
	_apply_viewport_settings(current_preset)
	_sync_material_library_preset_lod(current_preset)

	var active_we: WorldEnvironment = world_environment
	var active_sun: DirectionalLight3D = directional_light
	if active_we != null:
		_apply_world_environment_internal(active_we, active_sun, current_preset)
	elif active_sun != null:
		_apply_directional_light_settings(active_sun, current_preset)

	_sync_filmic_lens_overlay(current_preset)

	# GameState.set_graphics_preset() already emits EventBus.graphics_preset_changed.
	# Emit directly on EventBus ONLY as fallback when GameState is unavailable.
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.set_graphics_preset(current_preset_name)
	else:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.graphics_preset_changed.emit(current_preset_name)

	_sync_settings_preset()


## Mirror the active preset into the player's Settings (`video/preset`) so a
## preset applied through a legacy code path (old GraphicsMenu, debug hotkeys,
## tests) is what the Settings menu shows and persists. No loop: Settings'
## _apply_preset() skips when current_preset_name already matches, and
## Settings.set_value() is a no-op when the value is unchanged. A stored "auto"
## is preserved while the active preset equals the detected recommendation.
## NOTE: this manager never touches Viewport.scaling_3d_scale/mode — render
## scale + upscaler are owned by Settings (`video/render_scale`, `upscaler`),
## which re-applies them on EventBus.graphics_preset_changed.
func _sync_settings_preset() -> void:
	if not is_inside_tree():
		return
	var settings: Node = get_node_or_null(^"/root/Settings")
	if settings == null or not settings.has_method(&"set_value") or not settings.has_method(&"get_value"):
		return
	var stored: String = String(settings.call(&"get_value", "video", "preset"))
	var cur: String = String(current_preset_name)
	if stored == cur:
		return
	if (stored == "auto" or stored.is_empty()) and StringName(cur) == detect_recommended_preset_name():
		return
	settings.call(&"set_value", "video", "preset", cur)


func apply_preset_by_name(preset_name: StringName) -> bool:
	var resolved: int = preset_from_name(preset_name)
	if resolved < 0:
		return false
	apply_preset(resolved as Preset)
	return true


func set_preset(preset_or_name: Variant) -> bool:
	var value_type: int = typeof(preset_or_name)
	if value_type == TYPE_INT:
		var iv: int = int(preset_or_name)
		if iv == Preset.RTX_ULTRA or iv == Preset.HIGH or iv == Preset.LAPTOP:
			apply_preset(iv as Preset)
			return true
		return false
	if value_type == TYPE_STRING_NAME:
		return apply_preset_by_name(preset_or_name as StringName)
	if value_type == TYPE_STRING:
		return apply_preset_by_name(StringName(preset_or_name as String))
	return false


func get_preset_name(preset: int = -1) -> StringName:
	var target: int = current_preset if preset < 0 else preset
	match target:
		Preset.RTX_ULTRA:
			return PRESET_RTX_ULTRA
		Preset.HIGH:
			return PRESET_HIGH
		Preset.LAPTOP:
			return PRESET_LAPTOP
		_:
			return PRESET_HIGH


func preset_from_name(preset_name: StringName) -> int:
	match preset_name:
		PRESET_RTX_ULTRA:
			return Preset.RTX_ULTRA
		PRESET_HIGH:
			return Preset.HIGH
		PRESET_LAPTOP:
			return Preset.LAPTOP
		_:
			return -1


func get_all_preset_names() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_GRAPHICS_PRESETS)
	return out


func register_world_environment(
	env_node: WorldEnvironment,
	sun_light: DirectionalLight3D = null,
	apply_now: bool = true
) -> void:
	if env_node == null or not is_instance_valid(env_node):
		world_environment = null
		if sun_light != null and is_instance_valid(sun_light):
			directional_light = sun_light
		else:
			directional_light = null
		return

	world_environment = env_node
	if sun_light != null and is_instance_valid(sun_light):
		directional_light = sun_light

	if apply_now:
		apply_to_world_environment(env_node, directional_light)


func unregister_world_environment() -> void:
	_world_env_ref = null
	_sun_light_ref = null
	_destroy_filmic_lens_overlay()


func register_directional_light(sun_light: DirectionalLight3D, apply_now: bool = true) -> void:
	directional_light = sun_light
	var active_sun: DirectionalLight3D = directional_light
	if apply_now and active_sun != null:
		_apply_directional_light_settings(active_sun, current_preset)


func apply_to_world_environment(
	world_env: WorldEnvironment,
	sun_light: DirectionalLight3D = null
) -> void:
	if world_env == null or not is_instance_valid(world_env):
		if sun_light != null and is_instance_valid(sun_light):
			directional_light = sun_light
			_apply_directional_light_settings(sun_light, current_preset)
		return

	world_environment = world_env
	if sun_light != null and is_instance_valid(sun_light):
		directional_light = sun_light

	_apply_rendering_server_settings(current_preset)
	_apply_viewport_settings(current_preset)
	_apply_world_environment_internal(world_env, directional_light, current_preset)
	_sync_filmic_lens_overlay(current_preset)


func get_filmic_lut_3d() -> Texture3D:
	if _filmic_lut_3d != null:
		return _filmic_lut_3d

	# Tier 1: Imported Resource (works inside embed_pck=true ProtocolBoilermaker.exe!)
	var can_load_res: bool = ResourceLoader.exists(_FILMIC_LUT_PATH) and (
		OS.has_feature("standalone") or FileAccess.file_exists(_FILMIC_LUT_PATH + ".import")
	)
	if can_load_res:
		var loaded: Resource = ResourceLoader.load(_FILMIC_LUT_PATH)
		if loaded is Texture3D:
			_filmic_lut_3d = loaded as Texture3D
			return _filmic_lut_3d
		if loaded is Texture2D:
			var strip_img: Image = (loaded as Texture2D).get_image()
			var use_strip: bool = strip_img != null and not strip_img.is_empty()
			if use_strip and strip_img.is_compressed() and not OS.has_feature("standalone") and FileAccess.file_exists(_FILMIC_LUT_PATH):
				use_strip = false
			if use_strip:
				var built: ImageTexture3D = _slice_strip_to_lut3d(strip_img)
				if built != null:
					_filmic_lut_3d = built
					return _filmic_lut_3d

	# Tier 2: Raw lossless PNG buffer fallback (pre-import CLI / raw filesystem)
	if FileAccess.file_exists(_FILMIC_LUT_PATH):
		var raw_bytes: PackedByteArray = FileAccess.get_file_as_bytes(_FILMIC_LUT_PATH)
		if not raw_bytes.is_empty():
			var png_img: Image = Image.new()
			if png_img.load_png_from_buffer(raw_bytes) == OK:
				var built2: ImageTexture3D = _slice_strip_to_lut3d(png_img)
				if built2 != null:
					_filmic_lut_3d = built2
					return _filmic_lut_3d

	# Tier 3: Bit-identical deterministic GDScript fallback (zero external failure mode)
	_filmic_lut_3d = _build_procedural_filmic_lut_33()
	return _filmic_lut_3d


func _slice_strip_to_lut3d(strip: Image) -> ImageTexture3D:
	var n: int = _FILMIC_LUT_SIZE
	if strip == null or strip.is_empty():
		return null
	if strip.get_width() != n * n or strip.get_height() != n:
		return null
	var work: Image = strip.duplicate() as Image
	if work.is_compressed():
		work.decompress()
	if work.get_format() != Image.FORMAT_RGBA8:
		work.convert(Image.FORMAT_RGBA8)
	var slices: Array[Image] = []
	slices.resize(n)
	for z: int in range(n):
		var slice_img: Image = Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		slice_img.blit_rect(work, Rect2i(z * n, 0, n, n), Vector2i.ZERO)
		slices[z] = slice_img
	var tex3d: ImageTexture3D = ImageTexture3D.new()
	var err: Error = tex3d.create(Image.FORMAT_RGBA8, n, n, n, false, slices)
	return tex3d if err == OK else null


func _build_procedural_filmic_lut_33() -> ImageTexture3D:
	var n: int = _FILMIC_LUT_SIZE
	var axis := PackedFloat32Array()
	axis.resize(n)
	for i: int in range(n):
		if i == 0:
			axis[i] = 0.0
		elif i == n - 1:
			axis[i] = 1.0
		else:
			axis[i] = (float(i) + 0.5) / float(n)

	var slices: Array[Image] = []
	slices.resize(n)
	for z: int in range(n):
		var b_in: float = axis[z]
		var slice_bytes := PackedByteArray()
		slice_bytes.resize(n * n * 4)
		for y: int in range(n):
			var g_in: float = axis[y]
			for x: int in range(n):
				var r_in: float = axis[x]
				var graded: Vector3 = _grade_filmic_pixel_srgb(r_in, g_in, b_in)
				var off: int = (y * n + x) * 4
				slice_bytes[off] = clampi(int(round(graded.x * 255.0)), 0, 255)
				slice_bytes[off + 1] = clampi(int(round(graded.y * 255.0)), 0, 255)
				slice_bytes[off + 2] = clampi(int(round(graded.z * 255.0)), 0, 255)
				slice_bytes[off + 3] = 255
		slices[z] = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, slice_bytes)

	var tex3d: ImageTexture3D = ImageTexture3D.new()
	var err: Error = tex3d.create(Image.FORMAT_RGBA8, n, n, n, false, slices)
	return tex3d if err == OK else null


static func _grade_filmic_pixel_srgb(r_in: float, g_in: float, b_in: float) -> Vector3:
	var cr: float = clampf(r_in, 0.0, 1.0)
	var cg: float = clampf(g_in, 0.0, 1.0)
	var cb: float = clampf(b_in, 0.0, 1.0)
	var lum: float = 0.2126 * cr + 0.7152 * cg + 0.0722 * cb

	# 1. Atmospheric Slate-Blue Toe Lift (#070a11 black floor, decaying above L=0.085)
	var toe_decay: float = exp(-lum / 0.085)
	cr = clampf(cr + 0.028 * toe_decay * (1.0 - cr), 0.0, 1.0)
	cg = clampf(cg + 0.042 * toe_decay * (1.0 - cg), 0.0, 1.0)
	cb = clampf(cb + 0.064 * toe_decay * (1.0 - cb), 0.0, 1.0)
	var lum1: float = 0.2126 * cr + 0.7152 * cg + 0.0722 * cb

	# 2. Overcast Dusk S-Curve + Mid-Shadow Open-Up + Kodak 2383 Highlight Shoulder
	var sin_l1: float = sin(PI * clampf(lum1, 0.0, 1.0))
	var s_delta: float = 0.022 * sin_l1 * tanh((lum1 - 0.28) * 2.8)
	var mid_t: float = (lum1 - 0.24) / 0.22
	var mid_lift: float = 0.018 * sin_l1 * exp(-(mid_t * mid_t))
	var hi_excess: float = maxf(lum1 - 0.68, 0.0) / 0.32
	var shoulder_delta: float = -0.024 * (hi_excess * hi_excess) * (1.0 - hi_excess * 0.60)
	var lum_target: float = clampf(lum1 + s_delta + mid_lift + shoulder_delta, 0.0, 1.0)
	var lum_scale: float = (lum_target / maxf(lum1, 1e-5)) if lum1 > 1e-5 else 1.0
	var chroma_safe: float = smoothstep(0.02, 0.14, lum1)
	var lum_diff: float = lum_target - lum1
	cr = clampf((cr + lum_diff) * (1.0 - chroma_safe) + (cr * lum_scale) * chroma_safe, 0.0, 1.0)
	cg = clampf((cg + lum_diff) * (1.0 - chroma_safe) + (cg * lum_scale) * chroma_safe, 0.0, 1.0)
	cb = clampf((cb + lum_diff) * (1.0 - chroma_safe) + (cb * lum_scale) * chroma_safe, 0.0, 1.0)
	var lum2: float = 0.2126 * cr + 0.7152 * cg + 0.0722 * cb

	# 3. Natural Overcast Saturation & Anti-Neon Restraint
	var mx: float = maxf(cr, maxf(cg, cb))
	var mn: float = minf(cr, minf(cg, cb))
	var sat: float = ((mx - mn) / maxf(mx, 1e-4)) if mx > 1e-4 else 0.0
	var mid_w: float = smoothstep(0.06, 0.24, lum2) * (1.0 - smoothstep(0.70, 0.95, lum2))
	var neon_excess: float = smoothstep(0.48, 0.92, sat)
	var sat_factor: float = 1.0 - 0.045 * mid_w - 0.105 * neon_excess
	cr = clampf(lum2 + (cr - lum2) * sat_factor, 0.0, 1.0)
	cg = clampf(lum2 + (cg - lum2) * sat_factor, 0.0, 1.0)
	cb = clampf(lum2 + (cb - lum2) * sat_factor, 0.0, 1.0)

	# 4. Blue-Hour vs. Warm Tungsten Split-Toning
	var shadow_w: float = (1.0 - smoothstep(0.05, 0.38, lum2)) * smoothstep(0.0, 0.06, lum2)
	var hi_w: float = smoothstep(0.44, 0.86, lum2) * (1.0 - 0.45 * smoothstep(0.92, 1.0, lum2))
	var sw65: float = shadow_w * 0.65
	var hw58: float = hi_w * 0.58
	cr *= (1.0 + (0.935 - 1.0) * sw65) * (1.0 + (1.048 - 1.0) * hw58)
	cg *= (1.0 + (0.990 - 1.0) * sw65) * (1.0 + (1.010 - 1.0) * hw58)
	cb *= (1.0 + (1.085 - 1.0) * sw65) * (1.0 + (0.932 - 1.0) * hw58)
	return Vector3(clampf(cr, 0.0, 1.0), clampf(cg, 0.0, 1.0), clampf(cb, 0.0, 1.0))


func _sync_filmic_lens_overlay(preset: Preset) -> void:
	var active_we: WorldEnvironment = world_environment
	if active_we == null or is_headless_or_dummy() or preset == Preset.LAPTOP or not is_inside_tree():
		_destroy_filmic_lens_overlay()
		return

	if _filmic_lens_layer == null or not is_instance_valid(_filmic_lens_layer):
		_filmic_lens_layer = CanvasLayer.new()
		_filmic_lens_layer.name = "FilmicLensOverlay"
		_filmic_lens_layer.layer = 0

		_filmic_lens_shader = Shader.new()
		_filmic_lens_shader.code = _FILMIC_LENS_OVERLAY_SHADER_CODE

		_filmic_lens_mat = ShaderMaterial.new()
		_filmic_lens_mat.shader = _filmic_lens_shader

		_filmic_lens_rect = ColorRect.new()
		_filmic_lens_rect.name = "FilmicLensRect"
		_filmic_lens_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_filmic_lens_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_filmic_lens_rect.color = Color(1.0, 1.0, 1.0, 1.0)
		_filmic_lens_rect.material = _filmic_lens_mat

		_filmic_lens_layer.add_child(_filmic_lens_rect)
		add_child(_filmic_lens_layer)

	if _filmic_lens_mat != null:
		if preset == Preset.RTX_ULTRA:
			_filmic_lens_mat.set_shader_parameter(&"vignette_strength", 0.095)
			_filmic_lens_mat.set_shader_parameter(&"grain_strength", 0.015)
		else:
			_filmic_lens_mat.set_shader_parameter(&"vignette_strength", 0.080)
			_filmic_lens_mat.set_shader_parameter(&"grain_strength", 0.013)


func _destroy_filmic_lens_overlay() -> void:
	if _filmic_lens_layer != null and is_instance_valid(_filmic_lens_layer):
		if _filmic_lens_layer.get_parent() != null:
			_filmic_lens_layer.get_parent().remove_child(_filmic_lens_layer)
		_filmic_lens_layer.free()
	_filmic_lens_layer = null
	_filmic_lens_rect = null
	_filmic_lens_mat = null
	_filmic_lens_shader = null


func apply_to_environment(env: Environment, preset: int = -1) -> void:
	if env == null:
		return

	var target: Preset = current_preset if preset < 0 else _sanitize_preset(preset)
	if preset < 0 or target == current_preset:
		_sync_material_library_preset_lod(target)

	env.background_mode = Environment.BG_SKY
	if env.sky == null:
		env.sky = _create_default_night_sky()
	_apply_storm_sky_preset(env.sky, target)

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# AgX Tonemapper + Rainy Blue-Hour Overcast Dusk 33^3 3D LUT Color Grading
	# Neutral BCS (1.0/1.0/1.0) avoids double-stacked 0.5-pivot shadow crush while the 3D LUT owns grading.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.00
	env.adjustment_saturation = 1.00
	env.adjustment_color_correction = get_filmic_lut_3d()

	match target:
		Preset.RTX_ULTRA:
			env.ambient_light_color = Color(0.36, 0.44, 0.58, 1.0)
			env.ambient_light_energy = 0.92
			env.ambient_light_sky_contribution = 0.90

			env.tonemap_exposure = 1.08
			env.tonemap_white = 8.0
			env.tonemap_agx_white = 5.8
			env.tonemap_agx_contrast = 1.14

			# SDFGI: set sdfgi_cascades FIRST and sdfgi_min_cell_size SECOND.
			# Never write sdfgi_max_distance afterward (auto-derived: c0=12.8, max=819.2).
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 6
			env.sdfgi_min_cell_size = 0.2
			env.sdfgi_bounce_feedback = 0.64
			env.sdfgi_energy = 1.32
			env.sdfgi_normal_bias = 1.35
			env.sdfgi_probe_bias = 1.15
			env.sdfgi_use_occlusion = true
			env.sdfgi_read_sky_light = true
			env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT

			# 64^3 Froxel Volumetric Fog: luminous rainy blue-hour dusk air, zero milky washout.
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.0028
			env.volumetric_fog_anisotropy = 0.56
			env.volumetric_fog_gi_inject = 0.72
			env.volumetric_fog_albedo = Color(0.55, 0.63, 0.74, 1.0)
			env.volumetric_fog_emission = Color(0.018, 0.024, 0.036, 1.0)
			env.volumetric_fog_emission_energy = 0.018
			env.volumetric_fog_ambient_inject = 0.22
			env.volumetric_fog_sky_affect = 0.26
			env.volumetric_fog_length = 220.0
			env.volumetric_fog_detail_spread = 2.2
			env.volumetric_fog_temporal_reprojection_enabled = true
			env.volumetric_fog_temporal_reprojection_amount = 0.90
			env.fog_enabled = false
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0012
			env.fog_light_color = Color(0.26, 0.32, 0.42, 1.0)
			env.fog_light_energy = 0.88
			env.fog_sky_affect = 0.48
			env.fog_aerial_perspective = 0.70

			# Hi-Z Temporal SSR (full-res via RenderingServer.environment_set_ssr_half_size(false)).
			env.ssr_enabled = true
			env.ssr_max_steps = 96
			env.ssr_fade_in = 0.10
			env.ssr_fade_out = 1.8
			env.ssr_depth_tolerance = 0.22

			# Natural Crevice-Grounding SSAO (keeping ENV_SSAO_QUALITY_MEDIUM half-res!) + Realistic SSIL.
			env.ssao_enabled = true
			env.ssao_radius = 0.90
			env.ssao_intensity = 1.55
			env.ssao_power = 1.48
			env.ssao_detail = 0.88
			env.ssao_horizon = 0.08
			env.ssao_sharpness = 0.98
			env.ssao_light_affect = 0.10
			env.ssao_ao_channel_affect = 0.42
			env.ssil_enabled = true
			env.ssil_radius = 5.5
			env.ssil_intensity = 0.95
			env.ssil_normal_rejection = 1.0

			# AgX Energy-Conserving Normalized Optical Halation (0-based level indices 0..6).
			env.glow_enabled = true
			env.glow_normalized = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
			env.glow_mix = 0.032
			env.glow_bloom = 0.024
			env.glow_intensity = 0.36
			env.glow_strength = 0.72
			env.glow_hdr_threshold = 1.50
			env.glow_hdr_scale = 2.0
			_apply_glow_levels(env, _GLOW_LEVELS_ULTRA)

		Preset.HIGH:
			env.ambient_light_color = Color(0.36, 0.44, 0.58, 1.0)
			env.ambient_light_energy = 0.90
			env.ambient_light_sky_contribution = 0.88

			env.tonemap_exposure = 1.08
			env.tonemap_white = 8.0
			env.tonemap_agx_white = 5.8
			env.tonemap_agx_contrast = 1.14

			# SDFGI: 4 cascades + 0.25 min cell size (auto-derived: c0=16.0, max=256.0).
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 4
			env.sdfgi_min_cell_size = 0.25
			env.sdfgi_bounce_feedback = 0.60
			env.sdfgi_energy = 1.24
			env.sdfgi_normal_bias = 1.40
			env.sdfgi_probe_bias = 1.20
			env.sdfgi_use_occlusion = true
			env.sdfgi_read_sky_light = true
			env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_50_PERCENT

			# 64^3 Froxel Volumetric Fog; analytical depth fog disabled.
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.0028
			env.volumetric_fog_anisotropy = 0.54
			env.volumetric_fog_gi_inject = 0.64
			env.volumetric_fog_albedo = Color(0.55, 0.63, 0.74, 1.0)
			env.volumetric_fog_emission = Color(0.018, 0.024, 0.036, 1.0)
			env.volumetric_fog_emission_energy = 0.018
			env.volumetric_fog_ambient_inject = 0.20
			env.volumetric_fog_sky_affect = 0.24
			env.volumetric_fog_length = 150.0
			env.volumetric_fog_detail_spread = 2.0
			env.volumetric_fog_temporal_reprojection_enabled = true
			env.volumetric_fog_temporal_reprojection_amount = 0.88
			env.fog_enabled = false
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0012
			env.fog_light_color = Color(0.26, 0.32, 0.42, 1.0)
			env.fog_light_energy = 0.88
			env.fog_sky_affect = 0.48
			env.fog_aerial_perspective = 0.70

			# Half-res Hi-Z SSR.
			env.ssr_enabled = true
			env.ssr_max_steps = 48
			env.ssr_fade_in = 0.14
			env.ssr_fade_out = 2.0
			env.ssr_depth_tolerance = 0.28

			# Medium Crevice-Grounding SSAO, SSIL disabled.
			env.ssao_enabled = true
			env.ssao_radius = 0.90
			env.ssao_intensity = 1.45
			env.ssao_power = 1.45
			env.ssao_detail = 0.72
			env.ssao_horizon = 0.08
			env.ssao_sharpness = 0.98
			env.ssao_light_affect = 0.10
			env.ssao_ao_channel_affect = 0.36
			env.ssil_enabled = false

			# AgX Energy-Conserving Normalized Optical Halation.
			env.glow_enabled = true
			env.glow_normalized = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
			env.glow_mix = 0.028
			env.glow_bloom = 0.020
			env.glow_intensity = 0.32
			env.glow_strength = 0.68
			env.glow_hdr_threshold = 1.55
			env.glow_hdr_scale = 2.0
			_apply_glow_levels(env, _GLOW_LEVELS_HIGH)

		Preset.LAPTOP:
			env.ambient_light_color = Color(0.38, 0.46, 0.60, 1.0)
			env.ambient_light_energy = 0.96
			env.ambient_light_sky_contribution = 0.85

			env.tonemap_exposure = 1.10
			env.tonemap_white = 6.5
			env.tonemap_agx_white = 5.6
			env.tonemap_agx_contrast = 1.12

			# Heavy GPU features off for iGPU / laptop 60-90 FPS target.
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = false

			# Analytical exponential aerial blue-hour fog fallback.
			env.fog_enabled = true
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0012
			env.fog_light_color = Color(0.26, 0.32, 0.42, 1.0)
			env.fog_light_energy = 0.92
			env.fog_sky_affect = 0.50
			env.fog_aerial_perspective = 0.72

			env.ssr_enabled = false

			# Fast low-cost Crevice SSAO, SSIL off.
			env.ssao_enabled = true
			env.ssao_radius = 0.82
			env.ssao_intensity = 1.25
			env.ssao_power = 1.42
			env.ssao_detail = 0.50
			env.ssao_horizon = 0.08
			env.ssao_sharpness = 0.98
			env.ssao_light_affect = 0.08
			env.ssao_ao_channel_affect = 0.28
			env.ssil_enabled = false

			# Lightweight 3-mip Normalized Physical Screen Bloom.
			env.glow_enabled = true
			env.glow_normalized = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
			env.glow_bloom = 0.016
			env.glow_intensity = 0.28
			env.glow_strength = 0.62
			env.glow_hdr_threshold = 1.62
			env.glow_hdr_scale = 2.0
			_apply_glow_levels(env, _GLOW_LEVELS_LAPTOP)


func create_default_night_environment(preset_override: StringName = &"") -> Environment:
	var target: Preset = current_preset
	if preset_override != &"":
		var parsed: int = preset_from_name(preset_override)
		if parsed >= 0:
			target = parsed as Preset

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.0
	env.sky = _create_default_night_sky()

	# Rainy blue-hour overcast dusk sky ambient & reflection response:
	# lifts masonry, limestone, vehicles, and faces out of crushed black shadows.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.36, 0.44, 0.58, 1.0)
	env.ambient_light_energy = 0.92
	env.ambient_light_sky_contribution = 0.90
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Luminous cool rainy twilight volumetric & analytical fog catching warm streetlamps
	# and Panopticon searchlights without milky washout.
	env.volumetric_fog_albedo = Color(0.55, 0.63, 0.74, 1.0)
	env.volumetric_fog_emission = Color(0.018, 0.024, 0.036, 1.0)
	env.volumetric_fog_emission_energy = 0.018
	env.volumetric_fog_ambient_inject = 0.22
	env.volumetric_fog_sky_affect = 0.26

	env.fog_light_color = Color(0.26, 0.32, 0.42, 1.0)
	env.fog_light_energy = 0.88
	env.fog_sun_scatter = 0.16
	env.fog_sky_affect = 0.48
	env.fog_aerial_perspective = 0.70

	apply_to_environment(env, target)
	return env


func get_detected_adapter_name() -> String:
	if detected_adapter_name.is_empty():
		detected_adapter_name = _query_video_adapter_name()
	return detected_adapter_name


func get_preset_summary(preset: int = -1) -> Dictionary:
	var target: int = current_preset if preset < 0 else preset
	match target:
		Preset.RTX_ULTRA:
			return {
				"name": String(PRESET_RTX_ULTRA),
				"sdfgi_cascades": 6,
				"volumetric_fog": true,
				"ssr_full_res": true,
				"ssao": true,
				"ssil": true,
				"shadow_atlas_size": 4096,
				"implemented": true,
				"tonemap_mode": "AGX",
				"tonemap_exposure": 1.08,
				"tonemap_white": 8.0,
				"tonemap_agx_white": 5.8,
				"tonemap_agx_contrast": 1.14,
				"adjustment_contrast": 1.00,
				"adjustment_saturation": 1.00,
				"adjustment_lut_size": _FILMIC_LUT_SIZE,
				"filmic_lens_overlay": true,
				"ambient_light_energy": 0.92,
				"ambient_light_sky_contribution": 0.90,
				"sdfgi_enabled": true,
				"sdfgi_min_cell_size": 0.2,
				"sdfgi_bounce_feedback": 0.64,
				"sdfgi_energy": 1.32,
				"sdfgi_normal_bias": 1.35,
				"sdfgi_probe_bias": 1.15,
				"volumetric_fog_size": 64,
				"volumetric_fog_density": 0.0028,
				"volumetric_fog_length": 220.0,
				"volumetric_fog_anisotropy": 0.56,
				"volumetric_fog_gi_inject": 0.72,
				"volumetric_fog_ambient_inject": 0.22,
				"volumetric_fog_sky_affect": 0.26,
				"analytical_fog": false,
				"ssr_enabled": true,
				"ssr_half_size": false,
				"ssr_max_steps": 96,
				"ssao_quality": "MEDIUM",
				"ssao_radius": 0.90,
				"ssao_intensity": 1.55,
				"ssao_power": 1.48,
				"ssao_detail": 0.88,
				"ssao_horizon": 0.08,
				"ssao_light_affect": 0.10,
				"ssao_ao_channel_affect": 0.42,
				"ssil_quality": "VERY_LOW",
				"ssil_radius": 5.5,
				"ssil_intensity": 0.95,
				"glow_normalized": true,
				"glow_mix": 0.032,
				"glow_bloom": 0.024,
				"glow_intensity": 0.36,
				"glow_strength": 0.72,
				"glow_hdr_threshold": 1.50,
				"glow_bicubic_upscale": true,
				"msaa_3d": "MSAA_2X",
				"use_taa": true,
				"screen_space_aa": "DISABLED",
				"directional_shadow_splits": 2,
				"directional_shadow_max_distance": 150.0,
				"directional_shadow_blur": 2.15,
				"directional_light_angular_distance": 1.8,
			}
		Preset.HIGH:
			return {
				"name": String(PRESET_HIGH),
				"sdfgi_cascades": 4,
				"volumetric_fog": true,
				"ssr_full_res": false,
				"ssao": true,
				"ssil": false,
				"shadow_atlas_size": 4096,
				"implemented": true,
				"tonemap_mode": "AGX",
				"tonemap_exposure": 1.08,
				"tonemap_white": 8.0,
				"tonemap_agx_white": 5.8,
				"tonemap_agx_contrast": 1.14,
				"adjustment_contrast": 1.00,
				"adjustment_saturation": 1.00,
				"adjustment_lut_size": _FILMIC_LUT_SIZE,
				"filmic_lens_overlay": true,
				"ambient_light_energy": 0.90,
				"ambient_light_sky_contribution": 0.88,
				"sdfgi_enabled": true,
				"sdfgi_min_cell_size": 0.25,
				"sdfgi_bounce_feedback": 0.60,
				"sdfgi_energy": 1.24,
				"sdfgi_normal_bias": 1.40,
				"sdfgi_probe_bias": 1.20,
				"volumetric_fog_size": 64,
				"volumetric_fog_density": 0.0028,
				"volumetric_fog_length": 150.0,
				"volumetric_fog_anisotropy": 0.54,
				"volumetric_fog_gi_inject": 0.64,
				"volumetric_fog_ambient_inject": 0.20,
				"volumetric_fog_sky_affect": 0.24,
				"analytical_fog": false,
				"ssr_enabled": true,
				"ssr_half_size": true,
				"ssr_max_steps": 48,
				"ssao_quality": "MEDIUM",
				"ssao_radius": 0.90,
				"ssao_intensity": 1.45,
				"ssao_power": 1.45,
				"ssao_detail": 0.72,
				"ssao_horizon": 0.08,
				"ssao_light_affect": 0.10,
				"ssao_ao_channel_affect": 0.36,
				"ssil_quality": "DISABLED",
				"ssil_radius": 0.0,
				"ssil_intensity": 0.0,
				"glow_normalized": true,
				"glow_mix": 0.028,
				"glow_bloom": 0.020,
				"glow_intensity": 0.32,
				"glow_strength": 0.68,
				"glow_hdr_threshold": 1.55,
				"glow_bicubic_upscale": true,
				"msaa_3d": "MSAA_2X",
				"use_taa": true,
				"screen_space_aa": "DISABLED",
				"directional_shadow_splits": 4,
				"directional_shadow_max_distance": 170.0,
				"directional_shadow_blur": 1.75,
				"directional_light_angular_distance": 1.4,
			}
		_:
			return {
				"name": String(PRESET_LAPTOP),
				"sdfgi_cascades": 0,
				"volumetric_fog": false,
				"ssr_full_res": false,
				"ssao": true,
				"ssil": false,
				"shadow_atlas_size": 2048,
				"implemented": true,
				"tonemap_mode": "AGX",
				"tonemap_exposure": 1.10,
				"tonemap_white": 6.5,
				"tonemap_agx_white": 5.6,
				"tonemap_agx_contrast": 1.12,
				"adjustment_contrast": 1.00,
				"adjustment_saturation": 1.00,
				"adjustment_lut_size": _FILMIC_LUT_SIZE,
				"filmic_lens_overlay": false,
				"ambient_light_energy": 0.96,
				"ambient_light_sky_contribution": 0.85,
				"sdfgi_enabled": false,
				"sdfgi_min_cell_size": 0.0,
				"sdfgi_bounce_feedback": 0.0,
				"sdfgi_energy": 0.0,
				"sdfgi_normal_bias": 0.0,
				"sdfgi_probe_bias": 0.0,
				"volumetric_fog_size": 0,
				"volumetric_fog_density": 0.0,
				"volumetric_fog_length": 0.0,
				"volumetric_fog_anisotropy": 0.0,
				"volumetric_fog_gi_inject": 0.0,
				"volumetric_fog_ambient_inject": 0.0,
				"volumetric_fog_sky_affect": 0.0,
				"analytical_fog": true,
				"ssr_enabled": false,
				"ssr_half_size": true,
				"ssr_max_steps": 0,
				"ssao_quality": "LOW",
				"ssao_radius": 0.82,
				"ssao_intensity": 1.25,
				"ssao_power": 1.42,
				"ssao_detail": 0.50,
				"ssao_horizon": 0.08,
				"ssao_light_affect": 0.08,
				"ssao_ao_channel_affect": 0.28,
				"ssil_quality": "DISABLED",
				"ssil_radius": 0.0,
				"ssil_intensity": 0.0,
				"glow_normalized": true,
				"glow_bloom": 0.016,
				"glow_intensity": 0.28,
				"glow_strength": 0.62,
				"glow_hdr_threshold": 1.62,
				"glow_bicubic_upscale": false,
				"msaa_3d": "MSAA_DISABLED",
				"use_taa": false,
				"screen_space_aa": "FXAA",
				"directional_shadow_splits": 2,
				"directional_shadow_max_distance": 120.0,
				"directional_shadow_blur": 1.20,
				"directional_light_angular_distance": 0.8,
			}


func _is_software_or_dummy_adapter(lower: String) -> bool:
	if lower.is_empty():
		return true
	for token: String in _SOFTWARE_ADAPTER_TOKENS:
		if lower.contains(token):
			return true
	return false


func _sanitize_preset(preset: int) -> Preset:
	match preset:
		Preset.RTX_ULTRA:
			return Preset.RTX_ULTRA
		Preset.HIGH:
			return Preset.HIGH
		Preset.LAPTOP:
			return Preset.LAPTOP
		_:
			return Preset.HIGH


func _has_imported_texture_artifact(path: String) -> bool:
	if OS.has_feature("standalone"):
		return ResourceLoader.exists(path)
	var import_path: String = path + ".import"
	if not FileAccess.file_exists(import_path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(import_path) != OK:
		return false
	var dest_files: Variant = cfg.get_value("deps", "dest_files", [])
	if dest_files is Array and not (dest_files as Array).is_empty():
		for df_var: Variant in (dest_files as Array):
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


func _load_optional_hdri_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	var can_load: bool = ResourceLoader.exists(path) and (
		OS.has_feature("standalone") or FileAccess.file_exists(path + ".import")
	) and _has_imported_texture_artifact(path)
	if not can_load:
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if loaded is Texture2D:
		return loaded as Texture2D
	return null


func _load_blue_hour_hdri(prefer_4k: bool) -> Texture2D:
	if prefer_4k:
		if _blue_hour_hdri_4k_tex == null:
			_blue_hour_hdri_4k_tex = _load_optional_hdri_texture(_BLUE_HOUR_HDRI_4K_PATH)
		if _blue_hour_hdri_4k_tex != null:
			return _blue_hour_hdri_4k_tex
	if _blue_hour_hdri_2k_tex == null:
		_blue_hour_hdri_2k_tex = _load_optional_hdri_texture(_BLUE_HOUR_HDRI_2K_PATH)
	return _blue_hour_hdri_2k_tex


func _sync_material_library_preset_lod(preset: Preset) -> void:
	const MAT_LIB_PATH: String = "res://materials/MaterialLibrary.gd"
	if not ResourceLoader.exists(MAT_LIB_PATH):
		return
	var mat_lib: Script = ResourceLoader.load(MAT_LIB_PATH) as Script
	if mat_lib == null:
		return
	var preset_name: StringName = get_preset_name(preset)
	for method_info: Dictionary in mat_lib.get_script_method_list():
		if str(method_info.get("name", "")) == "apply_graphics_preset_lod":
			mat_lib.call(&"apply_graphics_preset_lod", preset_name)
			return


func _create_default_night_sky() -> Sky:
	var sky: Sky = Sky.new()
	# PROCESS_MODE_INCREMENTAL prevents TIME-driven storm_sky.gdshader from re-baking
	# the entire 6-face radiance cubemap mipchain every single frame (~1.5 ms GPU savings!).
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	if ResourceLoader.exists(_STORM_SKY_SHADER_PATH):
		var storm_shader: Shader = ResourceLoader.load(_STORM_SKY_SHADER_PATH) as Shader
		if storm_shader != null:
			var sky_mat: ShaderMaterial = ShaderMaterial.new()
			sky_mat.shader = storm_shader
			sky_mat.set_shader_parameter(&"zenith_color", Color(0.105, 0.155, 0.255, 1.0))
			sky_mat.set_shader_parameter(&"horizon_color", Color(0.285, 0.345, 0.435, 1.0))
			sky_mat.set_shader_parameter(&"city_glow_color", Color(0.68, 0.50, 0.34, 1.0))
			sky_mat.set_shader_parameter(&"cloud_dark_color", Color(0.145, 0.185, 0.255, 1.0))
			sky_mat.set_shader_parameter(&"cloud_lit_color", Color(0.38, 0.45, 0.56, 1.0))
			sky_mat.set_shader_parameter(&"moon_dir", Vector3(-0.42, 0.61, 0.67))
			sky_mat.set_shader_parameter(&"moon_color", Color(0.80, 0.87, 0.96, 1.0))
			sky_mat.set_shader_parameter(&"cloud_coverage", 0.78)
			sky_mat.set_shader_parameter(&"cloud_speed", 0.016)
			sky_mat.set_shader_parameter(&"city_glow_intensity", 0.28)
			sky_mat.set_shader_parameter(&"lightning_flash", 0.0)
			sky_mat.set_shader_parameter(&"heat_crimson_tint", 0.0)
			sky_mat.set_shader_parameter(&"sky_energy", 1.05)

			var prefer_4k: bool = (current_preset != Preset.LAPTOP)
			var hdri_tex: Texture2D = _load_blue_hour_hdri(prefer_4k)
			sky_mat.set_shader_parameter(&"hdri_tex", hdri_tex)
			sky_mat.set_shader_parameter(&"use_hdri", hdri_tex != null)
			sky_mat.set_shader_parameter(&"hdri_exposure", 0.56)
			sky_mat.set_shader_parameter(&"hdri_rotation", 0.35)
			sky_mat.set_shader_parameter(&"hdri_tint", Color(0.76, 0.87, 1.04, 1.0))
			sky_mat.set_shader_parameter(&"hdri_ibl_boost", 1.35)
			sky_mat.set_shader_parameter(&"cloud_drift_overlay", 0.22 if prefer_4k else 0.14)

			sky.sky_material = sky_mat
			return sky

	# Graceful fallback ONLY if storm_sky.gdshader fails to load.
	var fallback_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	fallback_mat.sky_top_color = Color(0.105, 0.155, 0.255, 1.0)
	fallback_mat.sky_horizon_color = Color(0.285, 0.345, 0.435, 1.0)
	fallback_mat.sky_curve = 0.20
	fallback_mat.sky_energy_multiplier = 1.05
	fallback_mat.ground_bottom_color = Color(0.085, 0.095, 0.118, 1.0)
	fallback_mat.ground_horizon_color = Color(0.16, 0.19, 0.24, 1.0)
	fallback_mat.ground_curve = 0.05
	fallback_mat.ground_energy_multiplier = 0.90
	fallback_mat.sun_angle_max = 18.0
	fallback_mat.sun_curve = 0.22
	fallback_mat.use_debanding = true
	sky.sky_material = fallback_mat
	return sky


func _apply_storm_sky_preset(sky: Sky, preset: Preset) -> void:
	if sky == null or not (sky.sky_material is ShaderMaterial):
		return
	var smat: ShaderMaterial = sky.sky_material as ShaderMaterial
	if smat.shader == null or smat.shader.resource_path != _STORM_SKY_SHADER_PATH:
		return

	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	smat.set_shader_parameter(&"zenith_color", Color(0.105, 0.155, 0.255, 1.0))
	smat.set_shader_parameter(&"horizon_color", Color(0.285, 0.345, 0.435, 1.0))
	smat.set_shader_parameter(&"city_glow_color", Color(0.68, 0.50, 0.34, 1.0))
	smat.set_shader_parameter(&"cloud_dark_color", Color(0.145, 0.185, 0.255, 1.0))
	smat.set_shader_parameter(&"cloud_lit_color", Color(0.38, 0.45, 0.56, 1.0))
	smat.set_shader_parameter(&"moon_color", Color(0.80, 0.87, 0.96, 1.0))
	smat.set_shader_parameter(&"city_glow_intensity", 0.28)

	var prefer_4k: bool = (preset != Preset.LAPTOP)
	var hdri_tex: Texture2D = _load_blue_hour_hdri(prefer_4k)
	smat.set_shader_parameter(&"hdri_tex", hdri_tex)
	smat.set_shader_parameter(&"use_hdri", hdri_tex != null)
	smat.set_shader_parameter(&"hdri_exposure", 0.56)
	smat.set_shader_parameter(&"hdri_rotation", 0.35)
	smat.set_shader_parameter(&"hdri_tint", Color(0.76, 0.87, 1.04, 1.0))
	smat.set_shader_parameter(&"hdri_ibl_boost", 1.35)

	match preset:
		Preset.RTX_ULTRA:
			smat.set_shader_parameter(&"cloud_coverage", 0.78)
			smat.set_shader_parameter(&"sky_energy", 1.05)
			smat.set_shader_parameter(&"cloud_drift_overlay", 0.22)
		Preset.HIGH:
			smat.set_shader_parameter(&"cloud_coverage", 0.72)
			smat.set_shader_parameter(&"sky_energy", 1.02)
			smat.set_shader_parameter(&"cloud_drift_overlay", 0.22)
		Preset.LAPTOP:
			smat.set_shader_parameter(&"cloud_coverage", 0.64)
			smat.set_shader_parameter(&"sky_energy", 0.98)
			smat.set_shader_parameter(&"cloud_drift_overlay", 0.14)


func _apply_glow_levels(env: Environment, levels: PackedFloat32Array) -> void:
	var count: int = mini(levels.size(), 7)
	for i: int in range(count):
		env.set_glow_level(i, levels[i])


func _apply_world_environment_internal(
	world_env: WorldEnvironment,
	sun_light: DirectionalLight3D,
	preset: Preset
) -> void:
	if world_env.environment == null:
		world_env.environment = create_default_night_environment(get_preset_name(preset))
	else:
		apply_to_environment(world_env.environment, preset)

	if sun_light != null and is_instance_valid(sun_light):
		_apply_directional_light_settings(sun_light, preset)


func _apply_rendering_server_settings(preset: Preset) -> void:
	match preset:
		Preset.RTX_ULTRA:
			RenderingServer.directional_shadow_atlas_set_size(4096, false)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_LOW
			)
			RenderingServer.positional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_LOW
			)
			RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
			RenderingServer.environment_set_volumetric_fog_filter_active(true)
			RenderingServer.environment_set_ssr_half_size(false)
			RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
				true,
				0.5,
				1,
				35.0,
				140.0
			)
			RenderingServer.environment_set_ssil_quality(
				RenderingServer.ENV_SSIL_QUALITY_VERY_LOW,
				true,
				0.5,
				1,
				35.0,
				140.0
			)
			RenderingServer.environment_glow_set_use_bicubic_upscale(true)

		Preset.HIGH:
			RenderingServer.directional_shadow_atlas_set_size(4096, false)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			)
			RenderingServer.positional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			)
			RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
			RenderingServer.environment_set_volumetric_fog_filter_active(true)
			RenderingServer.environment_set_ssr_half_size(true)
			RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
				true,
				0.5,
				2,
				40.0,
				220.0
			)
			RenderingServer.environment_glow_set_use_bicubic_upscale(true)

		Preset.LAPTOP:
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_LOW
			)
			RenderingServer.positional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_LOW
			)
			RenderingServer.environment_set_volumetric_fog_filter_active(false)
			RenderingServer.environment_set_ssr_half_size(true)
			RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_LOW,
				true,
				0.5,
				1,
				30.0,
				150.0
			)
			RenderingServer.environment_glow_set_use_bicubic_upscale(false)


func _apply_viewport_settings(preset: Preset) -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	if vp == null or not is_instance_valid(vp):
		return

	vp.use_debanding = true
	match preset:
		Preset.RTX_ULTRA:
			vp.positional_shadow_atlas_size = 4096
			vp.positional_shadow_atlas_16_bits = false
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64
			vp.msaa_3d = Viewport.MSAA_2X
			vp.use_taa = true
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

		Preset.HIGH:
			vp.positional_shadow_atlas_size = 4096
			vp.positional_shadow_atlas_16_bits = false
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64
			vp.msaa_3d = Viewport.MSAA_2X
			vp.use_taa = true
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

		Preset.LAPTOP:
			vp.positional_shadow_atlas_size = 2048
			vp.positional_shadow_atlas_16_bits = true
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.use_taa = false
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _apply_directional_light_settings(sun_light: DirectionalLight3D, preset: Preset) -> void:
	if sun_light == null or not is_instance_valid(sun_light):
		return

	sun_light.shadow_enabled = true
	match preset:
		Preset.RTX_ULTRA:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 150.0
			sun_light.directional_shadow_blend_splits = false
			sun_light.directional_shadow_fade_start = 0.85
			sun_light.directional_shadow_split_1 = 0.24
			sun_light.shadow_blur = 2.15
			sun_light.light_angular_distance = 1.8

		Preset.HIGH:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.directional_shadow_max_distance = 170.0
			sun_light.directional_shadow_blend_splits = true
			sun_light.directional_shadow_fade_start = 0.80
			sun_light.directional_shadow_split_1 = 0.10
			sun_light.directional_shadow_split_2 = 0.25
			sun_light.directional_shadow_split_3 = 0.55
			sun_light.shadow_blur = 1.75
			sun_light.light_angular_distance = 1.4

		Preset.LAPTOP:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 120.0
			sun_light.directional_shadow_blend_splits = false
			sun_light.directional_shadow_fade_start = 0.75
			sun_light.directional_shadow_split_1 = 0.25
			sun_light.shadow_blur = 1.20
			sun_light.light_angular_distance = 0.8
