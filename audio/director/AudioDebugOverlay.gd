extends CanvasLayer
## AudioDebugOverlay (Audio CORE). No class_name.
## Hidden by default. F10 toggles it (handled in _unhandled_input, no InputMap action), and the
## --audio_debug command-line argument shows it at boot. It refreshes at 4 Hz only while visible.
## It shows active SFX per id, voice current/queue, music state/section/bar, bus levels, the
## last 20 sounds with timestamps, and plays per minute.

const REFRESH_SEC := 0.25
const BUSES: Array[StringName] = [
	&"Master", &"Music", &"SFX", &"SFX_World", &"Weapons", &"Vehicles", &"Voice", &"Voice_PA",
	&"Voice_Barks", &"UI", &"Ambient",
]

var _director: Object = null
var _panel: PanelContainer = null
var _label: Label = null
var _accum: float = 0.0


func setup(director: Object) -> void:
	_director = director


func _init() -> void:
	layer = 120
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build()
	set_process(visible)


func _build() -> void:
	if _panel != null:
		return
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(8, 8)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.72)
	sb.set_content_margin_all(8.0)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override(&"panel", sb)
	_label = Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Courier New", "monospace"])
	_label.add_theme_font_override(&"font", font)
	_label.add_theme_font_size_override(&"font_size", 12)
	_label.add_theme_color_override(&"font_color", Color(0.75, 1.0, 0.8))
	_panel.add_child(_label)
	add_child(_panel)


func set_overlay_visible(on: bool) -> void:
	visible = on
	set_process(on)
	if on:
		_accum = REFRESH_SEC
		if is_inside_tree():
			refresh()


func toggle() -> void:
	set_overlay_visible(not visible)


func is_overlay_visible() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_F10:
			toggle()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	if _accum >= REFRESH_SEC:
		_accum = 0.0
		refresh()


func refresh() -> void:
	_build()
	_label.text = build_text()


## The overlay text (public so tests can check it without rendering).
func build_text() -> String:
	if _director == null or not is_instance_valid(_director) or not _director.has_method(&"get_debug_snapshot"):
		return "AudioDirector: not available"
	var s: Dictionary = _director.call(&"get_debug_snapshot")
	var lines: PackedStringArray = []
	var now: int = int(s.get("now_ms", 0))
	lines.append("AUDIO DEBUG  t=%.1fs%s  seed=%s  plays/min=%d   [F10]" % [
		float(now) / 1000.0, " (debug clock)" if bool(s.get("debug_clock", false)) else "",
		str(s.get("seed", -1)), int(s.get("plays_per_minute", 0))])

	var m: Dictionary = s.get("music", {})
	lines.append("MUSIC  state=%s  target=%s  section=%s  bar=%s  key=%s  enabled=%s  intensity=%.2f%s" % [
		str(m.get("state", "?")), str(m.get("target_state", "-")), str(m.get("section", "-")),
		str(m.get("bar", "-")), str(m.get("key", "-")), str(m.get("enabled", "?")),
		float(m.get("intensity", 0.0)), "" if bool(m.get("module", true)) else "  (no MusicDirector)"])

	var v: Dictionary = s.get("voices", {})
	var cur: Variant = v.get("current", {})
	var cur_txt: String = "-"
	if cur is Dictionary and not (cur as Dictionary).is_empty():
		cur_txt = _voice_desc(cur)
	lines.append("VOICE  current: %s" % cur_txt)
	var q: Array = v.get("queue", [])
	lines.append("       queue(%d): %s" % [q.size(), ", ".join(_map_voice(q, 4))])

	var counts: Dictionary = s.get("active_counts", {})
	var active: Array = s.get("active_sfx", [])
	var parts: PackedStringArray = []
	var keys: Array = counts.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(counts[a]) > int(counts[b]))
	for k: Variant in keys:
		parts.append("%s x%d" % [str(k), int(counts[k])])
	lines.append("SFX active=%d: %s" % [active.size(), ", ".join(parts) if not parts.is_empty() else "-"])

	var bus_parts: PackedStringArray = []
	for b: StringName in BUSES:
		var idx: int = AudioServer.get_bus_index(b)
		if idx < 0:
			continue
		var peak: float = maxf(AudioServer.get_bus_peak_volume_left_db(idx, 0), AudioServer.get_bus_peak_volume_right_db(idx, 0))
		bus_parts.append("%s %+.0fdB%s pk%s" % [String(b), AudioServer.get_bus_volume_db(idx),
			" M" if AudioServer.is_bus_mute(idx) else "", "-inf" if peak <= -79.0 else "%+.0f" % peak])
	lines.append("BUS  " + "  ".join(bus_parts))

	var t: Dictionary = s.get("sfx_totals", {})
	if not t.is_empty():
		lines.append("SFX totals: played=%d coalesced=%d cooldown=%d steal=%d/%d reject=%d/%d culled=%d" % [
			int(t.get("played", 0)), int(t.get("coalesced", 0)), int(t.get("cooldown", 0)) + int(t.get("category_cooldown", 0)),
			int(t.get("instance_steal", 0)), int(t.get("pool_steal", 0)), int(t.get("instance_reject", 0)),
			int(t.get("pool_reject", 0)), int(t.get("culled", 0))])
	var mods: Dictionary = s.get("modules", {})
	var bad: PackedStringArray = []
	for mk: Variant in mods.keys():
		if str(mods[mk]) != "ok":
			bad.append("%s:%s" % [str(mk), str(mods[mk])])
	if not bad.is_empty():
		lines.append("MODULES " + " ".join(bad))

	lines.append("LAST SOUNDS (newest first):")
	var recent: Array = s.get("recent", [])
	for i: int in range(recent.size() - 1, -1, -1):
		var r: Dictionary = recent[i]
		lines.append("  %8.2fs  %-28s v%d  %-10s %s" % [float(int(r.get("ms", 0))) / 1000.0, str(r.get("id", "?")),
			int(r.get("variant", 0)), str(r.get("bus", "")), "3D" if bool(r.get("spatial", false)) else "2D"])
	return "\n".join(lines)


func _voice_desc(e: Dictionary) -> String:
	var txt: String = str(e.get("text", ""))
	if txt.length() > 48:
		txt = txt.substr(0, 45) + "..."
	return "%s [%s p%s] \"%s\"" % [str(e.get("line_id", "?")), str(e.get("category", "?")), str(e.get("priority", "?")), txt]


func _map_voice(q: Array, cap: int) -> PackedStringArray:
	var out: PackedStringArray = []
	for i: int in range(mini(q.size(), cap)):
		var e: Variant = q[i]
		out.append(str((e as Dictionary).get("line_id", "?")) if e is Dictionary else str(e))
	if q.size() > cap:
		out.append("+%d" % (q.size() - cap))
	if out.is_empty():
		out.append("-")
	return out
