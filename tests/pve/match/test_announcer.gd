extends SceneTree
## AnnouncerLines tests. Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_announcer.gd

const AL := preload("res://gameplay/match/AnnouncerLines.gd")
const GDD_PATH: String = "res://docs/pve/GDD.md"

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	_test_gdd_verbatim()
	_test_ids_and_tags()
	_test_events()
	_test_shuffle_bag()
	print("RESULT: %d passed, %d failed (original lines: %d, total lines: %d)" % [_passes, _fails, AL.original_line_count(), AL.LINES.size()])
	quit(1 if _fails > 0 else 0)


## Parses the numbered quotes under "**Announcer**" in GDD §9.
func _gdd_announcer_quotes() -> Array:
	var out: Array = []
	var f := FileAccess.open(GDD_PATH, FileAccess.READ)
	if f == null:
		return out
	var inside: bool = false
	var re := RegEx.new()
	re.compile("^\\s*\\d+\\.\\s+\"(.*?)\"")
	while not f.eof_reached():
		var line: String = f.get_line()
		if line.begins_with("**Announcer**"):
			inside = true
			continue
		if not inside:
			continue
		var m: RegExMatch = re.search(line)
		if m != null:
			out.append(m.get_string(1))
		elif not out.is_empty():
			break
	return out


func _test_gdd_verbatim() -> void:
	var quotes: Array = _gdd_announcer_quotes()
	_check(quotes.size() == 16, "parsed 16 GDD announcer quotes (got %d)" % quotes.size())
	var values: Array = AL.LINES.values()
	for q: String in quotes:
		_check(values.has(q), "GDD line verbatim: %s" % q)
	for id: StringName in AL.GDD_IDS:
		_check(AL.has_line(id), "GDD id present: %s" % id)
	_check(AL.GDD_IDS.size() == 16, "16 GDD ids")
	# every GDD id maps to a GDD quote (and the mapping is 1:1)
	var mapped: Dictionary = {}
	for id: StringName in AL.GDD_IDS:
		var raw: String = AL.LINES[id]
		_check(quotes.has(raw), "GDD id %s text is a GDD quote" % id)
		mapped[raw] = true
	_check(mapped.size() == 16, "GDD ids map to 16 distinct quotes")
	# GDD §2 Hunger PA cues ([Stop] -> {stop})
	_check(String(AL.LINES.get(&"ann_stop_contested", "")) == "Occupation of [Stop] contested.".replace("[Stop]", "{stop}"), "§2 contested cue verbatim")
	_check(String(AL.LINES.get(&"ann_raid_inbound", "")) == "[Stop] Hunger critical: raid inbound in 30 seconds.".replace("[Stop]", "{stop}"), "§2 raid cue verbatim")
	var ids_named: Array = [&"ann_campus_closed", &"ann_sector_lost", &"ann_gathering", &"ann_sector_reclaimed", &"ann_dining_property",
		&"ann_hunger_rising", &"ann_boss_engaged", &"ann_weather", &"ann_construction", &"ann_train_crossing", &"ann_student_fallen",
		&"ann_all_revived", &"ann_final_exam", &"ann_reclassified", &"ann_pete_hammer", &"ann_tuition_lasers"]
	for id: StringName in ids_named:
		_check(AL.has_line(id), "brief id present: %s" % id)


func _test_ids_and_tags() -> void:
	_check(AL.original_line_count() >= 30, "at least 30 original lines (%d)" % AL.original_line_count())
	_check(AL.get_line(&"ann_sector_lost", {"location": "Ross-Ade"}) == "Sector Ross-Ade compromised. Deploying more paperwork.", "tag {location} substituted")
	_check(AL.get_line(&"ann_raid_inbound", {"stop": "Ford Dining Court"}) == "Ford Dining Court Hunger critical: raid inbound in 30 seconds.", "tag {stop} substituted")
	_check(AL.get_line(&"nope") == "" and not AL.has_line(&"nope"), "unknown id -> empty")
	var leftover: Array = []
	var dup: Dictionary = {}
	for id: Variant in AL.all_ids():
		var t: String = AL.get_line(id)
		if t.contains("{") or t.contains("}"):
			leftover.append(id)
		if t.strip_edges().is_empty():
			leftover.append(id)
		var raw: String = AL.LINES[id]
		if dup.has(raw):
			leftover.append("dup:" + String(id))
		dup[raw] = true
	_check(leftover.is_empty(), "no unresolved tags / empty / duplicate lines with default tags %s" % str(leftover))
	var tagged: int = 0
	for id: Variant in AL.all_ids():
		var raw: String = AL.LINES[id]
		for k: String in ["{location}", "{stop}", "{name}", "{count}"]:
			if raw.contains(k):
				tagged += 1
				var t2: String = AL.get_line(id, {"location": "LOC", "stop": "STOP", "name": "NAME", "count": 3})
				_check(not t2.contains("{"), "%s substitutes with explicit tags" % id)
				break
	_check(tagged >= 6, "several lines use tags (%d)" % tagged)


func _test_events() -> void:
	var required: Array = [&"match_start", &"objective_complete", &"sector_liberated", &"breather_start", &"breather_end",
		&"rest_stop_captured", &"stop_contested", &"raid_warning", &"train", &"squad_wipe", &"retake", &"extraction", &"victory", &"defeat"]
	for i: int in range(1, 8):
		required.append(StringName("sector_start_S%d" % i))
	for e: StringName in required:
		_check(not AL.lines_for_event(e).is_empty(), "event %s has lines" % e)
	var bad: Array = []
	var any_obj_start: bool = false
	for e: Variant in AL.EVENTS.keys():
		if String(e).begins_with("objective_start_"):
			any_obj_start = true
		for id: Variant in AL.EVENTS[e]:
			if not AL.has_line(id):
				bad.append("%s:%s" % [e, id])
	_check(bad.is_empty(), "every event id resolves %s" % str(bad))
	_check(any_obj_start, "objective_start_<type> events exist")
	_check(AL.lines_for_event(&"sector_start_S4").size() >= 1 and AL.get_line(AL.lines_for_event(&"sector_start_S4")[0]).contains("quiet hours"), "S4 line mentions quiet hours")
	_check(AL.pick_for_event(&"no_such_event", null).is_empty(), "unknown event -> []")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for e: Variant in AL.EVENTS.keys():
		if (AL.EVENTS[e] as Array).size() < 2:
			continue
		var prev: StringName = &""
		var ok: bool = true
		for i: int in 60:
			var p: Array = AL.pick_for_event(e, rng, {"stop": "Wiley"})
			if p.size() != 2 or p[0] == prev or String(p[1]).contains("{"):
				ok = false
			prev = p[0]
		_check(ok, "pick_for_event %s never repeats immediately" % e)
	var victory: String = AL.get_line(AL.lines_for_event(&"victory")[0])
	_check(victory.length() > 0, "victory line: %s" % victory)


func _test_shuffle_bag() -> void:
	var pool: int = AL.FLAVOR_POOL.size()
	var window: int = AL.flavor_window(pool)
	_check(pool >= 8, "flavor pool size %d" % pool)
	_check(window >= 4 and window >= ceili(0.7 * pool) and window < pool, "window %d (>=4, >=70%% of %d, < pool)" % [window, pool])
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var recent: Array = []
	var history: Array = []
	for i: int in 500:
		var p: Array = AL.pick_flavor(rng, recent)
		history.append(p[0])
		if not AL.has_line(p[0]) or String(p[1]).is_empty():
			_check(false, "flavor pick %d valid" % i)
			return
	var viol_last4: int = 0
	var viol_70: int = 0
	var need: int = ceili(0.7 * pool)
	for i: int in history.size():
		for j: int in range(maxi(0, i - 4), i):
			if history[j] == history[i]:
				viol_last4 += 1
		# no repeat until 70% of the pool has played: between two plays of the same id
		# there must be at least `need` - 1 other distinct picks (i.e. the gap >= need)
		for j: int in range(maxi(0, i - need + 1), i):
			if history[j] == history[i]:
				viol_70 += 1
	_check(viol_last4 == 0, "500 picks: no line within the last 4 (%d violations)" % viol_last4)
	_check(viol_70 == 0, "500 picks: no repeat before 70%% of the pool has played (%d violations)" % viol_70)
	var counts: Dictionary = {}
	for id: Variant in history:
		counts[id] = int(counts.get(id, 0)) + 1
	_check(counts.size() == pool, "every flavor line played (%d/%d)" % [counts.size(), pool])
	var mn: int = 1 << 30
	var mx: int = 0
	for v: Variant in counts.values():
		mn = mini(mn, int(v))
		mx = maxi(mx, int(v))
	_check(mn > 0 and float(mx) / float(mn) < 2.5, "flavor distribution reasonably even (min %d, max %d)" % [mn, mx])
	_check(recent.size() <= pool, "recent list bounded (%d)" % recent.size())
