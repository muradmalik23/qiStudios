extends Node
## BarkLibrary (Audio / VOICE sub-worker). Loads res://data/audio/barks/*.json, owns
## per-pool anti-repeat pickers, tag filling and speaker / category / pool cooldowns.
##
## Contract (audio/AUDIO_TEAM_CONTRACT.md):
##   setup(director), load_dir(path), pick(pool_id, speaker, tags) -> Dictionary,
##   has_pool(id), pool_ids(), pool_size(id)
## Extensions: set_chatter(mode), set_seed(n), get_pool(id), get_load_errors(),
##   all_line_ids(), can_pick(pool_id, speaker), reset_cooldowns(), stats(),
##   set_pick_mode(mode), pool_history(id).
##
## GDD §9 rotation rules, as implemented here:
##   * Every pool is a no-repeat bag. By default (pick mode "auto") this is CORE's
##     audio/director/ShuffleBag.gd, whose sliding window max(4, ceil(0.7 n) - 1) gives "the
##     last 4 are never eligible; nothing repeats until 70% of the pool has played".
##     Every bag result is re-checked against the lines that were actually played.
##   * When required tags exclude some lines, or ShuffleBag.gd is missing, a built-in
##     picker is used: a line is eligible only if it is not among the last
##     K = clamp(ceil(0.7 * n), min(4, n - 1), n - 1) played lines; among eligible lines the
##     pick is random, weighted toward lines that have waited longest (no starvation). If
##     tags leave nothing outside the 70% window, it is relaxed for that pick, but the
##     last-4 rule stays absolute. Lines missing a required tag are skipped.
##   * Speaker cooldown (pool "speaker_cooldown_sec", default 6 s), category cooldown 3 s,
##     pool cooldown ("pool_cooldown_sec"). Lines with priority >= 70 (downed/revive,
##     announcer, story) ignore the speaker/category cooldowns so they are never blocked by
##     idle chatter; they still respect their own pool cooldown.
##   * voice_chatter: off -> only priority >= 80; rare -> idle/reaction pools disabled and
##     every cooldown x3; normal.

const SHUFFLE_BAG_PATH := "res://audio/director/ShuffleBag.gd"
const DEFAULT_DIR := "res://data/audio/barks"

const DEFAULT_SPEAKER_COOLDOWN_SEC := 6.0
const DEFAULT_CATEGORY_COOLDOWN_SEC := 3.0
const DEFAULT_MAX_DISTANCE := 40.0
const COOLDOWN_EXEMPT_PRIORITY := 70
const CHATTER_OFF_MIN_PRIORITY := 80
const RARE_COOLDOWN_SCALE := 3.0
const REPEAT_FRACTION := 0.7
const HARD_NO_REPEAT := 4
const KNOWN_TAGS: Array[String] = ["name", "enemy", "location", "stop", "boss"]
const VALID_VOICES: Array[String] = ["player", "aurelius", "announcer", "clerk", "boss", "civilian", "civ_a", "civ_b", "civ_c"]

## Category -> default priority (contract "Category priority guide").
const CATEGORY_PRIORITY := {
	&"story": 100, &"announcer": 80, &"downed": 70, &"revive": 70, &"system": 70,
	&"boss": 60, &"callout": 40, &"clerk": 30, &"taunt": 25, &"reaction": 15, &"idle": 10,
}
const RARE_DISABLED_CATEGORIES := [&"idle", &"reaction"]

var rng := RandomNumberGenerator.new()

var _director: Object = null
var _pools: Dictionary = {}          # StringName -> pool Dictionary
var _pool_order: Array[StringName] = []
var _line_index: Dictionary = {}     # line id (String) -> pool id
var _errors: Array[String] = []
var _warned: Dictionary = {}
var _chatter: StringName = &"normal"
var _pick_mode: StringName = &"auto"
var _shuffle_bag_script: Script = null
var _shuffle_bag_checked := false

var _speaker_last_ms: Dictionary = {}   # speaker -> ms
var _category_last_ms: Dictionary = {}  # category -> ms
var _pool_last_ms: Dictionary = {}      # pool -> ms
var _stats := {
	"picks": 0, "rejected_cooldown": 0, "rejected_chatter": 0, "rejected_no_line": 0,
	"rejected_unknown_pool": 0, "skipped_missing_tags": 0,
}


func _init() -> void:
	rng.randomize()


func setup(director: Object) -> void:
	_director = director
	var settings := _get_settings()
	if settings != null and settings.has_method(&"get_value"):
		set_chatter(StringName(str(settings.call(&"get_value", "audio", "voice_chatter", "normal"))))


func set_seed(n: int) -> void:
	rng.seed = n
	for id in _pools:
		var p: Dictionary = _pools[id]
		if p.get("bag") != null and p["bag"] is Object and p["bag"].has_method(&"reset"):
			p["bag"].call(&"reset")


func set_chatter(mode: StringName) -> void:
	var m := StringName(str(mode).to_lower())
	if m != &"off" and m != &"rare" and m != &"normal":
		m = &"normal"
	_chatter = m


func get_chatter() -> StringName:
	return _chatter


## &"auto" (default: ShuffleBag when available, built-in picker otherwise),
## &"shufflebag" (same as auto) or &"gdd70" (always the built-in picker).
func set_pick_mode(mode: StringName) -> void:
	_pick_mode = &"gdd70" if mode == &"gdd70" else &"auto"


func get_pick_mode() -> StringName:
	return _pick_mode


## True when picks go through CORE's ShuffleBag.gd.
func uses_shuffle_bag() -> bool:
	return _pick_mode != &"gdd70" and _get_shuffle_bag_script() != null


# --------------------------------------------------------------------------------------
# Loading
# --------------------------------------------------------------------------------------

func load_dir(path: String = DEFAULT_DIR) -> int:
	var dir := DirAccess.open(path)
	if dir == null:
		_err("BarkLibrary: cannot open bark dir %s" % path)
		return 0
	var files: Array[String] = []
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if not dir.current_is_dir():
			# Exported builds may list "x.json.remap"/"x.json.import"; strip to the source name.
			var name := f.trim_suffix(".remap").trim_suffix(".import")
			if name.get_extension().to_lower() == "json" and not files.has(name):
				files.append(name)
		f = dir.get_next()
	dir.list_dir_end()
	files.sort()
	var loaded := 0
	for file_name in files:
		loaded += load_file(path.path_join(file_name))
	return loaded


## Loads one bark JSON file. Returns the number of pools added.
func load_file(file_path: String) -> int:
	var text := FileAccess.get_file_as_string(file_path)
	if text.is_empty():
		_err("BarkLibrary: empty or unreadable %s" % file_path)
		return 0
	var json := JSON.new()
	if json.parse(text) != OK:
		_err("BarkLibrary: JSON parse error in %s line %d: %s" % [file_path, json.get_error_line(), json.get_error_message()])
		return 0
	return load_data(json.data, file_path)


## Loads already-parsed bark data (also used by tests). Returns pools added.
func load_data(data: Variant, source: String = "<data>") -> int:
	if not (data is Dictionary) or not (data.get("pools") is Array):
		_err("BarkLibrary: %s has no 'pools' array" % source)
		return 0
	var added := 0
	for raw in data["pools"]:
		if not (raw is Dictionary):
			_err("BarkLibrary: %s contains a non-object pool" % source)
			continue
		var pool := _parse_pool(raw, source)
		if pool.is_empty():
			continue
		var id: StringName = pool["id"]
		if _pools.has(id):
			_err("BarkLibrary: duplicate pool id '%s' (%s and %s)" % [id, _pools[id]["source"], source])
			continue
		_pools[id] = pool
		_pool_order.append(id)
		added += 1
	return added


func _parse_pool(raw: Dictionary, source: String) -> Dictionary:
	var id := StringName(str(raw.get("id", "")).strip_edges())
	if id == &"":
		_err("BarkLibrary: pool without id in %s" % source)
		return {}
	var category := StringName(str(raw.get("category", "idle")).strip_edges().to_lower())
	var priority := int(raw.get("priority", CATEGORY_PRIORITY.get(category, 20)))
	var voice := str(raw.get("voice", "player")).strip_edges().to_lower()
	if not VALID_VOICES.has(voice):
		_err("BarkLibrary: pool '%s' has unknown voice '%s' (using player)" % [id, voice])
		voice = "player"
	var lines: Array = []
	var raw_lines: Variant = raw.get("lines", [])
	if not (raw_lines is Array):
		_err("BarkLibrary: pool '%s' lines is not an array" % id)
		raw_lines = []
	for rl in raw_lines:
		var line := _parse_line(rl, id)
		if line.is_empty():
			continue
		var lid: String = line["id"]
		if _line_index.has(lid):
			_err("BarkLibrary: duplicate line id '%s' (pools %s and %s)" % [lid, _line_index[lid], id])
			continue
		_line_index[lid] = id
		lines.append(line)
	if lines.is_empty():
		_err("BarkLibrary: pool '%s' has no valid lines" % id)
	var pool := {
		"id": id,
		"category": category,
		"priority": clampi(priority, 0, 100),
		"voice": StringName(voice),
		"speaker_cooldown_sec": maxf(0.0, float(raw.get("speaker_cooldown_sec", DEFAULT_SPEAKER_COOLDOWN_SEC))),
		"pool_cooldown_sec": maxf(0.0, float(raw.get("pool_cooldown_sec", 0.0))),
		"max_distance": maxf(1.0, float(raw.get("max_distance", DEFAULT_MAX_DISTANCE))),
		"lines": lines,
		"source": source,
		"history": [],       # line indices, most recent last
		"pick_count": 0,
		"last_pick_at": {},  # line index -> pick_count when last played
		"bag": null,
	}
	return pool


func _parse_line(rl: Variant, pool_id: StringName) -> Dictionary:
	var lid := ""
	var text := ""
	var requires: Array[String] = []
	var extra := {}
	if rl is String:
		text = rl
	elif rl is Dictionary:
		lid = str(rl.get("id", "")).strip_edges()
		text = str(rl.get("text", ""))
		var req: Variant = rl.get("requires", [])
		if req is Array:
			for r in req:
				var tag := str(r).strip_edges().trim_prefix("{").trim_suffix("}")
				if tag != "" and not requires.has(tag):
					requires.append(tag)
		for k in ["voice", "priority", "speaker", "category", "trigger"]:
			if rl.has(k):
				extra[k] = rl[k]
	else:
		_err("BarkLibrary: pool '%s' has a non-object line" % pool_id)
		return {}
	text = text.strip_edges()
	if text.is_empty():
		_err("BarkLibrary: pool '%s' line '%s' has empty text" % [pool_id, lid])
		return {}
	# Every {tag} that appears in the text is implicitly required.
	for tag in _tags_in_text(text):
		if not requires.has(tag):
			requires.append(tag)
	if lid == "":
		lid = "%s_auto_%08x" % [pool_id, hash(text) & 0x7fffffff]
	var line := {"id": lid, "text": text, "requires": requires}
	line.merge(extra)
	return line


static func _tags_in_text(text: String) -> Array[String]:
	var out: Array[String] = []
	var i := text.find("{")
	while i >= 0:
		var j := text.find("}", i + 1)
		if j < 0:
			break
		var tag := text.substr(i + 1, j - i - 1).strip_edges()
		if tag != "" and tag.is_valid_identifier() and not out.has(tag):
			out.append(tag)
		i = text.find("{", j + 1)
	return out


# --------------------------------------------------------------------------------------
# Queries
# --------------------------------------------------------------------------------------

func has_pool(id: StringName) -> bool:
	return _pools.has(StringName(id))


func pool_ids() -> Array[StringName]:
	return _pool_order.duplicate()


func pool_size(id: StringName) -> int:
	var p: Dictionary = _pools.get(StringName(id), {})
	return (p.get("lines", []) as Array).size()


## Read-only view of a pool (without picker internals).
func get_pool(id: StringName) -> Dictionary:
	var p: Dictionary = _pools.get(StringName(id), {})
	if p.is_empty():
		return {}
	return {
		"id": p["id"], "category": p["category"], "priority": p["priority"], "voice": p["voice"],
		"speaker_cooldown_sec": p["speaker_cooldown_sec"], "pool_cooldown_sec": p["pool_cooldown_sec"],
		"max_distance": p["max_distance"], "lines": (p["lines"] as Array).duplicate(true), "source": p["source"],
	}


func pool_history(id: StringName) -> Array:
	var p: Dictionary = _pools.get(StringName(id), {})
	return (p.get("history", []) as Array).duplicate()


func get_load_errors() -> Array[String]:
	return _errors.duplicate()


func all_line_ids() -> Array[String]:
	var out: Array[String] = []
	for k in _line_index:
		out.append(str(k))
	return out


func stats() -> Dictionary:
	var s := _stats.duplicate()
	s["pools"] = _pools.size()
	s["lines"] = _line_index.size()
	s["chatter"] = _chatter
	return s


func reset_cooldowns() -> void:
	_speaker_last_ms.clear()
	_category_last_ms.clear()
	_pool_last_ms.clear()


## Cheap pre-check (no state change): would pick() be allowed by chatter + cooldowns?
func can_pick(pool_id: StringName, speaker: StringName = &"") -> bool:
	var p: Dictionary = _pools.get(StringName(pool_id), {})
	if p.is_empty():
		return false
	return _gate(p, speaker, _now()) == ""


# --------------------------------------------------------------------------------------
# Picking
# --------------------------------------------------------------------------------------

## Returns {line_id, text, category, priority, voice, pool_id, speaker, max_distance} or {}.
## Commits the pick (history + cooldowns) when successful.
func pick(pool_id: StringName, speaker: StringName = &"", tags: Dictionary = {}) -> Dictionary:
	var pid := StringName(pool_id)
	var p: Dictionary = _pools.get(pid, {})
	if p.is_empty():
		_stats["rejected_unknown_pool"] += 1
		if not _warned.has(pid):
			_warned[pid] = true
			push_warning("BarkLibrary: unknown bark pool '%s'" % pid)
		return {}
	var now := _now()
	var gate := _gate(p, speaker, now)
	if gate != "":
		_stats[gate] += 1
		return {}
	var str_tags := _normalize_tags(tags)
	var idx := _choose_line(p, str_tags)
	if idx < 0:
		_stats["rejected_no_line"] += 1
		return {}
	var line: Dictionary = p["lines"][idx]
	_commit(p, idx, speaker, now)
	_stats["picks"] += 1
	var category: StringName = StringName(str(line.get("category", p["category"])))
	return {
		"line_id": StringName(line["id"]),
		"text": fill_tags(line["text"], str_tags),
		"category": category,
		"priority": int(line.get("priority", p["priority"])),
		"voice": StringName(str(line.get("voice", p["voice"]))),
		"pool_id": pid,
		"speaker": speaker,
		"max_distance": p["max_distance"],
	}


## Returns "" if allowed, otherwise the stats key of the rejection reason.
func _gate(p: Dictionary, speaker: StringName, now: int) -> String:
	var priority: int = p["priority"]
	var category: StringName = p["category"]
	if _chatter == &"off" and priority < CHATTER_OFF_MIN_PRIORITY:
		return "rejected_chatter"
	if _chatter == &"rare" and RARE_DISABLED_CATEGORIES.has(category) and priority < CHATTER_OFF_MIN_PRIORITY:
		return "rejected_chatter"
	var scale := RARE_COOLDOWN_SCALE if (_chatter == &"rare" and priority < CHATTER_OFF_MIN_PRIORITY) else 1.0
	var pool_cd_ms := int(float(p["pool_cooldown_sec"]) * 1000.0 * scale)
	if pool_cd_ms > 0 and _pool_last_ms.has(p["id"]) and now - int(_pool_last_ms[p["id"]]) < pool_cd_ms:
		return "rejected_cooldown"
	if priority >= COOLDOWN_EXEMPT_PRIORITY:
		return ""
	if speaker != &"" and _speaker_last_ms.has(speaker):
		var spk_cd_ms := int(float(p["speaker_cooldown_sec"]) * 1000.0 * scale)
		if now - int(_speaker_last_ms[speaker]) < spk_cd_ms:
			return "rejected_cooldown"
	if _category_last_ms.has(category):
		var cat_cd_ms := int(DEFAULT_CATEGORY_COOLDOWN_SEC * 1000.0 * scale)
		if now - int(_category_last_ms[category]) < cat_cd_ms:
			return "rejected_cooldown"
	return ""


func _commit(p: Dictionary, idx: int, speaker: StringName, now: int) -> void:
	var hist: Array = p["history"]
	hist.append(idx)
	var keep := maxi(HARD_NO_REPEAT, (p["lines"] as Array).size())
	while hist.size() > keep:
		hist.pop_front()
	p["pick_count"] = int(p["pick_count"]) + 1
	var last_at: Dictionary = p["last_pick_at"]
	last_at[idx] = p["pick_count"]
	_pool_last_ms[p["id"]] = now
	if speaker != &"":
		_speaker_last_ms[speaker] = now
	_category_last_ms[p["category"]] = now


static func repeat_window(n: int) -> int:
	if n <= 1:
		return 0
	return clampi(ceili(REPEAT_FRACTION * float(n)), mini(HARD_NO_REPEAT, n - 1), n - 1)


func _choose_line(p: Dictionary, tags: Dictionary) -> int:
	var lines: Array = p["lines"]
	var n := lines.size()
	if n == 0:
		return -1
	var eligible: Array[int] = []
	for i in n:
		if _line_has_tags(lines[i], tags):
			eligible.append(i)
		else:
			_stats["skipped_missing_tags"] += 1
	if eligible.is_empty():
		return -1
	eligible = _filter_by_trigger(lines, eligible, tags)
	# The bag is only used when every line is eligible; filtering a bag would silently
	# consume lines that were never heard.
	if _pick_mode != &"gdd70" and eligible.size() == n:
		var via_bag := _choose_with_shuffle_bag(p)
		if via_bag >= 0:
			return via_bag
	var hist: Array = p["history"]
	# Strict window first (70% rule), then the absolute last-4 rule.
	for window in [repeat_window(n), mini(HARD_NO_REPEAT, n - 1)]:
		var recent := _recent_set(hist, window)
		var cands: Array[int] = []
		for i in eligible:
			if not recent.has(i):
				cands.append(i)
		if not cands.is_empty():
			return _weighted_oldest(p, cands)
	# Trigger-narrowed subsets can be fully inside the window: avoid only the last line, then any.
	if eligible.size() < n:
		var last_i: int = int(hist[hist.size() - 1]) if not hist.is_empty() else -1
		var soft: Array[int] = []
		for i in eligible:
			if i != last_i:
				soft.append(i)
		return _weighted_oldest(p, soft if not soft.is_empty() else eligible)
	return -1


## Soft "trigger" filter (boss_<short> pools: spot/attack/hurt/phase/kill/death/...).
## tags.trigger set -> lines with that trigger if any exist, else untriggered lines, else all.
## No tags.trigger -> no filtering (every eligible line; keeps bag fairness). Never returns empty.
func _filter_by_trigger(lines: Array, eligible: Array[int], tags: Dictionary) -> Array[int]:
	var want := str(tags.get("trigger", "")).strip_edges().to_lower()
	if want == "":
		return eligible
	var matched: Array[int] = []
	var plain: Array[int] = []
	for i in eligible:
		var trig := str((lines[i] as Dictionary).get("trigger", "")).strip_edges().to_lower()
		if trig == "":
			plain.append(i)
		elif want != "" and trig == want:
			matched.append(i)
	if not matched.is_empty():
		return matched
	if not plain.is_empty():
		return plain
	return eligible


func _recent_set(hist: Array, window: int) -> Dictionary:
	var out := {}
	var start := maxi(0, hist.size() - window)
	for k in range(start, hist.size()):
		out[hist[k]] = true
	return out


## Random pick weighted by how long each candidate has waited (never-played lines weigh most).
func _weighted_oldest(p: Dictionary, cands: Array[int]) -> int:
	if cands.size() == 1:
		return cands[0]
	var count: int = p["pick_count"]
	var last_at: Dictionary = p["last_pick_at"]
	var n: int = (p["lines"] as Array).size()
	var weights: Array[float] = []
	var total := 0.0
	for i in cands:
		var age := float(count - int(last_at[i])) if last_at.has(i) else float(n * 2)
		var w := 1.0 + age
		weights.append(w)
		total += w
	var r := rng.randf() * total
	for k in cands.size():
		r -= weights[k]
		if r <= 0.0:
			return cands[k]
	return cands[cands.size() - 1]


func _choose_with_shuffle_bag(p: Dictionary) -> int:
	var script := _get_shuffle_bag_script()
	if script == null:
		return -1
	var n: int = (p["lines"] as Array).size()
	if p["bag"] == null:
		# -1 = ShuffleBag default window: max(4, ceil(0.7 n) - 1), clamped to n - 2.
		p["bag"] = script.new(n, -1, rng)
	var bag: Object = p["bag"]
	if not bag.has_method(&"next"):
		return -1
	var window := mini(HARD_NO_REPEAT, n - 1)
	if bag.has_method(&"get_window"):
		window = maxi(window, int(bag.call(&"get_window")))
	# Verify against what was actually played (built-in picks may have interleaved).
	var recent := _recent_set(p["history"], window)
	for _attempt in 3:
		var i := int(bag.call(&"next"))
		if i < 0 or i >= n:
			return -1
		if not recent.has(i):
			return i
	return -1


func _get_shuffle_bag_script() -> Script:
	if not _shuffle_bag_checked:
		_shuffle_bag_checked = true
		if ResourceLoader.exists(SHUFFLE_BAG_PATH):
			_shuffle_bag_script = load(SHUFFLE_BAG_PATH) as Script
	return _shuffle_bag_script


# --------------------------------------------------------------------------------------
# Tags
# --------------------------------------------------------------------------------------

func _normalize_tags(tags: Dictionary) -> Dictionary:
	var out := {}
	for k in tags:
		var key := str(k).strip_edges().trim_prefix("{").trim_suffix("}")
		var v: Variant = tags[k]
		if v == null:
			continue
		var s := str(v).strip_edges()
		if s.is_empty():
			continue
		out[key] = s
	return out


static func _line_has_tags(line: Dictionary, tags: Dictionary) -> bool:
	for t in line.get("requires", []):
		if not tags.has(t):
			return false
	return true


## Replaces {tag} tokens. Unknown tokens with no value are left untouched (the picker never
## selects such lines because every {tag} in the text is required).
static func fill_tags(text: String, tags: Dictionary) -> String:
	var out := text
	for k in tags:
		out = out.replace("{%s}" % k, str(tags[k]))
	return out


# --------------------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------------------

func _now() -> int:
	if _director != null and is_instance_valid(_director) and _director.has_method(&"now_ms"):
		return int(_director.call(&"now_ms"))
	return Time.get_ticks_msec()


func _get_settings() -> Node:
	if not is_inside_tree():
		var ml := Engine.get_main_loop()
		if ml is SceneTree:
			return (ml as SceneTree).root.get_node_or_null("Settings")
		return null
	return get_node_or_null("/root/Settings")


func _err(msg: String) -> void:
	_errors.append(msg)
	push_warning(msg)
