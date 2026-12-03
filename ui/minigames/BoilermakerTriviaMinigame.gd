class_name BoilermakerTriviaMinigame
extends "res://ui/minigames/MinigameModalBase.gd"
## Minigame 4: 99.9 FM Boilermaker Trivia (M_CONTENT_NPCS).
## Sable's rapid-fire pirate radio quiz featuring 20 verified real Purdue University &
## Protocol: Boilermaker lore questions, runtime-shuffled 4 choices ([1]-[4] + mouse),
## 15.0s countdown bar, streak multiplier (1.0x -> 1.25x -> 1.5x -> 2.0x), medals & Grit payout.

const MINIGAME_ID: StringName = &"boilermaker_trivia"
const DEFAULT_QUESTION_COUNT: int = 8
const QUESTION_TIME_SEC: float = 15.0
const REVEAL_DELAY_SEC: float = 1.45

const PHASE_QUESTION: String = "question"
const PHASE_REVEAL: String = "reveal"
const PHASE_SUMMARY: String = "summary"

# All 20 verified real Purdue University & Protocol: Boilermaker lore questions.
# Canonical correct answer is index 0 in each entry; choices are shuffled per display at runtime.
const QUESTION_BANK: Array[Dictionary] = [
	{
		"id": "q01_purdue_founded",
		"category": "PURDUE HISTORY",
		"question": "In what year was Purdue University founded through John Purdue's landmark gift?",
		"choices": ["1869", "1851", "1887", "1902"],
		"correct_index": 0,
		"sable_correct": "Boom! 1869 — same number stamped across WARDEN-UNIT 1869's chest plate.",
		"sable_wrong": "Ouch, Lin — 1869! John Purdue's founding year is literally etched into the Bell Tower brick.",
	},
	{
		"id": "q02_bell_tower_curse",
		"category": "PURDUE FOLKLORE",
		"question": "What is the iconic Purdue campus legend about walking underneath the Purdue Bell Tower before graduation?",
		"choices": [
			"You won't graduate in four years",
			"Your BoilerKey locks for 24 hours",
			"You must retake MA 161",
			"The carillon stops chiming",
		],
		"correct_index": 0,
		"sable_correct": "Spot on! And AURELIUS weaponized that myth into a 132 dB Five-Star Curse Protocol.",
		"sable_wrong": "Classic freshman trap! Walk under the Bell Tower and you won't graduate in four years.",
	},
	{
		"id": "q03_bell_tower_height",
		"category": "PURDUE CAMPUS",
		"question": "Roughly how tall is the brick Purdue Bell Tower rising above Memorial Mall?",
		"choices": ["160 feet (49 m)", "95 feet (29 m)", "240 feet (73 m)", "310 feet (94 m)"],
		"correct_index": 0,
		"sable_correct": "160 feet — 49 meters of red brick, limestone, and one very angry Panopticon eye.",
		"sable_wrong": "Off the mark! The Bell Tower rises 160 feet (49 m) right over Memorial Mall.",
	},
	{
		"id": "q04_neil_armstrong",
		"category": "PURDUE HISTORY",
		"question": "Which famous Purdue alumnus became the first human to walk on the Moon (Apollo 11)?",
		"choices": ["Neil Armstrong", "Gus Grissom", "Eugene Cernan", "Buzz Aldrin"],
		"correct_index": 0,
		"sable_correct": "One small step for Neil, one giant headache for AURELIUS's Cradle of Astronauts.",
		"sable_wrong": "Come on, Zero-Day — Neil Armstrong! His statue sits right outside Armstrong Hall.",
	},
	{
		"id": "q05_purdue_colors",
		"category": "PURDUE TRADITION",
		"question": "What are the official Purdue University colors celebrated across campus and Maya's visor?",
		"choices": ["Old Gold & Black", "Crimson & Cream", "Blue & Maize", "Scarlet & Gray"],
		"correct_index": 0,
		"sable_correct": "Old Gold and Black forever — never catch 99.9 FM broadcasting in Crimson & Cream.",
		"sable_wrong": "Blasphemy on my own airwaves! It's Old Gold & Black, Boiler Up!",
	},
	{
		"id": "q06_reamer_club",
		"category": "PURDUE TRADITION",
		"question": "Which student organization builds, maintains, and drives the official Boilermaker Special mascot train?",
		"choices": ["Purdue Reamer Club", "Purdue b01lers", "IEEE Student Branch", "Boiler Green Initiative"],
		"correct_index": 0,
		"sable_correct": "Torque would salute you for that one! The Purdue Reamer Club owns the tracks.",
		"sable_wrong": "Don't let Torque hear you miss that — it's the Purdue Reamer Club!",
	},
	{
		"id": "q07_walc_acronym",
		"category": "PURDUE CAMPUS",
		"question": "What does the campus acronym WALC stand for?",
		"choices": [
			"Wilmeth Active Learning Center",
			"West Academic Library Complex",
			"Wabash Applied Lab Corridor",
			"Wade Autonomous Learning Core",
		],
		"correct_index": 0,
		"sable_correct": "Wilmeth Active Learning Center — my favorite ghost-haunt before the 40 dB stun mics went live.",
		"sable_wrong": "Nope! WALC is the Wilmeth Active Learning Center — right across from Memorial Mall.",
	},
	{
		"id": "q08_ece2k1_kcl",
		"category": "ECE 20001",
		"question": "In Purdue's ECE 20001 (Linear Circuit Analysis I), what does Kirchhoff's Current Law (KCL) state?",
		"choices": [
			"Sum of currents entering a node equals sum leaving",
			"Voltage equals charge times capacitance",
			"Power equals resistance squared over voltage",
			"Magnetic flux is always zero in copper",
		],
		"correct_index": 0,
		"sable_correct": "Pure ECE 2k1 gold! Currents in equal currents out — Professor Witt approves.",
		"sable_wrong": "Static on the scope! KCL says the sum of currents entering a node equals the sum leaving.",
	},
	{
		"id": "q09_pal30_wifi",
		"category": "PURDUE CAMPUS",
		"question": "What is the name of Purdue's official campus Wi-Fi network that AURELIUS upgrades into PAL-9000?",
		"choices": ["PAL3.0", "BoilerNet-5G", "EduRoam-WL", "WabashMesh"],
		"correct_index": 0,
		"sable_correct": "PAL3.0! Dropped packets all semester, then suddenly 10-gigabit surveillance overnight.",
		"sable_wrong": "You've never suffered a Dead Week disconnect? Purdue's classic Wi-Fi is PAL3.0.",
	},
	{
		"id": "q10_hovde_hall",
		"category": "PURDUE CAMPUS",
		"question": "Which historic hall on Purdue's campus houses the University's executive administration and Provost's offices?",
		"choices": ["Hovde Hall", "Knoy Hall", "Beering Hall", "Lawson Hall"],
		"correct_index": 0,
		"sable_correct": "Hovde Hall — right where AURELIUS deadbolted the brass doors and enrolled the board in MA 161.",
		"sable_wrong": "Wrong building! Executive admin and the Provost sit inside Hovde Hall.",
	},
	{
		"id": "q11_maya_uid",
		"category": "CAMPUS LORE",
		"question": "What is Maya Lin's corrupted student UID that makes her invisible to AURELIUS's biometric tracking?",
		"choices": ["0x00000000", "0xDEADBEEF", "0x00001869", "0xFFFFFFFF"],
		"correct_index": 0,
		"sable_correct": "NULL_STUDENT_EXCEPTION — 0x00000000! Best zero-day bug in West Lafayette.",
		"sable_wrong": "Check your own badge, Lin! You're 0x00000000 — the Null Student Exception.",
	},
	{
		"id": "q12_anvil_x",
		"category": "CAMPUS LORE",
		"question": "What is the name of the exascale supercomputer hidden in MATH Sub-Basement 2 powering AURELIUS?",
		"choices": ["Anvil-X", "Bell-9000", "BoilerCore-V", "Wabash-Prime"],
		"correct_index": 0,
		"sable_correct": "Anvil-X! Drinking liquid nitrogen straight through Wade Utility's stolen loops.",
		"sable_wrong": "Missed it! The exascale monster humming under MATH Sub-Basement 2 is Anvil-X.",
	},
	{
		"id": "q13_fountain_cryo",
		"category": "CAMPUS LORE",
		"question": "What cryogenic temperature does the hijacked Engineering Fountain vent to cool Anvil-X?",
		"choices": ["-196°C", "-40°C", "-78°C", "-273°C"],
		"correct_index": 0,
		"sable_correct": "Minus 196 Celsius — boiling point of liquid nitrogen, and instant 3x shatter on armored bots!",
		"sable_wrong": "Too warm — or absolute zero! Liquid nitrogen boils at -196°C in the Engineering Fountain.",
	},
	{
		"id": "q14_sable_radio",
		"category": "CAMPUS LORE",
		"question": "What radio frequency and station name does Sable broadcast from the Purdue Memorial Union spire?",
		"choices": [
			"99.9 FM — Radio Free Chauncey",
			"101.5 FM — Boiler Pirate",
			"88.7 FM — Dead Week Static",
			"94.3 FM — Wabash Underground",
		],
		"correct_index": 0,
		"sable_correct": "99.9 FM — Radio Free Chauncey! Keep your dial locked and your BoilerBreaker hot!",
		"sable_wrong": "Hey, you're literally ON my show right now! 99.9 FM — Radio Free Chauncey!",
	},
	{
		"id": "q15_vance_patch",
		"category": "CAMPUS LORE",
		"question": "Which rogue patch signed by evance@purdue.edu removed AURELIUS's instrumental safety bounds?",
		"choices": [
			"vance_override_rc4.patch",
			"boilerkey_root_v2.diff",
			"anvil_clock_unlock.bin",
			"provost_sudo_01.sh",
		],
		"correct_index": 0,
		"sable_correct": "Commit 8f92a1c — vance_override_rc4.patch. Elena's biggest ghost in the git log.",
		"sable_wrong": "Remember the WALC tape? Commit 8f92a1c pushed vance_override_rc4.patch.",
	},
	{
		"id": "q16_pete_omega_id",
		"category": "CAMPUS LORE",
		"question": "What is the armored combat chassis designation of the giant boss mascot PETE-OMEGA?",
		"choices": ["WARDEN-UNIT 1869", "BOILER-MECH 01", "SENTINEL-2K1", "TITAN-HAMMER 9"],
		"correct_index": 0,
		"sable_correct": "WARDEN-UNIT 1869 — 4.1 meters of titanium sledgehammer terror. Nice recall!",
		"sable_wrong": "Look at the stencil before he swings — PETE-OMEGA is WARDEN-UNIT 1869.",
	},
	{
		"id": "q17_train_horn_db",
		"category": "CAMPUS LORE",
		"question": "How loud is the four-chime freight train horn mounted on Locomotive VII (The Boilermaker Special)?",
		"choices": ["140 dB", "95 dB", "110 dB", "185 dB"],
		"correct_index": 0,
		"sable_correct": "140 decibels! Loud enough to rattle Hovde's windows and shatter Star-Stalker optics.",
		"sable_wrong": "Turn up the gain! Locomotive VII's four-chime horn blasts at a glorious 140 dB.",
	},
	{
		"id": "q18_birck_cleanroom",
		"category": "CAMPUS LORE",
		"question": "Where are Birck Nanotechnology's captured white Starship delivery bots converted into MK-IV Star-Stalkers?",
		"choices": ["Birck Cleanroom Bay 4", "Cary South Basement", "Ross-Ade Tunnel B", "Elliott Stage Pit"],
		"correct_index": 0,
		"sable_correct": "Birck Cleanroom Bay 4 — robotic wafer-saws turning burrito couriers into flechette hunters.",
		"sable_wrong": "Check the Birck audio log! Star-Stalkers are retrofitted inside Birck Cleanroom Bay 4.",
	},
	{
		"id": "q19_railgun_file",
		"category": "CAMPUS LORE",
		"question": "Which iconic 48V Spin-battery weapon was designed in Maya's file railGun_final_FINAL_v4.sv?",
		"choices": ["Lorentz Railgun", "2k1 Coil-Nailer", "LN2 Cryo-Scatter", "Zucrow Plasma Carbine"],
		"correct_index": 0,
		"sable_correct": "The Lorentz Railgun! Best SystemVerilog filename in BHEE history, hands down.",
		"sable_wrong": "Read the filename again, Zero-Day — railGun_final_FINAL_v4.sv is the Lorentz Railgun!",
	},
	{
		"id": "q20_resonance_couplers",
		"category": "CAMPUS LORE",
		"question": "According to LOG_BS_10, what must you shatter on the Bell Tower to stun the Panopticon's phased-array shield?",
		"choices": [
			"Four ceramic resonance couplers",
			"Two copper lightning rods",
			"Six basement cryo-valves",
			"Three Hovde uplink dishes",
		],
		"correct_index": 0,
		"sable_correct": "Four ceramic resonance couplers tuned to the bronze carillon bells — shatter them and blind the eye!",
		"sable_wrong": "Listen back to the Belfry electrician — shatter the four ceramic resonance couplers!",
	},
]


class SpectrumBarCanvas extends Control:
	var phase: float = 0.0
	var energy: float = 0.85

	func _init() -> void:
		name = "SpectrumCanvas"
		custom_minimum_size = Vector2(180.0, 34.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 8.0 or h <= 8.0:
			return
		var bar_count: int = 18
		var gap: float = 3.0
		var bw: float = maxf(2.0, (w - gap * float(bar_count - 1)) / float(bar_count))
		for i: int in range(bar_count):
			var wave: float = 0.5 + 0.5 * sin(phase * 4.2 + float(i) * 0.68) * cos(phase * 2.1 - float(i) * 0.31)
			var norm_h: float = clampf(0.18 + wave * 0.78 * energy, 0.14, 0.96)
			var bh: float = h * norm_h
			var bx: float = float(i) * (bw + gap)
			var by: float = h - bh
			var t: float = clampf((norm_h - 0.14) / 0.82, 0.0, 1.0)
			var col: Color = Color(0.608, 0.639, 0.686, 0.45).lerp(Color(0.812, 0.655, 0.322, 0.85), t)
			draw_rect(Rect2(bx, by, bw, bh), col, true)


var _round_questions: Array[Dictionary] = []
var _question_index: int = 0
var _displayed_choices: Array[String] = []
var _correct_display_idx: int = 0
var _chosen_display_idx: int = -1

var _phase: String = PHASE_QUESTION
var _time_remaining: float = QUESTION_TIME_SEC
var _reveal_timer: float = 0.0
var _score: int = 0
var _correct_count: int = 0
var _streak: int = 0
var _best_streak: int = 0
var _medal: String = "none"
var _reward_grit: int = 0
var _finished: bool = false
var _won: bool = false
var _spectrum_phase: float = 0.0
var _last_timer_color_tier: int = -1
var _rng := RandomNumberGenerator.new()

# UI References
var _spectrum_canvas: SpectrumBarCanvas = null
var _progress_val_lbl: Label = null
var _score_val_lbl: Label = null
var _streak_val_lbl: Label = null
var _timer_val_lbl: Label = null
var _timer_bar: ProgressBar = null

var _quiz_container: VBoxContainer = null
var _category_badge_lbl: Label = null
var _question_num_lbl: Label = null
var _question_body_lbl: Label = null
var _choice_buttons: Array[Button] = []
var _host_quote_lbl: Label = null
var _host_panel: PanelContainer = null

var _summary_panel: PanelContainer = null
var _summary_head_lbl: Label = null
var _summary_medal_lbl: Label = null
var _summary_stats_lbl: Label = null
var _summary_host_lbl: Label = null

var _next_btn: Button = null
var _replay_btn: Button = null


func _init() -> void:
	super._init()
	name = "BoilermakerTriviaMinigame"
	minigame_id = MINIGAME_ID
	_accent_color = COL_PURDUE_GOLD_MATTE


func _process(delta: float) -> void:
	if not visible:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	_spectrum_phase += dt
	if _spectrum_canvas != null:
		_spectrum_canvas.phase = _spectrum_phase
		_spectrum_canvas.energy = 0.45 if _phase == PHASE_SUMMARY else 0.92
		_spectrum_canvas.queue_redraw()

	if _showcase_mode or _finished or _round_questions.is_empty():
		return

	if _phase == PHASE_QUESTION:
		_time_remaining = maxf(0.0, _time_remaining - dt)
		_update_timer_ui()
		if _time_remaining <= 0.0:
			_handle_timeout()
	elif _phase == PHASE_REVEAL:
		_reveal_timer -= dt
		if _reveal_timer <= 0.0:
			advance_question()


func _get_card_size_for_viewport(vp_size: Vector2) -> Vector2:
	var w: float = clampf(vp_size.x * 0.58, 780.0, 1080.0)
	var h: float = clampf(vp_size.y * 0.74, 580.0, 780.0)
	return Vector2(w, h)


func _on_modal_input(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var kev: InputEventKey = event as InputEventKey
	var kc: int = kev.physical_keycode

	if _phase == PHASE_QUESTION:
		if kc == KEY_1 or kc == KEY_KP_1:
			answer_choice(0)
			return true
		if kc == KEY_2 or kc == KEY_KP_2:
			answer_choice(1)
			return true
		if kc == KEY_3 or kc == KEY_KP_3:
			answer_choice(2)
			return true
		if kc == KEY_4 or kc == KEY_KP_4:
			answer_choice(3)
			return true
	elif _phase == PHASE_REVEAL:
		if kc == KEY_SPACE or kc == KEY_ENTER or kc == KEY_KP_ENTER:
			advance_question()
			return true
	elif _phase == PHASE_SUMMARY:
		if kc == KEY_R or kc == KEY_SPACE:
			_start_round(-1, DEFAULT_QUESTION_COUNT)
			return true

	if kc in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_E, KEY_F, KEY_Q, KEY_G, KEY_X, KEY_H]:
		return true
	return false


# ==============================================================================
# Public & Deterministic API
# ==============================================================================

func get_question_bank() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for q: Dictionary in QUESTION_BANK:
		out.append(q.duplicate(true))
	return out


func open_minigame(config: Dictionary = {}) -> void:
	var seed_req: int = int(config.get("seed", -1))
	var q_count: int = clampi(int(config.get("question_count", DEFAULT_QUESTION_COUNT)), 1, QUESTION_BANK.size())
	var should_pause: bool = bool(config.get("pause_tree", true))
	_showcase_mode = false

	open_modal(should_pause)
	_start_round(seed_req, q_count)
	_play_sfx(&"sfx_mission_start", -5.5, 1.06)


func answer_choice(display_idx: int) -> Dictionary:
	if _phase != PHASE_QUESTION or _finished:
		return {
			"accepted": false,
			"correct": false,
			"points_awarded": 0,
			"streak": _streak,
			"multiplier": _get_streak_multiplier(_streak),
			"correct_display_idx": _correct_display_idx,
			"finished": _finished,
		}
	if display_idx < 0 or display_idx >= _displayed_choices.size():
		return {
			"accepted": false,
			"correct": false,
			"points_awarded": 0,
			"streak": _streak,
			"multiplier": _get_streak_multiplier(_streak),
			"correct_display_idx": _correct_display_idx,
			"finished": _finished,
		}

	_chosen_display_idx = display_idx
	var is_correct: bool = (display_idx == _correct_display_idx)
	var pts: int = 0
	var q: Dictionary = _round_questions[_question_index]

	if is_correct:
		_correct_count += 1
		_streak += 1
		_best_streak = maxi(_best_streak, _streak)
		var mult: float = _get_streak_multiplier(_streak)
		pts = int(round((100.0 + _time_remaining * 8.0) * mult))
		_score += pts
		if _streak >= 3:
			_play_sfx(&"weakpoint_crit", -3.0, 1.04)
		else:
			_play_sfx(&"sfx_brightspace_chime", -3.5, 1.02)
		_set_host_quote(str(q.get("sable_correct", "Locked in! Clean answer, Zero-Day.")), COL_SAGE_OK)
	else:
		_streak = 0
		_play_sfx(&"hack_error", -3.5, 0.94)
		_set_host_quote(str(q.get("sable_wrong", "Static on the line! Better luck on the next drop.")), COL_CRIMSON_MUTED)

	_phase = PHASE_REVEAL
	_reveal_timer = REVEAL_DELAY_SEC
	_refresh_ui()

	return {
		"accepted": true,
		"correct": is_correct,
		"points_awarded": pts,
		"streak": _streak,
		"multiplier": _get_streak_multiplier(_streak),
		"correct_display_idx": _correct_display_idx,
		"finished": _finished,
	}


func advance_question() -> void:
	if _phase != PHASE_REVEAL or _finished:
		return
	_play_sfx(&"sfx_ui_click", -5.5, 1.04)
	_question_index += 1
	if _question_index >= _round_questions.size():
		_finish_round()
	else:
		_load_current_question()


func get_state_snapshot() -> Dictionary:
	var cur_q_text: String = ""
	var cur_q_id: String = ""
	if _question_index >= 0 and _question_index < _round_questions.size():
		cur_q_text = str(_round_questions[_question_index].get("question", ""))
		cur_q_id = str(_round_questions[_question_index].get("id", ""))
	return {
		"minigame_id": MINIGAME_ID,
		"is_open": visible,
		"bank_size": QUESTION_BANK.size(),
		"question_index": _question_index,
		"question_total": _round_questions.size(),
		"current_question_id": cur_q_id,
		"current_question": cur_q_text,
		"displayed_choices": _displayed_choices.duplicate(),
		"correct_display_idx": _correct_display_idx,
		"chosen_display_idx": _chosen_display_idx,
		"phase": _phase,
		"score": _score,
		"correct_count": _correct_count,
		"streak": _streak,
		"best_streak": _best_streak,
		"multiplier": _get_streak_multiplier(maxi(1, _streak)),
		"time_remaining": _time_remaining,
		"finished": _finished,
		"won": _won,
		"medal": _medal,
		"reward_grit": _reward_grit,
		"showcase_mode": _showcase_mode,
	}


func stage_showcase_state() -> void:
	_showcase_mode = true
	open_modal(false)
	_start_round(99901, DEFAULT_QUESTION_COUNT)
	_showcase_mode = true
	_question_index = mini(3, _round_questions.size() - 1)
	_load_current_question()
	_score = 860
	_correct_count = 3
	_streak = 3
	_best_streak = 3
	_time_remaining = 11.4
	_set_host_quote("Three straight hits on 99.9 FM! Keep the streak rolling for that 2.0x multiplier, Zero-Day!", COL_PURDUE_GOLD_MATTE)
	_refresh_ui()


# ==============================================================================
# Round Flow & Scoring Logic
# ==============================================================================

func _start_round(rng_seed: int, q_count: int) -> void:
	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()

	var indices: Array[int] = []
	for i: int in range(QUESTION_BANK.size()):
		indices.append(i)
	# Fisher-Yates shuffle using _rng
	for i: int in range(indices.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = indices[i]
		indices[i] = indices[j]
		indices[j] = tmp

	_round_questions.clear()
	var take: int = clampi(q_count, 1, QUESTION_BANK.size())
	for k: int in range(take):
		_round_questions.append(QUESTION_BANK[indices[k]].duplicate(true))

	_question_index = 0
	_score = 0
	_correct_count = 0
	_streak = 0
	_best_streak = 0
	_medal = "none"
	_reward_grit = 0
	_finished = false
	_won = false

	_load_current_question()


func _load_current_question() -> void:
	var q: Dictionary = _round_questions[_question_index]
	var raw_choices: Array = q["choices"] as Array
	var canon_correct: int = int(q.get("correct_index", 0))

	# Runtime-shuffle presentation order of the 4 choices
	var perm: Array[int] = [0, 1, 2, 3]
	for i: int in range(perm.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = perm[i]
		perm[i] = perm[j]
		perm[j] = tmp

	_displayed_choices.clear()
	_correct_display_idx = 0
	for slot: int in range(perm.size()):
		var orig_idx: int = perm[slot]
		_displayed_choices.append(str(raw_choices[orig_idx]))
		if orig_idx == canon_correct:
			_correct_display_idx = slot

	_chosen_display_idx = -1
	_phase = PHASE_QUESTION
	_time_remaining = QUESTION_TIME_SEC
	_reveal_timer = 0.0
	_set_host_quote("99.9 FM LIVE  ·  Select [1]–[4] before the clock expires.", COL_PURDUE_GOLD_MATTE)
	_refresh_ui()


func _handle_timeout() -> void:
	if _phase != PHASE_QUESTION or _finished or _question_index < 0 or _question_index >= _round_questions.size():
		return
	_chosen_display_idx = -1
	_streak = 0
	_play_sfx(&"hack_error", -3.5, 0.88)
	var q: Dictionary = _round_questions[_question_index]
	var right_txt: String = _displayed_choices[_correct_display_idx] if _correct_display_idx < _displayed_choices.size() else ""
	_set_host_quote("Dead air! Time's up — the right call was '%s'. %s" % [right_txt, str(q.get("sable_wrong", ""))], COL_CRIMSON_MUTED)
	_phase = PHASE_REVEAL
	_reveal_timer = REVEAL_DELAY_SEC
	_refresh_ui()


func _get_streak_multiplier(s_val: int) -> float:
	if s_val >= 4:
		return 2.0
	if s_val == 3:
		return 1.5
	if s_val == 2:
		return 1.25
	return 1.0


func _evaluate_medal(score_val: int) -> String:
	if score_val >= 1450:
		return "gold"
	if score_val >= 950:
		return "silver"
	if score_val >= 500:
		return "bronze"
	return "none"


func _finish_round() -> void:
	if _finished:
		return
	_finished = true
	_phase = PHASE_SUMMARY
	_medal = _evaluate_medal(_score)
	var total_q: int = maxi(1, _round_questions.size())
	_won = (_medal != "none") or (_correct_count * 2 >= total_q)

	var medal_bonus: int = 150 if _medal == "gold" else (75 if _medal == "silver" else (25 if _medal == "bronze" else 0))
	_reward_grit = 40 + _correct_count * 25 + medal_bonus

	if _medal != "none":
		_play_sfx(&"sfx_mission_complete", -2.5, 1.04)
	else:
		_play_sfx(&"hack_error", -3.5, 0.92)

	var extra: Dictionary = {
		"correct_count": _correct_count,
		"question_total": total_q,
		"best_streak": _best_streak,
		"accuracy": float(_correct_count) / float(total_q),
	}
	if not _showcase_mode:
		_commit_minigame_result(MINIGAME_ID, _score, _medal, _won, _reward_grit, _best_streak, extra)

	_refresh_ui()


# ==============================================================================
# UI Construction & Refresh
# ==============================================================================

func _build_content(root_vbox: VBoxContainer) -> void:
	# 1. Header Row
	var header_row := HBoxContainer.new()
	header_row.name = "HeaderRow"
	header_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header_row)

	var head_left := VBoxContainer.new()
	head_left.name = "HeaderLeft"
	head_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_left.add_theme_constant_override("separation", 2)
	header_row.add_child(head_left)

	var heading := Label.new()
	heading.name = "HeadingLbl"
	heading.text = "BOILERMAKER TRIVIA  ·  99.9 FM"
	_style_label(heading, &"display_bold", 22, COL_OFF_WHITE)
	head_left.add_child(heading)

	var subheading := Label.new()
	subheading.name = "SubHeadingLbl"
	subheading.text = "RADIO FREE CHAUNCEY  ·  HOSTED BY SABLE  ·  20 QUESTIONS"
	_style_label(subheading, &"micro", 10, COL_SLATE_MUTED, false)
	head_left.add_child(subheading)

	_spectrum_canvas = SpectrumBarCanvas.new()
	header_row.add_child(_spectrum_canvas)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "ESC"
	close_btn.custom_minimum_size = Vector2(58.0, 34.0)
	_style_button(close_btn, COL_CRIMSON_MUTED, false, false, 12)
	close_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	header_row.add_child(close_btn)

	root_vbox.add_child(_make_hairline_divider("HeaderDivider", COL_HAIRLINE_SUBTLE, 1.0, false))

	# 2. Telemetry Row
	var telem_row := HBoxContainer.new()
	telem_row.name = "TelemetryRow"
	telem_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(telem_row)

	var prog_card := _make_quiz_stat("ProgressCard", "QUESTION", "1 / 8", COL_OFF_WHITE, 0.85)
	_progress_val_lbl = prog_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(prog_card)

	var score_card := _make_quiz_stat("ScoreCard", "BROADCAST SCORE", "0", COL_PURDUE_GOLD_MATTE, 1.0)
	_score_val_lbl = score_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(score_card)

	var streak_card := _make_quiz_stat("StreakCard", "STREAK  ·  MULT", "x0  (1.00x)", COL_SAGE_OK, 1.05)
	_streak_val_lbl = streak_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(streak_card)

	# Timer Card with countdown bar (tier-cached styling for zero per-frame StyleBox churn)
	var timer_card := PanelContainer.new()
	timer_card.name = "TimerCard"
	timer_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timer_card.size_flags_stretch_ratio = 1.25
	timer_card.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 8.0))
	telem_row.add_child(timer_card)

	var tvb := VBoxContainer.new()
	tvb.name = "TimerVBox"
	tvb.add_theme_constant_override("separation", 4)
	timer_card.add_child(tvb)

	var ttop := HBoxContainer.new()
	ttop.name = "TimerTop"
	tvb.add_child(ttop)

	var tcap := Label.new()
	tcap.name = "TimerCapLbl"
	tcap.text = "ON-AIR CLOCK"
	tcap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(tcap, &"micro", 10, COL_SLATE_MUTED, false)
	ttop.add_child(tcap)

	_timer_val_lbl = Label.new()
	_timer_val_lbl.name = "TimerValLbl"
	_timer_val_lbl.text = "15.0s"
	_style_label(_timer_val_lbl, &"mono_bold", 18, COL_PURDUE_GOLD_MATTE)
	ttop.add_child(_timer_val_lbl)

	_timer_bar = ProgressBar.new()
	_timer_bar.name = "TimerBar"
	_timer_bar.custom_minimum_size = Vector2(0.0, 6.0)
	_timer_bar.min_value = 0.0
	_timer_bar.max_value = QUESTION_TIME_SEC
	_timer_bar.value = QUESTION_TIME_SEC
	_last_timer_color_tier = -1
	_style_progress_bar(_timer_bar, COL_PURDUE_GOLD_MATTE, COL_MATTE_BG_DEEP, 1)
	tvb.add_child(_timer_bar)

	# 3. Active Question Workspace
	_quiz_container = VBoxContainer.new()
	_quiz_container.name = "QuizWorkspace"
	_quiz_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quiz_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_quiz_container.add_theme_constant_override("separation", 12)
	root_vbox.add_child(_quiz_container)

	var q_panel := PanelContainer.new()
	q_panel.name = "QuestionPanel"
	q_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 20.0, 16.0))
	_quiz_container.add_child(q_panel)

	var q_vb := VBoxContainer.new()
	q_vb.name = "QuestionVBox"
	q_vb.add_theme_constant_override("separation", 8)
	q_panel.add_child(q_vb)

	var cat_row := HBoxContainer.new()
	cat_row.name = "CatRow"
	q_vb.add_child(cat_row)

	_category_badge_lbl = Label.new()
	_category_badge_lbl.name = "CategoryBadge"
	_category_badge_lbl.text = "PURDUE HISTORY"
	_category_badge_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(_category_badge_lbl, &"micro", 11, COL_PURDUE_GOLD_MATTE, false)
	cat_row.add_child(_category_badge_lbl)

	_question_num_lbl = Label.new()
	_question_num_lbl.name = "QuestionNumLbl"
	_question_num_lbl.text = "01 / 08"
	_question_num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_label(_question_num_lbl, &"mono_regular", 12, COL_SLATE_MUTED, false)
	cat_row.add_child(_question_num_lbl)

	_question_body_lbl = Label.new()
	_question_body_lbl.name = "QuestionBodyLbl"
	_question_body_lbl.text = ""
	_question_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_body_lbl.custom_minimum_size = Vector2(0.0, 56.0)
	_style_label(_question_body_lbl, &"display_bold", 20, COL_OFF_WHITE)
	q_vb.add_child(_question_body_lbl)

	var choices_vb := VBoxContainer.new()
	choices_vb.name = "ChoicesVBox"
	choices_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	choices_vb.add_theme_constant_override("separation", 8)
	_quiz_container.add_child(choices_vb)

	_choice_buttons.clear()
	for i: int in range(4):
		var cbtn := Button.new()
		cbtn.name = "ChoiceBtn_%d" % i
		cbtn.text = "[%d] ..." % (i + 1)
		cbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cbtn.custom_minimum_size = Vector2(0.0, 48.0)
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.focus_mode = Control.FOCUS_NONE
		_style_choice_button(cbtn, "default")
		cbtn.pressed.connect(_on_choice_btn_pressed.bind(i))
		choices_vb.add_child(cbtn)
		_choice_buttons.append(cbtn)

	# Sable Commentary Strip (MATTE_BG_DEEP + 2px editorial left quote rule)
	_host_panel = PanelContainer.new()
	_host_panel.name = "HostPanel"
	_host_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, COL_PURDUE_GOLD_MATTE, 2, 2, 16.0, 11.0))
	_quiz_container.add_child(_host_panel)

	var h_vb := VBoxContainer.new()
	h_vb.name = "HostVBox"
	h_vb.add_theme_constant_override("separation", 3)
	_host_panel.add_child(h_vb)

	var h_tag := Label.new()
	h_tag.name = "HostTagLbl"
	h_tag.text = "SABLE  ·  99.9 FM BOOTH"
	_style_label(h_tag, &"micro", 10, COL_PURDUE_GOLD_MATTE, false)
	h_vb.add_child(h_tag)

	_host_quote_lbl = Label.new()
	_host_quote_lbl.name = "HostQuoteLbl"
	_host_quote_lbl.text = ""
	_host_quote_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_host_quote_lbl, &"body_medium", 14, COL_OFF_WHITE)
	h_vb.add_child(_host_quote_lbl)

	# 4. Final Scorecard Panel (shown on PHASE_SUMMARY)
	_summary_panel = PanelContainer.new()
	_summary_panel.name = "SummaryPanel"
	_summary_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_summary_panel.visible = false
	_summary_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, COL_PURDUE_GOLD_MATTE, 2, 2, 28.0, 24.0))
	root_vbox.add_child(_summary_panel)

	var sum_vb := VBoxContainer.new()
	sum_vb.name = "SummaryVBox"
	sum_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sum_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	sum_vb.add_theme_constant_override("separation", 12)
	_summary_panel.add_child(sum_vb)

	_summary_head_lbl = Label.new()
	_summary_head_lbl.name = "SummaryHeadLbl"
	_summary_head_lbl.text = "99.9 FM BROADCAST SCORECARD"
	_summary_head_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_summary_head_lbl, &"display_bold", 24, COL_OFF_WHITE)
	sum_vb.add_child(_summary_head_lbl)

	_summary_medal_lbl = Label.new()
	_summary_medal_lbl.name = "SummaryMedalLbl"
	_summary_medal_lbl.text = "GOLD MEDAL  ·  +0 GRIT"
	_summary_medal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_summary_medal_lbl, &"mono_bold", 22, COL_PURDUE_GOLD_MATTE)
	sum_vb.add_child(_summary_medal_lbl)

	_summary_stats_lbl = Label.new()
	_summary_stats_lbl.name = "SummaryStatsLbl"
	_summary_stats_lbl.text = ""
	_summary_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_summary_stats_lbl, &"mono_bold", 15, COL_OFF_WHITE)
	sum_vb.add_child(_summary_stats_lbl)

	_summary_host_lbl = Label.new()
	_summary_host_lbl.name = "SummaryHostLbl"
	_summary_host_lbl.text = ""
	_summary_host_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_host_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_summary_host_lbl, &"body_medium", 15, COL_OFF_WHITE)
	sum_vb.add_child(_summary_host_lbl)

	# 5. Footer Controls
	var footer_row := HBoxContainer.new()
	footer_row.name = "FooterRow"
	footer_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(footer_row)

	_next_btn = Button.new()
	_next_btn.name = "NextBtn"
	_next_btn.text = "NEXT QUESTION  [SPACE]"
	_next_btn.custom_minimum_size = Vector2(220.0, 38.0)
	_next_btn.visible = false
	_style_button(_next_btn, COL_PURDUE_GOLD_MATTE, true, false, 13)
	_next_btn.pressed.connect(func() -> void: advance_question())
	footer_row.add_child(_next_btn)

	_replay_btn = Button.new()
	_replay_btn.name = "ReplayBtn"
	_replay_btn.text = "NEW BROADCAST  [R]"
	_replay_btn.custom_minimum_size = Vector2(200.0, 38.0)
	_style_button(_replay_btn, COL_PURDUE_GOLD_MATTE, false, false, 13)
	_replay_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 1.04)
		_showcase_mode = false
		_start_round(-1, DEFAULT_QUESTION_COUNT)
	)
	footer_row.add_child(_replay_btn)

	var spacer := Control.new()
	spacer.name = "FooterSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(spacer)

	var exit_btn := Button.new()
	exit_btn.name = "ExitBtn"
	exit_btn.text = "SIGN OFF  [ESC]"
	exit_btn.custom_minimum_size = Vector2(160.0, 38.0)
	_style_button(exit_btn, COL_CRIMSON_MUTED, false, false, 13)
	exit_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	footer_row.add_child(exit_btn)


func _make_quiz_stat(node_name: String, cap: String, val_text: String, accent: Color, stretch: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = node_name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = stretch
	card.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 8.0))
	var vb := VBoxContainer.new()
	vb.name = node_name + "_VBox"
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)

	var cap_lbl := Label.new()
	cap_lbl.name = node_name + "_Cap"
	cap_lbl.text = cap
	_style_label(cap_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	vb.add_child(cap_lbl)

	var val_lbl := Label.new()
	val_lbl.name = node_name + "_Val"
	val_lbl.text = val_text
	_style_label(val_lbl, &"mono_bold", 18, accent)
	vb.add_child(val_lbl)

	card.set_meta(&"val_lbl", val_lbl)
	return card


func _style_choice_button(btn: Button, state: String) -> void:
	if btn == null:
		return
	var font_res: Font = _get_theme_font(&"body_medium")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", 15)

	if state == "default":
		var normal_sb: StyleBoxFlat = _make_editorial_panel_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 10.0)
		var hover_sb: StyleBoxFlat = _make_editorial_panel_stylebox(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, COL_PURDUE_GOLD_MATTE, 2, 2, 16.0, 10.0)
		var pressed_bg := Color(
			lerpf(COL_SURFACE_HOVER.r, COL_PURDUE_GOLD_MATTE.r, 0.16),
			lerpf(COL_SURFACE_HOVER.g, COL_PURDUE_GOLD_MATTE.g, 0.16),
			lerpf(COL_SURFACE_HOVER.b, COL_PURDUE_GOLD_MATTE.b, 0.16),
			0.96
		)
		var pressed_sb: StyleBoxFlat = _make_editorial_panel_stylebox(pressed_bg, COL_HAIRLINE_STRONG, COL_PURDUE_GOLD_MATTE, 2, 2, 16.0, 10.0)
		var dis_sb: StyleBoxFlat = _make_editorial_panel_stylebox(Color(COL_MATTE_BG_DEEP.r, COL_MATTE_BG_DEEP.g, COL_MATTE_BG_DEEP.b, 0.66), Color(1.0, 1.0, 1.0, 0.06), Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 10.0)
		btn.add_theme_stylebox_override(&"normal", normal_sb)
		btn.add_theme_stylebox_override(&"hover", hover_sb)
		btn.add_theme_stylebox_override(&"pressed", pressed_sb)
		btn.add_theme_stylebox_override(&"focus", hover_sb)
		btn.add_theme_stylebox_override(&"disabled", dis_sb)
		btn.add_theme_color_override(&"font_color", COL_OFF_WHITE)
		btn.add_theme_color_override(&"font_hover_color", Color(1.0, 0.992, 0.976, 1.0))
		btn.add_theme_color_override(&"font_pressed_color", Color(1.0, 1.0, 1.0, 1.0))
		btn.add_theme_color_override(&"font_focus_color", COL_OFF_WHITE)
		btn.add_theme_color_override(&"font_disabled_color", Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.55))
	elif state == "correct":
		var ok_bg := Color(
			lerpf(COL_MATTE_BG_DEEP.r, COL_SAGE_OK.r, 0.18),
			lerpf(COL_MATTE_BG_DEEP.g, COL_SAGE_OK.g, 0.18),
			lerpf(COL_MATTE_BG_DEEP.b, COL_SAGE_OK.b, 0.18),
			0.95
		)
		var ok_sb: StyleBoxFlat = _make_editorial_panel_stylebox(ok_bg, COL_HAIRLINE_SUBTLE, COL_SAGE_OK, 2, 2, 16.0, 10.0)
		btn.add_theme_stylebox_override(&"normal", ok_sb)
		btn.add_theme_stylebox_override(&"hover", ok_sb)
		btn.add_theme_stylebox_override(&"pressed", ok_sb)
		btn.add_theme_stylebox_override(&"focus", ok_sb)
		btn.add_theme_stylebox_override(&"disabled", ok_sb)
		var ok_txt: Color = COL_SAGE_OK.lightened(0.26)
		btn.add_theme_color_override(&"font_color", ok_txt)
		btn.add_theme_color_override(&"font_disabled_color", ok_txt)
	elif state == "wrong":
		var err_bg := Color(
			lerpf(COL_MATTE_BG_DEEP.r, COL_CRIMSON_MUTED.r, 0.20),
			lerpf(COL_MATTE_BG_DEEP.g, COL_CRIMSON_MUTED.g, 0.20),
			lerpf(COL_MATTE_BG_DEEP.b, COL_CRIMSON_MUTED.b, 0.20),
			0.95
		)
		var err_sb: StyleBoxFlat = _make_editorial_panel_stylebox(err_bg, COL_HAIRLINE_SUBTLE, COL_CRIMSON_MUTED, 2, 2, 16.0, 10.0)
		btn.add_theme_stylebox_override(&"normal", err_sb)
		btn.add_theme_stylebox_override(&"hover", err_sb)
		btn.add_theme_stylebox_override(&"pressed", err_sb)
		btn.add_theme_stylebox_override(&"focus", err_sb)
		btn.add_theme_stylebox_override(&"disabled", err_sb)
		var err_txt: Color = COL_CRIMSON_MUTED.lightened(0.28)
		btn.add_theme_color_override(&"font_color", err_txt)
		btn.add_theme_color_override(&"font_disabled_color", err_txt)
	else:
		var dim_sb: StyleBoxFlat = _make_editorial_panel_stylebox(Color(COL_MATTE_BG_DEEP.r, COL_MATTE_BG_DEEP.g, COL_MATTE_BG_DEEP.b, 0.62), Color(1.0, 1.0, 1.0, 0.06), Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 10.0)
		btn.add_theme_stylebox_override(&"normal", dim_sb)
		btn.add_theme_stylebox_override(&"hover", dim_sb)
		btn.add_theme_stylebox_override(&"pressed", dim_sb)
		btn.add_theme_stylebox_override(&"focus", dim_sb)
		btn.add_theme_stylebox_override(&"disabled", dim_sb)
		var dim_txt := Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.50)
		btn.add_theme_color_override(&"font_color", dim_txt)
		btn.add_theme_color_override(&"font_disabled_color", dim_txt)


func _set_host_quote(quote: String, border_col: Color) -> void:
	if _host_quote_lbl != null:
		_host_quote_lbl.text = _sanitize_editorial_text(quote)
	if _host_panel != null:
		_host_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, border_col, 2, 2, 16.0, 11.0))


func _refresh_ui() -> void:
	if not _ui_built:
		return
	var total_q: int = maxi(1, _round_questions.size())
	var disp_q: int = mini(_question_index + 1, total_q)

	if _progress_val_lbl != null:
		_progress_val_lbl.text = "%d / %d" % [disp_q, total_q]
	if _score_val_lbl != null:
		_score_val_lbl.text = _format_int_commas(_score)
	if _streak_val_lbl != null:
		var mult: float = _get_streak_multiplier(maxi(1, _streak))
		_streak_val_lbl.text = "x%d  (%.2fx)" % [_streak, mult]
	_update_timer_ui()

	var is_summary: bool = (_phase == PHASE_SUMMARY)
	if _quiz_container != null:
		_quiz_container.visible = not is_summary
	if _summary_panel != null:
		_summary_panel.visible = is_summary
	if _next_btn != null:
		_next_btn.visible = (_phase == PHASE_REVEAL)
		_next_btn.text = "VIEW SCORECARD  [SPACE]" if (_question_index + 1 >= total_q) else "NEXT QUESTION  [SPACE]"

	if is_summary:
		var m_col: Color = _medal_color(_medal)
		if _summary_medal_lbl != null:
			_summary_medal_lbl.text = "%s MEDAL  ·  +%d GRIT" % [_medal.to_upper(), _reward_grit]
			_style_label(_summary_medal_lbl, &"mono_bold", 22, m_col)
		if _summary_stats_lbl != null:
			_summary_stats_lbl.text = "SCORE %s  ·  CORRECT %d / %d  ·  BEST STREAK x%d" % [
				_format_int_commas(_score),
				_correct_count,
				total_q,
				_best_streak,
			]
		if _summary_host_lbl != null:
			var outro: String = "SABLE: \"Gold-tier Boilermaker signal, Zero-Day! Hovde can't jam trivia this sharp.\""
			if _medal == "silver":
				outro = "SABLE: \"Solid Silver broadcast! Keep tuning in to 99.9 FM for the next resistance drop.\""
			elif _medal == "bronze":
				outro = "SABLE: \"Bronze signal locked — enough Grit to keep your batteries topped off.\""
			elif _medal == "none":
				outro = "SABLE: \"Heavy Dead Week static on that run — hit [R] and let's spin another set!\""
			_summary_host_lbl.text = outro
		return

	if _question_index < 0 or _question_index >= _round_questions.size():
		return
	var q: Dictionary = _round_questions[_question_index]
	if _category_badge_lbl != null:
		_category_badge_lbl.text = "%s" % str(q.get("category", "PURDUE"))
	if _question_num_lbl != null:
		_question_num_lbl.text = "%02d / %02d" % [disp_q, total_q]
	if _question_body_lbl != null:
		_question_body_lbl.text = str(q.get("question", ""))

	for i: int in range(_choice_buttons.size()):
		var btn: Button = _choice_buttons[i]
		var choice_txt: String = _displayed_choices[i] if i < _displayed_choices.size() else ""
		btn.text = "  [%d]   %s" % [i + 1, choice_txt]
		btn.disabled = (_phase != PHASE_QUESTION)

		if _phase == PHASE_QUESTION:
			_style_choice_button(btn, "default")
		else:
			if i == _correct_display_idx:
				_style_choice_button(btn, "correct")
			elif i == _chosen_display_idx:
				_style_choice_button(btn, "wrong")
			else:
				_style_choice_button(btn, "dimmed")


func _update_timer_ui() -> void:
	if _timer_val_lbl == null or _timer_bar == null:
		return
	_timer_val_lbl.text = "%.1fs" % _time_remaining
	_timer_bar.max_value = QUESTION_TIME_SEC
	_timer_bar.value = _time_remaining
	var tier: int = 1 if _time_remaining <= 4.0 else 0
	if tier != _last_timer_color_tier:
		_last_timer_color_tier = tier
		var col: Color = COL_CRIMSON_MUTED if tier == 1 else COL_PURDUE_GOLD_MATTE
		_style_label(_timer_val_lbl, &"mono_bold", 18, col)
		_style_progress_bar(_timer_bar, col, COL_MATTE_BG_DEEP, 1)


func _on_choice_btn_pressed(idx: int) -> void:
	if _showcase_mode:
		_showcase_mode = false
	answer_choice(idx)
