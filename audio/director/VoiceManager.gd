extends Node
## VoiceManager (Audio / VOICE sub-worker). Child of the AudioDirector.
##
## Owns the voice queue and everything that decides *whether* and *when* a line is heard,
## plus the rendering of the line itself:
##   * Two channels: "narrative" (story / announcer / PA: at most 1 line) and "bark"
##     (everything else: at most 1 non-positional bark, up to BARK_CAP = 2 when both
##     overlapping barks are positional and come from different speakers).
##   * Higher priority preempts the playing line on its channel; equal or lower waits.
##   * Queued lines expire after their TTL instead of playing late.
##   * Breathing gap 3-6 s (random) after any line below GAP_EXEMPT_PRIORITY. Lines at or
##     above it (downed/revive 70, announcer 80, story 100) ignore the gap.
##   * Category cooldowns; nag-type categories grow x1.5 on every repeat (reset when the
##     category stays quiet long enough or on notify_state_changed()).
##   * GDD §9: 30% chance to drop a low-priority (< 40) line when 3+ lines are queued.
##   * voice_chatter: off = only priority >= 80; rare = idle/reaction off, bark cooldowns x3
##     and the bark breathing gap x3 (9-18 s).
##   * Barks with a position are culled beyond 40 m (or the pool's max_distance) from the
##     listener (active Camera3D; no camera = everything is in range).
##   * Logic runs on the director clock (director.now_ms()) and duration estimates
##     clamp(0.9 + chars / 15, 1.2, 7.0) s, so it is deterministic under the Dummy driver.
##
## Rendering (only when audio is real, see render_policy):
##   * announcer / aurelius / boss / robots -> res://audio/AureliusVocoder.gd
##     (generate_pcm_buffer, rendered off the main thread, cached as AudioStreamWAV).
##     Non-positional PA -> bus Voice_PA; robots/boss with a position -> Voice_Barks (3D).
##   * player / clerk -> a procedural "voice blip" cadence (syllables counted from the text,
##     pitch + formant scale per speaker, punctuation-aware contour). No fake TTS.
##
## Emits director.subtitle / director.voice_started, EventBus.bark and
## EventBus.announcer_line (all has_signal-guarded). Our own announcer_line emissions are
## remembered so EventRouter can skip them: is_own_emission(line_id).

signal line_started(line_id: StringName, category: StringName, text: String, duration_sec: float)
signal line_ended(line_id: StringName, reason: StringName)   # finished | preempted | stopped

const VOCODER_PATH := "res://audio/AureliusVocoder.gd"

const CH_NARRATIVE := &"narrative"
const CH_BARK := &"bark"
const NARRATIVE_CATEGORIES := [&"story", &"announcer", &"narrative", &"advisor", &"tutorial", &"pa"]
const ROBOT_VOICES := [&"announcer", &"aurelius", &"boss", &"robot"]

const CRITICAL_PRIORITY := 80          # chatter "off" still plays these
const GAP_EXEMPT_PRIORITY := 70        # downed/revive and above ignore / don't cause the gap
const LOW_PRIORITY_THRESHOLD := 40     # below this, the 30% queue-pressure skip applies
const QUEUE_PRESSURE := 3
const QUEUE_SKIP_CHANCE := 0.3
const MAX_QUEUE := 8
const GAP_MIN_MS := 3000
const GAP_MAX_MS := 6000
const BARK_CAP := 2
const DEFAULT_CULL_DISTANCE := 40.0
const NAG_GROWTH := 1.5
const NAG_MAX_SCALE := 8.0
const RARE_COOLDOWN_SCALE := 3.0
const OWN_EMISSION_TTL_MS := 5000
## A foreign announcer_line may wait in our queue behind other PA lines before we voice it,
## so the "already on the bus" mark lives longer than our own-emission mark.
const EXTERNAL_MARK_TTL_MS := 30000
## Announcer dedupe: a PA line whose text or event key (opts.event_key, else pool_id) is already
## playing, queued, or started within this window is dropped (review P1-1 / P1-3).
const ANNOUNCER_DEDUPE_MS := 6000

## Seconds. Categories missing here have no voice-level cooldown.
const CATEGORY_COOLDOWN_SEC := {
	&"announcer": 2.5,
	&"boss": 3.0, &"callout": 3.0, &"clerk": 3.0, &"taunt": 3.0, &"reaction": 3.0, &"idle": 3.0,
	&"nag": 90.0, &"tip": 90.0, &"hint": 60.0, &"advisor_tip": 120.0, &"low_ammo": 20.0,
	&"low_hp": 30.0, &"objective_reminder": 60.0,
}
const NAG_CATEGORIES := [&"nag", &"tip", &"hint", &"advisor_tip", &"low_ammo", &"low_hp", &"objective_reminder"]
const RARE_DISABLED_CATEGORIES := [&"idle", &"reaction"]
## For these categories the cooldown is a minimum gap between starts: a request inside it is queued
## (and starts once the gap has passed, see _try_start) instead of being rejected.
const QUEUED_COOLDOWN_CATEGORIES := [&"announcer"]

# Rendering
const RENDER_RATE := 22050
const VOCODER_RATE := 44100
const VOCODER_MAX_FRAMES := 262144
const MAX_WAV_CACHE := 40
const PLAYERS_PER_KIND := 3

## &"auto": render unless the audio driver is Dummy. &"always" / &"never".
var render_policy: StringName = &"auto"
## Tests: render inline instead of on the WorkerThreadPool.
var render_sync := false
## Vector3 to force a listener position (tests); null = use the active Camera3D.
var listener_override: Variant = null

var rng := RandomNumberGenerator.new()

var _director: Object = null
var _library: Object = null
var _chatter: StringName = &"normal"
var _seq := 0
var _queue: Array[Dictionary] = []
var _narrative: Dictionary = {}
var _barks: Array[Dictionary] = []
var _gap_until := {CH_NARRATIVE: 0, CH_BARK: 0}
var _cat_last_start: Dictionary = {}    # category -> ms
var _nag_scale: Dictionary = {}         # category -> float multiplier
var _own_emissions: Dictionary = {}     # line_id -> expiry ms
var _external_announcer: Dictionary = {}  # line_id -> expiry ms
var _recent_announcer: Array[Dictionary] = []   # {text, key, ms} of started announcer lines
var emitted_by_director := false        # true only while we are emitting announcer_line

var _stats := {
	"accepted": 0, "started": 0, "finished": 0, "preempted": 0, "expired": 0, "queued": 0,
	"rejected_chatter": 0, "rejected_cooldown": 0, "rejected_duplicate": 0, "rejected_culled": 0,
	"rejected_queue_pressure": 0, "rejected_queue_full": 0, "evicted": 0, "rendered": 0,
	"render_cache_hits": 0, "rejected_announcer_dup": 0,
}
var _started_by_category: Dictionary = {}

# Audio
var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _player_for_seq: Dictionary = {}    # seq -> player node
var _follow_for_seq: Dictionary = {}    # seq -> Node3D to follow
var _wav_cache: Dictionary = {}         # key -> {wav, used}
var _cache_tick := 0
var _jobs: Array[Dictionary] = []
var _vocoder_renderer: Object = null
var _eventbus_connected := false


func _init() -> void:
	rng.randomize()


func _ready() -> void:
	_connect_eventbus()


func _exit_tree() -> void:
	for job in _jobs:
		if job.has("task_id"):
			WorkerThreadPool.wait_for_task_completion(int(job["task_id"]))
	_jobs.clear()
	if _vocoder_renderer != null and is_instance_valid(_vocoder_renderer):
		(_vocoder_renderer as Node).free()
	_vocoder_renderer = null


func _process(_delta: float) -> void:
	update(_now())


func setup(director: Object) -> void:
	_director = director
	var settings := _get_root_node("Settings")
	if settings != null and settings.has_method(&"get_value"):
		set_chatter(StringName(str(settings.call(&"get_value", "audio", "voice_chatter", "normal"))))
	_connect_eventbus()


func set_library(lib: Object) -> void:
	_library = lib


func set_seed(n: int) -> void:
	rng.seed = n


func set_chatter(mode: StringName) -> void:
	var m := StringName(str(mode).to_lower())
	if m != &"off" and m != &"rare" and m != &"normal":
		m = &"normal"
	_chatter = m
	var lib := _get_library()
	if lib != null and lib.has_method(&"set_chatter"):
		lib.call(&"set_chatter", m)
	if m == &"off":
		# Drop queued chatter right away; a playing line may finish.
		var kept: Array[Dictionary] = []
		for e in _queue:
			if int(e["priority"]) >= CRITICAL_PRIORITY:
				kept.append(e)
			else:
				_stats["rejected_chatter"] += 1
		_queue = kept


func get_chatter() -> StringName:
	return _chatter


## Resets the x1.5 nag growth (call when the player state that caused the nag changed).
func notify_state_changed(category: StringName = &"") -> void:
	if category == &"":
		_nag_scale.clear()
	else:
		_nag_scale.erase(category)


func is_own_emission(line_id: StringName) -> bool:
	var key := StringName(line_id)
	if emitted_by_director:
		return true
	if not _own_emissions.has(key):
		return false
	return _now() <= int(_own_emissions[key])


# --------------------------------------------------------------------------------------
# Public queue API
# --------------------------------------------------------------------------------------

## opts: speaker, voice, pos (Vector3 | Node3D | null), pool_id, max_distance, channel,
##       emit_event (default true).
## Returns true if the line started or was queued; false if it was rejected.
func play_voice(line_id: StringName, category: StringName, priority: int, ttl: float = 4.0, text: String = "", opts: Dictionary = {}) -> bool:
	var now := _now()
	update(now)
	var cat := StringName(str(category).to_lower())
	var prio := clampi(priority, 0, 100)
	var lid := StringName(line_id)
	if lid == &"":
		lid = StringName("vo_%d" % (_seq + 1))
	var reason := _precheck(lid, cat, prio, opts.get("pos"), float(opts.get("max_distance", DEFAULT_CULL_DISTANCE)), _channel_for(cat, opts), now)
	if reason == "" and _is_announcer_req(cat, opts) and _is_announcer_duplicate(text, _announcer_key(opts), now):
		_stats["rejected_announcer_dup"] += 1
		reason = "rejected_duplicate"
	if reason != "":
		_stats[reason] += 1
		return false
	var e := _make_entry(lid, cat, prio, ttl, text, opts, now)
	if _try_start(e, now, true):
		_stats["accepted"] += 1
		return true
	if float(ttl) <= 0.0:
		_stats["expired"] += 1
		return false
	# GDD §9: queue pressure skip for low-priority lines.
	if prio < LOW_PRIORITY_THRESHOLD and _queue.size() >= QUEUE_PRESSURE and rng.randf() < QUEUE_SKIP_CHANCE:
		_stats["rejected_queue_pressure"] += 1
		return false
	if _queue.size() >= MAX_QUEUE:
		var worst := _worst_queued_index()
		if worst < 0 or int(_queue[worst]["priority"]) >= prio:
			_stats["rejected_queue_full"] += 1
			return false
		_queue.remove_at(worst)
		_stats["evicted"] += 1
	_queue.append(e)
	_stats["queued"] += 1
	_stats["accepted"] += 1
	return true


## Full bark pipeline: chatter/cooldown/distance pre-checks (so a suppressed bark does not
## consume the pool's bag), BarkLibrary.pick(), then play_voice(). Returns the spoken text
## or "" when suppressed.
func bark(pool_id: StringName, speaker: StringName = &"", pos: Variant = null, tags: Dictionary = {}, ttl: float = 2.5) -> String:
	var lib := _get_library()
	if lib == null or not lib.has_method(&"pick"):
		return ""
	var pool: Dictionary = {}
	if lib.has_method(&"get_pool"):
		pool = lib.call(&"get_pool", pool_id)
	if not pool.is_empty():
		var cat := StringName(str(pool.get("category", "idle")))
		var prio := int(pool.get("priority", 20))
		var maxd := float(pool.get("max_distance", DEFAULT_CULL_DISTANCE))
		var reason := _precheck(&"", cat, prio, pos, maxd, _channel_for(cat, {}), _now())
		if reason != "":
			_stats[reason] += 1
			return ""
	var res: Dictionary = lib.call(&"pick", pool_id, speaker, tags)
	if res.is_empty():
		return ""
	var spk: StringName = speaker if speaker != &"" else StringName(str(res.get("voice", "player")))
	var ok := play_voice(res["line_id"], res["category"], int(res["priority"]), ttl, str(res["text"]), {
		"speaker": spk, "voice": res.get("voice", &"player"), "pos": pos,
		"pool_id": pool_id, "max_distance": res.get("max_distance", DEFAULT_CULL_DISTANCE),
	})
	return str(res["text"]) if ok else ""


## Announcer pool -> PA voice + EventBus.announcer_line. Returns the text or "".
## opts.event_key (optional): dedupe key (e.g. "boss_spawn:carillon_overlord"); defaults to the pool id.
func announce(pool_id: StringName, tags: Dictionary = {}, ttl: float = 8.0, opts: Dictionary = {}) -> String:
	var lib := _get_library()
	if lib == null or not lib.has_method(&"pick"):
		return ""
	# Cheap pre-check so a duplicate does not consume the pool's shuffle bag.
	var pre_key := str(opts.get("event_key", "")) if str(opts.get("event_key", "")) != "" else str(pool_id)
	if _is_announcer_duplicate("", pre_key, _now()):
		_stats["rejected_announcer_dup"] += 1
		_stats["rejected_duplicate"] += 1
		return ""
	var res: Dictionary = lib.call(&"pick", pool_id, &"announcer", tags)
	if res.is_empty():
		return ""
	var cat: StringName = res["category"]
	if not NARRATIVE_CATEGORIES.has(cat):
		cat = &"announcer"
	var ok := play_voice(res["line_id"], cat, maxi(int(res["priority"]), CRITICAL_PRIORITY), ttl, str(res["text"]), {
		"speaker": &"announcer", "voice": res.get("voice", &"announcer"), "pool_id": pool_id, "channel": CH_NARRATIVE,
		"event_key": pre_key,
	})
	return str(res["text"]) if ok else ""


func stop_all() -> void:
	_queue.clear()
	_recent_announcer.clear()
	_cat_last_start.erase(&"announcer")   # a hard stop also resets the PA cooldown (replays allowed)
	if not _narrative.is_empty():
		_end_entry(_narrative, &"stopped")
		_narrative = {}
	for b in _barks:
		_end_entry(b, &"stopped")
	_barks.clear()


func clear_queue() -> void:
	_queue.clear()


## Driven by the director's _process (and our own _process; calling it twice per frame is
## harmless because every step is a function of the clock).
func update(now_ms: int) -> void:
	var now := now_ms
	# 1. Finish lines whose (estimated) duration elapsed.
	if not _narrative.is_empty() and now >= int(_narrative["end_ms"]):
		_finish(_narrative, now)
		_narrative = {}
	for i in range(_barks.size() - 1, -1, -1):
		if now >= int(_barks[i]["end_ms"]):
			var b: Dictionary = _barks[i]
			_barks.remove_at(i)
			_finish(b, now)
	# 2. Drop expired queue entries.
	for i in range(_queue.size() - 1, -1, -1):
		if now > int(_queue[i]["expire_ms"]):
			_queue.remove_at(i)
			_stats["expired"] += 1
	# 3. Start queued lines (best priority first, then FIFO). Queued lines never preempt.
	if not _queue.is_empty():
		_queue.sort_custom(_queue_order)
		var i := 0
		while i < _queue.size():
			var e: Dictionary = _queue[i]
			if e["channel"] == CH_BARK and _is_culled(e):
				_queue.remove_at(i)
				_stats["rejected_culled"] += 1
				continue
			if _try_start(e, now, false):
				_queue.remove_at(i)
				continue
			i += 1
	# 4. Rendering + 3D follow + bookkeeping.
	_pump_jobs()
	_update_follow()
	_prune_marks(now)


# --------------------------------------------------------------------------------------
# Introspection
# --------------------------------------------------------------------------------------

func current() -> Dictionary:
	var barks: Array = []
	for b in _barks:
		barks.append(_public(b))
	return {"narrative": _public(_narrative) if not _narrative.is_empty() else {}, "barks": barks}


func queue_snapshot() -> Array:
	var out: Array = []
	var now := _now()
	for e in _queue:
		var d := _public(e)
		d["ttl_left_ms"] = int(e["expire_ms"]) - now
		out.append(d)
	return out


func stats() -> Dictionary:
	var s := _stats.duplicate()
	s["by_category"] = _started_by_category.duplicate()
	s["queue"] = _queue.size()
	s["chatter"] = _chatter
	s["wav_cache"] = _wav_cache.size()
	return s


func gap_until(channel: StringName) -> int:
	return int(_gap_until.get(channel, 0))


func category_cooldown_ms(category: StringName) -> int:
	return _category_cooldown_ms(StringName(category), 0)


static func estimate_duration_sec(text: String) -> float:
	return clampf(0.9 + float(text.length()) / 15.0, 1.2, 7.0)


# --------------------------------------------------------------------------------------
# Internals: gating
# --------------------------------------------------------------------------------------

func _channel_for(cat: StringName, opts: Dictionary) -> StringName:
	var forced := StringName(str(opts.get("channel", "")))
	if forced == CH_NARRATIVE or forced == CH_BARK:
		return forced
	return CH_NARRATIVE if NARRATIVE_CATEGORIES.has(cat) else CH_BARK


## Returns "" if the line may be accepted, otherwise the stats key of the rejection.
func _precheck(lid: StringName, cat: StringName, prio: int, pos: Variant, max_dist: float, channel: StringName, now: int) -> String:
	if _chatter == &"off" and prio < CRITICAL_PRIORITY:
		return "rejected_chatter"
	if _chatter == &"rare" and prio < CRITICAL_PRIORITY and RARE_DISABLED_CATEGORIES.has(cat):
		return "rejected_chatter"
	if lid != &"" and _is_active_or_queued(lid):
		return "rejected_duplicate"
	if not QUEUED_COOLDOWN_CATEGORIES.has(cat) and not _category_ready(cat, prio, now):
		return "rejected_cooldown"
	if channel == CH_BARK and pos != null:
		if _distance_to_listener(pos) > maxf(1.0, max_dist):
			return "rejected_culled"
	return ""


func _category_cooldown_ms(cat: StringName, prio: int) -> int:
	var base := float(CATEGORY_COOLDOWN_SEC.get(cat, 0.0))
	if base <= 0.0:
		return 0
	if NAG_CATEGORIES.has(cat):
		base *= float(_nag_scale.get(cat, 1.0))
	if _chatter == &"rare" and prio < CRITICAL_PRIORITY:
		base *= RARE_COOLDOWN_SCALE
	return int(base * 1000.0)


func _category_ready(cat: StringName, prio: int, now: int) -> bool:
	if not _cat_last_start.has(cat):
		return true
	return now - int(_cat_last_start[cat]) >= _category_cooldown_ms(cat, prio)


## True for PA/announcer requests (narrative channel, announcer category or voice).
func _is_announcer_req(cat: StringName, opts: Dictionary) -> bool:
	if _channel_for(cat, opts) != CH_NARRATIVE:
		return false
	if cat == &"announcer":
		return true
	return StringName(str(opts.get("voice", "")).to_lower()) == &"announcer" or StringName(str(opts.get("speaker", "")).to_lower()) == &"announcer"


func _announcer_key(opts: Dictionary) -> String:
	var k := str(opts.get("event_key", ""))
	if k != "":
		return k
	return str(opts.get("pool_id", ""))


static func _norm_text(text: String) -> String:
	return text.strip_edges().to_lower()


## Text or key already playing, queued, or started within ANNOUNCER_DEDUPE_MS.
func _is_announcer_duplicate(text: String, key: String, now: int) -> bool:
	var t := _norm_text(text)
	if t == "" and key == "":
		return false
	var live: Array[Dictionary] = []
	if not _narrative.is_empty():
		live.append(_narrative)
	live.append_array(_queue)
	for e in live:
		if not bool(e.get("ann", false)):
			continue
		if (t != "" and str(e.get("ann_text", "")) == t) or (key != "" and str(e.get("ann_key", "")) == key):
			return true
	for r in _recent_announcer:
		var age := now - int(r["ms"])
		if age < 0 or age >= ANNOUNCER_DEDUPE_MS:
			continue
		if (t != "" and str(r["text"]) == t) or (key != "" and str(r["key"]) == key):
			return true
	return false


func _is_active_or_queued(lid: StringName) -> bool:
	if not _narrative.is_empty() and _narrative["line_id"] == lid:
		return true
	for b in _barks:
		if b["line_id"] == lid:
			return true
	for e in _queue:
		if e["line_id"] == lid:
			return true
	return false


func _is_culled(e: Dictionary) -> bool:
	var p: Variant = e.get("pos")
	if p == null:
		return false
	if p is Object and not is_instance_valid(p):
		return true   # the speaker is gone
	return _distance_to_listener(p) > float(e.get("max_distance", DEFAULT_CULL_DISTANCE))


func _distance_to_listener(pos: Variant) -> float:
	var target: Variant = _resolve_pos(pos)
	if target == null:
		return 0.0
	var listener: Variant = _listener_pos()
	if listener == null:
		return 0.0
	return (target as Vector3).distance_to(listener as Vector3)


func _resolve_pos(pos: Variant) -> Variant:
	if pos is Vector3:
		return pos
	if pos is Node3D and is_instance_valid(pos) and (pos as Node3D).is_inside_tree():
		return (pos as Node3D).global_position
	return null


func _listener_pos() -> Variant:
	if listener_override is Vector3:
		return listener_override
	if not is_inside_tree():
		return null
	var vp := get_viewport()
	if vp == null:
		return null
	var cam := vp.get_camera_3d()
	if cam == null or not cam.is_inside_tree():
		return null
	return cam.global_position


# --------------------------------------------------------------------------------------
# Internals: starting / finishing
# --------------------------------------------------------------------------------------

func _make_entry(lid: StringName, cat: StringName, prio: int, ttl: float, text: String, opts: Dictionary, now: int) -> Dictionary:
	_seq += 1
	var channel := _channel_for(cat, opts)
	var voice := StringName(str(opts.get("voice", "")).to_lower())
	if voice == &"":
		voice = &"announcer" if channel == CH_NARRATIVE else &"player"
	var speaker := StringName(str(opts.get("speaker", "")))
	if speaker == &"":
		speaker = voice
	var dur := estimate_duration_sec(text if not text.is_empty() else "...........................")
	return {
		"seq": _seq, "line_id": lid, "category": cat, "priority": prio, "text": text,
		"speaker": speaker, "voice": voice, "pos": opts.get("pos"), "channel": channel,
		"pool_id": StringName(str(opts.get("pool_id", ""))),
		"max_distance": float(opts.get("max_distance", DEFAULT_CULL_DISTANCE)),
		"emit_event": bool(opts.get("emit_event", true)),
		"enq_ms": now, "expire_ms": now + int(maxf(0.0, ttl) * 1000.0),
		"dur_ms": int(dur * 1000.0), "start_ms": -1, "end_ms": -1,
		"ann": _is_announcer_req(cat, opts), "ann_key": _announcer_key(opts), "ann_text": _norm_text(text),
	}


func _queue_order(a: Dictionary, b: Dictionary) -> bool:
	if int(a["priority"]) != int(b["priority"]):
		return int(a["priority"]) > int(b["priority"])
	return int(a["seq"]) < int(b["seq"])


func _worst_queued_index() -> int:
	var worst := -1
	for i in _queue.size():
		if worst < 0 or int(_queue[i]["priority"]) < int(_queue[worst]["priority"]) \
				or (int(_queue[i]["priority"]) == int(_queue[worst]["priority"]) and int(_queue[i]["seq"]) < int(_queue[worst]["seq"])):
			worst = i
	return worst


## Starts `e` if its channel allows it. `allow_preempt` is true only for fresh requests.
func _try_start(e: Dictionary, now: int, allow_preempt: bool) -> bool:
	var prio: int = e["priority"]
	if not _category_ready(e["category"], prio, now):
		return false
	var gap_ok := prio >= GAP_EXEMPT_PRIORITY or now >= int(_gap_until[e["channel"]])
	if e["channel"] == CH_NARRATIVE:
		if _narrative.is_empty():
			if not gap_ok:
				return false
			_start(e, now)
			return true
		if allow_preempt and prio > int(_narrative["priority"]):
			_end_entry(_narrative, &"preempted")
			_narrative = {}
			_start(e, now)
			return true
		return false
	# Bark channel.
	if _bark_slot_free(e):
		if not gap_ok:
			return false
		_start(e, now)
		return true
	if allow_preempt:
		var victim := -1
		for i in _barks.size():
			if int(_barks[i]["priority"]) < prio and (victim < 0 or int(_barks[i]["priority"]) < int(_barks[victim]["priority"])):
				victim = i
		if victim >= 0:
			var v: Dictionary = _barks[victim]
			_barks.remove_at(victim)
			if not _bark_slot_free(e):
				_barks.insert(victim, v)   # another bark still blocks; nothing was stopped
				return false
			_end_entry(v, &"preempted")
			_start(e, now)
			return true
	return false


## 1 bark at a time; a 2nd overlapping bark only if both are positional, from different
## speakers (e.g. two robots across a quad). Never more than BARK_CAP.
func _bark_slot_free(e: Dictionary) -> bool:
	if _barks.is_empty():
		return true
	if _barks.size() >= BARK_CAP:
		return false
	if e.get("pos") == null:
		return false
	for b in _barks:
		if b.get("pos") == null or b["speaker"] == e["speaker"]:
			return false
	return true


func _start(e: Dictionary, now: int) -> void:
	e["start_ms"] = now
	e["end_ms"] = now + int(e["dur_ms"])
	if e["channel"] == CH_NARRATIVE:
		_narrative = e
	else:
		_barks.append(e)
	var cat: StringName = e["category"]
	# Nag growth: repeats inside the quiet window grow the cooldown x1.5.
	if NAG_CATEGORIES.has(cat):
		var base_ms := int(float(CATEGORY_COOLDOWN_SEC.get(cat, 60.0)) * 1000.0)
		if _cat_last_start.has(cat) and now - int(_cat_last_start[cat]) < base_ms * 4:
			_nag_scale[cat] = minf(float(_nag_scale.get(cat, 1.0)) * NAG_GROWTH, NAG_MAX_SCALE)
		else:
			_nag_scale[cat] = 1.0
	_cat_last_start[cat] = now
	if bool(e.get("ann", false)):
		_recent_announcer.append({"text": e.get("ann_text", ""), "key": e.get("ann_key", ""), "ms": now})
		while _recent_announcer.size() > 32:
			_recent_announcer.pop_front()
	_stats["started"] += 1
	_started_by_category[cat] = int(_started_by_category.get(cat, 0)) + 1
	_emit_started(e)
	_play_audio(e)


func _finish(e: Dictionary, now: int) -> void:
	if int(e["priority"]) < GAP_EXEMPT_PRIORITY:
		var gap := rng.randi_range(GAP_MIN_MS, GAP_MAX_MS)
		if _chatter == &"rare" and e["channel"] == CH_BARK:
			gap = int(float(gap) * RARE_COOLDOWN_SCALE)   # rare: 9-18 s of quiet between barks
		_gap_until[e["channel"]] = maxi(int(_gap_until[e["channel"]]), int(e["end_ms"]) + gap)
	_stats["finished"] += 1
	_release_audio(e, false)
	line_ended.emit(e["line_id"], &"finished")


func _end_entry(e: Dictionary, reason: StringName) -> void:
	if reason == &"preempted":
		_stats["preempted"] += 1
	_release_audio(e, true)
	line_ended.emit(e["line_id"], reason)


func _public(e: Dictionary) -> Dictionary:
	if e.is_empty():
		return {}
	var pos: Variant = _resolve_pos(e.get("pos"))
	return {
		"line_id": e["line_id"], "category": e["category"], "priority": e["priority"],
		"text": e["text"], "speaker": e["speaker"], "voice": e["voice"], "channel": e["channel"],
		"start_ms": e["start_ms"], "end_ms": e["end_ms"], "pos": pos,
	}


func _emit_started(e: Dictionary) -> void:
	var dur := float(e["dur_ms"]) / 1000.0
	var text: String = e["text"]
	line_started.emit(e["line_id"], e["category"], text, dur)
	if _director != null and is_instance_valid(_director):
		if not text.is_empty() and _director.has_signal(&"subtitle"):
			_director.emit_signal(&"subtitle", e["speaker"], text, dur, e["category"])
		if _director.has_signal(&"voice_started"):
			_director.emit_signal(&"voice_started", e["line_id"], e["category"], text, dur)
	if not bool(e["emit_event"]):
		return
	var bus := _get_root_node("EventBus")
	if bus == null:
		return
	var lid: StringName = e["line_id"]
	if e["channel"] == CH_NARRATIVE and (e["category"] == &"announcer" or e["voice"] == &"announcer"):
		if _external_announcer.has(lid):
			return   # someone else already announced it on the bus; we only voice it
		if bus.has_signal(&"announcer_line"):
			_own_emissions[lid] = _now() + OWN_EMISSION_TTL_MS
			emitted_by_director = true
			bus.emit_signal(&"announcer_line", lid, text)
			emitted_by_director = false
	elif e["channel"] == CH_BARK and bus.has_signal(&"bark"):
		var p: Variant = _resolve_pos(e.get("pos"))
		bus.emit_signal(&"bark", e["speaker"], lid, text, p if p is Vector3 else Vector3.ZERO)


func _prune_marks(now: int) -> void:
	for d in [_own_emissions, _external_announcer]:
		var dead: Array = []
		for k in d:
			if now > int(d[k]):
				dead.append(k)
		for k in dead:
			d.erase(k)


func _connect_eventbus() -> void:
	if _eventbus_connected:
		return
	var bus := _get_root_node("EventBus")
	if bus == null:
		return
	_eventbus_connected = true
	if bus.has_signal(&"announcer_line"):
		var c := Callable(self, &"_on_bus_announcer_line")
		if not bus.is_connected(&"announcer_line", c):
			bus.connect(&"announcer_line", c)
	if bus.has_signal(&"settings_changed"):
		var c2 := Callable(self, &"_on_settings_changed")
		if not bus.is_connected(&"settings_changed", c2):
			bus.connect(&"settings_changed", c2)


func _on_bus_announcer_line(line_id: StringName, _text: String) -> void:
	if emitted_by_director or is_own_emission(line_id):
		return
	_external_announcer[StringName(line_id)] = _now() + EXTERNAL_MARK_TTL_MS


func _on_settings_changed(section: StringName, key: StringName, value: Variant) -> void:
	if str(section) == "audio" and str(key) == "voice_chatter":
		set_chatter(StringName(str(value)))


# --------------------------------------------------------------------------------------
# Rendering + playback
# --------------------------------------------------------------------------------------

func _should_render() -> bool:
	if render_policy == &"never":
		return false
	if render_policy == &"always":
		return true
	return AudioServer.get_driver_name() != "Dummy"


func _play_audio(e: Dictionary) -> void:
	if not _should_render() or not is_inside_tree():
		return
	var key := _render_key(e)
	if _wav_cache.has(key):
		_stats["render_cache_hits"] += 1
		_cache_tick += 1
		_wav_cache[key]["used"] = _cache_tick
		_start_stream(e, _wav_cache[key]["wav"])
		return
	var job := _make_job(e, key)
	if render_sync or not _can_thread():
		_render_job(job)
		_complete_job(job)
	else:
		job["task_id"] = WorkerThreadPool.add_task(_render_job.bind(job), false, "VoiceManager render")
		_jobs.append(job)


func _can_thread() -> bool:
	return OS.get_processor_count() > 1


func _render_key(e: Dictionary) -> String:
	return "%s|%s|%s" % [_render_kind(e), e["speaker"], e["text"] if not str(e["text"]).is_empty() else str(e["line_id"])]


func _render_kind(e: Dictionary) -> StringName:
	return &"vocoder" if ROBOT_VOICES.has(e["voice"]) else &"blip"


func _make_job(e: Dictionary, key: String) -> Dictionary:
	var text: String = e["text"] if not str(e["text"]).is_empty() else str(e["line_id"]).replace("_", " ")
	var job := {
		"seq": e["seq"], "key": key, "kind": _render_kind(e), "text": text,
		"dur": float(e["dur_ms"]) / 1000.0, "bytes": PackedByteArray(), "rate": RENDER_RATE,
	}
	if job["kind"] == &"vocoder":
		if _vocoder_renderer == null:
			var script := load(VOCODER_PATH) as Script
			if script != null:
				_vocoder_renderer = script.new()
		job["vocoder"] = _vocoder_renderer
	else:
		var v := speaker_voice_params(e["speaker"], e["voice"])
		job["f0"] = v["f0"]
		job["formant"] = v["formant"]
		job["seed"] = hash(key)
	return job


## Runs on a worker thread (or inline). Touches only the job dictionary.
static func _render_job(job: Dictionary) -> void:
	if job["kind"] == &"vocoder":
		var voc: Object = job.get("vocoder")
		if voc == null or not voc.has_method(&"generate_pcm_buffer"):
			return
		var frames := clampi(int(float(job["dur"]) * VOCODER_RATE), 4096, VOCODER_MAX_FRAMES)
		var pcm: PackedVector2Array = voc.call(&"generate_pcm_buffer", job["text"], frames)
		job["bytes"] = _decimate_to_s16(pcm, 0.92)
	else:
		job["bytes"] = render_blips(job["text"], float(job["f0"]), float(job["formant"]), int(job["seed"]), RENDER_RATE)


func _pump_jobs() -> void:
	if _jobs.is_empty():
		return
	for i in range(_jobs.size() - 1, -1, -1):
		var job: Dictionary = _jobs[i]
		var tid := int(job["task_id"])
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_jobs.remove_at(i)
			_complete_job(job)


func _complete_job(job: Dictionary) -> void:
	var bytes: PackedByteArray = job["bytes"]
	if bytes.size() < 4:
		return
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(job["rate"])
	wav.stereo = false
	wav.data = bytes
	_stats["rendered"] += 1
	_cache_put(job["key"], wav)
	var e := _active_entry_by_seq(int(job["seq"]))
	if not e.is_empty():
		_start_stream(e, wav)


func _cache_put(key: String, wav: AudioStreamWAV) -> void:
	_cache_tick += 1
	_wav_cache[key] = {"wav": wav, "used": _cache_tick}
	while _wav_cache.size() > MAX_WAV_CACHE:
		var oldest := ""
		var oldest_t := 1 << 62
		for k in _wav_cache:
			if int(_wav_cache[k]["used"]) < oldest_t:
				oldest_t = int(_wav_cache[k]["used"])
				oldest = k
		_wav_cache.erase(oldest)


func _active_entry_by_seq(seq: int) -> Dictionary:
	if not _narrative.is_empty() and int(_narrative["seq"]) == seq:
		return _narrative
	for b in _barks:
		if int(b["seq"]) == seq:
			return b
	return {}


func _start_stream(e: Dictionary, wav: AudioStreamWAV) -> void:
	if not is_inside_tree():
		return
	var seq: int = e["seq"]
	var robot := ROBOT_VOICES.has(e["voice"])
	var bus: StringName
	if e["channel"] == CH_NARRATIVE and robot and e.get("pos") == null:
		bus = _bus(&"Voice_PA", [&"Voice_Aurelius", &"Voice"])
	else:
		bus = _bus(&"Voice_Barks", [&"Voice"])
	var pitch := 1.0
	if robot and e["voice"] != &"announcer":
		var h := absi(hash(str(e["speaker"])))
		pitch = 0.78 if e["voice"] == &"boss" else 0.92 + float(h % 17) * 0.01
	var target: Variant = _resolve_pos(e.get("pos"))
	var node: Node = null
	if target is Vector3:
		var p3 := _free_player_3d()
		p3.bus = bus
		p3.global_position = target
		p3.max_distance = maxf(10.0, float(e["max_distance"]) * 1.25)
		p3.stream = wav
		p3.pitch_scale = pitch
		p3.volume_db = 0.0
		p3.play()
		node = p3
		if e.get("pos") is Node3D:
			_follow_for_seq[seq] = e["pos"]
	else:
		var p2 := _free_player_2d()
		p2.bus = bus
		p2.stream = wav
		p2.pitch_scale = pitch
		p2.volume_db = -1.5 if e["channel"] == CH_BARK else 0.0
		p2.play()
		node = p2
	_player_for_seq[seq] = node
	# Keep the logical slot busy for as long as the audio actually runs.
	var len_ms := int(wav.get_length() / maxf(pitch, 0.01) * 1000.0) + 80
	e["end_ms"] = maxi(int(e["end_ms"]), _now() + len_ms)


func _release_audio(e: Dictionary, fade: bool) -> void:
	var seq: int = e["seq"]
	_follow_for_seq.erase(seq)
	if not _player_for_seq.has(seq):
		return
	var node: Node = _player_for_seq[seq]
	_player_for_seq.erase(seq)
	if node == null or not is_instance_valid(node):
		return
	if not fade or not node.is_inside_tree():
		node.call(&"stop")
		return
	var tw := node.create_tween()
	tw.tween_property(node, "volume_db", -40.0, 0.09)
	tw.tween_callback(Callable(node, &"stop"))


func _update_follow() -> void:
	if _follow_for_seq.is_empty():
		return
	for seq in _follow_for_seq.keys():
		var n: Variant = _follow_for_seq[seq]
		var pl: Variant = _player_for_seq.get(seq)
		if not (n is Node3D) or not is_instance_valid(n) or not (pl is AudioStreamPlayer3D):
			_follow_for_seq.erase(seq)
			continue
		if (n as Node3D).is_inside_tree():
			(pl as AudioStreamPlayer3D).global_position = (n as Node3D).global_position


func _in_use(node: Node) -> bool:
	return _player_for_seq.values().has(node)


func _free_player_2d() -> AudioStreamPlayer:
	for p in _players_2d:
		if not _in_use(p) and not p.playing:
			return p
	if _players_2d.size() < PLAYERS_PER_KIND:
		var p := AudioStreamPlayer.new()
		p.name = "Voice2D_%d" % _players_2d.size()
		add_child(p)
		_players_2d.append(p)
		return p
	for p in _players_2d:
		if not _in_use(p):
			return p
	return _players_2d[0]


func _free_player_3d() -> AudioStreamPlayer3D:
	for p in _players_3d:
		if not _in_use(p) and not p.playing:
			return p
	if _players_3d.size() < PLAYERS_PER_KIND:
		var p := AudioStreamPlayer3D.new()
		p.name = "Voice3D_%d" % _players_3d.size()
		p.unit_size = 6.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.max_db = 3.0
		add_child(p)
		_players_3d.append(p)
		return p
	for p in _players_3d:
		if not _in_use(p):
			return p
	return _players_3d[0]


static func _bus(preferred: StringName, fallbacks: Array) -> StringName:
	if AudioServer.get_bus_index(preferred) >= 0:
		return preferred
	for f in fallbacks:
		if AudioServer.get_bus_index(f) >= 0:
			return f
	return &"Master"


# --------------------------------------------------------------------------------------
# Procedural voices
# --------------------------------------------------------------------------------------

## Stable per-speaker pitch / formant scale. Players 105-210 Hz, clerks 150-250 Hz.
static func speaker_voice_params(speaker: StringName, voice: StringName) -> Dictionary:
	var preset: Dictionary = preload("res://audio/director/VoicePresets.gd").params_for(speaker, voice)
	if not preset.is_empty():
		return preset
	var h := absi(hash(str(speaker) + "#voice"))
	var t := float(h % 1000) / 999.0
	var lo := 105.0
	var hi := 210.0
	if voice == &"clerk":
		lo = 150.0
		hi = 250.0
	var f0 := lerpf(lo, hi, t)
	var formant := lerpf(0.92, 1.12, clampf(t + float((h >> 10) % 100) / 500.0 - 0.1, 0.0, 1.0))
	return {"f0": f0, "formant": formant}


## Counts syllables (vowel groups) per word; used for the blip cadence.
static func syllable_plan(text: String) -> Array:
	var plan: Array = []   # entries: {"v": vowel char, "onset": bool} or {"pause": seconds}
	var lower := text.to_lower()
	var in_vowel := false
	var had_consonant := false
	var word_has_syl := false
	for i in lower.length():
		var c := lower[i]
		if "aeiouy".contains(c):
			# Silent final "e" ("the" keeps it, "time"/"make" do not get a 2nd syllable).
			var at_word_end := i + 1 >= lower.length() or not _is_alnum(lower[i + 1])
			if c == "e" and at_word_end and had_consonant and word_has_syl and not in_vowel:
				in_vowel = false
				had_consonant = true
				continue
			if not in_vowel:
				plan.append({"v": c, "onset": had_consonant})
				word_has_syl = true
			in_vowel = true
			had_consonant = false
		elif (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			in_vowel = false
			had_consonant = true
		else:
			if had_consonant and not word_has_syl:
				plan.append({"v": "e", "onset": true})   # "Hm", "BB", digits
			in_vowel = false
			had_consonant = false
			word_has_syl = false
			var pause := 0.0
			if c == " ":
				pause = 0.045
			elif c == "," or c == ";" or c == ":":
				pause = 0.16
			elif c == "." or c == "!" or c == "?":
				pause = 0.24
			elif c == "-":
				pause = 0.1
			if pause > 0.0:
				if not plan.is_empty() and plan[plan.size() - 1].has("pause"):
					plan[plan.size() - 1]["pause"] = maxf(float(plan[plan.size() - 1]["pause"]), pause)
				else:
					plan.append({"pause": pause})
	if had_consonant and not word_has_syl:
		plan.append({"v": "e", "onset": true})
	while not plan.is_empty() and plan[plan.size() - 1].has("pause"):
		plan.pop_back()
	return plan


static func _is_alnum(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "0" and c <= "9")


const _VOWEL_F1 := {"a": 780.0, "e": 520.0, "i": 330.0, "o": 540.0, "u": 360.0, "y": 340.0}
const _VOWEL_F2 := {"a": 1230.0, "e": 1820.0, "i": 2250.0, "o": 900.0, "u": 820.0, "y": 2100.0}


## Short formant-chirp "voice blip" rendering (mono 16-bit PCM bytes). Deterministic for a
## given (text, f0, formant, seed). Thread-safe (no engine state).
static func render_blips(text: String, f0: float, formant: float, seed: int, rate: int = RENDER_RATE) -> PackedByteArray:
	var plan := syllable_plan(text)
	if plan.is_empty():
		plan = [{"v": "a", "onset": false}]
	var trimmed := text.strip_edges()
	var question := trimmed.ends_with("?")
	var exclaim := trimmed.ends_with("!") or (trimmed.length() > 3 and trimmed == trimmed.to_upper() and trimmed.to_lower() != trimmed)
	var r := RandomNumberGenerator.new()
	r.seed = seed
	# Cap so a long line stays a short cadence (subtitle carries the words).
	var syl_total := 0
	for s in plan:
		if s.has("v"):
			syl_total += 1
	var max_syl := 34
	var sr := float(rate)
	var total_sec := 0.05
	var events: Array = []   # [start_sec, dur_sec, f0_start, f0_end, f1, f2, amp, onset]
	var syl_i := 0
	for s in plan:
		if s.has("pause"):
			total_sec += float(s["pause"])
			continue
		if syl_i >= max_syl:
			break
		var prog := float(syl_i) / float(maxi(1, mini(syl_total, max_syl) - 1))
		var dur := r.randf_range(0.068, 0.105)
		var contour := 1.06 - 0.12 * prog                      # declination
		if question and prog > 0.75:
			contour = 1.0 + 0.22 * (prog - 0.75) / 0.25
		if exclaim:
			contour *= 1.08
		var accent := 1.0 + (0.07 if r.randf() < 0.28 else 0.0) + r.randf_range(-0.035, 0.035)
		var fs := f0 * contour * accent
		var fe := fs * (1.04 if (question and prog > 0.75) else r.randf_range(0.93, 0.98))
		var v: String = s["v"]
		var f1 := float(_VOWEL_F1.get(v, 520.0)) * formant
		var f2 := float(_VOWEL_F2.get(v, 1500.0)) * formant
		var amp := r.randf_range(0.75, 1.0) * (1.12 if exclaim else 1.0)
		events.append([total_sec, dur, fs, fe, f1, f2, amp, bool(s["onset"])])
		total_sec += dur + r.randf_range(0.012, 0.026)
		syl_i += 1
	total_sec += 0.06
	var n := int(total_sec * sr)
	var buf := PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)
	var noise_state := (seed & 0x3fffffff) | 1
	for ev in events:
		var s0 := int(float(ev[0]) * sr)
		var seg_len := int(float(ev[1]) * sr)
		var fs: float = ev[2]
		var fe: float = ev[3]
		var amp: float = ev[6]
		var onset: bool = ev[7]
		# Two RBJ bandpass formants (constant 0 dB peak) fed by a soft sawtooth.
		var c1 := _bp_coefs(float(ev[4]), 5.5, sr)
		var c2 := _bp_coefs(float(ev[5]), 8.0, sr)
		var x1 := 0.0
		var x2 := 0.0
		var a1y1 := 0.0
		var a1y2 := 0.0
		var a2y1 := 0.0
		var a2y2 := 0.0
		var lp := 0.0
		var phase := 0.0
		var att := maxi(1, int(0.008 * sr))
		var rel := maxi(1, int(0.03 * sr))
		var burst := int(0.012 * sr) if onset else 0
		for k in seg_len + rel:
			var idx := s0 + k
			if idx >= n:
				break
			var t := float(k) / float(maxi(1, seg_len))
			var f := lerpf(fs, fe, minf(t, 1.0))
			phase += f / sr
			if phase >= 1.0:
				phase -= 1.0
			var saw := 2.0 * phase - 1.0
			lp += 0.35 * (saw - lp)                     # tame the buzz
			noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
			var white := float(noise_state) / 1073741823.5 - 1.0
			var src := lp + white * 0.04
			var env := 1.0
			if k < att:
				env = float(k) / float(att)
			elif k >= seg_len:
				env = maxf(0.0, 1.0 - float(k - seg_len) / float(rel))
			var o1: float = c1[0] * (src - x2) - c1[1] * a1y1 - c1[2] * a1y2
			var o2: float = c2[0] * (src - x2) - c2[1] * a2y1 - c2[2] * a2y2
			x2 = x1
			x1 = src
			a1y2 = a1y1
			a1y1 = o1
			a2y2 = a2y1
			a2y1 = o2
			var voiced := (o1 * 1.0 + o2 * 0.7 + lp * 0.12) * env
			var cons := 0.0
			if k < burst:
				cons = (white - 0.6 * x2) * 0.35 * (1.0 - float(k) / float(burst))
			buf[idx] += (voiced + cons) * amp
	# Normalize to -2 dBFS peak with a soft clip.
	var peak := 0.0
	for i in n:
		peak = maxf(peak, absf(buf[i]))
	var gain := 0.79 / maxf(peak, 1e-4)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var v := tanh(buf[i] * gain * 1.1) / tanh(1.1)
		out.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return out


static func _bp_coefs(freq: float, q: float, sr: float) -> PackedFloat32Array:
	var w := TAU * clampf(freq, 60.0, sr * 0.45) / sr
	var al := sin(w) / (2.0 * q)
	var ia := 1.0 / (1.0 + al)
	return PackedFloat32Array([al * ia, -2.0 * cos(w) * ia, (1.0 - al) * ia])


## 44.1 kHz stereo vocoder PCM -> 22.05 kHz mono s16 (half-band [1 2 1]/4 smoothing).
static func _decimate_to_s16(pcm: PackedVector2Array, gain: float) -> PackedByteArray:
	var n_in := pcm.size()
	var n := n_in / 2
	var out := PackedByteArray()
	if n <= 0:
		return out
	out.resize(n * 2)
	for i in n:
		var j := i * 2
		var a := pcm[j - 1].x if j > 0 else pcm[j].x
		var b := pcm[j].x
		var c := pcm[j + 1].x if j + 1 < n_in else b
		var v := (a + 2.0 * b + c) * 0.25 * gain
		out.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return out


# --------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------

func _now() -> int:
	if _director != null and is_instance_valid(_director) and _director.has_method(&"now_ms"):
		return int(_director.call(&"now_ms"))
	return Time.get_ticks_msec()


func _get_library() -> Object:
	if _library != null and is_instance_valid(_library):
		return _library
	_library = null
	if _director == null or not is_instance_valid(_director):
		return null
	for prop in [&"bark_library", &"barks", &"_bark_library", &"_barks"]:
		var v: Variant = _director.get(prop)
		if v is Object and is_instance_valid(v) and (v as Object).has_method(&"pick"):
			_library = v
			return _library
	if _director is Node:
		for c in (_director as Node).get_children():
			if c != self and c.has_method(&"pick") and c.has_method(&"pool_ids"):
				_library = c
				return _library
	return null


func _get_root_node(node_name: String) -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null(node_name)
	return null
