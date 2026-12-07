extends RefCounted
## BOILER DOWN music: small static music-theory toolkit used by ProceduralComposer.
## No class_name (project rule). Use: const MusicTheory := preload("res://audio/music/MusicTheory.gd")

const SCALES := {
	&"major": [0, 2, 4, 5, 7, 9, 11],
	&"lydian": [0, 2, 4, 6, 7, 9, 11],
	&"mixolydian": [0, 2, 4, 5, 7, 9, 10],
	&"dorian": [0, 2, 3, 5, 7, 9, 10],
	&"minor": [0, 2, 3, 5, 7, 8, 10],
	&"phrygian": [0, 1, 3, 5, 7, 8, 10],
	&"harmonic_minor": [0, 2, 3, 5, 7, 8, 11],
}

const NOTE_NAMES := ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]


static func scale_of(mode: StringName) -> Array:
	return SCALES.get(mode, SCALES[&"minor"])


## Scale degree (0-based, may be negative or >= 7) to a MIDI note relative to root_midi.
static func degree_to_midi(root_midi: int, mode: StringName, degree: int) -> int:
	var sc: Array = scale_of(mode)
	var n: int = sc.size()
	var octave: int = int(floor(float(degree) / float(n)))
	var idx: int = degree - octave * n
	return root_midi + octave * 12 + int(sc[idx])


## Chord built by stacking scale thirds on a degree. size 3 = triad, 4 = 7th, 5 = 9th.
## `color` lets styles force borrowed tones: "sus2", "sus4", "add9", "power".
static func chord_tones(root_midi: int, mode: StringName, degree: int, size: int = 3, color: StringName = &"") -> Array:
	var out: Array = []
	match color:
		&"power":
			out = [degree_to_midi(root_midi, mode, degree), degree_to_midi(root_midi, mode, degree + 4), degree_to_midi(root_midi, mode, degree + 7)]
			return out
		&"sus2":
			out = [degree_to_midi(root_midi, mode, degree), degree_to_midi(root_midi, mode, degree + 1), degree_to_midi(root_midi, mode, degree + 4)]
		&"sus4":
			out = [degree_to_midi(root_midi, mode, degree), degree_to_midi(root_midi, mode, degree + 3), degree_to_midi(root_midi, mode, degree + 4)]
		_:
			for k in range(mini(size, 3)):
				out.append(degree_to_midi(root_midi, mode, degree + k * 2))
	if size >= 4:
		out.append(degree_to_midi(root_midi, mode, degree + 6))
	if size >= 5 or color == &"add9":
		out.append(degree_to_midi(root_midi, mode, degree + 8))
	return out


## Voice-leads `tones` (any octave) into the [lo, hi] range so the result moves as little
## as possible from `prev` (an Array of MIDI notes). Deterministic.
static func voice_lead(prev: Array, tones: Array, lo: int, hi: int) -> Array:
	var pcs: Array = []
	for t in tones:
		pcs.append(posmod(int(t), 12))
	var center: float = (lo + hi) * 0.5
	if not prev.is_empty():
		var s: float = 0.0
		for p in prev:
			s += float(p)
		center = s / float(prev.size())
	var best: Array = []
	var best_cost: float = INF
	# Try each inversion (rotate which pc is the bass) and pick the nearest octave placement.
	for inv in range(pcs.size()):
		var v: Array = []
		var base_pc: int = int(pcs[inv])
		var note: int = lo + posmod(base_pc - lo, 12)
		v.append(note)
		for k in range(1, pcs.size()):
			var pc: int = int(pcs[(inv + k) % pcs.size()])
			var nxt: int = v[v.size() - 1] + 1 + posmod(pc - (v[v.size() - 1] + 1), 12)
			v.append(nxt)
		# shift by octaves toward center
		for shift in [-12, 0, 12]:
			var ok := true
			var cost: float = 0.0
			var avg: float = 0.0
			for n in v:
				var m: int = int(n) + shift
				if m < lo - 2 or m > hi + 2:
					ok = false
					break
				avg += m
			if not ok:
				continue
			avg /= float(v.size())
			cost = absf(avg - center)
			if not prev.is_empty():
				for i in range(mini(prev.size(), v.size())):
					cost += absf(float(int(v[i]) + shift - int(prev[i]))) * 0.15
			if cost < best_cost:
				best_cost = cost
				best = []
				for n in v:
					best.append(int(n) + shift)
	if best.is_empty():
		for t in tones:
			best.append(clampi(int(t), lo, hi))
	return best


## 32-bit FNV-1a over a list of ints. Deterministic across runs/platforms.
static func hash_ints(values: Array) -> int:
	var h: int = 2166136261
	for v in values:
		var x: int = int(v)
		for b in range(4):
			h = h ^ ((x >> (b * 8)) & 0xFF)
			h = (h * 16777619) & 0xFFFFFFFF
	return h


static func mix_seed(a: int, b: int, c: int = 0, d: int = 0) -> int:
	return hash_ints([a, b, c, d, 0x5EED])


static func note_name(midi: int) -> String:
	return "%s%d" % [NOTE_NAMES[posmod(midi, 12)], int(floor(midi / 12.0)) - 1]


static func key_name(root_midi: int, mode: StringName) -> String:
	return "%s %s" % [NOTE_NAMES[posmod(root_midi, 12)], String(mode)]


static func midi_to_hz(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)


## Euclidean rhythm E(k, n) rotated by r -> Array of bools.
static func euclid(k: int, n: int, r: int = 0) -> Array:
	var out: Array = []
	out.resize(n)
	for i in range(n):
		out[i] = false
	if k <= 0 or n <= 0:
		return out
	for i in range(n):
		var hit: bool = ((i * k) % n) < k
		out[posmod(i + r, n)] = hit
	return out
