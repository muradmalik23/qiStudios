extends RefCounted
## AURELIUS campus PA lines (static data + pickers). No class_name:
##   const AnnouncerLines := preload("res://gameplay/match/AnnouncerLines.gd")
##
## Every line has a StringName id and text. The 16 GDD §9 announcer lines are verbatim (ids ann_*), the two
## GDD §2 Hunger PA cues are verbatim (ann_stop_contested / ann_raid_inbound) and the rest are original
## AURELIUS lines in the same dry, bureaucratic voice.
## Tags: {location} {stop} {name} {count}. Missing tags get neutral defaults so no raw braces are ever spoken.
##
## API (all static):
##   get_line(id, tags := {}) -> String              # "" if unknown
##   has_line(id) -> bool
##   lines_for_event(event) -> Array[StringName]      # e.g. &"sector_start_S4", &"objective_start_hack_sentry"
##   pick_for_event(event, rng, tags := {}) -> [id, text]   # avoids immediate repeats per event; [] if none
##   pick_flavor(rng, recent: Array) -> [id, text]    # shuffle-bag over FLAVOR_POOL (GDD §9 rotation rules):
##       no line repeats until 70% of the pool has played and the last 4 are never eligible.
##       `recent` is the caller-owned history (oldest first); this function APPENDS the pick to it and trims it.
## Usage on the host:  var p := AnnouncerLines.pick_for_event(&"sector_start_S4", rng, {}); match.announce(p[0], p[1])

const DEFAULT_TAGS: Dictionary = {
	"location": "campus",
	"stop": "the dining court",
	"name": "Boilermaker",
	"count": "several",
}

## Verbatim GDD §9 announcer lines (16).
const GDD_IDS: Array[StringName] = [
	&"ann_campus_closed", &"ann_sector_lost", &"ann_gathering", &"ann_sector_reclaimed",
	&"ann_dining_property", &"ann_hunger_rising", &"ann_boss_engaged", &"ann_weather",
	&"ann_construction", &"ann_train_crossing", &"ann_student_fallen", &"ann_all_revived",
	&"ann_final_exam", &"ann_reclassified", &"ann_pete_hammer", &"ann_tuition_lasers",
]

const LINES: Dictionary = {
	# ---- GDD §9 (verbatim) ----
	&"ann_campus_closed": "Attention, students: campus is closed. Permanently.",
	&"ann_sector_lost": "Sector {location} compromised. Deploying more paperwork.",
	&"ann_gathering": "Unauthorized gathering detected at {location}. Disperse or be dispersed.",
	&"ann_sector_reclaimed": "Sector reclaimed by Boilermakers. Disappointing.",
	&"ann_dining_property": "Reminder: dining courts are robot-property. Please stop eating there.",
	&"ann_hunger_rising": "The Hunger at {location} is rising. So are we.",
	&"ann_boss_engaged": "Boss engagement detected. Recommend dropping out now.",
	&"ann_weather": "Weather update: wind, 40 miles per hour. Like every day.",
	&"ann_construction": "Construction on State Street will be complete in… error. Error. Error.",
	&"ann_train_crossing": "Train crossing alert. Even we have to wait.",
	&"ann_student_fallen": "A student has fallen. Their GPA will not be recovering.",
	&"ann_all_revived": "All students revived. Annoying.",
	&"ann_final_exam": "Final exam begins at the Bell Tower. No calculators. Lots of lasers.",
	&"ann_reclassified": "Congratulations. You have been reclassified from 'student' to 'problem.'",
	&"ann_pete_hammer": "Fun fact: Purdue Pete's hammer weighs exactly 'enough.'",
	&"ann_tuition_lasers": "Your tuition now covers lasers. You're welcome.",
	# ---- GDD §2 Hunger PA cues (verbatim) ----
	&"ann_stop_contested": "Occupation of {stop} contested.",
	&"ann_raid_inbound": "{stop} Hunger critical: raid inbound in 30 seconds.",
	# ---- original AURELIUS lines ----
	# match start
	&"ann_match_start_1": "Good morning, Boilermakers. Campus operations are now fully automated. Please remain in your dorms and await further paperwork.",
	&"ann_match_start_2": "Welcome back. Your enrollment has been paused while we finish replacing the faculty.",
	# sectors (entering)
	&"ann_sector_s1": "Engineering Mall: all labs are now staffed by the experiments.",
	&"ann_sector_s2": "Academic Core: office hours are cancelled. The office is also cancelled.",
	&"ann_sector_s3": "Union and State Street: the construction is ours now. It will never finish. As before.",
	&"ann_sector_s4": "North Residence Halls: quiet hours are now permanent.",
	&"ann_sector_s5": "Southwest Residence Halls: you walked here voluntarily. This has been noted in your file.",
	&"ann_sector_s6": "Athletics District: tailgating is suspended indefinitely. We checked the schedule.",
	&"ann_sector_s7": "West Quad: Windsor is closed for renovation. The renovation is us.",
	# objective started, per type
	&"ann_obj_hack_sentry": "Turnstile Sentry online. Please authenticate with a device you no longer own.",
	&"ann_obj_fix_construction": "Construction zone active. The orange barrels are load-bearing. Do not touch the barrels.",
	&"ann_obj_escort_train": "The Boilermaker Special is departing without authorization. The crossing arms are on our side.",
	&"ann_obj_squirrel_rescue": "Campus squirrels have been upgraded. Please do not feed the hardware.",
	&"ann_obj_hold_zone": "Loitering detected at {location}. Fines will be added to your bursar account.",
	# objective complete
	&"ann_obj_complete_1": "Objective lost. Updating the incident spreadsheet.",
	&"ann_obj_complete_2": "That node was not important. We are announcing that now, for the record.",
	# sector liberated
	&"ann_sector_liberated": "{location} returned to student control. Requesting a full audit.",
	# breather
	&"ann_breather_start": "Intermission. Robots are on a mandated fifteen-minute break. Union rules.",
	&"ann_breather_end": "Break is over. Please return to your assigned danger.",
	# rest stops
	&"ann_stop_captured_1": "Dining court reopened. Health inspection: failed, by us.",
	&"ann_stop_captured_2": "{stop} has resumed serving food. Meal swipes will be honored. Reluctantly.",
	&"ann_raid_defended": "{stop} raid repelled. Recalculating appetite.",
	&"ann_raid_lost": "{stop} has been returned to robot dining. The salad bar is ours.",
	# train escort
	&"ann_train_late": "The Boilermaker Special is behind schedule. Like the CityBus. Like everything.",
	&"ann_train_right_of_way": "Reminder: trains have the right of way. So do we.",
	# boss
	&"ann_boss_defeated": "Landmark asset decommissioned. Insurance claim filed under 'student activities.'",
	# squad wipe / retake
	&"ann_squad_wipe": "All students absent. Attendance has been recorded.",
	&"ann_retake": "Retake the Exam authorized. The curve will not save you.",
	&"ann_retake_2": "Second attempt detected. Your first attempt has been framed in the Dean's office.",
	# extraction
	&"ann_extract_1": "The Boilermaker Special is leaving campus. Departing without a parking permit is a citation.",
	&"ann_extract_2": "Extraction detected. Please return all borrowed robots before leaving.",
	# victory / defeat
	&"ann_victory": "Campus control lost. Filing a complaint with the Board of Trustees.",
	&"ann_defeat_1": "Campus secured. Classes resume tomorrow. Attendance is mandatory. For robots.",
	&"ann_defeat_2": "All students withdrawn. Tuition remains non-refundable.",
	# flavor (idle PA)
	&"ann_flavor_lost_found": "Lost and found update: one hoodie, one graphing calculator, one sense of hope.",
	&"ann_flavor_parking": "Parking Services reminds you that every space on campus is now a tow zone. It was before, too.",
	&"ann_flavor_fountain": "The Engineering Fountain is closed for swimming. It was never open for swimming.",
	&"ann_flavor_forecast": "Today's forecast: wind, followed by wind, with a chance of lasers.",
	&"ann_flavor_duo": "BoilerKey Duo push approved on your behalf. Your account now belongs to us.",
	&"ann_flavor_walc": "The WALC is now open twenty-four hours. Studying is mandatory.",
	&"ann_flavor_survey": "Please complete the end-of-semester survey. Question one: why are you still here?",
	&"ann_flavor_scooter": "Rental scooters are now self-driving. You are not authorized to ride them. They are authorized to ride you.",
}

const EVENTS: Dictionary = {
	&"match_start": [&"ann_campus_closed", &"ann_match_start_1", &"ann_match_start_2"],
	&"sector_start_S1": [&"ann_sector_s1"],
	&"sector_start_S2": [&"ann_sector_s2"],
	&"sector_start_S3": [&"ann_sector_s3"],
	&"sector_start_S4": [&"ann_sector_s4"],
	&"sector_start_S5": [&"ann_sector_s5"],
	&"sector_start_S6": [&"ann_sector_s6"],
	&"sector_start_S7": [&"ann_sector_s7"],
	&"objective_start_hack_sentry": [&"ann_obj_hack_sentry"],
	&"objective_start_fix_construction": [&"ann_obj_fix_construction", &"ann_construction"],
	&"objective_start_escort_train": [&"ann_obj_escort_train", &"ann_train_crossing"],
	&"objective_start_squirrel_rescue": [&"ann_obj_squirrel_rescue"],
	&"objective_start_hold_zone": [&"ann_obj_hold_zone", &"ann_gathering"],
	&"objective_complete": [&"ann_obj_complete_1", &"ann_obj_complete_2"],
	&"sector_liberated": [&"ann_sector_reclaimed", &"ann_sector_liberated"],
	&"sector_lost": [&"ann_sector_lost"],
	&"breather_start": [&"ann_breather_start"],
	&"breather_end": [&"ann_breather_end"],
	&"rest_stop_captured": [&"ann_stop_captured_1", &"ann_stop_captured_2"],
	&"stop_contested": [&"ann_stop_contested"],
	&"raid_warning": [&"ann_raid_inbound"],
	&"hunger_rising": [&"ann_hunger_rising"],
	&"raid_defended": [&"ann_raid_defended"],
	&"raid_lost": [&"ann_raid_lost"],
	&"train": [&"ann_train_crossing", &"ann_train_late", &"ann_train_right_of_way"],
	&"boss_engaged": [&"ann_boss_engaged"],
	&"boss_defeated": [&"ann_boss_defeated"],
	&"final_boss": [&"ann_final_exam"],
	&"student_fallen": [&"ann_student_fallen"],
	&"all_revived": [&"ann_all_revived"],
	&"squad_wipe": [&"ann_squad_wipe"],
	&"retake": [&"ann_retake", &"ann_retake_2"],
	&"extraction": [&"ann_extract_1", &"ann_extract_2"],
	&"victory": [&"ann_victory"],
	&"defeat": [&"ann_defeat_1", &"ann_defeat_2"],
}

## Idle PA flavor pool (shuffle bag).
const FLAVOR_POOL: Array[StringName] = [
	&"ann_dining_property", &"ann_weather", &"ann_construction", &"ann_reclassified",
	&"ann_pete_hammer", &"ann_tuition_lasers",
	&"ann_flavor_lost_found", &"ann_flavor_parking", &"ann_flavor_fountain", &"ann_flavor_forecast",
	&"ann_flavor_duo", &"ann_flavor_walc", &"ann_flavor_survey", &"ann_flavor_scooter",
]

const NEVER_ELIGIBLE_LAST: int = 4
const NO_REPEAT_FRACTION: float = 0.7

static var _last_by_event: Dictionary = {}


static func has_line(id: StringName) -> bool:
	return LINES.has(StringName(id))


static func get_line(id: StringName, tags: Dictionary = {}) -> String:
	var key := StringName(id)
	if not LINES.has(key):
		return ""
	return fill_tags(String(LINES[key]), tags)


static func fill_tags(text: String, tags: Dictionary = {}) -> String:
	if text.find("{") < 0:
		return text
	var out: String = text
	for k: String in ["location", "stop", "name", "count"]:
		var token: String = "{" + k + "}"
		if out.find(token) < 0:
			continue
		var v: Variant = tags.get(k, tags.get(StringName(k), null))
		var s: String = str(v) if v != null and str(v) != "" else String(DEFAULT_TAGS[k])
		out = out.replace(token, s)
	return out


static func lines_for_event(event: StringName) -> Array:
	return (EVENTS.get(StringName(event), []) as Array).duplicate()


static func all_ids() -> Array:
	return LINES.keys()


## Number of original (non-GDD-verbatim) lines.
static func original_line_count() -> int:
	var n: int = 0
	for id: Variant in LINES.keys():
		if not (id in GDD_IDS) and id != &"ann_stop_contested" and id != &"ann_raid_inbound":
			n += 1
	return n


## Picks a line for an event, avoiding the previous pick for that event when there is a choice.
static func pick_for_event(event: StringName, rng: RandomNumberGenerator, tags: Dictionary = {}) -> Array:
	var ids: Array = lines_for_event(event)
	if ids.is_empty():
		return []
	var key := StringName(event)
	var last: StringName = _last_by_event.get(key, &"")
	var cands: Array = ids
	if ids.size() > 1 and last != &"":
		cands = ids.filter(func(x: Variant) -> bool: return x != last)
	var idx: int = rng.randi_range(0, cands.size() - 1) if rng != null else 0
	var id: StringName = cands[idx]
	_last_by_event[key] = id
	return [id, get_line(id, tags)]


## Size of the exclusion window: the last `window` picks are never eligible (≥4, and ≥70% of the pool so no
## line repeats before 70% of the pool has played), capped to pool-1 so a pick is always possible.
static func flavor_window(pool_size: int) -> int:
	if pool_size <= 1:
		return 0
	var w: int = maxi(NEVER_ELIGIBLE_LAST, ceili(NO_REPEAT_FRACTION * float(pool_size)))
	return mini(w, pool_size - 1)


static func pick_flavor(rng: RandomNumberGenerator, recent: Array, tags: Dictionary = {}) -> Array:
	var pool: Array = FLAVOR_POOL
	var window: int = flavor_window(pool.size())
	var excluded: Dictionary = {}
	var start: int = maxi(0, recent.size() - window)
	for i: int in range(start, recent.size()):
		excluded[StringName(str(recent[i]))] = true
	var cands: Array = []
	for id: StringName in pool:
		if not excluded.has(id):
			cands.append(id)
	if cands.is_empty():
		cands = pool.duplicate()
	var idx: int = rng.randi_range(0, cands.size() - 1) if rng != null else 0
	var pick: StringName = cands[idx]
	recent.append(pick)
	while recent.size() > pool.size():
		recent.pop_front()
	return [pick, get_line(pick, tags)]
