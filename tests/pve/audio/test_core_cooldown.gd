extends SceneTree
## Audio CORE: SfxPlayer gating with the director debug clock: min_retrigger coalescing
## (double-trigger net), per-id cooldown, max_instances steal/reject, global pool steal/reject,
## spatial culling and instance expiry.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_core_cooldown.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"

var _fails: int = 0
var _passes: int = 0
var d: Node = null
var sfx: Node = null
var reg: Object = null


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _totals() -> Dictionary:
	return (sfx.call(&"stats") as Dictionary)["totals"]


func _run() -> void:
	# Always a fresh instance so autoload state (or another test) can't leak in.
	d = (load(DIRECTOR_PATH) as Script).new()
	d.name = "AudioDirectorCooldownTest"
	root.add_child(d)
	await process_frame
	sfx = d.call(&"get_sfx_player")
	reg = d.call(&"get_registry")
	_ok(sfx != null and reg != null, "director created SfxPlayer and SoundRegistry")
	if sfx == null or reg == null:
		_finish()
		return
	d.call(&"set_seed", 12345)
	sfx.set(&"culling_enabled", false)
	sfx.call(&"reset_runtime")
	sfx.call(&"reset_stats")

	var t0: int = 1_000_000
	d.call(&"set_debug_clock_ms", t0)
	_ok(int(d.call(&"now_ms")) == t0 and bool(d.call(&"is_debug_clock")), "debug clock is frozen at the set value")
	await process_frame
	_ok(int(d.call(&"now_ms")) == t0, "debug clock does not move with frames")

	_test_min_retrigger(t0)
	_test_cooldown()
	_test_max_instances()
	_test_pool()
	_test_culling()
	_test_expiry()

	d.call(&"set_debug_clock_ms", -1)
	_ok(not bool(d.call(&"is_debug_clock")) and absi(int(d.call(&"now_ms")) - Time.get_ticks_msec()) <= 2, "set_debug_clock_ms(-1) restores the real clock")
	_finish()


func _finish() -> void:
	if d != null:
		d.queue_free()
		d = null
	await process_frame
	await process_frame
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func _test_min_retrigger(_t0: int) -> void:
	var sid: StringName = reg.call(&"resolve_weapon", &"zucrow_carbine", &"fire")
	var def: Dictionary = reg.call(&"get_def", sid)
	var mr: int = int(def.get("min_retrigger_ms", 0))
	_ok(sid == &"wpn_zucrow_carbine_fire", "zucrow_carbine fire resolves to wpn_zucrow_carbine_fire (got %s)" % sid)
	_ok(mr >= 40 and mr <= 60 and int(def.get("max_instances", 0)) == 6, "weapon def: min_retrigger %d in [40,60], max_instances %d == 6" % [mr, int(def.get("max_instances", 0))])

	var before: int = int(_totals()["coalesced"])
	var p := Vector3(10, 0, 0)
	var a: bool = d.call(&"play_sfx", sid, p)
	var b: bool = d.call(&"play_sfx", sid, p)               # same ms, same place: double trigger
	var c: bool = d.call(&"play_sfx", sid, p + Vector3(1, 0, 0))   # same ms, 1 m away: still coalesced
	_ok(a and not b and not c, "double trigger in the same ms (same place / within 3 m) is coalesced (a=%s b=%s c=%s)" % [a, b, c])
	_ok(int(_totals()["coalesced"]) - before == 2, "coalesced stat counted 2 (got %d)" % (int(_totals()["coalesced"]) - before))
	var far: bool = d.call(&"play_sfx", sid, p + Vector3(20, 0, 0))
	_ok(far, "same id, same ms, 20 m away (another shooter) is not coalesced")
	d.call(&"advance_debug_clock", mr - 1)
	_ok(not bool(d.call(&"play_sfx", sid, p)), "still coalesced at min_retrigger - 1 ms")
	d.call(&"advance_debug_clock", 1)
	_ok(bool(d.call(&"play_sfx", sid, p)), "plays again exactly at min_retrigger ms")

	# 2D path: UI double click in the same ms.
	var u1: bool = d.call(&"play_ui", &"ui_click")
	var u2: bool = d.call(&"play_ui", &"ui_click")
	_ok(u1 and not u2, "play_ui twice in the same ms: first plays, second coalesced (%s, %s)" % [u1, u2])
	# play_weapon double-trigger (two systems firing the same event in the same frame).
	d.call(&"advance_debug_clock", 500)
	var w1: bool = d.call(&"play_weapon", &"coil_nailer_2k1", &"fire", Vector3(0, 0, 5))
	var w2: bool = d.call(&"play_weapon", &"coil_nailer_2k1", &"fire", Vector3(0, 0, 5))
	_ok(w1 and not w2, "play_weapon double trigger is coalesced (%s, %s)" % [w1, w2])


func _test_cooldown() -> void:
	d.call(&"advance_debug_clock", 20000)
	# Pick a real id with a meaningful per-id cooldown.
	var sid: StringName = &""
	var cd: int = 0
	for cand: StringName in [&"sfx_siren_wail", &"capture_complete", &"boss_roar_generic", &"sfx_mission_start"]:
		var dd: Dictionary = reg.call(&"get_def", cand)
		if int(dd.get("cooldown_ms", 0)) >= 500 and not bool(dd.get("unknown", false)):
			sid = cand
			cd = int(dd["cooldown_ms"])
			break
	_ok(sid != &"", "found an id with cooldown >= 500 ms (%s, %d ms)" % [sid, cd])
	if sid == &"":
		return
	var before: int = int(_totals()["cooldown"])
	_ok(bool(d.call(&"play_sfx", sid, null)), "%s plays" % sid)
	d.call(&"advance_debug_clock", 300)   # past min_retrigger, inside cooldown
	_ok(not bool(d.call(&"play_sfx", sid, null)), "%s rejected 300 ms later (cooldown)" % sid)
	_ok(int(_totals()["cooldown"]) - before == 1, "cooldown stat counted the rejection")
	d.call(&"advance_debug_clock", cd - 301)
	_ok(not bool(d.call(&"play_sfx", sid, null)), "%s still rejected at cooldown - 1 ms" % sid)
	d.call(&"advance_debug_clock", 1)
	_ok(bool(d.call(&"play_sfx", sid, null)), "%s plays again at exactly cooldown ms" % sid)


func _test_max_instances() -> void:
	d.call(&"advance_debug_clock", 20000)
	var sid: StringName = &"explosion_large"
	var def: Dictionary = reg.call(&"get_def", sid)
	var mi: int = int(def.get("max_instances", 0))
	var prio: int = int(def.get("priority", 50))
	_ok(mi == 4 and int(def.get("cooldown_ms", 0)) == 0, "explosion_large: max_instances %d == 4, no cooldown" % mi)
	var t: Dictionary = _totals()
	var steal0: int = int(t["instance_steal"])
	var rej0: int = int(t["instance_reject"])
	var played := 0
	for i: int in range(mi):
		if bool(d.call(&"play_sfx", sid, Vector3(i * 10.0, 0, 0))):
			played += 1
	_ok(played == mi and int(sfx.call(&"active_count", sid)) == mi, "%d explosions at distinct positions all play (active %d)" % [mi, int(sfx.call(&"active_count", sid))])
	var fifth: bool = d.call(&"play_sfx", sid, Vector3(100, 0, 0))
	_ok(fifth and int(_totals()["instance_steal"]) - steal0 == 1, "5th equal-priority explosion steals the oldest instance")
	_ok(int(sfx.call(&"active_count", sid)) == mi, "active count stays at max_instances (%d)" % int(sfx.call(&"active_count", sid)))
	var low: bool = d.call(&"play_sfx", sid, Vector3(200, 0, 0), {"priority": prio - 20})
	_ok(not low and int(_totals()["instance_reject"]) - rej0 == 1, "lower-priority explosion is rejected when the id is full")

	# Enemy death: max 3, cooldown 50 ms.
	var ed: Dictionary = reg.call(&"get_def", &"enemy_death")
	_ok(int(ed.get("max_instances", 0)) == 3 and int(ed.get("cooldown_ms", 0)) >= 40, "enemy_death: max 3, cooldown %d ms" % int(ed.get("cooldown_ms", 0)))


func _test_pool() -> void:
	d.call(&"advance_debug_clock", 20000)
	_ok(int(sfx.call(&"active_count")) == 0, "all instances expired after 20 s")
	var cap: int = int((sfx.get_script() as Script).get_script_constant_map().get("POOL_2D", 10))
	var ids: Array[StringName] = []
	for id: StringName in (reg.call(&"all_ids") as Array):
		var dd: Dictionary = reg.call(&"get_def", id)
		if int(dd.get("cooldown_ms", 0)) == 0 and int(dd.get("category_cooldown_ms", 0)) == 0 and int(dd.get("max_instances", 0)) >= 1:
			ids.append(id)
		if ids.size() >= cap + 2:
			break
	_ok(ids.size() >= cap + 2, "found %d cooldown-free ids for the pool test" % ids.size())
	if ids.size() < cap + 2:
		return
	var t: Dictionary = _totals()
	var steal0: int = int(t["pool_steal"])
	var rej0: int = int(t["pool_reject"])
	var filled := 0
	for i: int in range(cap):
		if bool(d.call(&"play_sfx", ids[i], null, {"priority": 40, "force_2d": true})):
			filled += 1
	_ok(filled == cap, "filled the 2D pool with %d voices" % filled)
	var hi: bool = d.call(&"play_sfx", ids[cap], null, {"priority": 60, "force_2d": true})
	_ok(hi and int(_totals()["pool_steal"]) - steal0 == 1, "higher-priority 2D sound steals a pool voice")
	var lo: bool = d.call(&"play_sfx", ids[cap + 1], null, {"priority": 10, "force_2d": true})
	_ok(not lo and int(_totals()["pool_reject"]) - rej0 == 1, "lower-priority 2D sound is rejected by a full pool")
	var n2d := 0
	for e: Dictionary in (sfx.call(&"active_snapshot") as Array):
		if not bool(e["spatial"]):
			n2d += 1
	_ok(n2d == cap, "2D logical voices never exceed the pool (%d)" % n2d)


func _test_culling() -> void:
	d.call(&"advance_debug_clock", 20000)
	sfx.set(&"culling_enabled", true)
	sfx.set(&"listener_override", Vector3.ZERO)
	var c0: int = int(_totals()["culled"])
	var far: bool = d.call(&"play_sfx", &"enemy_death", Vector3(5000, 0, 0))
	_ok(not far and int(_totals()["culled"]) - c0 == 1, "non-critical 3D sound beyond max_distance is culled")
	var near: bool = d.call(&"play_sfx", &"enemy_death", Vector3(5, 0, 0))
	_ok(near, "same sound within range plays")
	var crit: bool = d.call(&"play_sfx", &"explosion_large", Vector3(5000, 0, 0), {"priority": 95})
	_ok(crit, "critical-priority sound is never distance-culled")
	sfx.set(&"listener_override", null)
	sfx.set(&"culling_enabled", false)


func _test_expiry() -> void:
	d.call(&"advance_debug_clock", 20000)
	_ok(bool(d.call(&"play_sfx", &"zucrow_carbine", Vector3(1, 0, 1))), "legacy id zucrow_carbine plays")
	_ok(int(sfx.call(&"active_count")) == 1, "one active instance right after play")
	d.call(&"advance_debug_clock", 13000)
	_ok(int(sfx.call(&"active_count")) == 0, "instance expires by its duration estimate under the debug clock")
