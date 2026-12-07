extends Control
## AUDIO tab. Live preview: every slider writes Settings immediately (bus volume changes
## as you drag) and plays a short preview blip on that bus when you let go.

const ST := preload("res://ui/settings/SettingsTheme.gd")

const BUS_ROWS: Array = [
	["master", "Master Volume", "Everything you hear."],
	["music", "Music Volume", "Menu, exploration, combat and boss music."],
	["sfx", "Effects Volume", "Weapons, robots, explosions, vehicles."],
	["voice", "Voice Volume", "Announcer, campus PA and squad chatter."],
	["ui", "Interface Volume", "Menu clicks and HUD alerts."],
	["ambient", "Ambient Volume", "Campus soundscape: wind, crowds, traffic."],
]
## Preview sound per bus (AudioDirector ids; missing ids are ignored by AudioDirector).
const PREVIEW_IDS: Dictionary = {
	"master": &"ui_confirm", "music": &"ui_confirm", "sfx": &"rifle_fire",
	"voice": &"ui_confirm", "ui": &"ui_confirm", "ambient": &"ui_confirm",
}

var _settings: Node = null
var _menu: Control = null
var _rows: Dictionary = {}   # key -> row dict
var _first: Control = null


func setup(settings: Node, menu: Control) -> void:
	_settings = settings
	_menu = menu
	var body: Dictionary = ST.make_tab_body(self)
	var list: VBoxContainer = body["list"]

	ST.section_header(list, "Music")
	var music_row: Dictionary = ST.toggle_row(list, "Music", _sv_get("music_enabled", true),
		func(on: bool) -> void:
			_sv_set("music_enabled", on)
			_update_music_enabled_state()
			if _menu != null and _menu.has_method(&"show_status"):
				_menu.call(&"show_status", "Music %s" % ("on" if on else "off")),
		"Turn all music on or off. Sound effects and voices keep playing.", "ON", "OFF")
	_rows["music_enabled"] = music_row
	_first = music_row["control"]

	ST.section_header(list, "Volume")
	for spec: Array in BUS_ROWS:
		var key: String = spec[0]
		var r: Dictionary = ST.slider_row(list, spec[1], 0.0, 1.0, 0.01, float(_sv_get(key, 1.0)), ST.fmt_percent,
			func(v: float) -> void: _sv_set(key, v, false),
			spec[2],
			func(v: float) -> void:
				_sv_set(key, v, true)
				_preview(key))
		# Keyboard/gamepad steps don't emit drag_ended: persist on focus loss too.
		(r["slider"] as HSlider).focus_exited.connect(func() -> void: _commit_if_dirty(key))
		_rows[key] = r

	ST.section_header(list, "Behaviour")
	_rows["mute_unfocused"] = ST.toggle_row(list, "Mute When Game Is in Background", _sv_get("mute_unfocused", false),
		func(on: bool) -> void: _sv_set("mute_unfocused", on),
		"Silences the game while you alt-tab away.")
	_rows["subtitles"] = ST.toggle_row(list, "Subtitles", _sv_get("subtitles", true),
		func(on: bool) -> void: _sv_set("subtitles", on),
		"Show text for announcer lines, barks and the intro.")
	_rows["voice_chatter"] = ST.option_row(list, "Squad & Robot Chatter",
		[["off", "Off"], ["rare", "Rare"], ["normal", "Normal"]], String(_sv_get("voice_chatter", "normal")),
		func(id: Variant) -> void: _sv_set("voice_chatter", String(id)),
		"How often teammates, shop clerks and robots crack wise.")
	_update_music_enabled_state()


func _sv_get(key: String, fallback: Variant) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", "audio", key, fallback)


func _sv_set(key: String, value: Variant, persist: bool = true) -> void:
	if _settings != null:
		_settings.call(&"set_value", "audio", key, value, persist)


var _dirty: Dictionary = {}

func _commit_if_dirty(key: String) -> void:
	if _settings == null:
		return
	var r: Dictionary = _rows.get(key, {})
	if r.is_empty():
		return
	_settings.call(&"set_value", "audio", key, (r["slider"] as HSlider).value, true)
	if _settings.has_method(&"has_unsaved_changes") and bool(_settings.call(&"has_unsaved_changes")):
		_settings.call(&"save_now")


func _preview(key: String) -> void:
	if not is_inside_tree():
		return
	var ad: Node = get_node_or_null(^"/root/AudioDirector")
	if ad == null:
		return
	var bus_name: String = String((_settings.get(&"AUDIO_BUS_KEYS") as Dictionary).get(StringName(key), &"Master")) if _settings != null else "Master"
	if key == "ui" and ad.has_method(&"play_ui"):
		ad.call(&"play_ui", &"ui_confirm")
	elif ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", PREVIEW_IDS.get(key, &"ui_confirm"), null, {"bus": bus_name})


func _update_music_enabled_state() -> void:
	var r: Dictionary = _rows.get("music", {})
	if r.is_empty():
		return
	var on: bool = bool(_sv_get("music_enabled", true))
	(r["row"] as Control).modulate.a = 1.0 if on else 0.45
	(r["value_label"] as Label).text = ST.fmt_percent((r["slider"] as HSlider).value) if on else "Muted"


func refresh() -> void:
	for spec: Array in BUS_ROWS:
		var key: String = spec[0]
		var r: Dictionary = _rows.get(key, {})
		if not r.is_empty():
			ST.set_slider_silent(r["slider"], float(_sv_get(key, 1.0)))
	for key2: String in ["music_enabled", "mute_unfocused", "subtitles"]:
		var r2: Dictionary = _rows.get(key2, {})
		if not r2.is_empty():
			ST.set_toggle_silent(r2["button"], bool(_sv_get(key2, false)))
	var rv: Dictionary = _rows.get("voice_chatter", {})
	if not rv.is_empty():
		ST.select_option_silent(rv["option"], String(_sv_get("voice_chatter", "normal")))
	_update_music_enabled_state()


func reset_to_defaults() -> void:
	if _settings != null:
		_settings.call(&"reset_section", "audio")
	refresh()


func first_focus() -> Control:
	return _first


func get_row(key: String) -> Dictionary:
	return _rows.get(key, {})
