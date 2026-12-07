extends SceneTree
## Audio INTEGRATION: the first vehicle explosion (and other first vehicle/traffic one-shots) never bakes on
## the main thread, on the default settings under the Dummy driver (Life's 1.8 s host hitch).
## - registry.nonblocking is ON by default (no --audio_async_bake needed)
## - VehicleController-style AudioDirector.play_sfx(id, pos, {}) on uncached patches costs < 5 ms each and
##   performs ZERO synchronous bakes on the main thread (placeholder/skip + urgent async bake)
## - AudioSynthesizer._sfx_wav on an uncached patch is non-blocking too (returns null, queues a bake)
## - the urgent bakes land within a few seconds; the replay uses real streams, still < 5 ms
## - vehicle/traffic ids are in the critical match-prewarm set, AFTER every weapon id
## - forcing sync (nonblocking=false / get_streams) is the only path that bakes on the main thread
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_vehicle_explosion_first_play.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"
const SFX_PATH := "res://audio/SFXPatches.gd"
const PLAY_BUDGET_USEC := 5000
const VEHICLE_PLAYS: Array[StringName] = [
	&"sfx_vehicle_explode", &"sfx_vehicle_disabled", &"vehicle_impact", &"vehicle_horn",
	&"vehicle_brake_screech", &"bus_door_open", &"traffic_horn_far",
]

var _fails: int = 0
var _passes: int = 0
var d: Node = null
var _own: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _stat(reg: Object, key: String) -> int:
	return int((reg.get(&"bake_stats") as Dictionary).get(key, 0))


func _run() -> void:
	d = root.get_node_or_null(^"AudioDirector")
	if d == null:
		d = (load(DIRECTOR_PATH) as GDScript).new()
		d.name = "AudioDirector"
		root.add_child(d)
		_own = true
	for i: int in range(3):
		await process_frame
	var reg: Object = d.get(&"registry")
	var sfx: Node = d.get(&"sfx")
	var SFX: Script = load(SFX_PATH)
	_ok(reg != null and sfx != null, "director modules present")
	if reg == null or sfx == null:
		_finish()
		return
	sfx.set(&"culling_enabled", false)
	print("METRIC: driver=%s nonblocking_default=%s" % [AudioServer.get_driver_name() if AudioServer.has_method(&"get_driver_name") else "?", str(reg.get(&"nonblocking"))])
	_ok(bool(reg.get(&"nonblocking")), "play path is non-blocking by default under %s (no flag needed)" % ("Dummy" if DisplayServer.get_name() == "headless" else DisplayServer.get_name()))

	# ---- 1. Critical set: vehicle ids present, after every weapon id.
	var crit: Array = d.call(&"get_critical_ids")
	var last_weapon: int = -1
	var SR: Script = load("res://audio/director/SoundRegistry.gd")
	var cmap: Dictionary = SR.get_script_constant_map()
	for w: StringName in cmap.get("GDD_WEAPON_IDS", []):
		for ev: StringName in cmap.get("WEAPON_EVENTS", []):
			var wid := StringName(str(reg.call(&"resolve_weapon", w, ev)))
			last_weapon = maxi(last_weapon, crit.find(wid))
	var first_vehicle: int = 1 << 30
	var veh_in: Array = []
	for vid: StringName in [&"explosion_large", &"sfx_vehicle_explode", &"vehicle_explode", &"vehicle_impact", &"vehicle_horn",
			&"vehicle_brake_screech", &"bus_door_open", &"bus_door_close", &"traffic_horn_far"]:
		if not bool(reg.call(&"has_id", vid)):
			continue
		var ix: int = crit.find(vid)
		if ix >= 0:
			veh_in.append(vid)
			if vid != &"explosion_large":   # explosion_large is also a combat id (grenades), may come earlier
				first_vehicle = mini(first_vehicle, ix)
	print("METRIC: critical_ids=%d last_weapon_index=%d first_vehicle_index=%d vehicle_ids_in_set=%d" % [crit.size(), last_weapon, first_vehicle, veh_in.size()])
	_ok(veh_in.size() >= 6, "vehicle/traffic ids are in the critical prewarm set (%s)" % str(veh_in))
	_ok(last_weapon >= 0 and first_vehicle > last_weapon, "vehicle ids come after every weapon id (%d > %d)" % [first_vehicle, last_weapon])
	_ok(not crit.has(&"cine_bell_gong"), "cinematic ids stay out of the critical set")

	# ---- 2. First vehicle explosion etc., VehicleController-style, nothing cached.
	var uncached: Array = []
	for id: StringName in VEHICLE_PLAYS:
		if bool(reg.call(&"has_id", id)) and not bool(reg.call(&"is_id_baked", id)):
			uncached.append(id)
	_ok(uncached.has(&"sfx_vehicle_explode"), "sfx_vehicle_explode starts uncached (fresh process) %s" % str(uncached))
	var sb0: int = _stat(reg, "sync_bakes_main")
	var ph0: int = _stat(reg, "placeholder_plays")
	var urg0: int = _stat(reg, "urgent")
	var max_us: int = 0
	var worst: String = ""
	var pos := Vector3(12.0, 0.0, -4.0)
	for id2: StringName in VEHICLE_PLAYS:
		if not bool(reg.call(&"has_id", id2)):
			continue
		var t0: int = Time.get_ticks_usec()
		d.call(&"play_sfx", id2, pos, {})
		var dt: int = Time.get_ticks_usec() - t0
		print("METRIC: first_play_usec[%s]=%d" % [id2, dt])
		if dt > max_us:
			max_us = dt
			worst = String(id2)
	var sb1: int = _stat(reg, "sync_bakes_main")
	print("METRIC: first_vehicle_plays max_usec=%d (%s) main_thread_sync_bakes=%d placeholders=%d urgent_bakes=%d" % [
		max_us, worst, sb1 - sb0, _stat(reg, "placeholder_plays") - ph0, _stat(reg, "urgent") - urg0])
	_ok(sb1 == sb0, "no main-thread bake during the first vehicle explosion/impact/horn/brake plays (delta %d)" % (sb1 - sb0))
	_ok(max_us < PLAY_BUDGET_USEC, "max first-play cost %d us < %d us (%s)" % [max_us, PLAY_BUDGET_USEC, worst])
	_ok(_stat(reg, "placeholder_plays") > ph0, "uncached first plays used the placeholder")
	_ok(_stat(reg, "urgent") > urg0 or int(reg.call(&"bakes_pending")) > 0, "urgent async bakes were queued")

	# ---- 3. AudioSynthesizer direct path (vocoder chime / no-director fallback) is non-blocking too.
	var synth: Node = root.get_node_or_null(^"AudioSynthesizer")
	if synth != null and synth.has_method(&"_sfx_wav"):
		var probe: StringName = &"sfx_brightspace_chime"
		var cached_before: bool = not (SFX.call(&"peek_variant_streams", probe, 1) as Array).is_empty()
		var ts: int = Time.get_ticks_usec()
		var w: Variant = synth.call(&"_sfx_wav", probe)
		var dts: int = Time.get_ticks_usec() - ts
		print("METRIC: synth_sfx_wav_usec[%s]=%d cached_before=%s returned=%s" % [probe, dts, cached_before, w != null])
		_ok(dts < PLAY_BUDGET_USEC, "AudioSynthesizer._sfx_wav on an uncached patch took %d us (< 5 ms)" % dts)
		_ok(cached_before or w == null, "uncached synth patch is skipped (null), not baked inline")
	else:
		print("NOTE: AudioSynthesizer autoload absent; synth check skipped")

	# ---- 4. The director pumps the urgent bakes; replays are real and cheap.
	var t_wait: int = Time.get_ticks_msec()
	var frame_max_us: int = 0
	var last_us: int = Time.get_ticks_usec()
	while Time.get_ticks_msec() - t_wait < 20000:
		await process_frame
		var now_us: int = Time.get_ticks_usec()
		frame_max_us = maxi(frame_max_us, now_us - last_us)
		last_us = now_us
		var all_done: bool = true
		for id3: StringName in uncached:
			if not bool(reg.call(&"is_id_baked", id3)):
				all_done = false
				break
		if all_done:
			break
	var bake_ms: int = Time.get_ticks_msec() - t_wait
	var baked_n: int = 0
	for id4: StringName in uncached:
		if bool(reg.call(&"is_id_baked", id4)):
			baked_n += 1
	print("METRIC: urgent vehicle bakes done in %d ms (%d/%d), worst frame while baking %.1f ms" % [bake_ms, baked_n, uncached.size(), frame_max_us / 1000.0])
	_ok(baked_n == uncached.size(), "all first-played vehicle patches baked asynchronously (%d/%d in %d ms)" % [baked_n, uncached.size(), bake_ms])
	var ph2: int = _stat(reg, "placeholder_plays")
	var max2: int = 0
	for id5: StringName in VEHICLE_PLAYS:
		if not bool(reg.call(&"has_id", id5)):
			continue
		var t1: int = Time.get_ticks_usec()
		d.call(&"play_sfx", id5, pos, {})
		max2 = maxi(max2, Time.get_ticks_usec() - t1)
	print("METRIC: replay max_usec=%d placeholder_delta=%d" % [max2, _stat(reg, "placeholder_plays") - ph2])
	_ok(_stat(reg, "placeholder_plays") == ph2, "replays use real streams (no placeholder)")
	_ok(max2 < PLAY_BUDGET_USEC, "replay cost %d us < 5 ms" % max2)
	_ok(_stat(reg, "sync_bakes_main") == sb0, "still zero main-thread bakes after the replays")

	# ---- 5. Only an explicit force bakes synchronously (proves the counter works).
	var forced_id: StringName = &""
	for cand: StringName in [&"bell_toll", &"pa_chime", &"boss_roar_generic", &"capture_complete", &"ui_toast"]:
		if bool(reg.call(&"has_id", cand)) and not bool(reg.call(&"is_id_baked", cand)):
			forced_id = cand
			break
	if forced_id != &"":
		reg.call(&"get_streams", forced_id)
		print("METRIC: forced get_streams[%s] main_thread_sync_bakes=%d" % [forced_id, _stat(reg, "sync_bakes_main") - sb0])
		_ok(_stat(reg, "sync_bakes_main") == sb0 + 1, "explicit get_streams (test-only) is the counted sync path")
	_finish()


func _finish() -> void:
	if d != null:
		var reg: Object = d.get(&"registry")
		if reg != null and reg.has_method(&"wait_all_bakes"):
			reg.call(&"wait_all_bakes")
		var sfx: Node = d.get(&"sfx")
		if sfx != null:
			sfx.call(&"stop_all")
			sfx.set(&"culling_enabled", true)
		if _own:
			d.queue_free()
	await process_frame
	await process_frame
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
