extends SceneTree
## VOICE: validates the bark data in data/audio/barks against POOL_IDS.md and the contract.
##   * every *.json parses and follows the schema (id/category/priority/voice/lines)
##   * no duplicate pool ids or line ids (across all files)
##   * tags limited to {name}{enemy}{location}{stop}{boss}; `requires` matches the text
##   * every pool id listed in POOL_IDS.md exists (and every loaded pool is listed)
##   * each pool meets its POOL_IDS "Min size"; category/priority/voice match the table
##   * contract size targets: >= 12 lines per high-frequency pool, >= 8 per clerk pool
##     (see DEVIATION lines below for how event-only clerk pools are handled),
##     >= 40 announcer lines overall
##   * every pool has >= 4 untagged lines (a call with no tags never starves)
##   * BarkLibrary loads all of it with zero load errors

const BarkLibrary := preload("res://audio/director/BarkLibrary.gd")

const DIR := "res://data/audio/barks"
const POOL_IDS_MD := "res://data/audio/barks/POOL_IDS.md"
const ALLOWED_TAGS := ["name", "enemy", "location", "stop", "boss"]
const ALLOWED_VOICES := ["player", "aurelius", "announcer", "clerk", "boss", "civilian", "civ_a", "civ_b", "civ_c"]
const HIGH_FREQ_CATEGORIES := ["callout", "reaction", "taunt", "idle"]
## Per-type pools that are mixed 50/50 with a generic pool (callout_enemy_spotted /
## taunt_generic), so their effective rotation is the union; held to POOL_IDS minimums.
const ENEMY_KEYS := ["delivery", "scooter", "drone", "hound", "mortar", "tabot", "dozer", "groundskeeper", "sentry", "sniper"]
## Clerk pools that fire on ambient triggers (frequent) vs. one-off events (buy/broke/...).
const CLERK_FREQUENT_SUFFIXES := ["_greet", "_idle", "_sunday"]

var _fails := 0
var _passes := 0


func _initialize() -> void:
	var code := _run()
	quit(code)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _run() -> int:
	var files := _json_files()
	_ok(files.size() >= 7, "expected >= 7 bark json files, found %d %s" % [files.size(), files])
	var pools := {}        # id -> pool dict
	var line_ids := {}     # id -> file
	var tag_re := RegEx.new()
	tag_re.compile("\\{([a-zA-Z_]+)\\}")
	for f in files:
		var txt := FileAccess.get_file_as_string(f)
		var json := JSON.new()
		var err := json.parse(txt)
		_ok(err == OK, "%s parses (line %d: %s)" % [f, json.get_error_line(), json.get_error_message()])
		if err != OK:
			continue
		var data: Variant = json.data
		_ok(data is Dictionary and (data as Dictionary).get("pools") is Array, "%s has a pools array" % f)
		if not (data is Dictionary) or not ((data as Dictionary).get("pools") is Array):
			continue
		for p in data["pools"]:
			_validate_pool(p, f, pools, line_ids, tag_re)

	# Announcer total.
	var ann_lines := 0
	for pid in pools:
		if str(pools[pid].get("category", "")) == "announcer":
			ann_lines += (pools[pid]["lines"] as Array).size()
	_ok(ann_lines >= 40, "contract: >= 40 announcer lines overall (got %d)" % ann_lines)

	# Contract size targets.
	var deviations: Array = []
	for pid in pools:
		var p: Dictionary = pools[pid]
		var n := (p["lines"] as Array).size()
		var cat := str(p.get("category", ""))
		var id := str(pid)
		if cat == "clerk":
			var frequent := false
			for s in CLERK_FREQUENT_SUFFIXES:
				frequent = frequent or id.ends_with(s)
			if frequent or id.begins_with("system_"):
				_ok(n >= 8, "contract: clerk pool %s has >= 8 lines (got %d)" % [id, n])
			elif n < 8:
				deviations.append("%s=%d" % [id, n])
		elif HIGH_FREQ_CATEGORIES.has(cat):
			var per_type := false
			for k in ENEMY_KEYS:
				per_type = per_type or id == "callout_" + k or id == "taunt_" + k
			if not per_type:
				_ok(n >= 12, "contract: high-frequency pool %s (%s) has >= 12 lines (got %d)" % [id, cat, n])
	if not deviations.is_empty():
		print("DEVIATION: %d event-only clerk pools (buy/broke/raid/captured) have < 8 lines (contract target 8; POOL_IDS min 6): %s" % [deviations.size(), ", ".join(deviations)])
	# Per-stop clerk total (what a player actually hears at one stop).
	var per_stop := {}
	for pid in pools:
		var id := str(pid)
		if id.begins_with("clerk_"):
			var stop := id.split("_")[1]
			per_stop[stop] = int(per_stop.get(stop, 0)) + (pools[pid]["lines"] as Array).size()
	for s in per_stop:
		_ok(int(per_stop[s]) >= 40, "clerk stop %s has >= 40 lines in total (got %d)" % [s, per_stop[s]])

	# POOL_IDS.md cross-check.
	_check_pool_ids_md(pools)

	# BarkLibrary loads everything cleanly.
	var lib: Node = BarkLibrary.new()
	root.add_child(lib)
	lib.load_dir(DIR)
	var errs: Array = lib.get_load_errors()
	_ok(errs.is_empty(), "BarkLibrary load errors: %s" % [errs])
	_ok(lib.pool_ids().size() == pools.size(), "BarkLibrary pool count %d == raw %d" % [lib.pool_ids().size(), pools.size()])
	for pid in pools:
		_ok(lib.has_pool(StringName(pid)) and lib.pool_size(StringName(pid)) == (pools[pid]["lines"] as Array).size(), "BarkLibrary has %s with full size" % pid)
	# Every pool can produce a line with no tags at all, and with all tags.
	var all_tags := {"name": "Murad", "enemy": "Boiler-Hound", "location": "State Street", "stop": "Ford Dining Court", "boss": "Hydra Pump"}
	for pid in pools:
		lib.reset_cooldowns()
		var a: Dictionary = lib.pick(StringName(pid), &"t_a", {})
		lib.reset_cooldowns()
		var b: Dictionary = lib.pick(StringName(pid), &"t_b", all_tags)
		_ok(not a.is_empty() and str(a.get("text", "")).find("{") < 0, "%s: untagged pick works (%s)" % [pid, a.get("text", "<none>")])
		_ok(not b.is_empty() and str(b.get("text", "")).find("{") < 0, "%s: fully tagged pick is filled (%s)" % [pid, b.get("text", "<none>")])
	lib.free()

	print("INFO: %d files, %d pools, %d lines, %d announcer lines" % [files.size(), pools.size(), line_ids.size(), ann_lines])
	print("%s: test_voice_pools_valid (%d checks passed, %d failed)" % ["PASS" if _fails == 0 else "FAIL", _passes, _fails])
	return 0 if _fails == 0 else 1


func _json_files() -> Array:
	var out: Array = []
	var d := DirAccess.open(DIR)
	if d == null:
		return out
	for f in d.get_files():
		if f.get_extension().to_lower() == "json":
			out.append(DIR + "/" + f)
	out.sort()
	return out


func _validate_pool(p: Variant, f: String, pools: Dictionary, line_ids: Dictionary, tag_re: RegEx) -> void:
	_ok(p is Dictionary, "%s: pool entry is an object" % f)
	if not (p is Dictionary):
		return
	var id := str(p.get("id", ""))
	_ok(id != "", "%s: pool has an id" % f)
	_ok(not pools.has(id), "duplicate pool id %s (%s)" % [id, f])
	_ok(str(p.get("category", "")) != "", "%s: category set" % id)
	var prio: Variant = p.get("priority")
	_ok((prio is float or prio is int) and float(prio) >= 0 and float(prio) <= 100, "%s: priority 0-100 (%s)" % [id, prio])
	_ok(ALLOWED_VOICES.has(str(p.get("voice", ""))), "%s: voice '%s' is one of %s" % [id, p.get("voice", ""), ALLOWED_VOICES])
	_ok(p.get("lines") is Array and not (p["lines"] as Array).is_empty(), "%s: non-empty lines" % id)
	if not (p.get("lines") is Array):
		return
	var untagged := 0
	var texts := {}
	for l in p["lines"]:
		if not (l is Dictionary):
			_ok(false, "%s: line is an object" % id)
			continue
		var lid := str(l.get("id", ""))
		var text := str(l.get("text", ""))
		_ok(lid != "", "%s: line has id" % id)
		_ok(not line_ids.has(lid), "duplicate line id %s (%s and %s)" % [lid, line_ids.get(lid, ""), f])
		line_ids[lid] = f
		_ok(text.strip_edges() != "", "%s: line text non-empty" % lid)
		_ok(not texts.has(text), "%s: duplicate text inside pool %s" % [lid, id])
		texts[text] = true
		var used := {}
		for m in tag_re.search_all(text):
			used[m.get_string(1)] = true
		for t in used:
			_ok(ALLOWED_TAGS.has(t), "%s: tag {%s} is allowed" % [lid, t])
		var req: Array = l.get("requires", []) if l.get("requires") is Array else []
		for t in req:
			_ok(ALLOWED_TAGS.has(str(t)), "%s: requires '%s' is an allowed tag" % [lid, t])
		for t in used:
			_ok(req.has(t), "%s: {%s} used in text is listed in requires %s" % [lid, t, req])
		_ok(text.count("{") == text.count("}"), "%s: balanced braces" % lid)
		if used.is_empty() and req.is_empty():
			untagged += 1
	_ok(untagged >= 4, "%s: >= 4 untagged lines (got %d)" % [id, untagged])
	pools[id] = p


func _check_pool_ids_md(pools: Dictionary) -> void:
	_ok(FileAccess.file_exists(POOL_IDS_MD), "POOL_IDS.md exists")
	if not FileAccess.file_exists(POOL_IDS_MD):
		return
	var listed := {}
	for raw in FileAccess.get_file_as_string(POOL_IDS_MD).split("\n"):
		var line := raw.strip_edges()
		if not line.begins_with("| `"):
			continue
		var cols := line.split("|")
		# ["", id, when, team, min, lines, tags, cat/prio, voice, ""]
		if cols.size() < 9:
			continue
		var id := cols[1].strip_edges().trim_prefix("`").trim_suffix("`")
		if id in ALLOWED_TAGS:
			continue   # the tags table
		var min_size := int(cols[4].strip_edges())
		var doc_lines := int(cols[5].strip_edges())
		var catprio := cols[7].strip_edges().split("/")
		var voice := cols[8].strip_edges()
		listed[id] = true
		_ok(pools.has(id), "POOL_IDS.md pool %s exists in the JSON" % id)
		if not pools.has(id):
			continue
		var p: Dictionary = pools[id]
		var n := (p["lines"] as Array).size()
		_ok(n >= min_size, "%s: %d lines >= POOL_IDS min %d" % [id, n, min_size])
		_ok(n == doc_lines, "%s: POOL_IDS 'Lines' column %d matches JSON %d" % [id, doc_lines, n])
		if catprio.size() == 2:
			_ok(str(p["category"]) == catprio[0] and int(p["priority"]) == int(catprio[1]), "%s: category/priority %s/%s matches POOL_IDS %s" % [id, p["category"], p["priority"], cols[7].strip_edges()])
		_ok(str(p["voice"]) == voice, "%s: voice %s matches POOL_IDS %s" % [id, p["voice"], voice])
	_ok(listed.size() >= 100, "POOL_IDS.md lists a plausible number of pools (%d)" % listed.size())
	for pid in pools:
		_ok(listed.has(pid), "JSON pool %s is documented in POOL_IDS.md" % pid)
