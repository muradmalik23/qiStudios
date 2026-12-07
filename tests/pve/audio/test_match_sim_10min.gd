extends SceneTree
## Audio INTEGRATION: 10-minute, 5-player match simulation at 20 Hz on the real AudioDirector.
## Debug clock + fixed seed. Events go through the real EventBus signals (enemy_killed, damage_dealt,
## player_hurt, weapon_fired, player_downed/revived, sector/rest-stop/match state, boss_*) plus direct
## director calls the way gameplay makes them (play_weapon, play_sfx footsteps/hits, play_ui, bark).
## Asserts voice density, bark repetition, voice caps, SFX variant/instance/rate limits, the music
## state flow with combat hysteresis, music_enabled=false and Settings -> bus volumes.
## user://settings.cfg is backed up first and restored byte-for-byte at the end.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_match_sim_10min.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"
const REGISTRY_PATH := "res://audio/director/SoundRegistry.gd"
const SETTINGS_FILE := "user://settings.cfg"
const SEED := 1234
const TICK_MS := 50
const MATCH_SEC := 600
const T0_MS := 200000
const MAX_VOICE_PER_MIN := 8
const MAX_SFX_PER_SEC := 40
const NARRATIVE_CATS := [&"story", &"announcer", &"narrative", &"advisor", &"tutorial", &"pa"]

# Combat windows [start, end) in sim seconds; boss fight is separate.
const COMBAT := [[40, 110], [150, 230], [300, 370]]
const BOSS := [385, 512]
const REST := [240, 290]

# peer -> weapon, rpm (0 = continuous beam/stream at tick rate), mag size
const LOADOUT := {
	1: [&"zucrow_carbine", 630, 30],
	2: [&"coil_nailer_2k1", 330, 24],
	3: [&"tesla_arc_rifle", 0, 100],
	4: [&"cryo_scatter_12", 96, 6],
	5: [&"tailgate_grill", 0, 120],
}
const BOSS_SWAP := {2: [&"lorentz_railgun", 45, 4], 4: [&"grade_curve_revolver", 120, 6], 5: [&"drum_mortar", 60, 6]}

var _fails: int = 0
var _passes: int = 0
var d: Node = null
var _own: bool = false
var bus: Node = null
var settings: Node = null
var reg: Object = null
var sfx: Node = null
var voice: Node = null
var lib: Node = null
var music: Node = null
var rng := RandomNumberGenerator.new()

var _settings_backup: PackedByteArray = PackedByteArray()
var _settings_existed: bool = false
var _orig_music_enabled: bool = true

# tracking
var _sim_ms: int = 0
var _voice_starts: Array = []          # [sim_ms, line_id, category]
var _voice_active_narr: Dictionary = {}
var _voice_active_bark: Dictionary = {}
var _voice_overlap_violations: int = 0
var _voice_max_narr: int = 0
var _voice_max_bark: int = 0
var _bark_cap: int = 2
var _sfx_per_sec: Dictionary = {}       # second -> starts
var _sfx_per_min: Dictionary = {}
var _sfx_last_variant: Dictionary = {}
var _sfx_variant_violations: Dictionary = {}
var _sfx_total: int = 0
var _inst_violations: Dictionary = {}
var _inst_max: Dictionary = {}          # id -> max simultaneous seen
var _music_log: Array = []              # [sim_sec, state]
var _music_samples: Dictionary = {}     # sim_sec -> state
var _kills_per_min: Dictionary = {}
var _events: Dictionary = {}
const PACED_SEC := 60
var _real0: int = 0
var _real_combat0: int = 0
var _real_paced_end: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _ev(name: String) -> void:
	_events[name] = int(_events.get(name, 0)) + 1


func _emit(sig: StringName, args: Array) -> void:
	if bus != null and bus.has_signal(sig):
		bus.callv(&"emit_signal", [sig] + args)
		_ev(String(sig))


func _run() -> void:
	# ---- settings backup first (set_music_enabled persists through Settings).
	_settings_existed = FileAccess.file_exists(SETTINGS_FILE)
	if _settings_existed:
		_settings_backup = FileAccess.get_file_as_bytes(SETTINGS_FILE)
	d = root.get_node_or_null(^"AudioDirector")
	if d == null:
		d = (load(DIRECTOR_PATH) as GDScript).new()
		d.name = "AudioDirector"
		root.add_child(d)
		_own = true
	for i: int in range(3):
		await process_frame
	bus = root.get_node_or_null(^"EventBus")
	settings = root.get_node_or_null(^"Settings")
	reg = d.get(&"registry")
	sfx = d.get(&"sfx")
	voice = d.get(&"voice")
	lib = d.get(&"bark_library")
	music = d.get(&"music")
	_ok(bus != null, "EventBus autoload present")
	_ok(reg != null and sfx != null and voice != null and lib != null, "director modules present (registry/sfx/voice/barks)")
	_ok(music != null, "MusicDirector present")
	if reg == null or sfx == null or voice == null or lib == null:
		await _finish()
		return
	_orig_music_enabled = bool(d.call(&"is_music_enabled"))
	var bc: Variant = voice.get(&"BARK_CAP")
	if bc != null:
		_bark_cap = int(bc)

	# ---- setup: deterministic, listener at the origin, async baking like a real client.
	rng.seed = SEED
	d.call(&"set_seed", SEED)
	d.call(&"set_debug_clock_ms", T0_MS)
	d.call(&"set_music_enabled", true)
	if voice.has_method(&"set_chatter"):
		voice.call(&"set_chatter", &"normal")
	sfx.set(&"listener_override", Vector3.ZERO)
	voice.set(&"listener_override", Vector3.ZERO)
	reg.set(&"nonblocking", true)
	# No start_prewarm here: the match-load prewarm (EventBus.match_state_changed lobby/intro) must cover
	# every combat-critical patch on its own, like a Dummy/headless client with no boot prewarm.
	sfx.connect(&"played", _on_sfx_played)
	voice.connect(&"line_started", _on_line_started)
	voice.connect(&"line_ended", _on_line_ended)
	d.connect(&"music_state_changed", _on_music_state)

	await _simulate()

	sfx.disconnect(&"played", _on_sfx_played)
	voice.disconnect(&"line_started", _on_line_started)
	voice.disconnect(&"line_ended", _on_line_ended)
	d.disconnect(&"music_state_changed", _on_music_state)
	_report_and_assert()
	await _check_music_disabled()
	await _check_settings_volumes()
	await _finish()


# =====================================================================  simulation

func _in(ranges: Array, s: float) -> bool:
	for r: Variant in ranges:
		if s >= float(r[0]) and s < float(r[1]):
			return true
	return false


func _simulate() -> void:
	var pools: Array = lib.call(&"pool_ids")
	var callout_pools: Array = []
	var clerk_pools: Array = []
	for p: Variant in pools:
		var ps: String = str(p)
		if ps.begins_with("callout_") and not ps.contains("downed") and not ps.contains("revived"):
			callout_pools.append(StringName(ps))
		if ps.contains("clerk"):
			clerk_pools.append(StringName(ps))
	clerk_pools.sort()
	var clerk_greet: StringName = &""
	for cp: StringName in clerk_pools:
		if String(cp).contains("greet"):
			clerk_greet = cp
			break
	if clerk_greet == &"" and not clerk_pools.is_empty():
		clerk_greet = clerk_pools[0]
	print("INFO: callout pools=%s clerk pools=%s" % [str(callout_pools), str(clerk_pools)])
	var edm: Dictionary = (load(REGISTRY_PATH) as GDScript).get_script_constant_map().get("ENEMY_DEATH_MAP", {})
	var enemy_types: Array = edm.keys() if not edm.is_empty() else [&"grunt"]
	var ambient_ids: Array = []
	for id: Variant in reg.call(&"all_ids"):
		var s: String = str(id)
		if s.contains("siren") or s.contains("train_horn") or s.contains("carillon_bell") or s.contains("ambient"):
			ambient_ids.append(StringName(s))
	if ambient_ids.is_empty():
		ambient_ids.append(&"train_horn")

	# per-player state
	var pl: Dictionary = {}
	for peer: int in LOADOUT.keys():
		var w: Array = LOADOUT[peer]
		pl[peer] = {"w": w[0], "rpm": int(w[1]), "mag": int(w[2]), "mag_max": int(w[2]), "acc": 0.0,
			"burst_until": 0, "pause_until": 0, "reload_until": 0, "step_ms": rng.randi_range(0, 400),
			"pos": Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)), "downed": false, "hit_ms": 0}
	var next_kill: int = 0
	var next_hurt: int = 0
	var next_callout: int = 0
	var next_ui: int = 0
	var next_ambient: int = 20000
	var next_pickup: int = 5000
	var boss_swapped: bool = false
	var scheduled: Array = [
		[0, &"match", [&"lobby"]], [20000, &"match", [&"intro"]], [30000, &"match", [&"sector"]],
		[35000, &"sector", [&"sector_a", &"contested", 0.0]], [116000, &"sector", [&"sector_a", &"liberated", 1.0]],
		[148000, &"sector", [&"sector_b", &"contested", 0.0]], [232000, &"sector", [&"sector_b", &"liberated", 1.0]],
		[240000, &"rest", [&"stop_1", &"open"]], [290000, &"rest", [&"stop_1", &"closed"]],
		[298000, &"sector", [&"sector_c", &"contested", 0.0]],
		[330000, &"down", [3]], [338000, &"revive", [3, 1]],
		[372000, &"sector", [&"sector_c", &"liberated", 1.0]],
		[380000, &"match", [&"boss"]], [382000, &"boss_spawn", [&"proctor_prime", "Proctor Prime"]],
		[420000, &"boss_hp", ["Proctor Prime", 6000.0, 10000.0, 0.0, 0.0, 2]],
		[440000, &"down", [2]], [447000, &"revive", [2, 5]],
		[470000, &"boss_hp", ["Proctor Prime", 2500.0, 10000.0, 0.0, 0.0, 3]],
		[512000, &"boss_dead", [&"proctor_prime"]], [530000, &"match", [&"extract"]], [580000, &"match", [&"results"]],
		[242000, &"clerk", [0]], [256000, &"clerk", [1]], [272000, &"clerk", [2]],
	]
	scheduled.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var si: int = 0
	var ticks: int = MATCH_SEC * 1000 / TICK_MS
	_real0 = Time.get_ticks_msec()
	for tick: int in range(ticks):
		_sim_ms = tick * TICK_MS
		_mark_real_time()
		d.call(&"set_debug_clock_ms", T0_MS + _sim_ms)
		var s: float = float(_sim_ms) / 1000.0
		var minute: int = _sim_ms / 60000
		var in_combat: bool = _in(COMBAT, s)
		var in_boss: bool = s >= BOSS[0] and s < BOSS[1]
		var fighting: bool = in_combat or in_boss
		var in_rest: bool = s >= REST[0] and s < REST[1]
		var in_lobby: bool = s < 20.0 or s >= 585.0
		var on_foot: bool = s >= 30.0 and s < 580.0

		# scheduled events
		while si < scheduled.size() and int(scheduled[si][0]) <= _sim_ms:
			var e: Array = scheduled[si]
			si += 1
			var a: Array = e[2]
			match e[1]:
				&"match":
					_emit(&"match_state_changed", a)
				&"sector":
					_emit(&"sector_state_changed", a)
				&"rest":
					_emit(&"rest_stop_state_changed", a)
				&"down":
					(pl[int(a[0])] as Dictionary)["downed"] = true
					_emit(&"player_downed", a)
				&"revive":
					(pl[int(a[0])] as Dictionary)["downed"] = false
					_emit(&"player_revived", a)
				&"boss_spawn":
					_emit(&"boss_spawned", a)
				&"boss_hp":
					_emit(&"boss_health_changed", a)
				&"boss_dead":
					_emit(&"boss_defeated", a)
				&"clerk":
					var idx: int = int(a[0])
					var pool: StringName = clerk_greet if idx == 0 or clerk_pools.size() < 2 else clerk_pools[idx % clerk_pools.size()]
					if pool != &"":
						d.call(&"bark", pool, &"clerk", Vector3(3, 0, 2))
						_ev("clerk_bark")

		if in_boss and not boss_swapped:
			boss_swapped = true
			for peer2: int in BOSS_SWAP.keys():
				var w2: Array = BOSS_SWAP[peer2]
				var st2: Dictionary = pl[peer2]
				st2["w"] = w2[0]; st2["rpm"] = int(w2[1]); st2["mag"] = int(w2[2]); st2["mag_max"] = int(w2[2])
				_emit(&"weapon_changed", [peer2, &"primary", w2[0]])
				d.call(&"play_weapon", w2[0], &"equip", st2["pos"])

		# players
		for peer3: int in pl.keys():
			var p: Dictionary = pl[peer3]
			if p["downed"]:
				continue
			if on_foot and not in_rest:
				p["pos"] = (p["pos"] as Vector3) + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
				p["pos"] = (p["pos"] as Vector3).limit_length(18.0)
				if _sim_ms >= int(p["step_ms"]):
					p["step_ms"] = _sim_ms + rng.randi_range(330, 450)
					d.call(&"play_sfx", &"footstep", p["pos"])
			if not fighting:
				continue
			if _sim_ms < int(p["reload_until"]):
				continue
			if _sim_ms >= int(p["burst_until"]) and _sim_ms >= int(p["pause_until"]):
				# start a new burst after a pause
				p["burst_until"] = _sim_ms + rng.randi_range(1200, 4000)
				p["pause_until"] = int(p["burst_until"]) + rng.randi_range(400, 2000)
			if _sim_ms >= int(p["burst_until"]):
				continue
			var shots: int = 0
			if int(p["rpm"]) <= 0:
				shots = 1
			else:
				p["acc"] = float(p["acc"]) + float(p["rpm"]) / 60.0 * float(TICK_MS) / 1000.0
				shots = int(floor(float(p["acc"])))
				p["acc"] = float(p["acc"]) - float(shots)
			for k: int in range(shots):
				d.call(&"play_weapon", p["w"], &"fire", p["pos"])
				p["mag"] = int(p["mag"]) - 1
				if peer3 == 1:
					_emit(&"weapon_fired", [p["w"], p["pos"], int(p["mag"]), 120])
				if int(p["mag"]) <= 0:
					p["mag"] = int(p["mag_max"])
					p["reload_until"] = _sim_ms + 2000
					d.call(&"play_weapon", p["w"], &"reload", p["pos"])
					if peer3 == 1:
						_emit(&"ammo_changed", [1, 0, 120])
					break
			if shots > 0 and _sim_ms - int(p["hit_ms"]) >= 250:
				p["hit_ms"] = _sim_ms
				var epos := Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(10, 30))
				_emit(&"damage_dealt", [peer3, null, rng.randf_range(8, 40), rng.randf() < 0.15, epos])
				d.call(&"play_sfx", &"enemy_hit_hull", epos)

		if fighting:
			if _sim_ms >= next_kill:
				next_kill = _sim_ms + rng.randi_range(1000, 3000)
				var et: Variant = enemy_types[rng.randi_range(0, enemy_types.size() - 1)]
				var killer: int = rng.randi_range(1, 5)
				_emit(&"enemy_killed", [StringName(str(et)), killer, Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(8, 30)), 25, rng.randf() < 0.2])
				_kills_per_min[minute] = int(_kills_per_min.get(minute, 0)) + 1
			if _sim_ms >= next_hurt:
				next_hurt = _sim_ms + rng.randi_range(2000, 5000)
				var victim: int = rng.randi_range(1, 5)
				_emit(&"player_hurt", [victim, rng.randf_range(5, 25), Vector3(rng.randf_range(-20, 20), 0, 20)])
				if victim == 1:
					_emit(&"player_damaged", [rng.randf_range(5, 25), Vector3(0, 0, 20), false])
			if _sim_ms >= next_callout and not callout_pools.is_empty():
				next_callout = _sim_ms + rng.randi_range(15000, 30000)
				var cpeer: int = rng.randi_range(1, 5)
				d.call(&"bark", callout_pools[rng.randi_range(0, callout_pools.size() - 1)], StringName("peer_%d" % cpeer), (pl[cpeer] as Dictionary)["pos"])
				_ev("callout_bark")
		elif on_foot and _sim_ms >= next_pickup:
			next_pickup = _sim_ms + rng.randi_range(4000, 9000)
			d.call(&"play_sfx", &"pickup_bb", (pl[rng.randi_range(1, 5)] as Dictionary)["pos"])
		if (in_lobby or in_rest) and _sim_ms >= next_ui:
			next_ui = _sim_ms + rng.randi_range(600, 2000)
			var ui_ids: Array = [&"ui_hover", &"ui_hover", &"ui_confirm", &"ui_back"] if in_lobby else [&"ui_hover", &"ui_buy", &"ui_deny", &"ui_confirm"]
			d.call(&"play_ui", ui_ids[rng.randi_range(0, ui_ids.size() - 1)])
			_ev("ui_click")
		if on_foot and _sim_ms >= next_ambient:
			next_ambient = _sim_ms + rng.randi_range(20000, 40000)
			d.call(&"play_sfx", ambient_ids[rng.randi_range(0, ambient_ids.size() - 1)], Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(30, 60)))
			_ev("ambient_oneshot")

		d.call(&"debug_tick")
		_sample_instances()
		if _sim_ms % 1000 == 0:
			_music_samples[_sim_ms / 1000] = StringName(str(d.call(&"get_music_state")))
			await process_frame   # let the autoload pump async bakes / voice jobs (once per sim second)
		# The first PACED_SEC run in real time, so the async match-load prewarm gets the real lobby/intro
		# time before combat (the bakes are wall-clock work on the WorkerThreadPool).
		if _sim_ms < PACED_SEC * 1000:
			while Time.get_ticks_msec() - _real0 < _sim_ms + TICK_MS:
				await process_frame


func _mark_real_time() -> void:
	if _sim_ms == int(COMBAT[0][0]) * 1000:
		_real_combat0 = Time.get_ticks_msec()
	elif _sim_ms == PACED_SEC * 1000:
		_real_paced_end = Time.get_ticks_msec()


func _sample_instances() -> void:
	var counts: Dictionary = sfx.call(&"active_counts")
	for id: Variant in counts.keys():
		var n: int = int(counts[id])
		var sid: StringName = StringName(str(id))
		if n > int(_inst_max.get(sid, 0)):
			_inst_max[sid] = n
		var def: Dictionary = reg.call(&"get_def", sid)
		var mi: int = int(def.get("max_instances", 0))
		if mi > 0 and n > mi:
			_inst_violations[sid] = maxi(int(_inst_violations.get(sid, 0)), n)


# =====================================================================  signal sinks

func _on_sfx_played(id: StringName, variant: int, _bus: StringName) -> void:
	_sfx_total += 1
	var sec: int = _sim_ms / 1000
	_sfx_per_sec[sec] = int(_sfx_per_sec.get(sec, 0)) + 1
	_sfx_per_min[sec / 60] = int(_sfx_per_min.get(sec / 60, 0)) + 1
	var def: Dictionary = reg.call(&"get_def", id)
	var nvar: int = int(def.get("variants", 1))
	if nvar >= 4 and _sfx_last_variant.has(id) and int(_sfx_last_variant[id]) == variant:
		_sfx_variant_violations[id] = int(_sfx_variant_violations.get(id, 0)) + 1
	_sfx_last_variant[id] = variant


func _on_line_started(line_id: StringName, category: StringName, _text: String, _dur: float) -> void:
	_voice_starts.append([_sim_ms, line_id, category])
	if NARRATIVE_CATS.has(category):
		_voice_active_narr[line_id] = true
	else:
		_voice_active_bark[line_id] = true
	_voice_max_narr = maxi(_voice_max_narr, _voice_active_narr.size())
	_voice_max_bark = maxi(_voice_max_bark, _voice_active_bark.size())
	if _voice_active_narr.size() > 1 or _voice_active_bark.size() > _bark_cap:
		_voice_overlap_violations += 1


func _on_line_ended(line_id: StringName, _reason: StringName) -> void:
	_voice_active_narr.erase(line_id)
	_voice_active_bark.erase(line_id)


func _on_music_state(state: StringName) -> void:
	_music_log.append([float(_sim_ms) / 1000.0, state])


# =====================================================================  report

func _pool_of(line_id: String) -> String:
	var rx := RegEx.new()
	rx.compile("^(.*)_\\d+$")
	var m := rx.search(line_id)
	return m.get_string(1) if m != null else line_id


func _check_match_prewarm() -> void:
	print("---- match-load prewarm ----")
	if not d.has_method(&"get_match_prewarm_report"):
		_ok(false, "AudioDirector has the match-load prewarm")
		return
	var rep: Dictionary = d.call(&"get_match_prewarm_report")
	var started: int = int(rep.get("started_ms", -1))
	var to_combat: int = _real_combat0 - started
	print("METRIC: sim match_prewarm reason=%s critical_patches=%s inflight=%s done_ms=%s real_ms_from_start_to_first_combat=%d frame_max_us=%s frames_over_16ms=%s unbaked_at_combat=%s combat_requeues=%s start_cost_us=%s"
		% [rep.get("reason"), rep.get("critical_patches"), rep.get("inflight"), rep.get("done_ms"), to_combat, rep.get("frame_max_us"), rep.get("frames_over_16ms"), rep.get("unbaked_at_combat"), rep.get("combat_requeues"), rep.get("start_cost_us")])
	_ok(str(rep.get("reason", "")).begins_with("match_state:"), "match-load prewarm started by EventBus.match_state_changed (%s)" % rep.get("reason"))
	_ok(int(rep.get("done_ms", -1)) >= 0 and int(rep.get("done_ms", -1)) <= to_combat, "all critical patches baked before the first combat (%s ms <= %d ms)" % [rep.get("done_ms"), to_combat])
	var crit: Dictionary = {}
	for c: Variant in d.call(&"get_critical_ids"):
		crit[str(c)] = true
	var plog: Array = reg.get(&"placeholder_log")
	var pre: Dictionary = {}
	var combat: Dictionary = {}
	var other_60: int = 0
	for e: Variant in plog:
		var ea: Array = e
		var t: int = int(ea[2])
		if t >= _real_paced_end:
			continue
		if not crit.has(str(ea[0])):
			other_60 += 1
			continue
		if t < _real_combat0:
			pre[str(ea[0])] = int(pre.get(str(ea[0]), 0)) + 1
		else:
			combat[str(ea[0])] = int(combat.get(str(ea[0]), 0)) + 1
	print("METRIC: first_60s critical placeholder plays: before_combat=%s in_combat=%s ; non-critical=%d" % [str(pre), str(combat), other_60])
	_ok(combat.is_empty(), "no critical id hits the silent placeholder in combat during the first 60 s (%s)" % str(combat))


func _report_and_assert() -> void:
	_check_match_prewarm()
	print("---- per-minute stats (sim) ----")
	print("min | voice | sfx_starts | max_sfx_per_s | kills | music@end")
	var voice_per_min: Dictionary = {}
	for v: Array in _voice_starts:
		var m: int = int(v[0]) / 60000
		voice_per_min[m] = int(voice_per_min.get(m, 0)) + 1
	var max_voice_min: int = 0
	var max_sfx_sec_overall: int = 0
	for m2: int in range(MATCH_SEC / 60):
		var mx: int = 0
		for s: int in range(m2 * 60, m2 * 60 + 60):
			mx = maxi(mx, int(_sfx_per_sec.get(s, 0)))
		max_sfx_sec_overall = maxi(max_sfx_sec_overall, mx)
		max_voice_min = maxi(max_voice_min, int(voice_per_min.get(m2, 0)))
		print("%3d | %5d | %10d | %13d | %5d | %s" % [m2, int(voice_per_min.get(m2, 0)), int(_sfx_per_min.get(m2, 0)), mx,
			int(_kills_per_min.get(m2, 0)), str(_music_samples.get(m2 * 60 + 59, &"?"))])
	print("METRIC: voice_lines_total=%d max_per_min=%d sfx_starts_total=%d max_sfx_per_sec=%d" % [_voice_starts.size(), max_voice_min, _sfx_total, max_sfx_sec_overall])
	print("METRIC: events=%s" % str(_events))
	var sst: Dictionary = sfx.call(&"stats")
	print("METRIC: sfx totals=%s" % str(sst.get("totals", {})))
	if voice.has_method(&"stats"):
		print("METRIC: voice stats=%s" % str(voice.call(&"stats")))
	print("METRIC: music log=%s" % str(_music_log))

	# voice density
	_ok(max_voice_min <= MAX_VOICE_PER_MIN, "voice lines per minute <= %d (max %d)" % [MAX_VOICE_PER_MIN, max_voice_min])
	var combat_minutes: Array = []
	for m3: int in range(MATCH_SEC / 60):
		var fight_s: int = 0
		for s2: int in range(m3 * 60, m3 * 60 + 60):
			if _in(COMBAT, float(s2)) or (s2 >= BOSS[0] and s2 < BOSS[1]):
				fight_s += 1
		if fight_s >= 30:
			combat_minutes.append(m3)
	var silent: Array = []
	for cm: int in combat_minutes:
		if int(voice_per_min.get(cm, 0)) < 1:
			silent.append(cm)
	_ok(silent.is_empty(), "every combat minute %s has >= 1 voice line (silent: %s)" % [str(combat_minutes), str(silent)])

	# bark repetition (pools with >= 12 lines)
	var seen: Dictionary = {}
	var repeats: Array = []
	var pool_plays: Dictionary = {}
	for v2: Array in _voice_starts:
		var lid: String = str(v2[1])
		var pool: String = _pool_of(lid)
		var size: int = int(lib.call(&"pool_size", StringName(pool)))
		if size < 12:
			continue
		pool_plays[pool] = int(pool_plays.get(pool, 0)) + 1
		if seen.has(lid):
			repeats.append("%s@%ds(first %ds)" % [lid, int(v2[0]) / 1000, int(seen[lid]) / 1000])
		else:
			seen[lid] = int(v2[0])
	print("METRIC: plays in pools>=12 lines: %s" % str(pool_plays))
	_ok(repeats.is_empty(), "no bark line repeated in 10 min for pools >= 12 lines (repeats: %s)" % str(repeats))

	# voice caps
	print("METRIC: voice max concurrent narrative=%d bark=%d (cap %d)" % [_voice_max_narr, _voice_max_bark, _bark_cap])
	_ok(_voice_overlap_violations == 0, "no voice overlap beyond caps (narrative<=1, barks<=%d; violations %d)" % [_bark_cap, _voice_overlap_violations])

	# SFX
	_ok(_sfx_variant_violations.is_empty(), "no back-to-back identical variant for ids with >= 4 variants (%s)" % str(_sfx_variant_violations))
	var top: Array = []
	for k: Variant in _inst_max.keys():
		top.append([int(_inst_max[k]), str(k)])
	top.sort()
	top.reverse()
	print("METRIC: max simultaneous instances (top): %s" % str(top.slice(0, 8)))
	_ok(_inst_violations.is_empty(), "simultaneous instances per id <= max_instances (%s)" % str(_inst_violations))
	_ok(max_sfx_sec_overall <= MAX_SFX_PER_SEC, "SFX starts per second <= %d with 5 players firing (max %d)" % [MAX_SFX_PER_SEC, max_sfx_sec_overall])
	_ok(_sfx_total > 3000, "SFX actually played (%d starts)" % _sfx_total)

	# music flow
	var expect: Array = [
		[10, &"menu"], [27, &"off"], [36, &"explore"], [46, &"combat"], [100, &"combat"], [116, &"combat"],
		[128, &"explore"], [200, &"combat"], [248, &"rest_stop"], [294, &"explore"], [320, &"combat"],
		[392, &"boss"], [450, &"boss"], [520, &"explore"], [540, &"explore"], [590, &"menu"],
	]
	var bad: Array = []
	for e: Array in expect:
		var got: StringName = _music_samples.get(int(e[0]), &"?")
		if got != e[1]:
			bad.append("t=%ds want %s got %s" % [e[0], e[1], got])
	_ok(bad.is_empty(), "music state follows menu/off/explore/combat/rest_stop/boss/menu with hysteresis (%s)" % str(bad))
	var combat_entries: int = 0
	var prev: StringName = &""
	for sec: int in range(MATCH_SEC):
		var st: StringName = _music_samples.get(sec, prev)
		if st == &"combat" and prev != &"combat":
			combat_entries += 1
		prev = st
	_ok(combat_entries == COMBAT.size(), "combat entered once per combat window, no flapping (%d entries for %d windows)" % [combat_entries, COMBAT.size()])
	var exit_s: int = -1
	for sec2: int in range(110, 140):
		if _music_samples.get(sec2, &"") != &"combat":
			exit_s = sec2
			break
	print("METRIC: combat exit after window end at 110 s -> left combat at %d s (hold %d s)" % [exit_s, exit_s - 110])
	_ok(exit_s >= 118 and exit_s <= 125, "combat hysteresis ~10 s after the last activity (left at %d s)" % exit_s)


func _music_players_playing() -> int:
	var n: int = 0
	if music == null:
		return 0
	var stack: Array = [music]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is AudioStreamPlayer and (node as AudioStreamPlayer).playing:
			n += 1
		for c: Node in node.get_children():
			stack.append(c)
	return n


func _music_playing_names() -> Array:
	var out: Array = []
	var stack: Array = [music]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is AudioStreamPlayer and (node as AudioStreamPlayer).playing:
			out.append(str(music.get_path_to(node)) + ":" + str((node as AudioStreamPlayer).stream))
		for ch: Node in node.get_children():
			stack.append(ch)
	return out


func _check_music_disabled() -> void:
	if music == null:
		_ok(false, "music disabled check needs MusicDirector")
		return
	d.call(&"set_debug_clock_ms", -1)
	d.call(&"set_music_enabled", true)
	d.call(&"set_music_state", &"explore", true)
	for i: int in range(5):
		await process_frame
	var before: Dictionary = music.call(&"debug_info") if music.has_method(&"debug_info") else {}
	print("METRIC: before disable playing=%s players_playing=%d" % [before.get("playing"), _music_players_playing()])
	d.call(&"set_music_enabled", false)
	var t_off: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_off < 3000 and _music_players_playing() > 0:
		await process_frame
	print("METRIC: music players stopped %d ms after disable (fade tail); still playing: %s" % [Time.get_ticks_msec() - t_off, str(_music_playing_names())])
	var info: Dictionary = music.call(&"debug_info") if music.has_method(&"debug_info") else {}
	var pp: int = _music_players_playing()
	print("METRIC: after disable state=%s playing=%s players_playing=%d" % [d.call(&"get_music_state"), info.get("playing"), pp])
	_ok(not bool(info.get("playing", true)), "music_enabled=false -> MusicDirector reports not playing")
	_ok(pp == 0, "music_enabled=false -> no music AudioStreamPlayer playing (%d)" % pp)
	_ok(StringName(str(d.call(&"get_music_state"))) == &"off", "music_enabled=false -> state off")


func _check_settings_volumes() -> void:
	var keys := {&"music": &"Music", &"sfx": &"SFX", &"voice": &"Voice", &"ui": &"UI", &"ambient": &"Ambient", &"master": &"Master"}
	var bc_script: Script = load("res://audio/director/BusController.gd")
	var bcn: Node = d.get(&"bus_controller")
	for key: StringName in keys.keys():
		var bname: StringName = keys[key]
		var idx: int = AudioServer.get_bus_index(bname)
		if idx < 0:
			_ok(false, "bus %s exists" % bname)
			continue
		if key == &"master" and bcn != null and bcn.has_method(&"is_focus_muted") and bool(bcn.call(&"is_focus_muted")):
			print("INFO: master focus-muted, skipped")
			continue
		var orig: Variant = settings.call(&"get_value", &"audio", key, 1.0) if settings != null else 1.0
		var db0: float = AudioServer.get_bus_volume_db(idx)
		var target: float = 0.3
		_set_setting(key, target)
		for i: int in range(3):
			await process_frame
		var db1: float = AudioServer.get_bus_volume_db(idx)
		var want: float = float(bc_script.call(&"linear_to_bus_db", target)) if bc_script != null and bc_script.has_method(&"linear_to_bus_db") else linear_to_db(target)
		_set_setting(key, orig)
		for i2: int in range(3):
			await process_frame
		var db2: float = AudioServer.get_bus_volume_db(idx)
		print("METRIC: settings audio.%s %s -> 0.3 : bus %s %.2f dB -> %.2f dB (want %.2f) -> restored %.2f dB" % [key, str(orig), bname, db0, db1, want, db2])
		_ok(absf(db1 - want) < 1.0 and absf(db1 - db0) > 0.5 or absf(float(orig) - target) < 0.01, "Settings audio.%s=0.3 changes bus %s volume (%.1f -> %.1f dB)" % [key, bname, db0, db1])
		_ok(absf(db2 - db0) < 0.5, "bus %s restored after audio.%s restored (%.1f dB)" % [bname, key, db2])


func _set_setting(key: StringName, v: Variant) -> void:
	if settings != null and settings.has_method(&"set_value"):
		settings.call(&"set_value", &"audio", key, v, false)
	else:
		_emit(&"settings_changed", [&"audio", key, v])


func _finish() -> void:
	if d != null:
		if reg != null:
			reg.set(&"nonblocking", false)
			if reg.has_method(&"wait_all_bakes"):
				reg.call(&"wait_all_bakes", true)
		if sfx != null:
			sfx.call(&"stop_all")
			sfx.set(&"listener_override", null)
		if voice != null:
			voice.set(&"listener_override", null)
			if voice.has_method(&"stop_all"):
				voice.call(&"stop_all")
		d.call(&"set_debug_clock_ms", -1)
		d.call(&"set_music_enabled", _orig_music_enabled)
	# restore user settings byte-for-byte
	if settings != null and settings.has_method(&"save_now"):
		settings.call(&"save_now")
	if _settings_existed:
		var f := FileAccess.open(SETTINGS_FILE, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_settings_backup)
			f.close()
	elif FileAccess.file_exists(SETTINGS_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_FILE))
	var same: bool = (not _settings_existed and not FileAccess.file_exists(SETTINGS_FILE)) or (_settings_existed and FileAccess.get_file_as_bytes(SETTINGS_FILE) == _settings_backup)
	_ok(same, "user://settings.cfg restored byte-for-byte")
	if _own and d != null:
		d.queue_free()
	await process_frame
	await process_frame
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
