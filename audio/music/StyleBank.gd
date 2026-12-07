extends RefCounted
## BOILER DOWN music: shared constants (instruments, layers) and per-state style data.
## Pure data + tiny helpers. No class_name (project rule).

# ---------------------------------------------------------------- instruments
const KICK := 0
const SNARE := 1
const CLAP := 2
const HAT := 3
const OHAT := 4
const TOM_L := 5
const TOM_H := 6
const CRASH := 7
const METAL := 8
const SHAKER := 9
const RIM := 10
const RISER := 11
const VINYL := 12
const BASS_SAW := 20
const BASS_SUB := 21
const BASS_DIST := 22
const PAD_WARM := 30
const PAD_GLASS := 31
const PAD_CHOIR := 32
const PLUCK := 40
const BELL := 41
const EPIANO := 42
const LEAD_SAW := 50
const BRASS := 51
const CARILLON := 52
const CARILLON_CORRUPT := 53

# Drum kit variants (stored in the event's "midi" field for drum instruments).
const KIT_SYNTHWAVE := 0
const KIT_INDUSTRIAL := 1
const KIT_LOFI := 2
const KIT_SOFT := 3
const KIT_HEAVY := 4

# ---------------------------------------------------------------- layers
const L_DRUMS := 0
const L_TOP := 1
const L_BASS := 2
const L_PAD := 3
const L_ARP := 4
const L_LEAD := 5
const L_FX := 6
const NUM_LAYERS := 7
const LAYER_NAMES := ["drums", "top", "bass", "pad", "arp", "lead", "fx"]

# Event layout: [start_step:float, dur_steps:float, inst:int, midi:int, vel:float, layer:int]
const EV_START := 0
const EV_DUR := 1
const EV_INST := 2
const EV_MIDI := 3
const EV_VEL := 4
const EV_LAYER := 5

const STEPS_PER_BAR := 16

const STATES := [&"menu", &"explore", &"combat", &"boss", &"rest_stop"]


static func is_drum(inst: int) -> bool:
	return inst < 20


static func is_music_state(s: StringName) -> bool:
	return STATES.has(s)


# ---------------------------------------------------------------- progressions
const PROG_MINOR := {
	0: [[5, 3], [6, 2], [3, 2], [2, 1]],
	5: [[2, 3], [6, 3], [3, 1], [0, 1]],
	2: [[6, 3], [5, 1], [3, 1]],
	6: [[0, 4], [5, 1], [2, 1]],
	3: [[6, 2], [4, 1], [0, 2], [5, 1]],
	4: [[0, 3], [5, 1]],
	1: [[0, 2], [6, 1]],
}
const PROG_MAJOR := {
	0: [[3, 3], [5, 2], [1, 2], [2, 1], [4, 1]],
	1: [[4, 4], [3, 1], [2, 1]],
	2: [[5, 3], [3, 2]],
	3: [[0, 2], [4, 2], [1, 1], [2, 1], [5, 1]],
	4: [[0, 3], [5, 2], [3, 1]],
	5: [[3, 3], [1, 2], [2, 1], [4, 1]],
	6: [[0, 2], [2, 1]],
}
const PROG_BOSS := {
	0: [[1, 2], [5, 2], [4, 2], [3, 1], [6, 1]],
	1: [[0, 3], [4, 1], [6, 1]],
	2: [[1, 1], [5, 1], [4, 1]],
	3: [[4, 2], [0, 1], [1, 1]],
	4: [[0, 4], [5, 1]],
	5: [[4, 2], [1, 2], [0, 1]],
	6: [[0, 2], [5, 1]],
}

# ---------------------------------------------------------------- Hail Purdue motif
## Public-domain melody "Hail Purdue" (1912). [step(16ths from motif start), dur(16ths), major-scale degree (0 = tonic)].
## NOTE: transcribed from memory as an *approximation* of the chorus opening ("Hail, hail to old Purdue! /
## All hail to our old gold and black!"); not verified against the 1912 score. Kept in one table so it can be
## corrected by ear without touching the engine.
const HAIL_PURDUE_MOTIF := [
	[0, 4, 4], [4, 4, 4], [8, 2, 2], [10, 2, 3], [12, 4, 4],
	[16, 8, 2], [24, 4, 0], [28, 4, 2],
	[32, 4, 3], [36, 2, 3], [38, 2, 4], [40, 4, 5], [44, 4, 5],
	[48, 4, 4], [52, 4, 3], [56, 8, 1],
]
## Closing phrase used by the victory stinger ("All hail our own Purdue!").
const HAIL_PURDUE_CADENCE := [
	[0, 2, 4], [2, 2, 4], [4, 4, 5], [8, 4, 6], [12, 4, 7], [16, 12, 7],
]

# ---------------------------------------------------------------- styles
const SECTION_LAYERS := {
	&"intro": [L_PAD, L_ARP, L_FX],
	&"A": [L_DRUMS, L_TOP, L_BASS, L_PAD, L_ARP],
	&"B": [L_DRUMS, L_TOP, L_BASS, L_PAD, L_ARP, L_LEAD, L_FX],
	&"breakdown": [L_PAD, L_ARP, L_LEAD, L_FX],
	&"bridge": [L_DRUMS, L_BASS, L_PAD, L_LEAD, L_FX],
	&"outro": [L_DRUMS, L_PAD, L_ARP],
}


static func get_style(state: StringName) -> Dictionary:
	match state:
		&"menu":
			return _menu()
		&"explore":
			return _explore()
		&"combat":
			return _combat()
		&"boss":
			return _boss()
		&"rest_stop":
			return _rest()
	return _menu()


static func _menu() -> Dictionary:
	return {
		"name": &"menu", "bpm": [88, 100], "swing": 0.0,
		"roots": [45, 50, 52, 48, 54, 53, 47], "modes": [&"minor", &"minor", &"dorian"],
		"prog": PROG_MINOR, "prog_major": PROG_MAJOR, "cadence": [6, 3, 4], "chord_size": [3, 4], "colors": [&"", &"", &"sus2", &"add9"],
		"bars_per_chord": [1, 1, 2], "phrase_len": [4, 8],
		"forms": [
			[&"intro", &"A", &"B", &"breakdown", &"A", &"B", &"outro"],
			[&"intro", &"A", &"A", &"bridge", &"B", &"breakdown", &"B", &"outro"],
			[&"intro", &"B", &"A", &"breakdown", &"bridge", &"B", &"outro"],
		],
		"section_bars": {&"intro": [4, 8], &"A": [8, 16], &"B": [8, 16], &"breakdown": [8], &"bridge": [8], &"outro": [4, 8]},
		"section_mod": {&"bridge": [3, -2, 5, 2], &"breakdown": [0, 3, 0], &"B": [0, 0, 2]},
		"skip_intro_after_first": false, "drop_outro": false, "gap_sec": [0, 0],
		"kit": KIT_SYNTHWAVE,
		"inst": {"bass": [BASS_SAW], "pad": [PAD_WARM, PAD_WARM, PAD_CHOIR], "arp": [PLUCK, BELL], "lead": [LEAD_SAW, BELL]},
		"drums": [
			{"k": "x.......x.......", "s": "....X.......X...", "h": "x.x.x.x.x.x.x.x.", "o": "", "p": "", "pi": CLAP},
			{"k": "x.....x.x.......", "s": "....X.......X...", "h": "..x...x...x...x.", "o": "..............x.", "p": "............x...", "pi": CLAP},
			{"k": "x.......x..x....", "s": "....X.......X...", "h": "xgxgxgxgxgxgxgxg", "o": "", "p": "", "pi": CLAP},
			{"k": "x.........x.....", "s": "....X.......X...", "h": "x.x.x.x.x.x.x.x.", "o": "......x.......x.", "p": "", "pi": RIM},
		],
		"bass": ["R-------R-------", "R.R.R.R.R.R.R.R.", "R..R..R.O..R..5.", "RgRgRgRgRgRgRgRg", "R-----R-R-----5a"],
		"arp": [
			{"seq": [0, 1, 2, 3], "rate": 1, "oct": 2, "gate": 0.55},
			{"seq": [0, 2, 1, 3, 2, 4, 3, 1], "rate": 1, "oct": 2, "gate": 0.5},
			{"seq": [0, 1, 2, 3, 2, 1], "rate": 2, "oct": 2, "gate": 0.7},
			{"seq": [3, 2, 1, 0], "rate": 1, "oct": 1, "gate": 0.45},
		],
		"lead": [
			[[0, 6], [6, 2], [8, 8], [16, 4], [20, 4], [24, 8]],
			[[0, 3], [3, 3], [6, 2], [8, 6], [14, 2], [16, 12], [28, 4]],
			[[4, 4], [8, 4], [12, 4], [16, 16]],
			[[0, 8], [10, 2], [12, 4], [16, 6], [22, 2], [24, 8]],
		],
		"pad_styles": [&"sustain", &"sustain", &"gate8", &"half"],
		"ranges": {"bass": [33, 52], "pad": [52, 72], "arp": [60, 86], "lead": [62, 86]},
		"layers": [[0.0, 0.25, 0.55], [0.2, 0.6, 0.25], [0.0, 0.2, 0.8], [0.0, 0.0, 1.0], [0.1, 0.5, 0.45], [0.35, 0.75, 0.3], [0.5, 0.9, 0.2]],
		"level_db": -5.0, "duck": 0.35, "delay_beats": 0.75, "delay_fb": 0.38, "delay_wet": 0.30,
		"density": 0.8,
	}


static func _explore() -> Dictionary:
	return {
		"name": &"explore", "bpm": [68, 82], "swing": 0.0,
		"roots": [44, 51, 48, 53, 55, 46, 50, 56], "modes": [&"major", &"lydian", &"major", &"mixolydian"],
		"prog": PROG_MAJOR, "prog_major": PROG_MAJOR, "cadence": [4, 3, 1], "chord_size": [4, 4, 5], "colors": [&"", &"add9", &"sus2", &""],
		"bars_per_chord": [2, 2, 1], "phrase_len": [4, 8],
		"forms": [
			[&"intro", &"A", &"bridge", &"B", &"outro"],
			[&"intro", &"A", &"breakdown", &"B", &"outro"],
			[&"A", &"bridge", &"A", &"outro"],
			[&"intro", &"B", &"bridge", &"outro"],
		],
		"section_bars": {&"intro": [4], &"A": [8], &"B": [8], &"breakdown": [4, 8], &"bridge": [4, 8], &"outro": [4]},
		"section_mod": {&"bridge": [5, -3, 2, 7], &"breakdown": [0, -3], &"B": [0, 2]},
		"skip_intro_after_first": false, "drop_outro": false, "gap_sec": [20, 60],
		"kit": KIT_SOFT,
		"inst": {"bass": [BASS_SUB], "pad": [PAD_GLASS, PAD_GLASS, PAD_WARM], "arp": [BELL, BELL, PLUCK], "lead": [BELL, EPIANO]},
		"drums": [
			{"k": "", "s": "", "h": "", "o": "", "p": "", "pi": SHAKER},
			{"k": "x...............", "s": "", "h": "", "o": "", "p": "......x.......x.", "pi": SHAKER},
			{"k": "x.........x.....", "s": "........g.......", "h": "", "o": "", "p": "x..x..x..x..x...", "pi": SHAKER},
			{"k": "", "s": "", "h": "", "o": "", "p": "..x...x...x...x.", "pi": RIM},
		],
		"bass": ["R---------------", "R-------5-------", "R-----------3---", "................", "R-------R-------"],
		"arp": [
			{"seq": [0, 2, 1, 3], "rate": 4, "oct": 2, "gate": 1.0, "sparse": 0.45},
			{"seq": [0, 1, 2, 3, 4], "rate": 2, "oct": 2, "gate": 1.0, "sparse": 0.3},
			{"seq": [4, 2, 3, 1], "rate": 4, "oct": 1, "gate": 1.0, "sparse": 0.55},
		],
		"lead": [
			[[0, 12], [16, 8], [24, 8]],
			[[4, 8], [16, 16]],
			[[0, 6], [8, 4], [12, 4], [20, 12]],
		],
		"pad_styles": [&"swell", &"swell", &"sustain"],
		"ranges": {"bass": [31, 50], "pad": [53, 74], "arp": [64, 91], "lead": [64, 88]},
		"layers": [[0.3, 0.7, 0.0], [0.4, 0.8, 0.0], [0.0, 0.3, 0.6], [0.0, 0.0, 1.0], [0.0, 0.4, 0.6], [0.2, 0.6, 0.5], [0.5, 1.0, 0.2]],
		"level_db": -5.0, "duck": 0.0, "delay_beats": 1.5, "delay_fb": 0.5, "delay_wet": 0.42,
		"density": 0.45,
	}


static func _combat() -> Dictionary:
	return {
		"name": &"combat", "bpm": [120, 140], "swing": 0.0,
		"roots": [52, 50, 45, 47, 53, 48, 49], "modes": [&"minor", &"phrygian", &"minor", &"dorian"],
		"prog": PROG_MINOR, "prog_major": PROG_MAJOR, "cadence": [6, 4, 3], "chord_size": [3, 3, 4], "colors": [&"", &"power", &"", &"sus4"],
		"bars_per_chord": [1, 1, 2], "phrase_len": [4, 8],
		"forms": [
			[&"intro", &"A", &"B", &"breakdown", &"B", &"bridge", &"A", &"B"],
			[&"intro", &"A", &"A", &"bridge", &"B", &"breakdown", &"B"],
			[&"intro", &"B", &"A", &"bridge", &"breakdown", &"B", &"A"],
		],
		"section_bars": {&"intro": [4], &"A": [8, 16], &"B": [8, 16], &"breakdown": [8], &"bridge": [8], &"outro": [4]},
		"section_mod": {&"bridge": [2, 3, -2, 5], &"breakdown": [0, 0, 3], &"B": [0, 0, 2, 1]},
		"skip_intro_after_first": true, "drop_outro": true, "gap_sec": [0, 0],
		"kit": KIT_SYNTHWAVE, "kit_alt": KIT_INDUSTRIAL,
		"inst": {"bass": [BASS_SAW, BASS_SAW, BASS_DIST], "pad": [PAD_WARM, PAD_CHOIR], "arp": [PLUCK, PLUCK, BELL], "lead": [LEAD_SAW, BRASS, LEAD_SAW]},
		"drums": [
			{"k": "X...x...X...x...", "s": "....X.......X...", "h": "x.x.x.x.x.x.x.x.", "o": "..x...x...x...x.", "p": "", "pi": CLAP},
			{"k": "X.....x...x.....", "s": "....X.......X..g", "h": "xgxgxgxgxgxgxgxg", "o": "", "p": "", "pi": CLAP},
			{"k": "X..x..x...x..x..", "s": "....X.......X...", "h": "x.x.x.x.x.x.x.x.", "o": "", "p": "......x.......x.", "pi": METAL},
			{"k": "X.x.X...X.x.X...", "s": "....X.......X...", "h": "..x...x...x...x.", "o": "..x...x...x...x.", "p": "", "pi": CLAP},
			{"k": "X.xxX.x.X.xxX.x.", "s": "....X.......X...", "h": "x.x.x.x.x.x.x.x.", "o": "", "p": "...x.......x....", "pi": METAL},
		],
		"bass": ["RRORRRORRRORRROR", "R.RRR.RRR.RRR.RR", "R.R.R.R.R.R.R.R.", "R..R..R.R..R..Ra", "LRLRLRLRLRLRLRLR", "RRRRRRRRRRRRRR5O"],
		"arp": [
			{"seq": [0, 1, 2, 1, 3, 2, 1, 2], "rate": 1, "oct": 2, "gate": 0.4},
			{"seq": [0, 2, 4, 2], "rate": 1, "oct": 2, "gate": 0.35},
			{"seq": [0, 1, 2, 3, 4, 5], "rate": 1, "oct": 2, "gate": 0.45},
			{"seq": [0, 0, 2, 0, 1, 0, 3, 0], "rate": 1, "oct": 1, "gate": 0.3},
		],
		"lead": [
			[[0, 2], [2, 2], [4, 4], [8, 2], [10, 2], [12, 4], [16, 2], [18, 2], [20, 4], [24, 8]],
			[[0, 3], [3, 3], [6, 2], [8, 3], [11, 3], [14, 2], [16, 8], [24, 4], [28, 4]],
			[[0, 4], [4, 4], [8, 8], [16, 4], [20, 2], [22, 2], [24, 8]],
			[[0, 1], [2, 1], [4, 2], [6, 2], [8, 6], [16, 1], [18, 1], [20, 2], [22, 2], [24, 8]],
		],
		"pad_styles": [&"sustain", &"pulse8", &"sustain", &"half"],
		"ranges": {"bass": [28, 48], "pad": [52, 72], "arp": [60, 86], "lead": [64, 88]},
		"layers": [[0.0, 0.15, 0.75], [0.1, 0.45, 0.35], [0.0, 0.1, 0.85], [0.0, 0.0, 0.8], [0.25, 0.6, 0.35], [0.45, 0.8, 0.25], [0.6, 1.0, 0.0]],
		"level_db": -8.0, "duck": 0.45, "delay_beats": 0.75, "delay_fb": 0.3, "delay_wet": 0.2,
		"density": 1.0,
	}


static func _boss() -> Dictionary:
	return {
		"name": &"boss", "bpm": [138, 150], "swing": 0.0,
		"roots": [45, 50, 52, 47, 44], "modes": [&"harmonic_minor", &"phrygian", &"harmonic_minor"],
		"prog": PROG_BOSS, "prog_major": PROG_MAJOR, "cadence": [4, 1, 4], "chord_size": [3, 3, 4], "colors": [&"", &"power", &"power", &""],
		"bars_per_chord": [1, 2, 1], "phrase_len": [4, 8],
		"forms": [
			[&"intro", &"A", &"B", &"bridge", &"breakdown", &"B", &"A", &"bridge"],
			[&"intro", &"A", &"bridge", &"B", &"breakdown", &"A", &"B"],
			[&"intro", &"B", &"A", &"breakdown", &"bridge", &"B", &"bridge"],
		],
		"section_bars": {&"intro": [4], &"A": [8, 16], &"B": [8, 16], &"breakdown": [8], &"bridge": [8], &"outro": [4]},
		"section_mod": {&"bridge": [0, 3, 0], &"breakdown": [0, -2, 1], &"B": [0, 1, 0]},
		"motif_sections": [&"bridge", &"B"],
		"skip_intro_after_first": true, "drop_outro": true, "gap_sec": [0, 0],
		"kit": KIT_HEAVY, "kit_alt": KIT_INDUSTRIAL,
		"inst": {"bass": [BASS_DIST], "pad": [PAD_CHOIR, PAD_CHOIR, PAD_WARM], "arp": [PLUCK, BELL], "lead": [BRASS, BRASS, LEAD_SAW]},
		"drums": [
			{"k": "X.....x...x.....", "s": "........X.......", "h": "x.x.x.x.x.x.x.x.", "o": "", "p": "..............xx", "pi": TOM_L},
			{"k": "X...X...X...X...", "s": "..g...X...g...X.", "h": "xgxgxgxgxgxgxgxg", "o": "", "p": "", "pi": METAL},
			{"k": "XxXxXxXxXxXxXxXx", "s": "....X.......X...", "h": "x.x.x.x.x.x.x.x.", "o": "", "p": "", "pi": CLAP},
			{"k": "X.......X.x.....", "s": "........X.......", "h": "..x...x...x...x.", "o": "", "p": "....x.......x...", "pi": METAL},
		],
		"bass": ["L-------L---L-L-", "R.RRR.RRR.RRR.RR", "L--L--L-L--L--5-", "LLLLLLLLLLLLLLLL", "L-L-L-LRL-L-L-5a"],
		"arp": [
			{"seq": [0, 0, 1, 0, 2, 0, 1, 0], "rate": 1, "oct": 1, "gate": 0.35},
			{"seq": [0, 2, 1, 3], "rate": 1, "oct": 2, "gate": 0.4},
			{"seq": [3, 2, 1, 0, 1, 2], "rate": 1, "oct": 2, "gate": 0.4},
		],
		"lead": [
			[[0, 8], [8, 8], [16, 4], [20, 4], [24, 8]],
			[[0, 6], [6, 2], [8, 8], [16, 6], [22, 2], [24, 8]],
			[[0, 4], [4, 4], [8, 4], [12, 4], [16, 16]],
		],
		"pad_styles": [&"sustain", &"stab", &"sustain"],
		"ranges": {"bass": [26, 46], "pad": [50, 72], "arp": [58, 84], "lead": [60, 86]},
		"layers": [[0.0, 0.1, 0.85], [0.1, 0.4, 0.45], [0.0, 0.1, 0.9], [0.0, 0.0, 0.85], [0.3, 0.7, 0.3], [0.2, 0.6, 0.55], [0.5, 1.0, 0.1]],
		"level_db": -5.5, "duck": 0.4, "delay_beats": 0.5, "delay_fb": 0.28, "delay_wet": 0.18,
		"density": 1.0,
	}


static func _rest() -> Dictionary:
	return {
		"name": &"rest_stop", "bpm": [74, 86], "swing": 0.2,
		"roots": [51, 53, 48, 46, 55, 50], "modes": [&"major", &"dorian", &"major", &"mixolydian"],
		"prog": PROG_MAJOR, "prog_major": PROG_MAJOR, "cadence": [4, 1, 3], "chord_size": [4, 5, 4], "colors": [&"", &"", &"add9"],
		"bars_per_chord": [1, 1, 2], "phrase_len": [4, 8],
		"forms": [
			[&"intro", &"A", &"B", &"A", &"bridge", &"B", &"outro"],
			[&"intro", &"A", &"A", &"breakdown", &"B", &"outro"],
			[&"A", &"B", &"bridge", &"A", &"B", &"outro"],
		],
		"section_bars": {&"intro": [4], &"A": [8], &"B": [8], &"breakdown": [4, 8], &"bridge": [8], &"outro": [4]},
		"section_mod": {&"bridge": [5, -2, 3], &"breakdown": [0], &"B": [0, 0, 2]},
		"skip_intro_after_first": false, "drop_outro": false, "gap_sec": [0, 0],
		"kit": KIT_LOFI,
		"inst": {"bass": [BASS_SUB], "pad": [EPIANO], "arp": [BELL, PLUCK], "lead": [EPIANO, BELL]},
		"drums": [
			{"k": "x......x..x.....", "s": "....x.......x...", "h": "x.x.x.x.x.x.x.x.", "o": "", "p": "", "pi": RIM},
			{"k": "x.........x.....", "s": "....x.......x..g", "h": "x.xxx.x.x.xxx.x.", "o": "", "p": "", "pi": RIM},
			{"k": "x.......x.......", "s": "....x.......x...", "h": "..x...x...x...x.", "o": "", "p": "..........x.....", "pi": SHAKER},
		],
		"bass": ["R-..5-..R-..3-.a", "R-.....R..5-....", "R---5---O---5--a", "R-------3---5---"],
		"arp": [
			{"seq": [0, 2, 1, 3], "rate": 2, "oct": 2, "gate": 0.9, "sparse": 0.35},
			{"seq": [3, 2, 1, 0], "rate": 2, "oct": 1, "gate": 0.9, "sparse": 0.5},
		],
		"lead": [
			[[2, 2], [4, 4], [10, 2], [12, 4], [18, 6], [26, 6]],
			[[0, 3], [3, 3], [6, 6], [16, 4], [22, 2], [24, 8]],
			[[4, 2], [6, 2], [8, 8], [20, 4], [24, 4]],
		],
		"pad_styles": [&"comp", &"comp", &"comp2"],
		"ranges": {"bass": [31, 50], "pad": [53, 74], "arp": [64, 88], "lead": [62, 84]},
		"layers": [[0.0, 0.2, 0.7], [0.0, 0.3, 0.55], [0.0, 0.1, 0.85], [0.0, 0.0, 1.0], [0.2, 0.6, 0.3], [0.3, 0.7, 0.4], [0.0, 0.0, 0.9]],
		"level_db": -9.0, "duck": 0.12, "delay_beats": 0.75, "delay_fb": 0.3, "delay_wet": 0.22,
		"density": 0.7,
	}
