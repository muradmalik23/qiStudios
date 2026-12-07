extends SceneTree
## Audio CORE: AudioDirector facade API, registry coverage, router hooks, overlay text.
## Uses /root/AudioDirector when the autoload is registered (it is the real boot path), otherwise
## instantiates autoload/AudioDirector.gd under root.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_core_api.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"
const NEW_PATCH_IDS: Array[StringName] = [
	&"ui_hover", &"ui_confirm", &"ui_back", &"ui_buy", &"ui_deny", &"ui_ready",
	&"pickup_bb", &"pickup_ammo", &"pickup_health", &"revive_tick", &"revive_done", &"player_downed_sting",
	&"enemy_hit_hull", &"enemy_hit_shield", &"shield_break", &"explosion_small", &"explosion_large",
	&"capture_tick", &"capture_complete", &"boss_roar_generic", &"pa_chime", &"bell_toll",
	&"wpn_generic_reload", &"wpn_generic_equip", &"wpn_generic_empty",
]
const GDD_WEAPONS: Array[StringName] = [
	&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle", &"slide_rule_sidearm",
	&"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun", &"tailgate_grill", &"drum_mortar",
	&"boilermaker_sledge", &"unfinished_p_boomerang", &"pete_bot_drone", &"textbook_grenade", &"bluelight_emp",
	&"detour_wall",
]

var _fails: int = 0
var _passes: int = 0
var d: Node = null
var _own_instance: bool = false
var _played_signals: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _on_sound_played(_id: StringName, _v: int, _bus: StringName) -> void:
	_played_signals += 1


func _played(id: StringName) -> int:
	var per_id: Dictionary = (d.call(&"get_stats") as Dictionary).get("per_id", {})
	var e: Variant = per_id.get(id)
	return int((e as Dictionary).get("played", 0)) if e is Dictionary else 0


func _run() -> void:
	var auto: Node = root.get_node_or_null(^"AudioDirector")
	if auto != null and auto.has_method(&"play_weapon") and auto.has_method(&"get_debug_snapshot"):
		d = auto
		print("INFO: using the /root/AudioDirector autoload")
	else:
		d = (load(DIRECTOR_PATH) as Script).new()
		d.name = "AudioDirectorApiTest"
		root.add_child(d)
		_own_instance = true
		print("INFO: autoload missing or stub; instantiated the director manually")
	await process_frame
	await process_frame
	print("INFO: modules ", d.call(&"get_module_status"))
	d.connect(&"sound_played", _on_sound_played)
	d.call(&"set_seed", 99)
	var sfx: Node = d.call(&"get_sfx_player")
	var reg: Object = d.call(&"get_registry")
	sfx.set(&"culling_enabled", false)
	sfx.call(&"reset_runtime")
	d.call(&"set_debug_clock_ms", 5_000_000)

	# --- basic API return values ---
	_ok(bool(d.call(&"play_sfx", &"sfx_ui_click")) == true, "play_sfx(sfx_ui_click) returns true")
	_ok(bool(d.call(&"play_ui", &"ui_confirm")) == true, "play_ui(ui_confirm) returns true")
	_ok(bool(d.call(&"play_weapon", &"zucrow_carbine", &"fire", Vector3(2, 0, 2))) == true, "play_weapon(zucrow_carbine, fire, pos) returns true")
	_ok(bool(d.call(&"play_weapon", &"tesla_arc_rifle", &"reload")) == true, "play_weapon(tesla_arc_rifle, reload) 2D returns true")
	_ok(_played_signals >= 4, "sound_played emitted for each play (%d)" % _played_signals)

	# --- unknown ids don't crash ---
	var u: Variant = d.call(&"play_sfx", &"totally_unknown_sound_xyz", Vector3(1, 0, 1))
	_ok(u is bool, "unknown sound id returns a bool without crashing (%s)" % str(u))
	_ok(reg.call(&"resolve_weapon", &"mystery_gun_9000", &"fire") == &"wpn_generic_fire", "unknown weapon resolves to wpn_generic_fire")
	var uw: Variant = d.call(&"play_weapon", &"mystery_gun_9000", &"bogus_event", Vector3(0, 0, 3))
	_ok(uw is bool, "unknown weapon + unknown event doesn't crash")
	_ok(bool(d.call(&"play_sfx", &"", null)) == false, "empty id returns false")

	# --- snapshot / stats ---
	var snap: Dictionary = d.call(&"get_debug_snapshot")
	for k: String in ["active_sfx", "voices", "music", "recent", "counters", "now_ms", "modules"]:
		_ok(snap.has(k), "snapshot has key '%s'" % k)
	_ok((snap.get("active_sfx", []) as Array).size() >= 4, "snapshot.active_sfx has entries (%d)" % (snap.get("active_sfx", []) as Array).size())
	var a0: Dictionary = (snap.get("active_sfx", [{}]) as Array)[0]
	_ok(a0.has("id") and a0.has("variant") and a0.has("age_ms") and a0.has("bus"), "active_sfx entries have id/variant/age_ms/bus")
	_ok((snap.get("recent", []) as Array).size() >= 4, "snapshot.recent has entries")
	var v: Dictionary = snap.get("voices", {})
	_ok(v.has("current") and v.has("queue"), "snapshot.voices has current and queue")
	var m: Dictionary = snap.get("music", {})
	_ok(m.has("state") and m.has("section") and m.has("bar") and m.has("enabled"), "snapshot.music has state/section/bar/enabled")
	_ok(int(snap.get("now_ms", -1)) == 5_000_000, "snapshot uses the director clock")
	var st: Dictionary = d.call(&"get_stats")
	_ok(st.has("per_id") and st.has("per_category") and st.has("plays_per_minute"), "get_stats has per_id/per_category/plays_per_minute")
	_ok(_played(&"sfx_ui_click") >= 1, "per_id stats count sfx_ui_click")
	_ok(int(d.call(&"plays_per_minute")) >= 4, "plays_per_minute counts recent plays (%d)" % int(d.call(&"plays_per_minute")))

	# --- registry coverage ---
	var sfxp: Script = load("res://audio/SFXPatches.gd")
	var consts: Dictionary = sfxp.get_script_constant_map() if sfxp != null else {}
	var aliases: Dictionary = consts.get("PATCH_ALIASES", {})
	var missing: Array = []
	for k2: Variant in aliases.keys():
		if not bool(reg.call(&"has_id", StringName(k2))):
			missing.append(k2)
		if not bool(reg.call(&"has_id", StringName(aliases[k2]))):
			missing.append(aliases[k2])
	for key: String in ["CORE_PATCH_IDS", "CAMPUS_HUD_PATCH_IDS"]:
		for pid: Variant in consts.get(key, []):
			if not bool(reg.call(&"has_id", StringName(pid))):
				missing.append(pid)
	_ok(aliases.size() > 0, "read %d PATCH_ALIASES from SFXPatches" % aliases.size())
	_ok(missing.is_empty(), "every SFXPatches alias, alias target and CORE/CAMPUS patch id resolves %s" % str(missing))
	var missing_new: Array = []
	for pid2: StringName in NEW_PATCH_IDS:
		if not bool(reg.call(&"has_id", pid2)):
			missing_new.append(pid2)
	_ok(missing_new.is_empty(), "every new contract patch id has a sound def %s" % str(missing_new))
	var fallback_ids: Array = []
	var status: Dictionary = reg.call(&"patch_status")
	for sid: Variant in status.keys():
		if bool((status[sid] as Dictionary).get("fallback", false)):
			fallback_ids.append(sid)
	print("INFO: %d sound ids, %d currently on a fallback patch" % [status.size(), fallback_ids.size()])

	var bad_w: Array = []
	for w: StringName in GDD_WEAPONS:
		var sid2: StringName = reg.call(&"resolve_weapon", w, &"fire")
		if sid2 != StringName("wpn_%s_fire" % w):
			bad_w.append("%s->%s" % [w, sid2])
	_ok(bad_w.is_empty(), "all 16 GDD weapons resolve to their own fire id %s" % str(bad_w))
	var fuzzy := {
		&"Zucrow Carbine": &"zucrow_carbine", &"weapon_coil_nailer": &"coil_nailer_2k1", &"cryo_scatter": &"cryo_scatter_12",
		&"railgun": &"lorentz_railgun", &"sfx_zucrow_carbine": &"zucrow_carbine",
	}
	var bad_f: Array = []
	for raw: StringName in fuzzy.keys():
		if reg.call(&"canonical_weapon", raw) != fuzzy[raw]:
			bad_f.append("%s->%s" % [raw, reg.call(&"canonical_weapon", raw)])
	_ok(bad_f.is_empty(), "legacy/fuzzy weapon ids map to GDD weapons %s" % str(bad_f))
	var ev_ok: bool = reg.call(&"resolve_weapon", &"lorentz_railgun", &"charge") != &"wpn_generic_charge" \
		and String(reg.call(&"resolve_weapon", &"zucrow_carbine", &"reload")).begins_with("wpn_")
	_ok(ev_ok, "weapon events resolve (railgun charge, carbine reload)")

	# --- determinism ---
	var seq_a: Array = _variant_sequence(sfx, reg)
	var seq_b: Array = _variant_sequence(sfx, reg)
	_ok(seq_a == seq_b and seq_a.size() == 8, "set_seed makes variant picks deterministic %s" % str(seq_a))

	# --- router hooks via EventBus ---
	var bus: Node = root.get_node_or_null(^"EventBus")
	var router: Object = d.call(&"get_module", &"EventRouter")
	if bus != null and router != null and bus.has_signal(&"enemy_killed"):
		d.call(&"advance_debug_clock", 20000)
		var death_id: StringName = reg.call(&"resolve_enemy_death", &"delivery_bot")
		var before: int = _played(death_id)
		bus.emit_signal(&"enemy_killed", &"delivery_bot", 1, Vector3(3, 0, 3), 10, false)
		_ok(_played(death_id) == before + 1, "EventBus.enemy_killed plays the death sound %s once" % death_id)
		if bus.has_signal(&"enemy_eliminated"):
			d.call(&"advance_debug_clock", 100)
			bus.emit_signal(&"enemy_eliminated", &"delivery_bot", Vector3(3, 0, 3), 10)
			_ok(_played(death_id) == before + 1, "legacy enemy_eliminated right after enemy_killed is de-duplicated")
		if bus.has_signal(&"weapon_fired"):
			var played_before: int = int(((d.call(&"get_stats") as Dictionary)["sfx"] as Dictionary)["totals"]["requests"])
			var ca_before: int = int((d.call(&"get_stats") as Dictionary)["counters"]["combat_activity"])
			d.call(&"advance_debug_clock", 1000)
			bus.emit_signal(&"weapon_fired", &"zucrow_carbine", Vector3.ZERO, 10, 50)
			var st2: Dictionary = d.call(&"get_stats")
			_ok(int((st2["sfx"] as Dictionary)["totals"]["requests"]) == played_before, "weapon_fired makes no sound request")
			_ok(int(st2["counters"]["combat_activity"]) == ca_before + 1, "weapon_fired counts as combat activity")
		if bus.has_signal(&"match_state_changed"):
			bus.emit_signal(&"match_state_changed", &"sector")
			d.call(&"advance_debug_clock", 50)
			var ms: StringName = d.call(&"get_music_state")
			var info: Dictionary = (d.call(&"get_debug_snapshot") as Dictionary)["music"]
			_ok(ms == &"explore" or ms == &"combat" or StringName(str(info.get("target_state", ""))) in [&"explore", &"combat"],
				"match_state_changed(sector) requests explore music (state %s, target %s)" % [ms, str(info.get("target_state", "-"))])
			bus.emit_signal(&"match_state_changed", &"lobby")
		var rs: Dictionary = router.call(&"stats")
		_ok((rs.get("connected", []) as Array).size() >= 10, "router connected %d EventBus signals" % (rs.get("connected", []) as Array).size())
	else:
		print("INFO: EventBus/EventRouter not available; router checks skipped")

	# --- voice facade ---
	var pv: Variant = d.call(&"play_voice", &"test_core_line_01", &"announcer", 90, 4.0, "This is a test line.")
	_ok(pv is bool and bool(pv), "play_voice(announcer, 90) accepted")
	var bk: Variant = d.call(&"bark", &"no_such_pool_xyz", &"player", null, {})
	_ok(bk is String and String(bk) == "", "bark on an unknown pool returns \"\" without crashing")
	var lib: Object = d.call(&"get_module", &"BarkLibrary")
	if lib != null and lib.has_method(&"has_pool") and bool(lib.call(&"has_pool", &"announcer_match_start")):
		var an: Variant = d.call(&"announce", &"announcer_match_start", {})
		_ok(an is String and String(an) != "", "announce(announcer_match_start) returns the line text: \"%s\"" % str(an))
	else:
		print("INFO: BarkLibrary/announcer pools not loaded; announce check skipped")

	# --- overlay ---
	var ov: Object = d.call(&"get_module", &"AudioDebugOverlay")
	_ok(ov != null and int(ov.get(&"layer")) == 120 and not bool(ov.get(&"visible")), "debug overlay exists on layer 120, hidden by default")
	if ov != null:
		d.call(&"set_debug_overlay_visible", true)
		var txt: String = ov.call(&"build_text")
		_ok(bool(ov.get(&"visible")) and txt.contains("AUDIO DEBUG") and txt.contains("LAST SOUNDS") and txt.contains("MUSIC"), "overlay text renders (%d chars)" % txt.length())
		d.call(&"toggle_debug_overlay")
		_ok(not bool(ov.get(&"visible")), "toggle hides the overlay")
		var f10 := InputEventKey.new()
		f10.keycode = KEY_F10
		f10.pressed = true
		root.push_input(f10)
		await process_frame
		var shown: bool = bool(ov.get(&"visible"))
		var f10_up := InputEventKey.new()
		f10_up.keycode = KEY_F10
		f10_up.pressed = false
		root.push_input(f10_up)
		root.push_input(f10)
		await process_frame
		_ok(shown and not bool(ov.get(&"visible")), "F10 key toggles the overlay on and off (no InputMap action)")

	d.call(&"set_debug_clock_ms", -1)
	sfx.set(&"culling_enabled", true)
	if _own_instance:
		d.queue_free()
	await process_frame
	await process_frame
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func _variant_sequence(sfx: Node, _reg: Object) -> Array:
	d.call(&"set_seed", 4242)
	sfx.call(&"reset_runtime")
	var out: Array = []
	var got: Array = []
	var cb := func(id: StringName, variant: int, _bus: StringName) -> void:
		if id == &"enemy_hit_hull":
			got.append(variant)
	d.connect(&"sound_played", cb)
	for i: int in range(8):
		d.call(&"advance_debug_clock", 500)
		d.call(&"play_sfx", &"enemy_hit_hull", Vector3(0, 0, 4))
	d.disconnect(&"sound_played", cb)
	out.append_array(got)
	return out
