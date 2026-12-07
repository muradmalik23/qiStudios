extends Node
## BUS: Settings -> bus volumes / mutes (AUDIO_TEAM_CONTRACT "BusController.gd").
## Created by AudioDirector as its first child; can also run standalone (tests) with a stub director.
##
## API: setup(director), apply_from_settings(forward_to_director := false), set_bus_linear(bus, v),
##      get_bus_linear(bus) -> float, set_bus_mute(bus, on), get_setting(key, default),
##      on_settings_changed(section, key, value), is_focus_muted() -> bool.
##
## Effective mute of a bus = user mute (set_bus_mute) OR linear volume == 0 OR
## (Master and focus-muted) OR (Music and music_enabled == false).  This mirrors Settings._apply_audio_bus
## so the two writers never fight each other.

const SETTINGS_CFG_PATH := "user://settings.cfg"
const MUTE_EPS := 0.0001
const SILENT_DB := -80.0

## Setting key -> bus name.
const BUS_KEYS := {
	&"master": &"Master",
	&"music": &"Music",
	&"sfx": &"SFX",
	&"voice": &"Voice",
	&"ui": &"UI",
	&"ambient": &"Ambient",
}

const DEFAULTS := {
	&"master": 1.0,
	&"music": 0.6,
	&"sfx": 0.9,
	&"voice": 1.0,
	&"ui": 0.8,
	&"ambient": 0.7,
	&"music_enabled": true,
	&"mute_unfocused": false,
	&"subtitles": true,
	&"voice_chatter": "normal",
}

## Optional override for tests: any Object with get_value(section, key, default).
var settings_provider: Object = null
## ConfigFile fallback path (tests may point this to a temp file).
var settings_path: String = SETTINGS_CFG_PATH

var _director: Object = null
var _linear: Dictionary = {}       # bus name -> linear 0..1
var _user_mute: Dictionary = {}    # bus name -> bool
var _focus_muted: bool = false
var _music_enabled: bool = true
var _last_forwarded_music: Variant = null
var _last_forwarded_chatter: Variant = null
var _cfg: ConfigFile = null
var _cfg_loaded_path: String = ""
var _connected: bool = false


func setup(director: Object) -> void:
	_director = director


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_settings_signal()


func _exit_tree() -> void:
	_disconnect_settings_signal()


# --------------------------------------------------------------------------------------------- settings

## Reads audio.<key> from Settings autoload, else user://settings.cfg, else contract defaults.
func get_setting(key: Variant, default: Variant = null) -> Variant:
	var k := StringName(str(key))
	var d: Variant = default
	if d == null and DEFAULTS.has(k):
		d = DEFAULTS[k]
	var prov: Object = _provider()
	if prov != null:
		var v: Variant = prov.call(&"get_value", "audio", String(k), d)
		return d if v == null else v
	var cfg := _config()
	if cfg != null and cfg.has_section_key("audio", String(k)):
		return cfg.get_value("audio", String(k), d)
	return d


## Re-applies every volume/mute from settings. Forwarding music_enabled to the director at boot is
## off by default because the director decides itself whether to start MENU music (nothing plays in _ready).
func apply_from_settings(forward_to_director: bool = false) -> void:
	_cfg = null  # re-read the file fallback on every full apply
	_music_enabled = _to_bool(get_setting(&"music_enabled", true), true)
	for key: StringName in BUS_KEYS.keys():
		_linear[BUS_KEYS[key]] = clampf(_to_float(get_setting(key, DEFAULTS[key]), DEFAULTS[key]), 0.0, 1.0)
	_apply_all()
	if not _to_bool(get_setting(&"mute_unfocused", false), false) and _focus_muted:
		_focus_muted = false
		_apply_bus(&"Master")
	_forward_chatter(String(get_setting(&"voice_chatter", "normal")))
	if forward_to_director:
		_forward_music_enabled(_music_enabled)
	else:
		_last_forwarded_music = _music_enabled


## EventBus.settings_changed(section, key, value) handler (also callable directly).
func on_settings_changed(section: Variant, key: Variant, value: Variant) -> void:
	if str(section) != "audio":
		return
	var k := StringName(str(key))
	if BUS_KEYS.has(k):
		set_bus_linear(BUS_KEYS[k], _to_float(value, DEFAULTS[k]))
	elif k == &"music_enabled":
		_music_enabled = _to_bool(value, true)
		_apply_bus(&"Music")
		_forward_music_enabled(_music_enabled)
	elif k == &"mute_unfocused":
		if not _to_bool(value, false) and _focus_muted:
			_focus_muted = false
			_apply_bus(&"Master")
	elif k == &"voice_chatter":
		_forward_chatter(str(value))


# --------------------------------------------------------------------------------------------- buses

## bus may be a setting key ("music") or a bus name ("Music", "Voice_PA"...). v is linear 0..1.
func set_bus_linear(bus: Variant, v: float) -> void:
	var name := _bus_name(bus)
	_linear[name] = clampf(v if is_finite(v) else 0.0, 0.0, 1.0)
	_apply_bus(name)


func get_bus_linear(bus: Variant) -> float:
	var name := _bus_name(bus)
	if _linear.has(name):
		return float(_linear[name])
	var idx := AudioServer.get_bus_index(name)
	if idx < 0:
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(idx)), 0.0, 1.0)


func set_bus_mute(bus: Variant, on: bool) -> void:
	var name := _bus_name(bus)
	_user_mute[name] = on
	_apply_bus(name)


func is_focus_muted() -> bool:
	return _focus_muted


static func linear_to_bus_db(v: float) -> float:
	if v <= MUTE_EPS:
		return SILENT_DB
	return linear_to_db(v)


func _apply_all() -> void:
	for name: StringName in _linear.keys():
		_apply_bus(name)
	for name: StringName in _user_mute.keys():
		if not _linear.has(name):
			_apply_bus(name)


func _apply_bus(name: StringName) -> void:
	var idx := AudioServer.get_bus_index(name)
	if idx < 0:
		return  # bus missing: never fall back to Master for volume writes (would clobber the master fader)
	var v: float = float(_linear.get(name, -1.0))
	if v >= 0.0:
		AudioServer.set_bus_volume_db(idx, linear_to_bus_db(v))
	var mute: bool = bool(_user_mute.get(name, false)) or (v >= 0.0 and v <= MUTE_EPS)
	if name == &"Master" and _focus_muted:
		mute = true
	if name == &"Music" and not _music_enabled:
		mute = true
	AudioServer.set_bus_mute(idx, mute)


func _bus_name(bus: Variant) -> StringName:
	var s := StringName(str(bus))
	if BUS_KEYS.has(s):
		return BUS_KEYS[s]
	var lower := StringName(str(bus).to_lower())
	if BUS_KEYS.has(lower) and AudioServer.get_bus_index(s) < 0:
		return BUS_KEYS[lower]
	return s


# --------------------------------------------------------------------------------------------- focus

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if _to_bool(get_setting(&"mute_unfocused", false), false):
				_focus_muted = true
				_apply_bus(&"Master")
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if _focus_muted:
				_focus_muted = false
				_apply_bus(&"Master")


# --------------------------------------------------------------------------------------------- forwarding

func _forward_music_enabled(on: bool) -> void:
	if _last_forwarded_music != null and bool(_last_forwarded_music) == on:
		return  # dedupe: Settings + director.set_music_enabled persistence can echo the same value back
	_last_forwarded_music = on
	var d := _get_director()
	if d != null and d.has_method(&"set_music_enabled"):
		d.call(&"set_music_enabled", on)


func _forward_chatter(mode: String) -> void:
	if _last_forwarded_chatter != null and String(_last_forwarded_chatter) == mode:
		return
	var d := _get_director()
	if d == null:
		return
	var vm: Object = null
	if d.has_method(&"get_voice_manager"):
		vm = d.call(&"get_voice_manager")
	elif d is Node:
		vm = (d as Node).get_node_or_null(^"VoiceManager")
	if vm != null and is_instance_valid(vm) and vm.has_method(&"set_chatter"):
		vm.call(&"set_chatter", mode)
		_last_forwarded_chatter = mode
	elif d.has_method(&"set_voice_chatter"):
		d.call(&"set_voice_chatter", mode)
		_last_forwarded_chatter = mode
	# else: VoiceManager not created yet; the next apply/settings change retries.


func _get_director() -> Object:
	if _director != null and is_instance_valid(_director):
		return _director
	var p := get_parent()
	if p != null and p.has_method(&"set_music_enabled"):
		return p
	return null


# --------------------------------------------------------------------------------------------- plumbing

func _provider() -> Object:
	if settings_provider != null and is_instance_valid(settings_provider) and settings_provider.has_method(&"get_value"):
		return settings_provider
	if not is_inside_tree():
		return null
	var s := get_node_or_null(^"/root/Settings")
	if s != null and s.has_method(&"get_value"):
		return s
	return null


func _config() -> ConfigFile:
	if _cfg != null and _cfg_loaded_path == settings_path:
		return _cfg
	_cfg = ConfigFile.new()
	_cfg_loaded_path = settings_path
	if _cfg.load(settings_path) != OK:
		_cfg = ConfigFile.new()  # missing/corrupt -> defaults
	return _cfg


func _connect_settings_signal() -> void:
	if _connected:
		return
	var eb := get_node_or_null(^"/root/EventBus")
	if eb != null and eb.has_signal(&"settings_changed"):
		if not eb.is_connected(&"settings_changed", on_settings_changed):
			eb.connect(&"settings_changed", on_settings_changed)
		_connected = true
		return
	# No EventBus signal: listen to the Settings autoload directly.
	var s := get_node_or_null(^"/root/Settings")
	if s != null and s.has_signal(&"changed") and not s.is_connected(&"changed", on_settings_changed):
		s.connect(&"changed", on_settings_changed)
		_connected = true


func _disconnect_settings_signal() -> void:
	var eb := get_node_or_null(^"/root/EventBus")
	if eb != null and eb.has_signal(&"settings_changed") and eb.is_connected(&"settings_changed", on_settings_changed):
		eb.disconnect(&"settings_changed", on_settings_changed)
	var s := get_node_or_null(^"/root/Settings")
	if s != null and s.has_signal(&"changed") and s.is_connected(&"changed", on_settings_changed):
		s.disconnect(&"changed", on_settings_changed)
	_connected = false


static func _to_float(v: Variant, d: float) -> float:
	match typeof(v):
		TYPE_FLOAT, TYPE_INT:
			return float(v)
		TYPE_STRING, TYPE_STRING_NAME:
			var s := str(v)
			return s.to_float() if s.is_valid_float() else d
		TYPE_BOOL:
			return 1.0 if v else 0.0
	return d


static func _to_bool(v: Variant, d: bool) -> bool:
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING, TYPE_STRING_NAME:
			var s := str(v).to_lower()
			if s in ["true", "1", "yes", "on"]:
				return true
			if s in ["false", "0", "no", "off"]:
				return false
	return d
