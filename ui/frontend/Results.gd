extends Control
## BOILER DOWN: "Official Transcript" results screen.
## Works standalone (Results.tscn as the current scene) and embedded in MatchOverlay
## (`overlay_mode = true`, hidden until the match ends).
## Data: FeApi.match_results() (Match.get_results) -> else local EventBus tallies -> else fe_demo.
## Schema: docs/pve/requests/frontend_to_match_results_api.md
## No class_name on purpose.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")

signal back_to_lobby_requested
signal main_menu_requested

## true when embedded in the in-match overlay (dims the live game instead of drawing a backdrop).
@export var overlay_mode: bool = false

const GRADES: Array[String] = ["A+", "A", "A-", "B+", "B", "B-", "C+", "C", "C-", "D", "F"]
const GRADE_CUTS: Array[float] = [1.55, 1.30, 1.12, 1.00, 0.90, 0.80, 0.70, 0.60, 0.50, 0.35]
const GRADE_POINTS: Dictionary = {
	"A+": 4.0, "A": 4.0, "A-": 3.7, "B+": 3.3, "B": 3.0, "B-": 2.7,
	"C+": 2.3, "C": 2.0, "C-": 1.7, "D": 1.0, "F": 0.0,
}
const STAT_KEYS: Array[String] = ["kills", "bb_earned", "revives", "downs", "boss_damage"]
const STAT_TITLES: Array[String] = ["KILLS", "BB EARNED", "REVIVES", "DOWNS", "BOSS DMG"]
const COL_W := 196.0
const GRADE_W := 150.0

## Normalized results currently shown.
var results: Dictionary = {}
## Test / demo overrides (-1 = auto from FeApi).
var force_host: int = -1
var force_local_peer: int = -1
## Test hook: emit the request signals only; skip FeApi scene changes.
var signals_only: bool = false

# ---- local EventBus tallies (fallback when Match.get_results() is unavailable)
var _tally: Dictionary = {}            # peer_id -> stats dict
var _tally_sectors: Dictionary = {}    # sector_id -> true (liberated)
var _tally_sector_ids: Dictionary = {} # every sector id seen
var _tally_bosses: Array[String] = []
var _boss_names: Dictionary = {}
var _last_currency: Dictionary = {}
var _tally_start_ms: int = 0
## Latest Match.results_ready payload (may arrive before match_state_changed(&"results")).
var _pending_results: Dictionary = {}

# ---- nodes
var _backdrop: Control
var _safe: MarginContainer
var _paper: PanelContainer
var _body: VBoxContainer
var _primary_btn: Button
var _menu_btn: Button
var _waiting_lbl: Label
var _intro_tw: Tween


func _ready() -> void:
	theme = FeStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tally_start_ms = Time.get_ticks_msec()
	_build_frame()
	_bind_bus()
	var m := FeApi.match_node()
	FeApi.connect_safe(m, &"results_ready", _on_results_ready)
	if not overlay_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var r := FeApi.match_results()
		set_results(r if not r.is_empty() else tally_results(&"victory"))
		_focus_primary.call_deferred()


func _exit_tree() -> void:
	var eb := FeApi.event_bus()
	FeApi.disconnect_safe(eb, &"enemy_killed", _on_enemy_killed)
	FeApi.disconnect_safe(eb, &"player_revived", _on_player_revived)
	FeApi.disconnect_safe(eb, &"player_downed", _on_player_downed)
	FeApi.disconnect_safe(eb, &"player_died", _on_player_died)
	FeApi.disconnect_safe(eb, &"currency_changed", _on_currency_changed)
	FeApi.disconnect_safe(eb, &"sector_state_changed", _on_sector_state_changed)
	FeApi.disconnect_safe(eb, &"damage_dealt", _on_damage_dealt)
	FeApi.disconnect_safe(eb, &"boss_spawned", _on_boss_spawned)
	FeApi.disconnect_safe(eb, &"boss_defeated", _on_boss_defeated)
	FeApi.disconnect_safe(FeApi.match_node(), &"results_ready", _on_results_ready)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		# Esc never leaves by accident: it moves focus to MAIN MENU (Enter then confirms).
		if _menu_btn != null and is_instance_valid(_menu_btn):
			_menu_btn.grab_focus()
			FeApi.ui_sound(&"back")
		get_viewport().set_input_as_handled()


# =============================================================== public API
## Show a results dictionary (Match.get_results schema). Missing keys get sane defaults.
func set_results(r: Dictionary) -> void:
	results = normalize(r)
	_rebuild()


## Opens the transcript (overlay use). Pulls Match results, else local tallies.
func show_results(outcome: StringName = &"victory", r: Dictionary = {}) -> void:
	var data := r
	if data.is_empty():
		data = _pending_results
	if data.is_empty():
		data = FeApi.match_results()
	if data.is_empty():
		data = tally_results(outcome)
	elif not data.has("outcome"):
		data = data.duplicate()
		data["outcome"] = String(outcome)
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_results(data)
	_focus_primary.call_deferred()


func is_host_view() -> bool:
	if force_host >= 0:
		return force_host == 1
	return FeApi.is_host()


func local_peer() -> int:
	if force_local_peer >= 0:
		return force_local_peer
	return FeApi.local_peer_id()


func primary_button() -> Button:
	return _primary_btn


func menu_button() -> Button:
	return _menu_btn


func waiting_label() -> Label:
	return _waiting_lbl


# =============================================================== grading
static func grade_for_ratio(ratio: float) -> String:
	for i in GRADE_CUTS.size():
		if ratio >= GRADE_CUTS[i]:
			return GRADES[i]
	return GRADES[GRADES.size() - 1]


## peer_id -> letter grade. Contribution = weighted share of team kills / boss damage /
## revives / BB, scaled so 1.0 == a fair share, nudged by downs and the outcome.
static func compute_grades(players: Dictionary, outcome: String) -> Dictionary:
	var out: Dictionary = {}
	var n := players.size()
	if n == 0:
		return out
	var totals: Dictionary = {}
	for k in ["kills", "boss_damage", "revives", "bb_earned"]:
		var t := 0.0
		for id in players:
			t += float((players[id] as Dictionary).get(k, 0))
		totals[k] = t
	var weights: Dictionary = {"kills": 0.35, "boss_damage": 0.25, "revives": 0.20, "bb_earned": 0.20}
	for id in players:
		var p: Dictionary = players[id]
		var contrib := 0.0
		for k in weights:
			var tot: float = totals[k]
			var share := (float(p.get(k, 0)) / tot) if tot > 0.0 else (1.0 / n)
			contrib += float(weights[k]) * share
		var ratio := contrib * n if n > 1 else 1.12
		ratio -= minf(0.3, 0.05 * float(p.get("downs", 0)))
		if outcome == "victory":
			ratio += 0.12
		elif outcome == "defeat":
			ratio -= 0.18
		else:
			ratio -= 0.35
		out[id] = grade_for_ratio(ratio)
	return out


static func gpa(grades: Dictionary) -> float:
	if grades.is_empty():
		return 0.0
	var s := 0.0
	for id in grades:
		s += float(GRADE_POINTS.get(grades[id], 0.0))
	return s / grades.size()


static func grade_color(g: String) -> Color:
	if g.begins_with("A"):
		return FeStyle.GOLD_HOT
	if g.begins_with("B"):
		return FeStyle.READY
	if g.begins_with("C"):
		return FeStyle.INFO
	if g.begins_with("D"):
		return FeStyle.WARN
	return FeStyle.ALERT


## Funny awards. Each = {id, title, flavor, peer, name, color, value}. At most `limit`.
## Table order: grade points desc, then kills desc. Honours and rows both use this.
static func rank_ids(players: Dictionary, grades: Dictionary) -> Array:
	var ids: Array = players.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ga := float(GRADE_POINTS.get(grades.get(a, "F"), 0.0))
		var gb := float(GRADE_POINTS.get(grades.get(b, "F"), 0.0))
		if ga != gb:
			return ga > gb
		return int((players[a] as Dictionary).get("kills", 0)) > int((players[b] as Dictionary).get("kills", 0)))
	return ids


## Funny awards. `order` (rank_ids) makes "Top of the Class" go to the table's rank-1 student;
## `bosses_defeated` == 0 suppresses "Final Exam Ace" (no exam passed). -1 = unknown.
## Every honour needs its stat > 0.
static func compute_awards(players: Dictionary, limit: int = 5, order: Array = [], bosses_defeated: int = -1) -> Array:
	var defs: Array = [
		{"id": &"kills", "stat": "kills", "min": 1, "title": "Top of the Class", "flavor": "%s robots expelled"},
		{"id": &"revive", "stat": "revives", "min": 1, "title": "Most Likely to Revive", "flavor": "%s classmates un-expelled"},
		{"id": &"floor", "stat": "downs", "min": 3, "title": "Floor Inspection Minor", "flavor": "Downed %s times. Very thorough"},
		{"id": &"weakpoint", "stat": "weakpoint_kills", "min": 1, "title": "Weakpoint Major", "flavor": "%s precision kills. Minor in optics"},
		{"id": &"boss", "stat": "boss_damage", "min": 1, "title": "Final Exam Ace", "flavor": "%s damage to the faculty bots"},
		{"id": &"bb", "stat": "bb_earned", "min": 1, "title": "Full-Ride Scholarship", "flavor": "%s BB. Tuition: handled"},
		{"id": &"attendance", "stat": "", "min": 0, "title": "Perfect Attendance", "flavor": "Never once visited the floor"},
	]
	var out: Array = []
	var ids: Array = players.keys()
	for d in defs:
		if out.size() >= limit:
			break
		var best_id: Variant = null
		var best_v := -1.0
		var stat: String = d["stat"]
		if d["id"] == &"boss" and bosses_defeated == 0:
			continue
		if d["id"] == &"kills" and not order.is_empty() and players.has(order[0]):
			best_id = order[0]
			best_v = float((players[best_id] as Dictionary).get("kills", 0))
			if best_v < maxf(1.0, float(d["min"])):
				continue
		elif stat == "":
			# perfect attendance: zero downs + deaths, and actually contributed something
			for id in ids:
				var p: Dictionary = players[id]
				if int(p.get("downs", 0)) == 0 and int(p.get("deaths", 0)) == 0 and int(p.get("kills", 0)) > 0:
					if float(p.get("kills", 0)) > best_v:
						best_v = float(p.get("kills", 0))
						best_id = id
			if best_id == null:
				continue
		else:
			for id in ids:
				var v := float((players[id] as Dictionary).get(stat, 0))
				if v > best_v:
					best_v = v
					best_id = id
			if best_id == null or best_v < maxf(1.0, float(d["min"])):
				continue
		var bp: Dictionary = players[best_id]
		var val_txt := _fmt_num(best_v)
		var flavor: String = d["flavor"]
		out.append({
			"id": d["id"], "title": d["title"],
			"flavor": flavor % val_txt if flavor.contains("%s") else flavor,
			"peer": best_id, "name": str(bp.get("name", "Student")),
			"color": int(bp.get("color", 0)), "value": best_v,
		})
	return out


static func _fmt_num(v: float) -> String:
	var i := int(round(v))
	var s := str(absi(i))
	var o := ""
	while s.length() > 3:
		o = "," + s.right(3) + o
		s = s.left(s.length() - 3)
	return ("-" if i < 0 else "") + s + o


static func _fmt_time(sec: float) -> String:
	var s := int(maxf(sec, 0.0))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%02d:%02d" % [s / 60, s % 60]


## Fills in defaults so the UI never trips on partial data. Player keys become ints.
static func normalize(r: Dictionary) -> Dictionary:
	var o: Dictionary = {}
	var oc := str(r.get("outcome", "victory")).to_lower()
	o["outcome"] = "defeat" if oc == "failed" else ("abandoned" if oc in ["abandon", "abandoned", "withdrawn"] else oc)
	o["mode"] = str(r.get("mode", "short"))
	o["difficulty"] = str(r.get("difficulty", "normal"))
	o["duration_sec"] = float(r.get("duration_sec", 0.0))
	o["sectors_liberated"] = int(r.get("sectors_liberated", 0))
	o["sectors_total"] = maxi(int(r.get("sectors_total", 0)), int(o["sectors_liberated"]))
	var bosses: Array[String] = []
	var rb: Variant = r.get("bosses_defeated", [])
	if rb is Array:
		for b in rb:
			bosses.append(str(b))
	o["bosses_defeated"] = bosses
	var ps: Dictionary = {}
	var rp: Variant = r.get("players", {})
	if rp is Dictionary:
		var idx := 0
		for k in (rp as Dictionary).keys():
			var src: Variant = rp[k]
			if not (src is Dictionary):
				continue
			var s: Dictionary = src
			var pid := int(k) if (k is int or str(k).is_valid_int()) else idx + 1
			ps[pid] = {
				"name": str(s.get("name", "Student %d" % (idx + 1))),
				"color": int(s.get("color", idx)),
				"kills": int(s.get("kills", 0)),
				"boss_damage": float(s.get("boss_damage", 0.0)),
				"bb_earned": int(s.get("bb_earned", 0)),
				"revives": int(s.get("revives", 0)),
				"downs": int(s.get("downs", 0)),
				"deaths": int(s.get("deaths", 0)),
				"weakpoint_kills": int(s.get("weakpoint_kills", 0)),
				"damage_dealt": float(s.get("damage_dealt", 0.0)),
				# Match-authored grade (preferred over compute_grades when it is a known letter).
				"grade": str(s.get("grade", "")),
				"grade_comment": str(s.get("grade_comment", "")),
			}
			idx += 1
	o["players"] = ps
	# -1 = Match did not report credit hours (tally fallback / old schema).
	o["credit_hours"] = int(r.get("credit_hours", -1))
	return o


## compute_grades, overridden per player by a Match-supplied grade when it is a known letter.
static func resolve_grades(players: Dictionary, outcome: String) -> Dictionary:
	var g := compute_grades(players, outcome)
	for id in players:
		var mg := str((players[id] as Dictionary).get("grade", "")).strip_edges().to_upper()
		if GRADES.has(mg):
			g[id] = mg
	return g


# =============================================================== local tallies
func _bind_bus() -> void:
	var eb := FeApi.event_bus()
	FeApi.connect_safe(eb, &"enemy_killed", _on_enemy_killed)
	FeApi.connect_safe(eb, &"player_revived", _on_player_revived)
	FeApi.connect_safe(eb, &"player_downed", _on_player_downed)
	FeApi.connect_safe(eb, &"player_died", _on_player_died)
	FeApi.connect_safe(eb, &"currency_changed", _on_currency_changed)
	FeApi.connect_safe(eb, &"sector_state_changed", _on_sector_state_changed)
	FeApi.connect_safe(eb, &"damage_dealt", _on_damage_dealt)
	FeApi.connect_safe(eb, &"boss_spawned", _on_boss_spawned)
	FeApi.connect_safe(eb, &"boss_defeated", _on_boss_defeated)


func _t(peer: int) -> Dictionary:
	if not _tally.has(peer):
		_tally[peer] = {"kills": 0, "boss_damage": 0.0, "bb_earned": 0, "revives": 0, "downs": 0,
			"deaths": 0, "weakpoint_kills": 0, "damage_dealt": 0.0}
	return _tally[peer]


func _on_enemy_killed(_type: StringName, killer_peer: int, _pos: Vector3, _bounty: int, weakpoint: bool) -> void:
	if killer_peer <= 0:
		return
	var t := _t(killer_peer)
	t["kills"] = int(t["kills"]) + 1
	if weakpoint:
		t["weakpoint_kills"] = int(t["weakpoint_kills"]) + 1


func _on_player_revived(_peer: int, by_peer: int) -> void:
	if by_peer > 0:
		var t := _t(by_peer)
		t["revives"] = int(t["revives"]) + 1


func _on_player_downed(peer: int) -> void:
	var t := _t(peer)
	t["downs"] = int(t["downs"]) + 1


func _on_player_died(peer: int) -> void:
	var t := _t(peer)
	t["deaths"] = int(t["deaths"]) + 1


func _on_currency_changed(peer: int, amount: int) -> void:
	var prev: int = int(_last_currency.get(peer, amount))
	_last_currency[peer] = amount
	if amount > prev:
		var t := _t(peer)
		t["bb_earned"] = int(t["bb_earned"]) + (amount - prev)


func _on_damage_dealt(peer: int, target: Node, amount: float, _crit: bool, _pos: Vector3) -> void:
	var t := _t(peer)
	t["damage_dealt"] = float(t["damage_dealt"]) + amount
	if target != null and is_instance_valid(target) and (target.is_in_group(&"boss") or target.is_in_group(&"bosses")):
		t["boss_damage"] = float(t["boss_damage"]) + amount


func _on_sector_state_changed(sector_id: StringName, state: StringName, _progress: float) -> void:
	_tally_sector_ids[sector_id] = true
	if state == &"liberated":
		_tally_sectors[sector_id] = true


func _on_boss_spawned(boss_id: StringName, display_name: String) -> void:
	_boss_names[boss_id] = display_name


func _on_boss_defeated(boss_id: StringName) -> void:
	_tally_bosses.append(str(_boss_names.get(boss_id, String(boss_id).capitalize())))


func _on_results_ready(r: Dictionary) -> void:
	if r.is_empty():
		return
	_pending_results = r.duplicate(true)
	if visible or not overlay_mode:
		set_results(r)


## Forget a buffered results_ready payload (overlay hides between matches).
func clear_pending_results() -> void:
	_pending_results = {}


## Results dictionary built from what this peer observed on the EventBus since _ready.
func tally_results(outcome: StringName) -> Dictionary:
	var ps: Dictionary = {}
	var roster := FeApi.players()
	for id in roster:
		var info: Dictionary = roster[id] if roster[id] is Dictionary else {}
		var d: Dictionary = _t(int(id)).duplicate()
		d["name"] = str(info.get("name", "Student"))
		d["color"] = int(info.get("color", ps.size()))
		ps[int(id)] = d
	for id in _tally:
		if not ps.has(id):
			var d2: Dictionary = (_tally[id] as Dictionary).duplicate()
			d2["name"] = FeApi.player_name() if int(id) == FeApi.local_peer_id() else "Student %d" % int(id)
			d2["color"] = ps.size()
			ps[id] = d2
	if ps.is_empty():
		var me: Dictionary = _t(FeApi.local_peer_id()).duplicate()
		me["name"] = FeApi.player_name()
		me["color"] = 0
		ps[FeApi.local_peer_id()] = me
	var opts := FeApi.match_options()
	var mode := str(opts.get("mode", "short"))
	var n := FeApi.net()
	if n != null:
		var mc: Variant = n.get(&"match_config")
		if mc is Dictionary and (mc as Dictionary).has("mode"):
			mode = str(mc["mode"])
	var total := maxi(_tally_sector_ids.size(), {"short": 2, "full": 3, "dead": 4}.get(mode, 2))
	return {
		"outcome": String(outcome) if outcome != &"failed" else "defeat",
		"mode": mode, "difficulty": str(opts.get("difficulty", "normal")),
		"duration_sec": (Time.get_ticks_msec() - _tally_start_ms) / 1000.0,
		"sectors_liberated": _tally_sectors.size(), "sectors_total": total,
		"bosses_defeated": _tally_bosses.duplicate(), "players": ps,
	}


# =============================================================== demo
func fe_demo(state: String) -> void:
	force_host = 1
	force_local_peer = 1
	match state:
		"defeat":
			set_results({
				"outcome": "defeat", "mode": "full", "difficulty": "hard", "duration_sec": 1338.0,
				"sectors_liberated": 1, "sectors_total": 3, "bosses_defeated": [],
				"players": {
					1: {"name": "Boilermurad", "color": 0, "kills": 64, "boss_damage": 3120.0, "bb_earned": 1840, "revives": 2, "downs": 6, "deaths": 2, "weakpoint_kills": 9},
					2: {"name": "SlideRuleSal", "color": 2, "kills": 41, "boss_damage": 4410.0, "bb_earned": 1215, "revives": 5, "downs": 4, "deaths": 1, "weakpoint_kills": 22},
					3: {"name": "TrainWhistle", "color": 1, "kills": 23, "boss_damage": 980.0, "bb_earned": 760, "revives": 0, "downs": 9, "deaths": 3, "weakpoint_kills": 3},
				},
			})
		"client":
			force_host = 0
			fe_demo_victory()
		_:
			fe_demo_victory()
	visible = true
	_focus_primary.call_deferred()


func fe_demo_victory() -> void:
	set_results({
		"outcome": "victory", "mode": "full", "difficulty": "normal", "duration_sec": 2142.0,
		"sectors_liberated": 3, "sectors_total": 3, "credit_hours": 100,
		"bosses_defeated": ["The Bell Tower Carillon-9000", "Ross-Ade Colossus"],
		"players": {
			1: {"name": "Boilermurad", "color": 0, "kills": 187, "boss_damage": 18420.0, "bb_earned": 6230, "revives": 4, "downs": 2, "deaths": 0, "weakpoint_kills": 41},
			2: {"name": "SlideRuleSal", "color": 2, "kills": 142, "boss_damage": 22960.0, "bb_earned": 5110, "revives": 7, "downs": 1, "deaths": 0, "weakpoint_kills": 66},
			3: {"name": "TrainWhistle", "color": 1, "kills": 121, "boss_damage": 9080.0, "bb_earned": 4475, "revives": 2, "downs": 5, "deaths": 1, "weakpoint_kills": 18},
			4: {"name": "PeteThePilot", "color": 3, "kills": 96, "boss_damage": 6315.0, "bb_earned": 3920, "revives": 11, "downs": 3, "deaths": 0, "weakpoint_kills": 12},
			5: {"name": "Krannert_Kid", "color": 4, "kills": 58, "boss_damage": 2110.0, "bb_earned": 2740, "revives": 1, "downs": 8, "deaths": 2, "weakpoint_kills": 6, "grade_comment": "Napped through the final"},
		},
	})


# =============================================================== layout
func _build_frame() -> void:
	_backdrop = TranscriptBackdrop.new()
	_backdrop.set("overlay", overlay_mode)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	var margin := MarginContainer.new()
	margin.name = "Safe"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe = margin
	_apply_safe()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	_paper = PanelContainer.new()
	_paper.name = "Transcript"
	var pb := FeStyle.box(Color(0.045, 0.045, 0.05, 0.93 if overlay_mode else 0.88), Color(1, 1, 1, 0.12), 1,
		[22, 0, 22, 0], Vector4(56, 30, 56, 28))
	pb.shadow_color = Color(0, 0, 0, 0.55)
	pb.shadow_size = 40
	_paper.add_theme_stylebox_override("panel", pb)
	_paper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	margin.add_child(_paper)

	var deco := PaperDeco.new()
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.add_child(deco)

	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", 16)
	_paper.add_child(_body)


## Safe area: >= 64 design px top/bottom (48 px at 1080p), panel width capped at 2400 design px
## and centred on ultrawide.
func _apply_safe() -> void:
	if _safe == null:
		return
	var w := size.x if size.x > 0.0 else 2560.0
	var side := int(maxf(120.0, (w - 2400.0) * 0.5))
	_safe.add_theme_constant_override("margin_left", side)
	_safe.add_theme_constant_override("margin_right", side)
	_safe.add_theme_constant_override("margin_top", 64)
	_safe.add_theme_constant_override("margin_bottom", 64)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_apply_safe()


func _clear_body() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_primary_btn = null
	_menu_btn = null
	_waiting_lbl = null


func _rebuild() -> void:
	if _body == null:
		return
	_clear_body()
	var r := results
	var outcome: String = r.get("outcome", "victory")
	var players: Dictionary = r.get("players", {})
	var grades := resolve_grades(players, outcome)
	var order := rank_ids(players, grades)
	var awards := compute_awards(players, 5, order, (r.get("bosses_defeated", []) as Array).size())
	var me := local_peer()
	var hot := FeStyle.GOLD_HOT if outcome == "victory" else (FeStyle.ALERT if outcome == "defeat" else FeStyle.WARN)

	_body.add_child(_build_header(outcome, hot, gpa(grades)))
	_body.add_child(FeStyle.hairline(Color(1, 1, 1, 0.10)))
	_body.add_child(_build_meta(r, hot))
	_body.add_child(_build_table(players, grades, awards, me))
	var aw := _build_awards(awards)
	if aw != null:
		_body.add_child(aw)
	_body.add_child(FeStyle.hairline(Color(1, 1, 1, 0.08)))
	_body.add_child(_build_footer())
	_wire_focus()
	_play_intro()


func _build_header(outcome: String, hot: Color, term_gpa: float) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)

	var seal := RegistrarSeal.new()
	seal.set("tint", FeStyle.GOLD)
	seal.custom_minimum_size = Vector2(150, 150)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(seal)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	left.add_child(FeStyle.kicker("Official Transcript  ·  Office of the Registrar (of Robot Removal)", 19, FeStyle.GOLD, 5))
	var big := {"victory": "VICTORY", "defeat": "DEFEAT"}.get(outcome, "INCOMPLETE") as String
	var h := FeStyle.heading(big, 108, hot)
	h.name = "Outcome"
	h.add_theme_constant_override("line_spacing", -18)
	left.add_child(h)
	var sub := {"victory": "Dean's List", "defeat": "Academic Probation"}.get(outcome, "Withdrawn") as String
	var quip := {
		"victory": "The robots have been formally expelled from West Lafayette.",
		"defeat": "Campus remains under robot administration. Please see your advisor.",
	}.get(outcome, "Withdrew before finals. The robots will remember this.") as String
	# The standing ("DEAN'S LIST") lives only on the rubber stamp; this line is just the quip.
	var ql := FeStyle.label(quip, 26, &"medium", FeStyle.TEXT_DIM)
	ql.name = "Quip"
	left.add_child(ql)

	# right: GPA block + rubber stamp
	var right := Control.new()
	right.custom_minimum_size = Vector2(640, 170)
	row.add_child(right)
	var gpa_box := VBoxContainer.new()
	gpa_box.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	gpa_box.offset_left = -270
	gpa_box.alignment = BoxContainer.ALIGNMENT_CENTER
	gpa_box.add_theme_constant_override("separation", -6)
	right.add_child(gpa_box)
	var gk := FeStyle.kicker("Squad GPA", 18, FeStyle.TEXT_DIM, 5)
	gk.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gpa_box.add_child(gk)
	var gv := FeStyle.label("%.2f" % term_gpa, 104, &"bold", FeStyle.TEXT)
	gv.name = "GPA"
	gv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gpa_box.add_child(gv)
	var ch := int(results.get("credit_hours", -1))
	var gs := FeStyle.kicker("of 4.00  ·  curve: none", 16, FeStyle.TEXT_MUTED, 3)
	gs.name = "GpaSub"
	gs.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gpa_box.add_child(gs)
	if ch >= 0:
		# Own line so the GPA block never grows past the paper's right edge.
		var chl := FeStyle.kicker("%d credit hours earned" % ch, 16, FeStyle.GOLD if ch > 0 else FeStyle.TEXT_MUTED, 3)
		chl.name = "CreditHours"
		chl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		chl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		chl.custom_minimum_size.y = 30  # breathing room under "of 4.00" (box separation is -6)
		gpa_box.add_child(chl)
	gpa_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var stamp := RubberStamp.new()
	stamp.name = "Standing"
	stamp.set("text", sub.to_upper())
	stamp.set("tint", hot)
	stamp.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	stamp.offset_right = 320
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(stamp)
	return row


func _build_meta(r: Dictionary, hot: Color) -> Control:
	var row := HBoxContainer.new()
	row.name = "Meta"
	row.add_theme_constant_override("separation", 0)
	var mode_name := str(r["mode"]).capitalize()
	for m in FeApi.MODES:
		if String(m["id"]) == str(r["mode"]):
			mode_name = m["name"]
	var diff_name := str(r["difficulty"]).capitalize()
	for d in FeApi.DIFFICULTIES:
		if String(d["id"]) == str(r["difficulty"]):
			diff_name = d["name"]
	var bosses: Array = r["bosses_defeated"]
	var lib := int(r["sectors_liberated"])
	var tot := int(r["sectors_total"])
	row.add_child(_meta_cell("Program", mode_name, FeStyle.TEXT, 1.0))
	row.add_child(_meta_cell("Grading", diff_name, FeStyle.TEXT, 1.25))
	row.add_child(_meta_cell("Time Enrolled", _fmt_time(float(r["duration_sec"])), FeStyle.TEXT, 0.62))
	var sec := _meta_cell("Sectors Liberated", "%d / %d" % [lib, tot], hot if lib >= tot and tot > 0 else FeStyle.TEXT, 0.9)
	var bar := SegBar.new()
	bar.set("filled", lib)
	bar.set("total", maxi(tot, 1))
	bar.set("tint", hot if lib >= tot else FeStyle.GOLD)
	bar.custom_minimum_size = Vector2(240, 8)
	(sec.get_child(0) as VBoxContainer).add_child(bar)
	sec.name = "Sectors"
	row.add_child(sec)
	var btxt := "None. The faculty bots remain tenured." if bosses.is_empty() else ", ".join(PackedStringArray(bosses))
	var bc := _meta_cell("Bosses Defeated" + ("" if bosses.is_empty() else "  ·  %d" % bosses.size()), btxt,
		FeStyle.TEXT if not bosses.is_empty() else FeStyle.TEXT_DIM, 1.85, 26)
	row.add_child(bc)
	return row


func _meta_cell(title: String, value: String, col: Color, ratio: float, vsize: int = 40) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_stretch_ratio = ratio
	var sb := FeStyle.box(Color(1, 1, 1, 0.025), Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(22, 12, 22, 14))
	sb.border_width_left = 2
	sb.border_color = Color(FeStyle.GOLD, 0.35)
	pc.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(v)
	v.add_child(FeStyle.kicker(title, 16, FeStyle.TEXT_DIM, 4))
	var l := FeStyle.label(value, vsize, &"semibold", col)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.custom_minimum_size.y = 52
	if vsize < 30:
		# long lists (bosses) wrap to two lines instead of truncating
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = 2
		l.custom_minimum_size.x = 120
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(l)
	return pc


func _build_table(players: Dictionary, grades: Dictionary, awards: Array, me: int) -> Control:
	var box := VBoxContainer.new()
	box.name = "Table"
	box.add_theme_constant_override("separation", 8)
	# header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 0)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(24, 0)
	hdr.add_child(spacer)
	var sh := FeStyle.kicker("Student  ·  Course Record", 17, FeStyle.GOLD, 5)
	sh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sh)
	for t in STAT_TITLES:
		var l := FeStyle.kicker(t, 17, FeStyle.TEXT_DIM, 4)
		l.custom_minimum_size = Vector2(COL_W, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hdr.add_child(l)
	var gh := FeStyle.kicker("Grade", 17, FeStyle.TEXT_DIM, 4)
	gh.custom_minimum_size = Vector2(GRADE_W + 24, 0)
	gh.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hdr.add_child(gh)
	var hs := Control.new()
	hs.custom_minimum_size = Vector2(22, 0)
	hdr.add_child(hs)
	box.add_child(hdr)

	# column totals / maxima for share bars and highlights
	var totals: Dictionary = {}
	var maxima: Dictionary = {}
	for k in STAT_KEYS:
		totals[k] = 0.0
		maxima[k] = 0.0
		for id in players:
			var v := float((players[id] as Dictionary).get(k, 0))
			totals[k] = float(totals[k]) + v
			maxima[k] = maxf(float(maxima[k]), v)
	# award chips per peer
	var chips: Dictionary = {}
	for a in awards:
		var pid: Variant = a["peer"]
		if not chips.has(pid):
			chips[pid] = []
		(chips[pid] as Array).append(a["title"])
	# sort rows: grade points then kills
	var ids: Array = rank_ids(players, grades)
	var rank := 0
	var host_id := 1
	for id in ids:
		rank += 1
		var p: Dictionary = players[id]
		box.add_child(_build_row(int(id), p, str(grades.get(id, "F")), chips.get(id, []), totals, maxima,
			int(id) == me, int(id) == host_id, rank))
	if ids.is_empty():
		var e := FeStyle.label("No students enrolled. The registrar is confused.", 26, &"medium", FeStyle.TEXT_DIM)
		box.add_child(e)
	return box


func _build_row(pid: int, p: Dictionary, grade: String, chip_titles: Array, totals: Dictionary,
		maxima: Dictionary, is_me: bool, is_host: bool, rank: int) -> Control:
	var pc := PanelContainer.new()
	pc.name = "Row_%d" % pid
	pc.add_to_group(&"transcript_row")
	var bg := Color(1, 1, 1, 0.035) if rank % 2 == 1 else Color(1, 1, 1, 0.018)
	var sb := FeStyle.box(bg, Color(FeStyle.GOLD, 0.65) if is_me else Color(1, 1, 1, 0.06), 2 if is_me else 1,
		[FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL, 0], Vector4(0, 6, 22, 6))
	pc.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	pc.add_child(row)
	var pcol := FeStyle.player_color(int(p.get("color", 0)))
	var strip := ColorRect.new()
	strip.color = pcol
	strip.custom_minimum_size = Vector2(6, 0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(strip)
	var rk := FeStyle.label("%02d" % rank, 22, &"semibold", FeStyle.TEXT_MUTED)
	rk.custom_minimum_size = Vector2(62, 0)
	rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(rk)
	# name block
	var nb := VBoxContainer.new()
	nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nb.alignment = BoxContainer.ALIGNMENT_CENTER
	nb.add_theme_constant_override("separation", 4)
	row.add_child(nb)
	var nl := HBoxContainer.new()
	nl.add_theme_constant_override("separation", 12)
	nb.add_child(nl)
	var nm := str(p.get("name", "Student"))
	if nm.length() > 18:
		nm = nm.left(17) + "…"
	var name_lbl := FeStyle.label(nm, 32, &"bold", Color(FeStyle.GOLD) if is_me else FeStyle.TEXT)
	name_lbl.name = "Name"
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	name_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nl.add_child(name_lbl)
	if is_me:
		nl.add_child(_tag("YOU", FeStyle.GOLD, true))
	if is_host:
		nl.add_child(_tag("HOST", FeStyle.TEXT_DIM, false))
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 8)
	nb.add_child(cr)
	var comment := str(p.get("grade_comment", "")).strip_edges()
	if comment != "":
		row.tooltip_text = comment
	if chip_titles.is_empty():
		var id_txt := "ID 00%d-%04d  ·  Major: Robot Removal" % [pid, 1869 + pid * 37]
		if comment != "":
			id_txt = comment if comment.length() <= 46 else comment.left(45) + "…"
		var sub_lbl := FeStyle.label(id_txt, 18, &"medium", FeStyle.TEXT_MUTED)
		sub_lbl.name = "GradeComment" if comment != "" else "StudentId"
		cr.add_child(sub_lbl)
	else:
		# With a Match grade comment: one honour chip + the comment; otherwise up to two chips.
		for t in chip_titles.slice(0, 1 if comment != "" else 2):
			cr.add_child(_chip(str(t)))
		if comment != "":
			var cl := FeStyle.label(comment if comment.length() <= 30 else comment.left(29) + "…", 18, &"medium", FeStyle.TEXT_MUTED)
			cl.name = "GradeComment"
			cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cr.add_child(cl)
	# stats
	for k in STAT_KEYS:
		var cell := StatCell.new()
		var v := float(p.get(k, 0))
		cell.set("text", _fmt_num(v))
		var tot: float = totals[k]
		cell.set("share", v / tot if tot > 0.0 else 0.0)
		cell.set("best", v > 0.0 and v >= float(maxima[k]) and k != "downs")
		cell.set("worst", k == "downs" and v > 0.0 and v >= float(maxima[k]))
		cell.set("tint", pcol)
		cell.custom_minimum_size = Vector2(COL_W, 70)
		row.add_child(cell)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(24, 0)
	row.add_child(gap)
	var badge := GradeBadge.new()
	badge.name = "Grade"
	badge.set("grade", grade)
	badge.set("tint", grade_color(grade))
	badge.custom_minimum_size = Vector2(GRADE_W, 70)
	row.add_child(badge)
	return pc


func _tag(t: String, col: Color, filled: bool) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.add_theme_stylebox_override("panel", FeStyle.box(col if filled else Color(0, 0, 0, 0), col, 1,
		[4, 0, 4, 0], Vector4(10, 1, 10, 1)))
	var l := FeStyle.kicker(t, 15, FeStyle.BLACK if filled else col, 3)
	pc.add_child(l)
	return pc


func _chip(t: String) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", FeStyle.box(Color(FeStyle.GOLD, 0.10), Color(FeStyle.GOLD, 0.35), 1,
		[0, 0, 6, 0], Vector4(10, 2, 12, 2)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	pc.add_child(h)
	h.add_child(FeStyle.label("★", 15, &"bold", FeStyle.GOLD_HOT))
	h.add_child(FeStyle.kicker(t, 15, FeStyle.GOLD, 2))
	return pc


func _build_awards(awards: Array) -> Control:
	if awards.is_empty():
		return null
	var v := VBoxContainer.new()
	v.name = "Awards"
	v.add_theme_constant_override("separation", 10)
	v.add_child(FeStyle.kicker("Honors & Distinctions", 17, FeStyle.GOLD, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	for a in awards:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", FeStyle.box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.08), 1,
			[FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL, 0], Vector4(14, 8, 16, 8)))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		pc.add_child(h)
		var ic := AwardIcon.new()
		ic.set("kind", a["id"])
		ic.custom_minimum_size = Vector2(52, 52)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tv)
		var tl := FeStyle.kicker(str(a["title"]), 17, FeStyle.GOLD, 2)
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tl.clip_text = true
		tv.add_child(tl)
		var nl := FeStyle.label(str(a["name"]), 26, &"bold", FeStyle.player_color(int(a["color"])))
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(nl)
		var fl := FeStyle.label(str(a["flavor"]), 17, &"medium", FeStyle.TEXT_DIM)
		fl.clip_text = true
		fl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(fl)
		row.add_child(pc)
	return v


func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.name = "Footer"
	row.add_theme_constant_override("separation", 18)
	var fine := VBoxContainer.new()
	fine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fine.alignment = BoxContainer.ALIGNMENT_CENTER
	fine.add_theme_constant_override("separation", 0)
	row.add_child(fine)
	var dt := Time.get_datetime_dict_from_system()
	fine.add_child(FeStyle.label("Issued %02d/%02d/%04d  ·  Registrar ref. BD-%04d-%s  ·  West Lafayette, IN" % [
		int(dt["month"]), int(dt["day"]), int(dt["year"]), int(results.get("duration_sec", 0.0)) % 10000,
		str(results.get("mode", "short")).to_upper()], 17, &"medium", FeStyle.TEXT_MUTED))
	fine.add_child(FeStyle.label("This transcript is unofficial until the robots stop twitching. Not valid for parking.",
		17, &"medium", FeStyle.TEXT_MUTED))

	_menu_btn = FeButton.new().setup("Main Menu", &"secondary", 26)
	_menu_btn.name = "MainMenu"
	_menu_btn.click_sound = &"back"
	_menu_btn.custom_minimum_size = Vector2(300, 68)
	_menu_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_menu_btn.pressed.connect(_on_main_menu)
	row.add_child(_menu_btn)

	if is_host_view():
		_primary_btn = FeButton.new().setup("Back to Lobby", &"primary", 28)
		_primary_btn.name = "BackToLobby"
		_primary_btn.click_sound = &"confirm"
		_primary_btn.custom_minimum_size = Vector2(400, 68)
		_primary_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_primary_btn.pressed.connect(_on_back_to_lobby)
		row.add_child(_primary_btn)
	else:
		var wait := PanelContainer.new()
		wait.name = "Waiting"
		wait.custom_minimum_size = Vector2(400, 68)
		wait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wait.add_theme_stylebox_override("panel", FeStyle.box(Color(FeStyle.GOLD, 0.06), Color(FeStyle.GOLD, 0.4), 1,
			[10, 0, 10, 0], Vector4(22, 6, 22, 6)))
		var wv := VBoxContainer.new()
		wv.alignment = BoxContainer.ALIGNMENT_CENTER
		wv.add_theme_constant_override("separation", -2)
		wait.add_child(wv)
		_waiting_lbl = FeStyle.kicker("Waiting for host…", 22, FeStyle.GOLD, 4)
		_waiting_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wv.add_child(_waiting_lbl)
		var ws := FeStyle.label("The host decides when class resumes", 16, &"medium", FeStyle.TEXT_DIM)
		ws.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wv.add_child(ws)
		row.add_child(wait)
		var tw := wait.create_tween().set_loops()
		tw.tween_property(_waiting_lbl, "modulate:a", 0.45, 0.9)
		tw.tween_property(_waiting_lbl, "modulate:a", 1.0, 0.9)
	return row


func _wire_focus() -> void:
	if _menu_btn == null:
		return
	if _primary_btn != null:
		_menu_btn.focus_neighbor_right = _menu_btn.get_path_to(_primary_btn)
		_primary_btn.focus_neighbor_left = _primary_btn.get_path_to(_menu_btn)
		_menu_btn.focus_next = _menu_btn.get_path_to(_primary_btn)
		_primary_btn.focus_next = _primary_btn.get_path_to(_menu_btn)
		_primary_btn.focus_previous = _primary_btn.get_path_to(_menu_btn)
		_menu_btn.focus_previous = _menu_btn.get_path_to(_primary_btn)


func _focus_primary() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	if _primary_btn != null and is_instance_valid(_primary_btn) and not _primary_btn.disabled and _primary_btn.visible:
		_primary_btn.grab_focus()
	elif _menu_btn != null and is_instance_valid(_menu_btn):
		_menu_btn.grab_focus()


func _play_intro() -> void:
	if _intro_tw != null and _intro_tw.is_valid():
		_intro_tw.kill()
	_paper.modulate.a = 0.0
	_intro_tw = create_tween().set_parallel(true)
	_intro_tw.tween_property(_paper, "modulate:a", 1.0, FeStyle.ANIM)
	var rows := get_tree().get_nodes_in_group(&"transcript_row") if is_inside_tree() else []
	var i := 0
	for r in rows:
		if not is_ancestor_of(r):
			continue
		var c := r as Control
		c.modulate.a = 0.0
		_intro_tw.tween_property(c, "modulate:a", 1.0, FeStyle.ANIM).set_delay(0.08 + 0.05 * i)
		i += 1


func _on_back_to_lobby() -> void:
	back_to_lobby_requested.emit()
	if signals_only:
		return
	FeApi.return_to_lobby()


func _on_main_menu() -> void:
	main_menu_requested.emit()
	if signals_only:
		return
	var t := get_tree()
	if t != null:
		t.paused = false
	FeApi.leave_game()
	FeApi.goto_scene(FeApi.FRONTEND_SCENE)


# =============================================================== drawn widgets
static func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	c = minf(c, minf(r.size.x, r.size.y) * 0.5)
	return PackedVector2Array([
		r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - c), Vector2(r.end.x - c, r.end.y),
		Vector2(r.position.x, r.end.y), r.position + Vector2(0, c),
	])


## Full-screen backdrop: dark ledger-paper grid, girders and a large faint seal watermark.
class TranscriptBackdrop extends Control:
	var overlay := false

	func _draw() -> void:
		var s := size
		if overlay:
			draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.02, 0.025, 0.78))
		else:
			var steps := 24
			for i in steps:
				var t := float(i) / steps
				var c := Color(0.075, 0.07, 0.06).lerp(Color(0.02, 0.02, 0.025), t)
				draw_rect(Rect2(0, s.y * t, s.x, s.y / steps + 1), c)
		# ledger grid
		var g := 64.0
		var x := 0.0
		while x < s.x:
			draw_line(Vector2(x, 0), Vector2(x, s.y), Color(1, 1, 1, 0.022), 1.0)
			x += g
		var y := 0.0
		while y < s.y:
			draw_line(Vector2(0, y), Vector2(s.x, y), Color(1, 1, 1, 0.022), 1.0)
			y += g
		# girder truss band at the bottom
		var by := s.y - 34
		draw_line(Vector2(0, by), Vector2(s.x, by), Color(0.81, 0.725, 0.569, 0.10), 2.0)
		draw_line(Vector2(0, s.y - 6), Vector2(s.x, s.y - 6), Color(0.81, 0.725, 0.569, 0.10), 2.0)
		var step := 56.0
		var k := 0.0
		while k < s.x:
			draw_line(Vector2(k, by), Vector2(k + step * 0.5, s.y - 6), Color(0.81, 0.725, 0.569, 0.07), 2.0)
			draw_line(Vector2(k + step * 0.5, s.y - 6), Vector2(k + step, by), Color(0.81, 0.725, 0.569, 0.07), 2.0)
			k += step
		# vignette
		for i in 10:
			var a := 0.035 * (10 - i) / 10.0
			draw_rect(Rect2(0, 0, s.x, 18 + i * 10), Color(0, 0, 0, a))
			draw_rect(Rect2(0, s.y - 18 - i * 10, s.x, 18 + i * 10), Color(0, 0, 0, a))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()


## Corner registration marks + perforation + faint watermark inside the transcript paper.
class PaperDeco extends Control:
	func _draw() -> void:
		var s := size
		# perforation dots along the top edge
		var x := 260.0
		while x < s.x - 260:
			draw_circle(Vector2(x, -22), 1.6, Color(1, 1, 1, 0.10))
			x += 18.0
		# watermark seal (large, very faint)
		var c := Vector2(s.x * 0.80, s.y * 0.60)
		var r := minf(s.x, s.y) * 0.34
		draw_arc(c, r, 0, TAU, 96, Color(0.81, 0.725, 0.569, 0.028), 10.0)
		draw_arc(c, r * 0.80, 0, TAU, 96, Color(0.81, 0.725, 0.569, 0.024), 3.0)
		for i in 24:
			var a := TAU * i / 24.0
			draw_line(c + Vector2.from_angle(a) * r * 0.84, c + Vector2.from_angle(a) * r * 0.95, Color(0.81, 0.725, 0.569, 0.03), 6.0)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()


## Registrar seal: gear ring + arc text + "BD" monogram + tiny boiler/steam glyph.
class RegistrarSeal extends Control:
	var tint := Color(0.81, 0.725, 0.569)
	const RING_TEXT := "OFFICE OF THE REGISTRAR  ·  OF ROBOT REMOVAL  ·  "

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 4
		var fnt: Font = FeStyle.font(&"bold")
		var fsemi: Font = FeStyle.font(&"semibold")
		# gear teeth
		var teeth := 28
		var pts := PackedVector2Array()
		for i in teeth * 2:
			var a := TAU * i / (teeth * 2)
			var rr := r if i % 2 == 0 else r - 6
			pts.append(c + Vector2.from_angle(a) * rr)
		pts.append(pts[0])
		draw_colored_polygon(pts, Color(tint, 0.10))
		draw_polyline(pts, Color(tint, 0.85), 1.5, true)
		draw_arc(c, r - 12, 0, TAU, 96, Color(tint, 0.9), 2.0, true)
		draw_arc(c, r * 0.58, 0, TAU, 96, Color(tint, 0.9), 1.5, true)
		# arc text
		var fs := int(r * 0.13)
		var ring_r := r * 0.79
		var n := RING_TEXT.length()
		for i in n:
			var a := -PI * 0.5 + TAU * i / n
			var p := c + Vector2.from_angle(a) * ring_r
			draw_set_transform(p, a + PI * 0.5, Vector2.ONE)
			draw_char(fsemi, Vector2(-fs * 0.3, fs * 0.35), RING_TEXT[i], fs, Color(tint, 0.85))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# monogram
		var ms := int(r * 0.52)
		var tw := fnt.get_string_size("BD", HORIZONTAL_ALIGNMENT_LEFT, -1, ms).x
		draw_string(fnt, c + Vector2(-tw * 0.5, ms * 0.30), "BD", HORIZONTAL_ALIGNMENT_LEFT, -1, ms, tint)
		# steam wisps above the monogram
		for k in 3:
			var x0 := c.x - 14 + k * 14
			var y0 := c.y - r * 0.30
			draw_line(Vector2(x0, y0), Vector2(x0 + 3, y0 - 8), Color(tint, 0.7), 1.5, true)
			draw_line(Vector2(x0 + 3, y0 - 8), Vector2(x0, y0 - 15), Color(tint, 0.7), 1.5, true)
		var ys := "EST. 2026"
		var yfs := int(r * 0.11)
		var yw := fsemi.get_string_size(ys, HORIZONTAL_ALIGNMENT_LEFT, -1, yfs).x
		draw_string(fsemi, c + Vector2(-yw * 0.5, r * 0.40), ys, HORIZONTAL_ALIGNMENT_LEFT, -1, yfs, Color(tint, 0.8))


## Rotated rubber stamp ("DEAN'S LIST" / "ACADEMIC PROBATION") with ink gaps.
class RubberStamp extends Control:
	var text := "DEAN'S LIST"
	var tint := Color(0.85, 0.67, 0.0)

	func _draw() -> void:
		var fnt: Font = FeStyle.tracked(&"bold", 4)
		var fs := 34
		var words := text.split(" ")
		var lines: Array[String] = []
		if text.length() > 12 and words.size() > 1:
			lines.append(words[0])
			lines.append(" ".join(words.slice(1)))
		else:
			lines.append(text)
		var w := 0.0
		for l in lines:
			w = maxf(w, fnt.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var h := lines.size() * fs * 1.15 + 34
		var bw := w + 52
		var c := size * 0.5
		draw_set_transform(c, deg_to_rad(-9.0), Vector2.ONE)
		var rect := Rect2(-bw * 0.5, -h * 0.5, bw, h)
		var ink := Color(tint, 0.82)
		draw_rect(rect, ink, false, 4.0)
		draw_rect(rect.grow(-8), Color(tint, 0.55), false, 1.5)
		var y := rect.position.y + 17 + fs * 0.92
		for l in lines:
			var lw := fnt.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(fnt, Vector2(-lw * 0.5, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
			y += fs * 1.15
		# ink wear: deterministic speckle gaps
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(text)
		for i in 70:
			var p := Vector2(rng.randf_range(rect.position.x, rect.end.x), rng.randf_range(rect.position.y, rect.end.y))
			draw_circle(p, rng.randf_range(0.8, 2.6), Color(0.05, 0.05, 0.055, 0.85))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Segmented progress pills (sectors liberated).
class SegBar extends Control:
	var filled := 0
	var total := 3
	var tint := Color(0.85, 0.67, 0.0)

	func _draw() -> void:
		var gap := 6.0
		var w := (size.x - gap * (total - 1)) / maxf(total, 1)
		for i in total:
			var r := Rect2(i * (w + gap), 0, w, size.y)
			draw_rect(r, tint if i < filled else Color(1, 1, 1, 0.12))


## Right-aligned big number with a thin "share of team" bar underneath.
class StatCell extends Control:
	var text := "0"
	var share := 0.0
	var best := false
	var worst := false
	var tint := Color.WHITE

	func _draw() -> void:
		var fnt: Font = FeStyle.font(&"semibold")
		var fs := 38
		var col := Color("#ECE8E1")
		if best:
			col = Color("#DAAA00")
		elif worst:
			col = Color("#FF5A5F")
		elif text == "0":
			col = Color("#5E5B56")
		var tw := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base_y := size.y * 0.5 + fs * 0.30
		draw_string(fnt, Vector2(size.x - tw, base_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		var bw := 120.0
		var by := base_y + 12
		draw_rect(Rect2(size.x - bw, by, bw, 3), Color(1, 1, 1, 0.08))
		var sw := bw * clampf(share, 0.0, 1.0)
		var bar_col := Color(tint, 0.85)
		if worst:
			bar_col = Color("#FF5A5F")
		elif best:
			bar_col = Color("#DAAA00")  # class-best: gold number + gold underline (no unexplained caret)
		draw_rect(Rect2(size.x - sw, by, sw, 3), bar_col)


## Chamfered letter-grade badge.
class GradeBadge extends Control:
	var grade := "A"
	var tint := Color(0.85, 0.67, 0.0)

	func _draw() -> void:
		var fnt: Font = FeStyle.font(&"bold")
		var r := Rect2(Vector2(8, 6), size - Vector2(8, 12))
		var poly := PackedVector2Array([r.position + Vector2(12, 0), Vector2(r.end.x, r.position.y),
			Vector2(r.end.x, r.end.y - 12), Vector2(r.end.x - 12, r.end.y), Vector2(r.position.x, r.end.y),
			r.position + Vector2(0, 12)])
		draw_colored_polygon(poly, Color(tint, 0.14))
		var o := poly.duplicate()
		o.append(poly[0])
		draw_polyline(o, Color(tint, 0.9), 2.0, true)
		var fs := 52
		var tw := fnt.get_string_size(grade, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(fnt, Vector2(r.position.x + (r.size.x - tw) * 0.5, r.position.y + r.size.y * 0.5 + fs * 0.34),
			grade, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tint)


## Small line-art icons for awards.
class AwardIcon extends Control:
	var kind: StringName = &"kills"

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2
		var gold := Color("#CFB991")
		var hot := Color("#DAAA00")
		# hex medal frame
		var hexp := PackedVector2Array()
		for i in 7:
			hexp.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * r)
		draw_colored_polygon(hexp.slice(0, 6), Color(gold, 0.10))
		draw_polyline(hexp, Color(gold, 0.8), 1.5, true)
		var k := r * 0.48
		match kind:
			&"revive":
				draw_rect(Rect2(c.x - k * 0.28, c.y - k, k * 0.56, k * 2), hot)
				draw_rect(Rect2(c.x - k, c.y - k * 0.28, k * 2, k * 0.56), hot)
			&"weakpoint":
				draw_arc(c, k, 0, TAU, 32, hot, 2.0, true)
				draw_arc(c, k * 0.45, 0, TAU, 24, hot, 2.0, true)
				draw_circle(c, 2.5, hot)
				for a in 4:
					var d := Vector2.from_angle(TAU * a / 4.0)
					draw_line(c + d * k * 0.75, c + d * k * 1.25, hot, 2.0)
			&"boss":
				var cr := PackedVector2Array([c + Vector2(-k, k * 0.6), c + Vector2(-k, -k * 0.5), c + Vector2(-k * 0.5, 0),
					c + Vector2(0, -k * 0.8), c + Vector2(k * 0.5, 0), c + Vector2(k, -k * 0.5), c + Vector2(k, k * 0.6)])
				draw_colored_polygon(cr, hot)
			&"bb":
				draw_circle(c, k, Color(hot, 0.25))
				draw_arc(c, k, 0, TAU, 32, hot, 2.0, true)
				var f: Font = FeStyle.font(&"bold")
				var fs := int(k * 1.1)
				var tw := f.get_string_size("BB", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(f, c + Vector2(-tw * 0.5, fs * 0.36), "BB", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hot)
			&"attendance":
				draw_polyline(PackedVector2Array([c + Vector2(-k * 0.8, 0), c + Vector2(-k * 0.2, k * 0.6), c + Vector2(k * 0.9, -k * 0.6)]), hot, 4.0, true)
			&"floor":
				draw_line(c + Vector2(-k, k * 0.6), c + Vector2(k, k * 0.6), hot, 3.0)
				draw_circle(c + Vector2(-k * 0.45, k * 0.25), k * 0.25, hot)
				draw_line(c + Vector2(-k * 0.2, k * 0.35), c + Vector2(k * 0.8, k * 0.35), hot, 4.0)
			_:
				# robot head with an X (kills)
				draw_rect(Rect2(c.x - k * 0.8, c.y - k * 0.6, k * 1.6, k * 1.3), hot, false, 2.0)
				draw_line(c + Vector2(0, -k * 0.6), c + Vector2(0, -k), hot, 2.0)
				draw_circle(c + Vector2(0, -k), 2.5, hot)
				draw_line(c + Vector2(-k * 0.5, -k * 0.3), c + Vector2(-k * 0.15, k * 0.05), hot, 2.0)
				draw_line(c + Vector2(-k * 0.15, -k * 0.3), c + Vector2(-k * 0.5, k * 0.05), hot, 2.0)
				draw_line(c + Vector2(k * 0.15, -k * 0.3), c + Vector2(k * 0.5, k * 0.05), hot, 2.0)
				draw_line(c + Vector2(k * 0.5, -k * 0.3), c + Vector2(k * 0.15, k * 0.05), hot, 2.0)
				draw_line(c + Vector2(-k * 0.4, k * 0.4), c + Vector2(k * 0.4, k * 0.4), hot, 2.0)
