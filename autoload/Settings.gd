extends Node
## BOILER DOWN â€” Settings autoload (ARCHITECTURE Â§6). Owner: Settings team.
##
## Persists every player-facing option in `user://settings.cfg` (ConfigFile), validates
## and migrates it, and APPLIES it: audio buses (by name, missing buses guarded),
## window/video, key bindings, colorblind/brightness post filter, FPS counter.
## Gameplay consumers (HUD, camera, player, Net, AudioDirector) read values through
## `get_value()` and listen to `changed` / `EventBus.settings_changed`.
##
## Public API:
##   get_value(section, key, default=null) -> Variant
##   set_value(section, key, value, persist:=true) -> bool   (validates, applies, saves, emits)
##   set_subvalue(section, key, field, value)   (nested dicts, e.g. crosshair.color)
##   get_default(section, key) / reset_key / reset_section(section) / reset_all()
##   open_menu(parent:Node=null) -> Control   close_menu()   is_menu_open()
##   bindings: get_rebindable_actions(), get_binding_slots(action), set_binding_slot(action, slot, ev, steal),
##             find_conflicts(action, ev), reset_bindings(action=""), event_to_text(ev), get_action_key_text(action)
##   helpers: get_palette_color(role), get_subtitle_font_px(), get_mouse_sensitivity(ads:=false),
##            get_crosshair_color(), get_camera_shake_scale(), apply_audio()

signal changed(section: StringName, key: StringName, value: Variant)
signal menu_opened(menu: Control)
signal menu_closed()
signal bindings_changed(action: StringName)

const SETTINGS_PATH: String = "user://settings.cfg"
const SCHEMA_VERSION: int = 2
const MENU_SCENE_PATH: String = "res://ui/settings/SettingsMenu.tscn"
const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const SAVE_DEBOUNCE_SEC: float = 0.35

## Bus key -> AudioServer bus name (ARCHITECTURE Â§5).
const AUDIO_BUS_KEYS: Dictionary = {
	&"master": &"Master",
	&"music": &"Music",
	&"sfx": &"SFX",
	&"voice": &"Voice",
	&"ui": &"UI",
	&"ambient": &"Ambient",
}

const WINDOW_MODES: Array = ["windowed", "borderless", "exclusive"]
const RESOLUTIONS: Array = ["native", "1280x720", "1600x900", "1920x1080", "2560x1440", "3440x1440", "3840x2160"]
const VSYNC_MODES: Array = ["off", "on", "adaptive", "mailbox"]
const FPS_CAPS: Array = [0, 30, 60, 75, 90, 120, 144, 165, 240]
const UPSCALERS: Array = ["bilinear", "fsr1", "fsr2"]
const CROSSHAIR_STYLES: Array = ["cross", "dot", "cross_dot", "circle", "circle_dot", "t_shape", "chevron"]
const COLORBLIND_MODES: Array = ["none", "protan", "deutan", "tritan"]
const SUBTITLE_SIZES: Array = ["small", "medium", "large", "huge"]
const SUBTITLE_FONT_PX: Dictionary = {"small": 22, "medium": 28, "large": 36, "huge": 46}
const VOICE_CHATTER: Array = ["off", "rare", "normal"]

## Actions never offered for rebinding (lock-out protection).
const NON_REBINDABLE: Array = [&"pause_menu", &"pause", &"graphics_menu"]
## Actions in the vehicle context may share keys with on-foot actions without conflict.
const VEHICLE_CONTEXT_PREFIX: String = "vehicle_"
const BINDING_SLOTS: int = 3  # 0 = primary KB/M, 1 = secondary KB/M, 2 = gamepad

## Schema: section -> key -> spec {type, default, [min,max], [options], [fields], [max_len]}
const SCHEMA: Dictionary = {
	"audio": {
		"master": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
		"music": {"type": TYPE_FLOAT, "default": 0.6, "min": 0.0, "max": 1.0},
		"sfx": {"type": TYPE_FLOAT, "default": 0.9, "min": 0.0, "max": 1.0},
		"voice": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
		"ui": {"type": TYPE_FLOAT, "default": 0.8, "min": 0.0, "max": 1.0},
		"ambient": {"type": TYPE_FLOAT, "default": 0.7, "min": 0.0, "max": 1.0},
		"music_enabled": {"type": TYPE_BOOL, "default": true},
		"mute_unfocused": {"type": TYPE_BOOL, "default": false},
		"subtitles": {"type": TYPE_BOOL, "default": true},
		"voice_chatter": {"type": TYPE_STRING, "default": "normal", "options": VOICE_CHATTER},
	},
	"video": {
		"window_mode": {"type": TYPE_STRING, "default": "borderless", "options": WINDOW_MODES},
		"resolution": {"type": TYPE_STRING, "default": "native", "options": RESOLUTIONS},
		"vsync": {"type": TYPE_STRING, "default": "on", "options": VSYNC_MODES},
		"fps_cap": {"type": TYPE_INT, "default": 0, "options": FPS_CAPS},
		"preset": {"type": TYPE_STRING, "default": "auto", "max_len": 32},
		"fov": {"type": TYPE_FLOAT, "default": 90.0, "min": 60.0, "max": 120.0},
		"render_scale": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.5, "max": 1.0},
		"upscaler": {"type": TYPE_STRING, "default": "fsr2", "options": UPSCALERS},
		"motion_blur": {"type": TYPE_BOOL, "default": false},
		"brightness": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.5, "max": 1.5},
	},
	"controls": {
		"sens": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.05, "max": 5.0},
		"ads_sens": {"type": TYPE_FLOAT, "default": 0.8, "min": 0.1, "max": 2.0},
		"invert_y": {"type": TYPE_BOOL, "default": false},
		"toggle_ads": {"type": TYPE_BOOL, "default": false},
		"toggle_crouch": {"type": TYPE_BOOL, "default": false},
		"gamepad_sens": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.1, "max": 3.0},
		"stick_deadzone": {"type": TYPE_FLOAT, "default": 0.2, "min": 0.05, "max": 0.6},
		"bindings": {"type": TYPE_DICTIONARY, "default": {}},
	},
	"gameplay": {
		"crosshair": {"type": TYPE_DICTIONARY, "default": {
			"style": "cross", "color": "6cff5a", "size": 10.0, "gap": 4.0, "thickness": 2.0,
			"outline": true, "outline_thickness": 1.0, "opacity": 1.0, "center_dot": false,
		}, "fields": {
			"style": {"type": TYPE_STRING, "default": "cross", "options": CROSSHAIR_STYLES},
			"color": {"type": TYPE_STRING, "default": "6cff5a", "color": true},
			"size": {"type": TYPE_FLOAT, "default": 10.0, "min": 2.0, "max": 40.0},
			"gap": {"type": TYPE_FLOAT, "default": 4.0, "min": 0.0, "max": 30.0},
			"thickness": {"type": TYPE_FLOAT, "default": 2.0, "min": 1.0, "max": 10.0},
			"outline": {"type": TYPE_BOOL, "default": true},
			"outline_thickness": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.5, "max": 4.0},
			"opacity": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.1, "max": 1.0},
			"center_dot": {"type": TYPE_BOOL, "default": false},
		}},
		"hud_scale": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.75, "max": 1.5},
		"damage_numbers": {"type": TYPE_BOOL, "default": true},
		"hit_markers": {"type": TYPE_BOOL, "default": true},
		"skip_intro": {"type": TYPE_BOOL, "default": false},
		"show_fps": {"type": TYPE_BOOL, "default": false},
	},
	"accessibility": {
		"colorblind": {"type": TYPE_STRING, "default": "none", "options": COLORBLIND_MODES},
		"colorblind_strength": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
		"subtitle_size": {"type": TYPE_STRING, "default": "medium", "options": SUBTITLE_SIZES},
		"subtitle_background": {"type": TYPE_BOOL, "default": true},
		"reduce_shake": {"type": TYPE_BOOL, "default": false},
		"high_contrast_hud": {"type": TYPE_BOOL, "default": false},
	},
	"network": {
		"player_name": {"type": TYPE_STRING, "default": "Boilermaker", "max_len": 16, "name": true},
		"last_ip": {"type": TYPE_STRING, "default": "127.0.0.1", "max_len": 64},
		"last_mode": {"type": TYPE_STRING, "default": "short", "options": ["short", "full", "dead"]},
		"last_difficulty": {"type": TYPE_STRING, "default": "normal", "options": ["easy", "normal", "hard"]},
		"last_loadout": {"type": TYPE_DICTIONARY, "default": {}},
	},
}

## Colorblind-safe semantic palettes (HUD/world markers call get_palette_color(role)).
const PALETTES: Dictionary = {
	"none": {"enemy": Color(1.0, 0.25, 0.22), "ally": Color(0.3, 0.85, 1.0), "good": Color(0.35, 0.95, 0.45),
		"bad": Color(1.0, 0.3, 0.25), "warning": Color(1.0, 0.75, 0.2), "crit": Color(1.0, 0.85, 0.15),
		"shield": Color(0.35, 0.7, 1.0), "health": Color(0.4, 0.95, 0.45), "objective": Color(0.81, 0.72, 0.49)},
	"protan": {"enemy": Color(1.0, 0.55, 0.0), "ally": Color(0.2, 0.55, 1.0), "good": Color(0.4, 0.85, 1.0),
		"bad": Color(1.0, 0.6, 0.0), "warning": Color(1.0, 0.9, 0.2), "crit": Color(1.0, 0.4, 0.9),
		"shield": Color(0.3, 0.6, 1.0), "health": Color(0.95, 0.95, 0.95), "objective": Color(1.0, 0.85, 0.35)},
	"deutan": {"enemy": Color(1.0, 0.45, 0.0), "ally": Color(0.15, 0.5, 1.0), "good": Color(0.4, 0.85, 1.0),
		"bad": Color(1.0, 0.5, 0.0), "warning": Color(1.0, 0.9, 0.25), "crit": Color(1.0, 0.4, 0.9),
		"shield": Color(0.3, 0.6, 1.0), "health": Color(0.95, 0.95, 0.95), "objective": Color(1.0, 0.85, 0.35)},
	"tritan": {"enemy": Color(1.0, 0.2, 0.35), "ally": Color(0.1, 0.85, 0.85), "good": Color(0.2, 0.85, 0.8),
		"bad": Color(1.0, 0.15, 0.3), "warning": Color(1.0, 0.45, 0.6), "crit": Color(1.0, 0.6, 0.75),
		"shield": Color(0.2, 0.8, 0.85), "health": Color(0.95, 0.95, 0.95), "objective": Color(1.0, 0.5, 0.6)},
}

const _POST_SHADER_CODE: String = """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform int mode = 0;
uniform float strength = 1.0;
uniform float brightness = 1.0;
vec3 simulate(vec3 c, int m) {
	mat3 rgb2lms = mat3(vec3(17.8824, 3.45565, 0.0299566), vec3(43.5161, 27.1554, 0.184309), vec3(4.11935, 3.86714, 1.46709));
	mat3 lms2rgb = mat3(vec3(0.0809444479, -0.0102485335, -0.000365296938), vec3(-0.130504409, 0.0540193266, -0.00412161469), vec3(0.116721066, -0.113614708, 0.693511405));
	vec3 lms = rgb2lms * c;
	if (m == 1) { lms.x = 2.02344 * lms.y - 2.52581 * lms.z; }
	else if (m == 2) { lms.y = 0.494207 * lms.x + 1.24827 * lms.z; }
	else if (m == 3) { lms.z = -0.395913 * lms.x + 0.801109 * lms.y; }
	return lms2rgb * lms;
}
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	if (mode > 0) {
		vec3 sim = simulate(c, mode);
		vec3 err = c - sim;
		vec3 shift = vec3(0.0, err.r * 0.7 + err.g, err.r * 0.7 + err.b);
		if (mode == 3) { shift = vec3(err.r + err.b * 0.7, err.g + err.b * 0.7, 0.0); }
		c = clamp(c + shift * strength, 0.0, 1.0);
	}
	c = pow(max(c, vec3(0.0)), vec3(1.0 / max(brightness, 0.05)));
	COLOR = vec4(c, 1.0);
}
"""

## Test hooks.
var config_path: String = SETTINGS_PATH
var audio_director_override: Object = null
var autosave: bool = true

var _values: Dictionary = {}           # section(String) -> {key(String) -> Variant}
var _default_bindings: Dictionary = {}  # action(StringName) -> Array[InputEvent]
var _loaded: bool = false
var _save_pending: bool = false
var _save_timer: Timer = null
var _focus_muted: bool = false
var _overlay_layer: CanvasLayer = null
var _post_rect: ColorRect = null
var _post_mat: ShaderMaterial = null
var _fps_label: Label = null
var _menu_layer: CanvasLayer = null
var _menu: Control = null
var _menu_prev_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
var _last_load_report: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer = Timer.new()
	_save_timer.name = "SaveDebounce"
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SEC
	_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.timeout.connect(save_now)
	add_child(_save_timer)
	_build_overlay()
	_bootstrap_inputs()
	load_settings()
	apply_all()
	# Autoloads after us (GraphicsPresetManager, AudioDirector) are not in the tree yet.
	call_deferred(&"_apply_deferred_dependents")


func _exit_tree() -> void:
	if _save_pending:
		save_now()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			if _save_pending:
				save_now()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if bool(get_value("audio", "mute_unfocused")):
				_focus_muted = true
				_apply_audio_bus(&"master")
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if _focus_muted:
				_focus_muted = false
				_apply_audio_bus(&"master")


func _process(_delta: float) -> void:
	if _fps_label != null and _fps_label.visible:
		var fps: float = Engine.get_frames_per_second()
		_fps_label.text = "%d FPS  %.1f ms" % [int(fps), 1000.0 / maxf(1.0, fps)]


# ---------------------------------------------------------------------------
# Core value API
# ---------------------------------------------------------------------------

func get_value(section: Variant, key: Variant, default: Variant = null) -> Variant:
	var s := String(section)
	var k := String(key)
	if _values.has(s) and (_values[s] as Dictionary).has(k):
		var v: Variant = _values[s][k]
		if v is Dictionary or v is Array:
			return v.duplicate(true)
		return v
	if default != null:
		return default
	return get_default(s, k)


func get_default(section: Variant, key: Variant) -> Variant:
	var spec: Dictionary = get_spec(section, key)
	if spec.is_empty():
		return null
	var d: Variant = spec.get("default")
	if d is Dictionary or d is Array:
		return d.duplicate(true)
	return d


func get_spec(section: Variant, key: Variant) -> Dictionary:
	var sec: Dictionary = SCHEMA.get(String(section), {})
	return sec.get(String(key), {})


func get_sections() -> Array:
	return SCHEMA.keys()


func get_section_keys(section: Variant) -> Array:
	return (SCHEMA.get(String(section), {}) as Dictionary).keys()


## Validates, stores, applies, (debounced) saves and emits. Returns true if the value changed.
## persist=false applies + emits without queuing a save (live slider drags / previews). NOTE: such
## values WILL be written by the next save of any key (or menu close); a caller that cancels a
## preview must restore the old value itself with set_value(old).
## bindings_changed(&"") means "all actions changed".
func set_value(section: Variant, key: Variant, value: Variant, persist: bool = true) -> bool:
	var s := String(section)
	var k := String(key)
	var spec: Dictionary = get_spec(s, k)
	if spec.is_empty():
		push_warning("Settings: unknown key %s/%s (stored unvalidated)" % [s, k])
	if s == "controls" and k == "bindings":
		var b: Dictionary = _validate_bindings_dict(value)
		if not _values.has(s):
			_values[s] = {}
		var prev: Variant = _values[s].get(k)
		if prev is Dictionary and prev == b:
			return false
		_values[s][k] = b
		_apply_all_bindings()
		if persist:
			_queue_save()
		else:
			_dirty_unsaved = true
		_emit_changed(s, k, b.duplicate(true))
		return true
	var clean: Variant = validate_value(s, k, value) if not spec.is_empty() else value
	if not _values.has(s):
		_values[s] = {}
	var old: Variant = _values[s].get(k)
	if old != null and typeof(old) == typeof(clean) and old == clean:
		if persist and _save_pending == false and _dirty_unsaved:
			_queue_save()
		return false
	_values[s][k] = clean
	_apply_key(s, k)
	if persist:
		_queue_save()
	else:
		_dirty_unsaved = true
	_emit_changed(s, k, clean)
	return true

var _dirty_unsaved: bool = false


## Convenience for nested dictionaries (e.g. crosshair.color).
func set_subvalue(section: Variant, key: Variant, field: String, value: Variant, persist: bool = true) -> bool:
	var d: Variant = get_value(section, key)
	if not (d is Dictionary):
		d = {}
	d[field] = value
	return set_value(section, key, d, persist)


func reset_key(section: Variant, key: Variant, persist: bool = true) -> void:
	set_value(section, key, get_default(section, key), persist)


func reset_section(section: Variant) -> void:
	var s := String(section)
	for k: Variant in get_section_keys(s):
		if s == "controls" and String(k) == "bindings":
			reset_bindings()
			continue
		# Music on/off is a deliberate player choice (the original "music is always on"
		# complaint): "Reset Audio" restores volumes but never turns music back on.
		if s == "audio" and String(k) == "music_enabled":
			continue
		reset_key(s, k, true)


func reset_all() -> void:
	for s: Variant in get_sections():
		reset_section(s)
	save_now()


func validate_value(section: Variant, key: Variant, value: Variant) -> Variant:
	var spec: Dictionary = get_spec(section, key)
	if spec.is_empty():
		return value
	if String(section) == "controls" and String(key) == "bindings":
		return _validate_bindings_dict(value)
	return _validate_with_spec(spec, value)


func _validate_with_spec(spec: Dictionary, value: Variant) -> Variant:
	var t: int = int(spec.get("type", TYPE_NIL))
	var d: Variant = spec.get("default")
	match t:
		TYPE_FLOAT:
			var f: float
			if value is float or value is int:
				f = float(value)
			elif value is String and (value as String).is_valid_float():
				f = (value as String).to_float()
			else:
				return d
			if is_nan(f) or is_inf(f):
				return d
			if spec.has("min"):
				f = maxf(f, float(spec["min"]))
			if spec.has("max"):
				f = minf(f, float(spec["max"]))
			return f
		TYPE_INT:
			var i: int
			if value is int or value is float:
				i = int(value)
			elif value is String and (value as String).is_valid_int():
				i = (value as String).to_int()
			else:
				return d
			if spec.has("options"):
				var opts: Array = spec["options"]
				if not opts.has(i):
					var best: int = int(d)
					var best_dist: int = 1 << 30
					for o: Variant in opts:
						var dist: int = absi(int(o) - i)
						if dist < best_dist:
							best_dist = dist
							best = int(o)
					return best
			if spec.has("min"):
				i = maxi(i, int(spec["min"]))
			if spec.has("max"):
				i = mini(i, int(spec["max"]))
			return i
		TYPE_BOOL:
			if value is bool:
				return value
			if value is int or value is float:
				return value != 0
			if value is String:
				var lower: String = (value as String).to_lower()
				if lower in ["true", "on", "yes", "1"]:
					return true
				if lower in ["false", "off", "no", "0"]:
					return false
			return d
		TYPE_STRING:
			if value is StringName:
				value = String(value)
			if not (value is String):
				return d
			var str_v: String = value
			if spec.has("options"):
				return str_v if (spec["options"] as Array).has(str_v) else d
			if bool(spec.get("color", false)):
				var hex: String = str_v.strip_edges().trim_prefix("#")
				return hex.to_lower() if (not hex.is_empty() and Color.html_is_valid(hex)) else d
			if bool(spec.get("name", false)):
				str_v = sanitize_player_name(str_v)
				return str_v if not str_v.is_empty() else d
			var max_len: int = int(spec.get("max_len", 256))
			return str_v.strip_edges().substr(0, max_len)
		TYPE_DICTIONARY:
			var src: Dictionary = value if value is Dictionary else {}
			if not spec.has("fields"):
				return src.duplicate(true)
			var out: Dictionary = {}
			var fields: Dictionary = spec["fields"]
			for fk: Variant in fields.keys():
				var fspec: Dictionary = fields[fk]
				out[fk] = _validate_with_spec(fspec, src.get(fk, fspec.get("default")))
			return out
	return value


static func sanitize_player_name(raw: String) -> String:
	var out := ""
	for i: int in raw.length():
		var ch: String = raw[i]
		var code: int = ch.unicode_at(0)
		if code < 32 or code == 127:
			continue
		if ch in ["[", "]", "{", "}", "<", ">", "\\", "\"", "|"]:
			continue
		out += ch
	out = out.strip_edges()
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.substr(0, 16).strip_edges()


# ---------------------------------------------------------------------------
# Persistence & migration
# ---------------------------------------------------------------------------

## Loads (or creates) the config. Returns a report {created, migrated_from, fixed:[...], corrupt}.
## Does NOT apply; call apply_all() afterwards (boot does).
func load_settings(path: String = "") -> Dictionary:
	if not path.is_empty():
		config_path = path
	var report: Dictionary = {"created": false, "migrated_from": -1, "fixed": [], "corrupt": false}
	_values.clear()
	for s: Variant in SCHEMA.keys():
		_values[s] = {}
		for k: Variant in (SCHEMA[s] as Dictionary).keys():
			_values[s][k] = get_default(s, k)
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(config_path):
		report["created"] = true
		_loaded = true
		_last_load_report = report
		if autosave:
			save_now()
		return report
	var err: int = cfg.load(config_path)
	if err != OK:
		push_warning("Settings: %s unreadable (err %d); backed up to .corrupt, using defaults" % [config_path, err])
		report["corrupt"] = true
		_backup_corrupt_file()
		_loaded = true
		_last_load_report = report
		if autosave:
			save_now()
		return report
	var version: int = int(cfg.get_value("meta", "version", 0))
	if version < SCHEMA_VERSION:
		report["migrated_from"] = version
		_migrate(cfg, version)
	for s: String in cfg.get_sections():
		if s == "meta":
			continue
		if not _values.has(s):
			_values[s] = {}
		for k: String in cfg.get_section_keys(s):
			var raw: Variant = cfg.get_value(s, k)
			if get_spec(s, k).is_empty():
				_values[s][k] = raw  # unknown/forward key: keep untouched
				continue
			var clean: Variant = validate_value(s, k, raw)
			if typeof(clean) != typeof(raw) or clean != raw:
				(report["fixed"] as Array).append("%s/%s" % [s, k])
			_values[s][k] = clean
	_loaded = true
	_last_load_report = report
	if autosave and (int(report["migrated_from"]) >= 0 or not (report["fixed"] as Array).is_empty()):
		save_now()
	return report


func get_last_load_report() -> Dictionary:
	return _last_load_report.duplicate(true)


func save_now() -> int:
	_save_pending = false
	_dirty_unsaved = false
	if _save_timer != null and is_instance_valid(_save_timer):
		_save_timer.stop()
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", SCHEMA_VERSION)
	cfg.set_value("meta", "saved_unix", int(Time.get_unix_time_from_system()))
	for s: Variant in _values.keys():
		var sec: Dictionary = _values[s]
		for k: Variant in sec.keys():
			cfg.set_value(String(s), String(k), sec[k])
	var dir: String = config_path.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	# Atomic-ish write: tmp then rename, so a crash mid-write never corrupts settings.
	var tmp: String = config_path + ".tmp"
	var err: int = cfg.save(tmp)
	if err != OK:
		push_warning("Settings: save failed (%d) for %s" % [err, tmp])
		return err
	if FileAccess.file_exists(config_path):
		DirAccess.remove_absolute(config_path)
	err = DirAccess.rename_absolute(tmp, config_path)
	if err != OK:
		err = cfg.save(config_path)
	return err


func has_unsaved_changes() -> bool:
	return _save_pending or _dirty_unsaved


func _queue_save() -> void:
	if not autosave:
		return
	_save_pending = true
	if _save_timer != null and is_instance_valid(_save_timer) and _save_timer.is_inside_tree():
		_save_timer.start()
	else:
		save_now()


func _backup_corrupt_file() -> void:
	var bak: String = config_path + ".corrupt"
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(bak)
	DirAccess.rename_absolute(config_path, bak)


func _migrate(cfg: ConfigFile, from_version: int) -> void:
	if from_version < 1:
		# v0 (pre-schema prototypes): percentages 0-100, "_volume" suffixes, fullscreen bool.
		var renames: Dictionary = {
			"audio/master_volume": "audio/master", "audio/music_volume": "audio/music",
			"audio/sfx_volume": "audio/sfx", "audio/voice_volume": "audio/voice",
			"controls/mouse_sensitivity": "controls/sens", "video/field_of_view": "video/fov",
			"video/graphics_preset": "video/preset", "network/name": "network/player_name",
		}
		for old_path: String in renames.keys():
			var a: PackedStringArray = old_path.split("/")
			var b: PackedStringArray = String(renames[old_path]).split("/")
			if cfg.has_section_key(a[0], a[1]):
				if not cfg.has_section_key(b[0], b[1]):
					cfg.set_value(b[0], b[1], cfg.get_value(a[0], a[1]))
				cfg.erase_section_key(a[0], a[1])
		for bus_key: Variant in AUDIO_BUS_KEYS.keys():
			if not cfg.has_section_key("audio", String(bus_key)):
				continue
			var v: Variant = cfg.get_value("audio", String(bus_key))
			if (v is float or v is int) and float(v) > 1.0:
				cfg.set_value("audio", String(bus_key), float(v) / 100.0)
		if cfg.has_section_key("video", "fullscreen"):
			cfg.set_value("video", "window_mode", "borderless" if bool(cfg.get_value("video", "fullscreen")) else "windowed")
			cfg.erase_section_key("video", "fullscreen")
	if from_version < 2:
		# v1 -> v2: window_mode "fullscreen" renamed "borderless"; vsync bool -> enum.
		if cfg.has_section_key("video", "window_mode"):
			var wm: Variant = cfg.get_value("video", "window_mode")
			if wm is String and wm == "fullscreen":
				cfg.set_value("video", "window_mode", "borderless")
		if cfg.has_section_key("video", "vsync"):
			var vs: Variant = cfg.get_value("video", "vsync")
			if vs is bool:
				cfg.set_value("video", "vsync", "on" if vs else "off")
	cfg.set_value("meta", "version", SCHEMA_VERSION)


# ---------------------------------------------------------------------------
# Apply
# ---------------------------------------------------------------------------

func apply_all() -> void:
	for bus_key: Variant in AUDIO_BUS_KEYS.keys():
		_apply_audio_bus(bus_key)
	_apply_music_enabled()
	_apply_video_display()
	_apply_render_scale()
	_apply_post_filter()
	_apply_fps_counter()
	_apply_all_bindings()


func _apply_deferred_dependents() -> void:
	apply_audio()
	_apply_preset()
	_apply_render_scale()
	var eb: Node = get_node_or_null(^"/root/EventBus")
	if eb != null and eb.has_signal(&"graphics_preset_changed"):
		var cb := Callable(self, &"_on_graphics_preset_changed")
		if not eb.is_connected(&"graphics_preset_changed", cb):
			eb.connect(&"graphics_preset_changed", cb)


func _on_graphics_preset_changed(_preset_name: Variant = null) -> void:
	# Presets rewrite viewport scaling; re-assert the player's render scale/upscaler.
	_apply_render_scale()


func _apply_key(s: String, k: String) -> void:
	match s:
		"audio":
			if AUDIO_BUS_KEYS.has(StringName(k)):
				_apply_audio_bus(StringName(k))
			elif k == "music_enabled":
				_apply_music_enabled()
			elif k == "mute_unfocused":
				if not bool(get_value("audio", "mute_unfocused")):
					_focus_muted = false
				_apply_audio_bus(&"master")
		"video":
			match k:
				"window_mode", "resolution", "vsync", "fps_cap":
					_apply_video_display()
				"preset":
					_apply_preset()
					_apply_render_scale()
				"render_scale", "upscaler":
					_apply_render_scale()
				"brightness":
					_apply_post_filter()
		"accessibility":
			if k == "colorblind" or k == "colorblind_strength":
				_apply_post_filter()
		"gameplay":
			if k == "show_fps":
				_apply_fps_counter()


static func linear_to_bus_db(v: float) -> float:
	if v <= 0.0001:
		return -80.0
	return linear_to_db(v)


func get_bus_index(bus_key: StringName) -> int:
	var bus_name: StringName = AUDIO_BUS_KEYS.get(bus_key, bus_key)
	return AudioServer.get_bus_index(bus_name)


func _apply_audio_bus(bus_key: StringName) -> void:
	var idx: int = get_bus_index(bus_key)
	if idx < 0:
		return  # Bus not created yet (Audio team); AudioDirector should call apply_audio() after creating buses.
	var v: float = float(get_value("audio", String(bus_key)))
	AudioServer.set_bus_volume_db(idx, linear_to_bus_db(v))
	var mute: bool = v <= 0.0001
	if bus_key == &"master" and _focus_muted:
		mute = true
	if bus_key == &"music" and not bool(get_value("audio", "music_enabled")):
		mute = true
	AudioServer.set_bus_mute(idx, mute)


## Public: AudioDirector should call this after it creates/loads the buses.
func apply_audio() -> void:
	for bus_key: Variant in AUDIO_BUS_KEYS.keys():
		_apply_audio_bus(bus_key)
	_apply_music_enabled()


func _audio_director() -> Object:
	if audio_director_override != null:
		return audio_director_override
	return get_node_or_null(^"/root/AudioDirector")


var _in_music_apply: bool = false

func _apply_music_enabled() -> void:
	var on: bool = bool(get_value("audio", "music_enabled"))
	_apply_audio_bus(&"music")
	if _in_music_apply:
		return  # AudioDirector called back into apply_audio()/set_value during our call.
	_in_music_apply = true
	var ad: Object = _audio_director()
	if ad != null and ad.has_method(&"set_music_enabled"):
		ad.call(&"set_music_enabled", on)
	_in_music_apply = false
	# Legacy procedural backend: never let it play music behind the player's back.
	if not on and audio_director_override == null:
		var synth: Node = get_node_or_null(^"/root/AudioSynthesizer")
		if synth != null:
			if synth.has_method(&"set_music_enabled"):
				synth.call(&"set_music_enabled", false)
			elif synth.has_method(&"stop_music"):
				synth.call(&"stop_music")


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _apply_video_display() -> void:
	Engine.max_fps = int(get_value("video", "fps_cap"))
	if _is_headless():
		return
	var vs: String = String(get_value("video", "vsync"))
	var vs_mode: int = DisplayServer.VSYNC_ENABLED
	match vs:
		"off": vs_mode = DisplayServer.VSYNC_DISABLED
		"adaptive": vs_mode = DisplayServer.VSYNC_ADAPTIVE
		"mailbox": vs_mode = DisplayServer.VSYNC_MAILBOX
	if DisplayServer.window_get_vsync_mode() != vs_mode:
		DisplayServer.window_set_vsync_mode(vs_mode)
	var wm: String = String(get_value("video", "window_mode"))
	var target_mode: int = DisplayServer.WINDOW_MODE_WINDOWED
	match wm:
		"borderless": target_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		"exclusive": target_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var cur_mode: int = DisplayServer.window_get_mode()
	var cur_is_windowed: bool = cur_mode == DisplayServer.WINDOW_MODE_WINDOWED or cur_mode == DisplayServer.WINDOW_MODE_MAXIMIZED
	if not (target_mode == DisplayServer.WINDOW_MODE_WINDOWED and cur_is_windowed) and cur_mode != target_mode:
		DisplayServer.window_set_mode(target_mode)
	if target_mode == DisplayServer.WINDOW_MODE_WINDOWED:
		var res: Vector2i = get_resolution_size()
		if res != Vector2i.ZERO:
			var screen: int = DisplayServer.window_get_current_screen()
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
			res.x = mini(res.x, usable.size.x)
			res.y = mini(res.y, usable.size.y)
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			if DisplayServer.window_get_size() != res:
				DisplayServer.window_set_size(res)
				DisplayServer.window_set_position(usable.position + (usable.size - res) / 2)


## Parsed `video.resolution` (Vector2i.ZERO for "native").
func get_resolution_size() -> Vector2i:
	var r: String = String(get_value("video", "resolution"))
	var parts: PackedStringArray = r.split("x")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	return Vector2i(parts[0].to_int(), parts[1].to_int())


func _graphics_preset_manager() -> Node:
	return get_node_or_null(^"/root/GraphicsPresetManager")


func _apply_preset() -> void:
	var gpm: Node = _graphics_preset_manager()
	if gpm == null or not gpm.has_method(&"set_preset"):
		return
	var p: String = String(get_value("video", "preset"))
	var target: StringName
	if p == "auto" or p.is_empty():
		if not gpm.has_method(&"detect_recommended_preset_name"):
			return
		target = gpm.call(&"detect_recommended_preset_name")
	else:
		target = StringName(p)
	var cur: Variant = gpm.get(&"current_preset_name")
	if cur != null and StringName(str(cur)) == target:
		return
	var ok: Variant = gpm.call(&"set_preset", target)
	if ok is bool and not ok:
		push_warning("Settings: unknown graphics preset '%s'" % String(target))


func _apply_render_scale() -> void:
	if _is_headless() or not is_inside_tree():
		return
	var vp: Viewport = get_tree().root
	if vp == null:
		return
	var scale: float = float(get_value("video", "render_scale"))
	var up: String = String(get_value("video", "upscaler"))
	var mode: int = Viewport.SCALING_3D_MODE_BILINEAR
	if scale < 0.999:
		match up:
			"fsr1": mode = Viewport.SCALING_3D_MODE_FSR
			"fsr2": mode = Viewport.SCALING_3D_MODE_FSR2
	vp.scaling_3d_mode = mode
	vp.scaling_3d_scale = scale


# ---------------------------------------------------------------------------
# Overlay (post filter + FPS counter) and menu hosting
# ---------------------------------------------------------------------------

func _build_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "SettingsOverlay"
	_overlay_layer.layer = 126
	_overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_overlay_layer)
	var shader := Shader.new()
	shader.code = _POST_SHADER_CODE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = shader
	_post_rect = ColorRect.new()
	_post_rect.name = "AccessibilityPostFilter"
	_post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_rect.material = _post_mat
	_post_rect.visible = false
	_overlay_layer.add_child(_post_rect)
	_fps_label = Label.new()
	_fps_label.name = "FpsCounter"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.offset_left = -260.0
	_fps_label.offset_right = -12.0
	_fps_label.offset_top = 8.0
	_fps_label.offset_bottom = 36.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_font_size_override(&"font_size", 18)
	_fps_label.add_theme_color_override(&"font_color", Color(0.85, 1.0, 0.85))
	_fps_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_fps_label.add_theme_constant_override(&"outline_size", 4)
	_fps_label.visible = false
	_overlay_layer.add_child(_fps_label)
	# Self-hosted menus sit BELOW the post filter so colorblind/brightness previews affect the menu too.
	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "SettingsMenuLayer"
	_menu_layer.layer = 120
	_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_menu_layer)


func _apply_post_filter() -> void:
	if _post_mat == null:
		return
	var cb: String = String(get_value("accessibility", "colorblind"))
	var mode: int = maxi(0, COLORBLIND_MODES.find(cb))
	var strength: float = float(get_value("accessibility", "colorblind_strength"))
	var bright: float = float(get_value("video", "brightness"))
	_post_mat.set_shader_parameter(&"mode", mode)
	_post_mat.set_shader_parameter(&"strength", strength)
	_post_mat.set_shader_parameter(&"brightness", bright)
	_post_rect.visible = (mode > 0 and strength > 0.001) or absf(bright - 1.0) > 0.005


func get_post_filter_state() -> Dictionary:
	return {
		"visible": _post_rect != null and _post_rect.visible,
		"mode": _post_mat.get_shader_parameter(&"mode") if _post_mat != null else 0,
		"strength": _post_mat.get_shader_parameter(&"strength") if _post_mat != null else 1.0,
		"brightness": _post_mat.get_shader_parameter(&"brightness") if _post_mat != null else 1.0,
	}


func _apply_fps_counter() -> void:
	if _fps_label == null:
		return
	var on: bool = bool(get_value("gameplay", "show_fps"))
	_fps_label.visible = on
	set_process(on)


## Opens the settings panel. `parent` may be a Control/CanvasLayer (front-end, pause menu);
## null (or a non-UI node) => hosted on Settings' own CanvasLayer. Never pauses the tree.
func open_menu(parent: Node = null) -> Control:
	if is_instance_valid(_menu):
		_menu.show()
		if _menu.has_method(&"focus_first"):
			_menu.call_deferred(&"focus_first")
		return _menu
	var scene: PackedScene = load(MENU_SCENE_PATH) as PackedScene
	if scene == null:
		push_error("Settings: cannot load %s" % MENU_SCENE_PATH)
		return null
	var menu: Control = scene.instantiate() as Control
	if menu == null:
		return null
	var host: Node = parent
	if host == null or not is_instance_valid(host) or not (host is Control or host is CanvasLayer or host is Window):
		# Self-hosted: move our layer to be the LAST child of root so the menu's _input runs
		# before any scene handler (Godot dispatches _input in reverse tree order).
		var root: Window = get_tree().root
		if _menu_layer.get_parent() != root:
			_menu_layer.get_parent().remove_child(_menu_layer)
			root.add_child(_menu_layer)
		else:
			root.move_child(_menu_layer, root.get_child_count() - 1)
		host = _menu_layer
		# Scenes loaded while the menu is open would otherwise get input before it.
		if not root.child_entered_tree.is_connected(_on_root_child_entered):
			root.child_entered_tree.connect(_on_root_child_entered)
	_menu = menu
	_menu_prev_mouse_mode = Input.mouse_mode
	_menu_prev_scene = weakref(get_tree().current_scene)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	menu.add_to_group(&"modal_ui")
	menu.add_to_group(&"settings_menu")
	menu.tree_exited.connect(_on_menu_tree_exited.bind(menu), CONNECT_ONE_SHOT)
	host.add_child(menu)
	menu_opened.emit(menu)
	return menu


func close_menu() -> void:
	if is_instance_valid(_menu):
		if _menu.has_method(&"close"):
			_menu.call(&"close")
		else:
			_menu.queue_free()


func is_menu_open() -> bool:
	return is_instance_valid(_menu) and _menu.is_inside_tree() and _menu.visible


func get_menu() -> Control:
	return _menu if is_instance_valid(_menu) else null


func _on_root_child_entered(node: Node) -> void:
	if node == _menu_layer or not is_instance_valid(_menu) or _menu.get_parent() != _menu_layer:
		return
	call_deferred(&"_keep_menu_layer_last")


func _keep_menu_layer_last() -> void:
	var root: Window = get_tree().root if get_tree() != null else null
	if root != null and is_instance_valid(_menu_layer) and _menu_layer.get_parent() == root:
		root.move_child(_menu_layer, root.get_child_count() - 1)


func _on_menu_tree_exited(menu: Control) -> void:
	if menu != _menu:
		return
	_menu = null
	if has_unsaved_changes():
		save_now()
	# Only restore the pre-menu mouse mode if we're still in the same scene (a self-hosted
	# menu survives scene changes; don't re-capture the cursor on the title screen).
	var cur: Node = get_tree().current_scene if get_tree() != null else null
	if cur == _menu_prev_scene.get_ref():
		Input.mouse_mode = _menu_prev_mouse_mode as Input.MouseMode
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_closed.emit()

var _menu_prev_scene: WeakRef = weakref(null)


# ---------------------------------------------------------------------------
# Input bindings
# ---------------------------------------------------------------------------

func _input_bootstrap() -> GDScript:
	return load(INPUT_BOOTSTRAP_PATH) as GDScript


func _bootstrap_inputs() -> void:
	var ib: GDScript = _input_bootstrap()
	if ib != null:
		ib.call(&"ensure_actions")
	_snapshot_default_bindings()


func _snapshot_default_bindings() -> void:
	_default_bindings.clear()
	refresh_action_defaults()


## Call if another system adds actions after boot so they get defaults + rebinding.
func refresh_action_defaults() -> void:
	var newly: Array[StringName] = []
	for a: StringName in InputMap.get_actions():
		if String(a).begins_with("ui_") or _default_bindings.has(a):
			continue
		var evs: Array = []
		for ev: InputEvent in InputMap.action_get_events(a):
			evs.append(ev.duplicate())
		_default_bindings[a] = evs
		newly.append(a)
	if not _bindings_booted or newly.is_empty():
		return
	# Actions registered after boot: apply any saved override now.
	var overrides: Variant = (_values.get("controls", {}) as Dictionary).get("bindings", {})
	if overrides is Dictionary:
		for a2: StringName in newly:
			if (overrides as Dictionary).has(String(a2)) and not NON_REBINDABLE.has(a2):
				_apply_override(a2, (overrides as Dictionary)[String(a2)])

var _bindings_booted: bool = false


func _apply_override(sa2: StringName, raw: Variant) -> void:
	var ser: Array = raw if raw is Array else []
	var slots: Array = [null, null, null]
	for i: int in mini(ser.size(), BINDING_SLOTS):
		if ser[i] is Dictionary and not (ser[i] as Dictionary).is_empty():
			slots[i] = dict_to_event(ser[i])
	InputMap.action_erase_events(sa2)
	for ev2: Variant in slots:
		if ev2 != null:
			InputMap.action_add_event(sa2, ev2)
	_mark_user_bound(sa2, true)


func get_rebindable_actions() -> Array[StringName]:
	refresh_action_defaults()
	var out: Array[StringName] = []
	var ib: GDScript = _input_bootstrap()
	var ordered: Array = []
	if ib != null:
		var ab: Variant = ib.get(&"ACTION_BINDINGS")
		if ab is Dictionary:
			ordered = (ab as Dictionary).keys()
	for a: Variant in ordered:
		var sa := StringName(a)
		if InputMap.has_action(sa) and not NON_REBINDABLE.has(sa) and not out.has(sa):
			out.append(sa)
	var extra: Array[StringName] = []
	for a: StringName in InputMap.get_actions():
		if String(a).begins_with("ui_") or NON_REBINDABLE.has(a) or out.has(a):
			continue
		extra.append(a)
	extra.sort()
	out.append_array(extra)
	return out


static func is_gamepad_event(ev: InputEvent) -> bool:
	return ev is InputEventJoypadButton or ev is InputEventJoypadMotion


func _slots_from_events(events: Array) -> Array:
	var slots: Array = [null, null, null]
	var kbm_i: int = 0
	for ev: Variant in events:
		if not (ev is InputEvent):
			continue
		if is_gamepad_event(ev):
			if slots[2] == null:
				slots[2] = ev
		elif kbm_i < 2:
			slots[kbm_i] = ev
			kbm_i += 1
	return slots


## [primary KB/M, secondary KB/M, gamepad]; empty slots are null.
func get_binding_slots(action: StringName) -> Array:
	if not InputMap.has_action(action):
		return [null, null, null]
	return _slots_from_events(InputMap.action_get_events(action))


func get_default_binding_slots(action: StringName) -> Array:
	return _slots_from_events(_default_bindings.get(action, []))


## Assigns `ev` (or null to clear) to a slot. With `steal`, removes the same input from
## conflicting actions first. Saves + emits. Returns the actions that conflicted.
func set_binding_slot(action: StringName, slot: int, ev: InputEvent, steal: bool = false) -> Array[StringName]:
	var conflicts: Array[StringName] = []
	if not InputMap.has_action(action) or slot < 0 or slot >= BINDING_SLOTS or NON_REBINDABLE.has(action):
		return conflicts
	if ev != null:
		ev = normalize_event(ev)
		conflicts = find_conflicts(action, ev)
		if steal:
			for other: StringName in conflicts:
				var oslots: Array = get_binding_slots(other)
				for i: int in oslots.size():
					if oslots[i] != null and events_match(oslots[i], ev):
						oslots[i] = null
				_write_action_slots(other, oslots)
				bindings_changed.emit(other)
	var slots: Array = get_binding_slots(action)
	if ev != null:
		for i: int in slots.size():
			if i != slot and slots[i] != null and events_match(slots[i], ev):
				slots[i] = null
	slots[slot] = ev
	_write_action_slots(action, slots)
	_store_bindings_and_emit()
	bindings_changed.emit(action)
	return conflicts


func _write_action_slots(action: StringName, slots: Array) -> void:
	InputMap.action_erase_events(action)
	for ev: Variant in slots:
		if ev != null:
			InputMap.action_add_event(action, ev)
	_mark_user_bound(action, not _slots_equal(slots, get_default_binding_slots(action)))


func _mark_user_bound(action: StringName, bound: bool) -> void:
	var ib: GDScript = _input_bootstrap()
	if ib == null:
		return
	var d: Variant = ib.get(&"user_bound_actions")
	if not (d is Dictionary):
		return
	if bound:
		(d as Dictionary)[action] = true
	else:
		(d as Dictionary).erase(action)


func _slots_equal(a: Array, b: Array) -> bool:
	for i: int in BINDING_SLOTS:
		var x: Variant = a[i] if i < a.size() else null
		var y: Variant = b[i] if i < b.size() else null
		if x == null and y == null:
			continue
		if x == null or y == null or not events_match(x, y):
			return false
	return true


func _store_bindings_and_emit(keep_orphans: bool = true) -> void:
	var overrides: Dictionary = {}
	if keep_orphans:
		# Keep saved overrides for actions not registered (yet) so a late-registered
		# action still gets its binding and rebinding something else doesn't drop it.
		var prev: Variant = (_values.get("controls", {}) as Dictionary).get("bindings", {})
		if prev is Dictionary:
			for pa: Variant in (prev as Dictionary).keys():
				if not InputMap.has_action(StringName(pa)):
					overrides[String(pa)] = (prev as Dictionary)[pa]
	for a: StringName in get_rebindable_actions():
		var slots: Array = get_binding_slots(a)
		if _slots_equal(slots, get_default_binding_slots(a)):
			continue
		var ser: Array = []
		for ev: Variant in slots:
			ser.append(event_to_dict(ev) if ev != null else {})
		overrides[String(a)] = ser
	if not _values.has("controls"):
		_values["controls"] = {}
	_values["controls"]["bindings"] = overrides
	_queue_save()
	_emit_changed("controls", "bindings", overrides.duplicate(true))


func reset_bindings(action: StringName = &"") -> void:
	var targets: Array[StringName] = []
	if action == &"":
		targets = get_rebindable_actions()
	else:
		targets.append(action)
	for a: StringName in targets:
		if not InputMap.has_action(a):
			continue
		InputMap.action_erase_events(a)
		for ev: Variant in _default_bindings.get(a, []):
			InputMap.action_add_event(a, (ev as InputEvent).duplicate())
		_mark_user_bound(a, false)
	_store_bindings_and_emit(action != &"")
	bindings_changed.emit(action)


func _apply_all_bindings() -> void:
	var overrides: Dictionary = get_value("controls", "bindings", {})
	for a: Variant in _default_bindings.keys():
		var sa := StringName(a)
		if not InputMap.has_action(sa) or overrides.has(String(sa)) or NON_REBINDABLE.has(sa):
			continue
		var ib: GDScript = _input_bootstrap()
		var was_bound: bool = false
		if ib != null and ib.get(&"user_bound_actions") is Dictionary:
			was_bound = (ib.get(&"user_bound_actions") as Dictionary).has(sa)
		if not was_bound:
			continue
		InputMap.action_erase_events(sa)
		for ev: Variant in _default_bindings[a]:
			InputMap.action_add_event(sa, (ev as InputEvent).duplicate())
		_mark_user_bound(sa, false)
	for a: Variant in overrides.keys():
		var sa2 := StringName(a)
		if not InputMap.has_action(sa2) or NON_REBINDABLE.has(sa2):
			continue
		_apply_override(sa2, overrides[a])
	_bindings_booted = true


func _validate_bindings_dict(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (value is Dictionary):
		return out
	for a: Variant in (value as Dictionary).keys():
		var arr: Variant = value[a]
		if not (arr is Array):
			continue
		var clean: Array = []
		for i: int in mini((arr as Array).size(), BINDING_SLOTS):
			var d: Variant = arr[i]
			if d is Dictionary and dict_to_event(d) != null:
				clean.append((d as Dictionary).duplicate())
			else:
				clean.append({})
		while clean.size() < BINDING_SLOTS:
			clean.append({})
		out[String(a)] = clean
	return out


## Actions (overlapping context) already using `ev`, excluding `action` itself.
func find_conflicts(action: StringName, ev: InputEvent) -> Array[StringName]:
	var out: Array[StringName] = []
	if ev == null:
		return out
	for other: StringName in get_rebindable_actions():
		if other == action or not contexts_overlap(action, other):
			continue
		for oev: InputEvent in InputMap.action_get_events(other):
			if events_match(oev, ev):
				out.append(other)
				break
	return out


static func get_action_context(action: StringName) -> StringName:
	var s := String(action)
	# vehicle_enter_exit is pressed on foot AND in the vehicle.
	if s == "vehicle_enter_exit":
		return &"global"
	if s.begins_with(VEHICLE_CONTEXT_PREFIX):
		return &"vehicle"
	if s in ["map_toggle", "pause", "pause_menu", "graphics_menu", "radio_toggle", "scoreboard", "push_to_talk", "chat", "ping"]:
		return &"global"
	return &"foot"


static func contexts_overlap(a: StringName, b: StringName) -> bool:
	var ca: StringName = get_action_context(a)
	var cb: StringName = get_action_context(b)
	return ca == cb or ca == &"global" or cb == &"global"


static func normalize_event(ev: InputEvent) -> InputEvent:
	if ev is InputEventKey:
		var k := InputEventKey.new()
		var src: InputEventKey = ev
		k.physical_keycode = src.physical_keycode if src.physical_keycode != KEY_NONE else src.keycode
		k.device = -1
		return k
	if ev is InputEventMouseButton:
		var m := InputEventMouseButton.new()
		m.button_index = (ev as InputEventMouseButton).button_index
		m.device = -1
		m.factor = 1.0
		return m
	if ev is InputEventJoypadButton:
		var j := InputEventJoypadButton.new()
		j.button_index = (ev as InputEventJoypadButton).button_index
		j.device = -1
		return j
	if ev is InputEventJoypadMotion:
		var jm := InputEventJoypadMotion.new()
		jm.axis = (ev as InputEventJoypadMotion).axis
		jm.axis_value = 1.0 if (ev as InputEventJoypadMotion).axis_value >= 0.0 else -1.0
		jm.device = -1
		return jm
	return ev.duplicate()


static func _key_code(ev: InputEventKey) -> int:
	return int(ev.physical_keycode) if ev.physical_keycode != KEY_NONE else int(ev.keycode)


static func events_match(a: InputEvent, b: InputEvent) -> bool:
	if a == null or b == null:
		return false
	if a is InputEventKey and b is InputEventKey:
		return _key_code(a) == _key_code(b)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return (a as InputEventJoypadButton).button_index == (b as InputEventJoypadButton).button_index
	if a is InputEventJoypadMotion and b is InputEventJoypadMotion:
		var ma: InputEventJoypadMotion = a
		var mb: InputEventJoypadMotion = b
		return ma.axis == mb.axis and signf(ma.axis_value) == signf(mb.axis_value)
	return false


static func event_to_dict(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		return {"t": "key", "code": _key_code(ev)}
	if ev is InputEventMouseButton:
		return {"t": "mouse", "button": int((ev as InputEventMouseButton).button_index)}
	if ev is InputEventJoypadButton:
		return {"t": "joy_button", "button": int((ev as InputEventJoypadButton).button_index)}
	if ev is InputEventJoypadMotion:
		return {"t": "joy_axis", "axis": int((ev as InputEventJoypadMotion).axis),
			"dir": 1 if (ev as InputEventJoypadMotion).axis_value >= 0.0 else -1}
	return {}


static func dict_to_event(d: Dictionary) -> InputEvent:
	match String(d.get("t", "")):
		"key":
			var code: int = int(d.get("code", 0))
			# Modifier/garbage bits (event_to_dict never writes masks) or an unnamed code -> reject.
			if code <= 0 or (code & ~int(KEY_CODE_MASK)) != 0:
				return null
			var kname: String = OS.get_keycode_string(code as Key)
			if kname.is_empty() or kname == "Unknown" or kname.contains(char(0xFFFD)):
				return null
			var k := InputEventKey.new()
			k.physical_keycode = code as Key
			k.device = -1
			return k
		"mouse":
			var b: int = int(d.get("button", 0))
			if b <= 0 or b > MOUSE_BUTTON_XBUTTON2:
				return null
			var m := InputEventMouseButton.new()
			m.button_index = b as MouseButton
			m.device = -1
			m.factor = 1.0
			return m
		"joy_button":
			var jb: int = int(d.get("button", -1))
			if jb < 0 or jb >= JOY_BUTTON_SDL_MAX:
				return null
			var j := InputEventJoypadButton.new()
			j.button_index = jb as JoyButton
			j.device = -1
			return j
		"joy_axis":
			var ax: int = int(d.get("axis", -1))
			if ax < 0 or ax >= JOY_AXIS_SDL_MAX:
				return null
			var jm := InputEventJoypadMotion.new()
			jm.axis = ax as JoyAxis
			jm.axis_value = 1.0 if int(d.get("dir", 1)) >= 0 else -1.0
			jm.device = -1
			return jm
	return null


static func event_to_text(ev: InputEvent) -> String:
	if ev == null:
		return "Unbound"
	if ev is InputEventKey:
		var code: int = _key_code(ev)
		var txt: String = OS.get_keycode_string(code as Key)
		if DisplayServer.get_name() != "headless":
			var label: int = DisplayServer.keyboard_get_label_from_physical(code as Key)
			if label != KEY_NONE:
				var lt: String = OS.get_keycode_string(label as Key)
				if not lt.is_empty():
					txt = lt
		return txt if not txt.is_empty() else "Key %d" % code
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "Mouse Left"
			MOUSE_BUTTON_RIGHT: return "Mouse Right"
			MOUSE_BUTTON_MIDDLE: return "Mouse Middle"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel Up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel Down"
			MOUSE_BUTTON_WHEEL_LEFT: return "Wheel Left"
			MOUSE_BUTTON_WHEEL_RIGHT: return "Wheel Right"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
		return "Mouse %d" % int((ev as InputEventMouseButton).button_index)
	if ev is InputEventJoypadButton:
		var names: Dictionary = {
			JOY_BUTTON_A: "Pad A", JOY_BUTTON_B: "Pad B", JOY_BUTTON_X: "Pad X", JOY_BUTTON_Y: "Pad Y",
			JOY_BUTTON_LEFT_SHOULDER: "Pad LB", JOY_BUTTON_RIGHT_SHOULDER: "Pad RB",
			JOY_BUTTON_LEFT_STICK: "Pad L3", JOY_BUTTON_RIGHT_STICK: "Pad R3",
			JOY_BUTTON_BACK: "Pad Back", JOY_BUTTON_START: "Pad Start",
			JOY_BUTTON_DPAD_UP: "D-Pad Up", JOY_BUTTON_DPAD_DOWN: "D-Pad Down",
			JOY_BUTTON_DPAD_LEFT: "D-Pad Left", JOY_BUTTON_DPAD_RIGHT: "D-Pad Right",
		}
		var bi: int = int((ev as InputEventJoypadButton).button_index)
		return names.get(bi, "Pad Button %d" % bi)
	if ev is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = ev
		var sgn: String = "+" if jm.axis_value >= 0.0 else "-"
		match jm.axis:
			JOY_AXIS_TRIGGER_LEFT: return "Pad LT"
			JOY_AXIS_TRIGGER_RIGHT: return "Pad RT"
			JOY_AXIS_LEFT_X: return "Left Stick X%s" % sgn
			JOY_AXIS_LEFT_Y: return "Left Stick Y%s" % sgn
			JOY_AXIS_RIGHT_X: return "Right Stick X%s" % sgn
			JOY_AXIS_RIGHT_Y: return "Right Stick Y%s" % sgn
		return "Axis %d%s" % [int(jm.axis), sgn]
	return ev.as_text()


## First KB/M binding as display text (for HUD prompts like "[E] Revive").
func get_action_key_text(action: StringName) -> String:
	for ev: Variant in get_binding_slots(action):
		if ev != null:
			return event_to_text(ev)
	return "Unbound"


# ---------------------------------------------------------------------------
# Consumer helpers
# ---------------------------------------------------------------------------

func get_palette_color(role: StringName) -> Color:
	var cb: String = String(get_value("accessibility", "colorblind"))
	var pal: Dictionary = PALETTES.get(cb, PALETTES["none"])
	return pal.get(String(role), (PALETTES["none"] as Dictionary).get(String(role), Color.WHITE))


func get_subtitle_font_px() -> int:
	return int(SUBTITLE_FONT_PX.get(String(get_value("accessibility", "subtitle_size")), 28))


func get_mouse_sensitivity(ads: bool = false) -> float:
	var s: float = float(get_value("controls", "sens"))
	if ads:
		s *= float(get_value("controls", "ads_sens"))
	return s


func get_crosshair_color() -> Color:
	var ch: Dictionary = get_value("gameplay", "crosshair")
	var c := Color.html(String(ch.get("color", "6cff5a")))
	c.a = float(ch.get("opacity", 1.0))
	return c


func get_camera_shake_scale() -> float:
	return 0.25 if bool(get_value("accessibility", "reduce_shake")) else 1.0


func _emit_changed(s: String, k: String, v: Variant) -> void:
	changed.emit(StringName(s), StringName(k), v)
	var eb: Node = get_node_or_null(^"/root/EventBus")
	if eb != null and eb.has_signal(&"settings_changed"):
		eb.emit_signal(&"settings_changed", StringName(s), StringName(k), v)
