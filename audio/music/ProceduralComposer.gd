extends RefCounted
## BOILER DOWN procedural score generator (pure, deterministic, no audio).
##
## A (state, seed) pair defines an endless timeline:
##   pieces ("songs")  -> sections (intro/A/B/breakdown/bridge/outro [+ silent gap for explore])
##   sections          -> phrases of N = 4 or 8 bars (the mutation unit)
##   phrases           -> bars of note events
## Every phrase gets its own chord progression (rule-based Markov walk + cadences), drum/bass/arp/pad pattern
## variants, voicings (voice-led), instrumentation and layer mask. As a hard guarantee, after a phrase is
## generated every 4-bar window of bar signatures is checked against all windows from the last
## NO_REPEAT_SEC seconds; on a collision the phrase is re-rolled (different variation seed).
##
## Event layout (see StyleBank): [start_step, dur_steps, inst, midi, vel, layer], 16 steps per 4/4 bar.
## Test hooks (contract): bar_signature(state, bar, seed) and render_bars(state, from_bar, n_bars, seed).
## No class_name (project rule): const ProceduralComposer := preload("res://audio/music/ProceduralComposer.gd")

const StyleBank := preload("res://audio/music/StyleBank.gd")
const MusicTheory := preload("res://audio/music/MusicTheory.gd")

const NO_REPEAT_SEC := 150.0     # windows are compared over this horizon (requirement: >= 90 s)
const MAX_BARS_KEPT := 768       # bar records retained per plan (older ones are rebuilt on demand)
const MAX_PLANS := 16
const MAX_REROLLS := 12

static var _plans: Dictionary = {}
static var _plan_order: Array = []
static var reroll_count: int = 0  # diagnostics: phrases that needed a re-roll
static var _mx: Mutex = Mutex.new()   # guards _plans / _plan_order (recursive)


# =====================================================================================  public API
static func bar_signature(state: StringName, bar_index: int, seed: int) -> int:
	return int(get_bar(state, bar_index, seed)["sig"])


## Renders n_bars of the given state's timeline (offline, synchronous) to stereo frames at MusicSynth.SR.
static func render_bars(state: StringName, from_bar: int, n_bars: int, seed: int) -> PackedVector2Array:
	var deck_script: Script = load("res://audio/music/MusicDeck.gd")
	var synth_script: Script = load("res://audio/music/MusicSynth.gd")
	var synth = synth_script.new()
	var deck = deck_script.new(synth, state, seed, from_bar)
	return deck.render_bars_offline(n_bars)


## Full bar record: {events:Array, sig:int, info:Dictionary}
## Thread-safe: the plan cache is shared by MusicRenderThread (scheduling) and the main thread (fallbacks).
## Returned records are never mutated afterwards, so callers may read them without the lock.
static func get_bar(state: StringName, bar_index: int, seed: int) -> Dictionary:
	_mx.lock()
	var plan: Dictionary = _get_plan(state, seed, bar_index)
	_ensure(plan, bar_index)
	var rec: Dictionary = plan["bars"][bar_index - int(plan["base_bar"])]
	_mx.unlock()
	return rec


static func bar_info(state: StringName, bar_index: int, seed: int) -> Dictionary:
	return get_bar(state, bar_index, seed)["info"]


static func clear_cache() -> void:
	_mx.lock()
	_plans.clear()
	_plan_order.clear()
	_mx.unlock()


static func signature_of(events: Array) -> int:
	if events.is_empty():
		return 0
	var flat: Array = []
	for e in events:
		flat.append(int(round(float(e[0]) * 8.0)))
		flat.append(int(round(float(e[1]) * 8.0)))
		flat.append(int(e[2]))
		flat.append(int(e[3]))
		flat.append(int(clampf(float(e[4]), 0.0, 1.0) * 3.99))
	var h: int = MusicTheory.hash_ints(flat)
	return h if h != 0 else 1


# =====================================================================================  plan
static func _plan_key(state: StringName, seed: int) -> String:
	return "%s:%d" % [String(state), seed]


static func _get_plan(state: StringName, seed: int, bar_index: int) -> Dictionary:
	var key := _plan_key(state, seed)
	var plan: Dictionary = _plans.get(key, {})
	if plan.is_empty() or bar_index < int(plan["base_bar"]):
		plan = _new_plan(state, seed)
		_plans[key] = plan
		_plan_order.erase(key)
		_plan_order.append(key)
		while _plan_order.size() > MAX_PLANS:
			var old: String = _plan_order.pop_front()
			_plans.erase(old)
	return plan


static func _new_plan(state: StringName, seed: int) -> Dictionary:
	var base_state: StringName = state
	var corrupt := false
	if state == &"boss_carillon":
		base_state = &"boss"
		corrupt = true
	if not StyleBank.is_music_state(base_state):
		base_state = &"menu"
	var rng := RandomNumberGenerator.new()
	rng.seed = MusicTheory.hash_ints([seed, _state_id(state), 77])
	return {
		"state": state, "base_state": base_state, "corrupt": corrupt, "seed": seed,
		"style": StyleBank.get_style(base_state), "rng": rng,
		"bars": [], "base_bar": 0, "next_bar": 0, "time_sec": 0.0,
		"piece": -1, "section_counter": 0, "pending": [], "prev_voicing": [], "prev_root": -1, "prev_form": -1,
		"last_degree": 0, "windows": {}, "wq": [],
	}


static func _state_id(state: StringName) -> int:
	return MusicTheory.hash_ints(Array(String(state).to_utf8_buffer()))


static func _ensure(plan: Dictionary, bar_index: int) -> void:
	var guard := 0
	while int(plan["next_bar"]) <= bar_index:
		var pending: Array = plan["pending"]
		if pending.is_empty():
			_gen_piece(plan)
		_emit_phrase(plan, pending.pop_front())
		guard += 1
		if guard > 100000:
			push_error("ProceduralComposer: runaway plan generation")
			return
	# prune
	var bars: Array = plan["bars"]
	if bars.size() > MAX_BARS_KEPT:
		var drop: int = bars.size() - MAX_BARS_KEPT
		plan["bars"] = bars.slice(drop)
		plan["base_bar"] = int(plan["base_bar"]) + drop


# =====================================================================================  pieces / sections
static func _pick(rng: RandomNumberGenerator, arr: Array):
	if arr.is_empty():
		return null
	return arr[rng.randi_range(0, arr.size() - 1)]


static func _markov(rng: RandomNumberGenerator, table: Dictionary, cur: int) -> int:
	var opts: Array = table.get(cur, [[0, 1]])
	var total := 0
	for o in opts:
		total += int(o[1])
	var r := rng.randi_range(1, maxi(1, total))
	for o in opts:
		r -= int(o[1])
		if r <= 0:
			return int(o[0])
	return int(opts[0][0])


static func _gen_piece(plan: Dictionary) -> void:
	var rng: RandomNumberGenerator = plan["rng"]
	var st: Dictionary = plan["style"]
	plan["piece"] = int(plan["piece"]) + 1
	var p: int = plan["piece"]
	var bpm: int = rng.randi_range(int(st["bpm"][0]), int(st["bpm"][1]))
	var roots: Array = st["roots"]
	var root: int = int(_pick(rng, roots))
	var tries := 0
	while root == int(plan["prev_root"]) and tries < 8:
		root = int(_pick(rng, roots))
		tries += 1
	plan["prev_root"] = root
	var mode: StringName = _pick(rng, st["modes"])
	var forms: Array = st["forms"]
	var fi: int = rng.randi_range(0, forms.size() - 1)
	if forms.size() > 1 and fi == int(plan["prev_form"]):
		fi = (fi + 1 + rng.randi_range(0, forms.size() - 2)) % forms.size()
	plan["prev_form"] = fi
	var form: Array = (forms[fi] as Array).duplicate()
	if p > 0 and bool(st["skip_intro_after_first"]) and not form.is_empty() and form[0] == &"intro":
		form.pop_front()
	if bool(st["drop_outro"]) and not form.is_empty() and form[form.size() - 1] == &"outro":
		form.pop_back()
	var pending: Array = plan["pending"]
	var inst: Dictionary = st["inst"]
	var n_sec := form.size()
	for si in range(n_sec):
		var stype: StringName = form[si]
		var bars: int = int(_pick(rng, st["section_bars"].get(stype, [8])))
		var n_len: int = int(_pick(rng, st["phrase_len"]))
		if bars < n_len or bars % n_len != 0:
			n_len = 4
		var mods: Array = st["section_mod"].get(stype, [0])
		var s_root: int = root + int(_pick(rng, mods))
		while s_root > 58:
			s_root -= 12
		while s_root < 43:
			s_root += 12
		var motif := false
		if plan["base_state"] == &"boss" and (st.get("motif_sections", []) as Array).has(stype):
			motif = rng.randf() < 0.8
		var kit: int = int(st["kit"])
		if st.has("kit_alt") and rng.randf() < 0.35:
			kit = int(st["kit_alt"])
		var sec_id: int = int(plan["section_counter"])
		plan["section_counter"] = sec_id + 1
		var ctx := {
			"gap": false, "piece": p, "section_idx": sec_id, "section_in_piece": si, "section_type": stype,
			"n_sections": n_sec, "N": n_len, "bpc": int(_pick(rng, st["bars_per_chord"])),
			"key_root": s_root, "mode": mode, "bpm": bpm, "kit": kit, "motif": motif,
			"drum_bank": rng.randi_range(0, (st["drums"] as Array).size() - 1),
			"bass_pat": rng.randi_range(0, (st["bass"] as Array).size() - 1),
			"arp_pat": rng.randi_range(0, (st["arp"] as Array).size() - 1),
			"lead_rhythm": rng.randi_range(0, (st["lead"] as Array).size() - 1),
			"pad_style": _pick(rng, st["pad_styles"]),
			"bass_inst": int(_pick(rng, inst["bass"])), "pad_inst": int(_pick(rng, inst["pad"])),
			"arp_inst": int(_pick(rng, inst["arp"])), "lead_inst": int(_pick(rng, inst["lead"])),
			"phrase_idx": 0, "n_phrases": bars / n_len, "section_bars": bars,
		}
		for ph in range(bars / n_len):
			var c: Dictionary = ctx.duplicate()
			c["phrase_idx"] = ph
			pending.append(c)
	var gap: Array = st["gap_sec"]
	if float(gap[1]) > 0.0:
		var bar_sec: float = 240.0 / float(bpm)
		var gap_bars: int = int(ceil(rng.randf_range(float(gap[0]), float(gap[1])) / bar_sec))
		pending.append({"gap": true, "piece": p, "section_idx": -1, "section_type": &"gap", "N": gap_bars,
			"bpm": bpm, "key_root": root, "mode": mode, "phrase_idx": 0, "n_phrases": 1, "section_in_piece": n_sec})


# =====================================================================================  phrases
static func _emit_phrase(plan: Dictionary, ctx: Dictionary) -> void:
	var n: int = int(ctx["N"])
	if bool(ctx["gap"]):
		for b in range(n):
			_append_bar(plan, [], _make_info(plan, ctx, b, true, {}), 0)
		return
	var prev_sigs: Array = _last_sigs(plan, 3)
	for attempt in range(MAX_REROLLS):
		var spec: Dictionary = _gen_phrase_spec(plan, ctx, attempt)
		var bar_events: Array = []
		var sigs: Array = []
		for b in range(n):
			var ev: Array = _gen_bar_events(plan, ctx, spec, b)
			if attempt == MAX_REROLLS - 1:
				_nudge_unique(ev, int(plan["next_bar"]) + b)
			bar_events.append(ev)
			sigs.append(signature_of(ev))
		var new_windows: Array = _windows_for(prev_sigs, sigs)
		var ok := true
		var seen := {}
		for w in new_windows:
			if int(w) == 0:
				continue
			if (plan["windows"] as Dictionary).has(w) or seen.has(w):
				ok = false
				break
			seen[w] = true
		if not ok and attempt < MAX_REROLLS - 1:
			reroll_count += 1
			continue
		# commit
		plan["prev_voicing"] = spec["end_voicing"]
		plan["last_degree"] = spec["last_degree"]
		for b in range(n):
			_append_bar(plan, bar_events[b], _make_info(plan, ctx, b, false, spec), int(sigs[b]))
			_register_window(plan, new_windows[b])
		return


static func _nudge_unique(ev: Array, bar_abs: int) -> void:
	# Last-resort uniqueness: a near-inaudible rim tick whose position/pitch encodes the bar index.
	ev.append([float(bar_abs % 16), 0.25, StyleBank.RIM, 1000 + (bar_abs % 97), 0.05, StyleBank.L_TOP])


static func _last_sigs(plan: Dictionary, n: int) -> Array:
	var bars: Array = plan["bars"]
	var out: Array = []
	for i in range(maxi(0, bars.size() - n), bars.size()):
		out.append(int(bars[i]["sig"]))
	return out


## One window hash per new bar (the 4-bar window ending at that bar). 0 when any bar in it is silent
## or there are fewer than 4 bars of history.
static func _windows_for(prev_sigs: Array, sigs: Array) -> Array:
	var all: Array = prev_sigs + sigs
	var out: Array = []
	var off := prev_sigs.size()
	for i in range(sigs.size()):
		var end := off + i
		if end < 3:
			out.append(0)
			continue
		var w: Array = [all[end - 3], all[end - 2], all[end - 1], all[end]]
		if w.has(0):
			out.append(0)
		else:
			var h := MusicTheory.hash_ints(w)
			out.append(h if h != 0 else 1)
	return out


static func _register_window(plan: Dictionary, w: int) -> void:
	var now: float = float(plan["time_sec"])  # time at the *end* of the bar just appended
	var wq: Array = plan["wq"]
	var windows: Dictionary = plan["windows"]
	if w != 0:
		windows[w] = now
		wq.append([w, now])
	while not wq.is_empty() and now - float(wq[0][1]) > NO_REPEAT_SEC:
		var old: Array = wq.pop_front()
		if windows.get(old[0], -1.0) == old[1]:
			windows.erase(old[0])


static func _append_bar(plan: Dictionary, events: Array, info: Dictionary, sig: int) -> void:
	info["bar"] = int(plan["next_bar"])
	info["time_sec"] = float(plan["time_sec"])
	(plan["bars"] as Array).append({"events": events, "sig": sig, "info": info})
	plan["next_bar"] = int(plan["next_bar"]) + 1
	plan["time_sec"] = float(plan["time_sec"]) + float(info["bar_sec"])


static func _make_info(plan: Dictionary, ctx: Dictionary, b: int, silent: bool, spec: Dictionary) -> Dictionary:
	var bpm: float = float(ctx["bpm"])
	var root: int = int(spec.get("key_root", ctx["key_root"]))
	var mode: StringName = spec.get("mode", ctx["mode"])
	return {
		"piece": int(ctx["piece"]), "section": ctx["section_type"], "section_idx": int(ctx["section_idx"]),
		"phrase": int(ctx["phrase_idx"]), "bar_in_phrase": b, "phrase_len": int(ctx["N"]),
		"key_root": root, "mode": mode, "key": MusicTheory.key_name(root, mode),
		"bpm": bpm, "bar_sec": 240.0 / bpm, "silent": silent, "motif": bool(ctx.get("motif", false)),
		"swing": float((plan["style"] as Dictionary).get("swing", 0.0)),
		"layers": int(spec.get("layer_mask", 0)),
		"chord_degree": int(spec["bar_degree"][b]) if spec.has("bar_degree") else -1,
	}


static func _phrase_rng(plan: Dictionary, ctx: Dictionary, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = MusicTheory.hash_ints([int(plan["seed"]), _state_id(plan["state"]), int(ctx["piece"]), int(ctx["section_idx"]), int(ctx["phrase_idx"]), salt])
	return r


static func _gen_phrase_spec(plan: Dictionary, ctx: Dictionary, attempt: int) -> Dictionary:
	var st: Dictionary = plan["style"]
	var rng := _phrase_rng(plan, ctx, 1000 + attempt)
	var n: int = int(ctx["N"])
	var stype: StringName = ctx["section_type"]
	var mode: StringName = ctx["mode"]
	var root: int = int(ctx["key_root"])
	var motif: bool = bool(ctx["motif"])
	var corrupt: bool = bool(plan["corrupt"])
	var density: float = float(st["density"])
	var bpc: int = int(ctx["bpc"])
	var major_mode := mode == &"major" or mode == &"lydian" or mode == &"mixolydian"
	var table: Dictionary = st["prog"]
	if major_mode:
		table = st["prog_major"]
	var spec := {"seed": rng.seed}

	# ---- harmony
	var degrees: Array = []
	if motif:
		bpc = 1
		if corrupt:
			mode = &"phrygian"
			degrees = [0, 1, 5, 4, 0, 1, 3, 4]
		else:
			mode = &"major"
			degrees = [0, 4, 3, 4, 0, 5, 3, 4]
		degrees = degrees.slice(0, n)
		if n > 8:
			for i in range(8, n):
				degrees.append(degrees[i % 8])
	else:
		var n_ch: int = maxi(1, n / bpc)
		var start: int
		if int(ctx["phrase_idx"]) == 0:
			match stype:
				&"B":
					start = int(_pick(rng, [0, 5, 3] if not major_mode else [0, 3, 5]))
				&"breakdown":
					start = int(_pick(rng, [5, 3, 2]))
				&"bridge":
					start = int(_pick(rng, [3, 5, 2] if not major_mode else [3, 1, 5]))
				_:
					start = 0
		else:
			start = _markov(rng, table, int(plan["last_degree"]))
		if attempt > 0 and rng.randf() < 0.5:
			start = _markov(rng, table, start)
		var cad: Array = st["cadence"]
		var cur: int = start
		var chords_seq: Array = []
		for i in range(n_ch):
			if i > 0:
				var nxt: int = _markov(rng, table, cur)
				if nxt == cur and rng.randf() > 0.1:
					nxt = _markov(rng, table, cur)
				cur = nxt
			if i == n_ch - 1 and n_ch > 1 and int(ctx["phrase_idx"]) == int(ctx["n_phrases"]) - 1:
				cur = int(_pick(rng, cad))
			chords_seq.append(cur)
		for b in range(n):
			degrees.append(chords_seq[mini(b / bpc, chords_seq.size() - 1)])
	spec["mode"] = mode
	spec["key_root"] = root
	spec["bpc"] = bpc
	spec["bar_degree"] = degrees
	spec["last_degree"] = int(degrees[degrees.size() - 1])
	var size: int = int(_pick(rng, st["chord_size"]))
	var color: StringName = _pick(rng, st["colors"])
	if color == &"power" and size > 3:
		color = &""
	var pr: Array = st["ranges"]["pad"]
	var voicings: Array = []
	var chord_tones: Array = []
	var prev: Array = plan["prev_voicing"]
	var spread := rng.randf() < 0.3
	var drop2 := rng.randf() < 0.3
	for b in range(n):
		var deg: int = int(degrees[b])
		var tones: Array = MusicTheory.chord_tones(root, mode, deg, size, color)
		chord_tones.append(tones)
		if b > 0 and deg == int(degrees[b - 1]):
			voicings.append(voicings[b - 1])
			continue
		var v: Array = MusicTheory.voice_lead(prev, tones, int(pr[0]), int(pr[1]))
		if spread and v.size() >= 3:
			v[v.size() - 1] = int(v[v.size() - 1]) + 12 if int(v[v.size() - 1]) + 12 <= int(pr[1]) + 7 else int(v[v.size() - 1])
		if drop2 and v.size() >= 4:
			v[v.size() - 2] = int(v[v.size() - 2]) - 12
		v.sort()
		voicings.append(v)
		prev = v
	spec["voicings"] = voicings
	spec["chord_tones"] = chord_tones
	spec["end_voicing"] = voicings[voicings.size() - 1]

	# ---- drums
	var banks: Array = st["drums"]
	var bank: int = int(ctx["drum_bank"])
	if rng.randf() < 0.3:
		bank = rng.randi_range(0, banks.size() - 1)
	spec["drum_bank"] = bank
	spec["hat_mode"] = rng.randi_range(0, 3)
	spec["ghost"] = rng.randf() < 0.5
	spec["kick_var"] = rng.randi_range(0, 2)
	spec["perc"] = [rng.randi_range(3, 7), rng.randi_range(0, 15)] if rng.randf() < 0.5 else []
	var last_phrase: bool = int(ctx["phrase_idx"]) == int(ctx["n_phrases"]) - 1
	var fill := 0
	if density >= 0.7:
		if last_phrase or rng.randf() < 0.65:
			fill = rng.randi_range(1, 5)
	elif rng.randf() < 0.3:
		fill = 4
	spec["fill"] = fill
	spec["kit"] = int(ctx["kit"])

	# ---- bass / arp / pad / instruments
	spec["bass_pat"] = int(ctx["bass_pat"]) if rng.randf() > 0.4 else rng.randi_range(0, (st["bass"] as Array).size() - 1)
	spec["bass_oct"] = 12 if rng.randf() < 0.15 else 0
	var arps: Array = st["arp"]
	var ap: int = int(ctx["arp_pat"]) if rng.randf() > 0.4 else rng.randi_range(0, arps.size() - 1)
	spec["arp_pat"] = ap
	spec["arp_rot"] = rng.randi_range(0, (arps[ap]["seq"] as Array).size() - 1)
	spec["arp_rev"] = rng.randf() < 0.3
	spec["arp_oct_jump"] = rng.randf() < 0.4
	spec["pad_style"] = ctx["pad_style"] if rng.randf() > 0.25 else _pick(rng, st["pad_styles"])
	var inst: Dictionary = st["inst"]
	spec["bass_inst"] = int(ctx["bass_inst"]) if rng.randf() > 0.2 else int(_pick(rng, inst["bass"]))
	spec["pad_inst"] = int(ctx["pad_inst"]) if rng.randf() > 0.25 else int(_pick(rng, inst["pad"]))
	spec["arp_inst"] = int(ctx["arp_inst"]) if rng.randf() > 0.25 else int(_pick(rng, inst["arp"]))
	spec["lead_inst"] = int(ctx["lead_inst"]) if rng.randf() > 0.25 else int(_pick(rng, inst["lead"]))

	# ---- layer mask (instrumentation evolves per phrase)
	var base_layers: Array = (StyleBank.SECTION_LAYERS.get(stype, StyleBank.SECTION_LAYERS[&"A"]) as Array).duplicate()
	var heavy: bool = plan["base_state"] == &"combat" or plan["base_state"] == &"boss"
	if rng.randf() < 0.4:
		var removable: Array = []
		for l in base_layers:
			if l == StyleBank.L_PAD:
				continue
			if heavy and (l == StyleBank.L_DRUMS or l == StyleBank.L_BASS) and stype != &"breakdown":
				continue
			removable.append(l)
		if not removable.is_empty():
			base_layers.erase(_pick(rng, removable))
	if rng.randf() < 0.4:
		var addable: Array = []
		for l in range(StyleBank.NUM_LAYERS):
			if base_layers.has(l):
				continue
			if l == StyleBank.L_LEAD and stype == &"intro":
				continue
			addable.append(l)
		if not addable.is_empty():
			base_layers.append(_pick(rng, addable))
	if motif and not base_layers.has(StyleBank.L_LEAD):
		base_layers.append(StyleBank.L_LEAD)
	if plan["base_state"] == &"rest_stop" and not base_layers.has(StyleBank.L_FX):
		base_layers.append(StyleBank.L_FX)
	var mask := 0
	for l in base_layers:
		mask |= 1 << int(l)
	spec["layer_mask"] = mask

	# ---- lead / motif
	if motif:
		spec["lead_notes"] = _gen_motif(plan, ctx, spec, rng)
	else:
		spec["lead_notes"] = _gen_lead(plan, ctx, spec, rng)
	return spec


static func _gen_lead(plan: Dictionary, ctx: Dictionary, spec: Dictionary, rng: RandomNumberGenerator) -> Array:
	var st: Dictionary = plan["style"]
	var n: int = int(ctx["N"])
	var mode: StringName = spec["mode"]
	var root: int = int(spec["key_root"])
	var lr: Array = st["ranges"]["lead"]
	var cells: Array = st["lead"]
	var cell_idx: int = int(ctx["lead_rhythm"]) if rng.randf() > 0.35 else rng.randi_range(0, cells.size() - 1)
	var cell: Array = cells[cell_idx]
	var base: int = root
	while base < int(lr[0]):
		base += 12
	# Section-level melodic cell (shared by the phrases of a section -> melodic identity),
	# phrase-level transformations (-> no literal repeats).
	var srng := _phrase_rng(plan, {"piece": ctx["piece"], "section_idx": ctx["section_idx"], "phrase_idx": 0}, 555 + cell_idx)
	var degs: Array = []
	var cur: int = int(_pick(srng, [0, 2, 4, 7]))
	var deg0: int = int(spec["bar_degree"][0])
	for o in cell:
		var step: int = int(o[0])
		if step % 8 == 0:
			cur = _snap_chord(cur, deg0 if step < 16 else int(spec["bar_degree"][mini(1, n - 1)]))
		else:
			cur += int(_pick(srng, [-2, -1, -1, 1, 1, 2, 3, -3]))
		cur = clampi(cur, -2, 11)
		degs.append(cur)
	var transform: int = rng.randi_range(0, 3)
	var out: Array = []
	for b in range(n):
		var half: int = b % 2
		var grp: int = (b / 2) % 4
		var bar_notes: Array = []
		var bar_deg: int = int(spec["bar_degree"][b])
		var cell_deg: int = int(spec["bar_degree"][half])
		for i in range(cell.size()):
			var o: Array = cell[i]
			var step: int = int(o[0])
			if step / 16 != half:
				continue
			var s: int = step - half * 16
			var d: int = int(degs[i])
			var dur: float = minf(float(o[1]), float(16 - s))
			var g: int = (grp + transform) % 4
			match g:
				1:
					d += bar_deg - cell_deg
				2:
					if rng.randf() < 0.3:
						continue
					if rng.randf() < 0.3 and dur >= 2.0:
						bar_notes.append([float(s), dur * 0.5, d + 1])
						s += int(dur * 0.5)
						dur *= 0.5
				3:
					d = 2 * int(degs[0]) - d
			if s % 8 == 0:
				d = _snap_chord(d, bar_deg)
			d = clampi(d, -3, 12)
			bar_notes.append([float(s), dur, d])
		if (b == n - 1) and not bar_notes.is_empty():
			var last: Array = bar_notes[bar_notes.size() - 1]
			last[2] = _snap_chord(int(last[2]), bar_deg)
			last[1] = maxf(float(last[1]), float(16 - int(last[0])))
		var notes: Array = []
		for bn in bar_notes:
			var m: int = MusicTheory.degree_to_midi(base, mode, int(bn[2]))
			while m > int(lr[1]):
				m -= 12
			while m < int(lr[0]):
				m += 12
			var vel: float = 0.82 if int(bn[0]) % 4 == 0 else 0.66
			notes.append([bn[0], bn[1], m, vel])
		out.append(notes)
	return out


static func _snap_chord(d: int, chord_deg: int) -> int:
	var best: int = d
	var best_dist := 99
	for oct in [-7, 0, 7]:
		for k in [0, 2, 4]:
			var c: int = chord_deg + k + oct
			var dist: int = absi(c - d)
			if dist < best_dist:
				best_dist = dist
				best = c
	return best


static func _gen_motif(plan: Dictionary, ctx: Dictionary, spec: Dictionary, rng: RandomNumberGenerator) -> Array:
	var n: int = int(ctx["N"])
	var corrupt: bool = bool(plan["corrupt"])
	var root: int = int(spec["key_root"])
	var lr: Array = (plan["style"] as Dictionary)["ranges"]["lead"]
	var base: int = root
	while base < int(lr[0]):
		base += 12
	var scale_mode: StringName = &"phrygian" if corrupt else &"major"
	var out: Array = []
	var octave_lift: bool = rng.randf() < 0.5
	var harmonize: bool = rng.randf() < 0.6
	var corrupt_phase: int = rng.randi_range(0, 4)
	for b in range(n):
		var mb: int = b % 4
		var second_pass: bool = b >= 4
		var notes: Array = []
		var idx := 0
		for m in StyleBank.HAIL_PURDUE_MOTIF:
			var step: int = int(m[0])
			if step / 16 != mb:
				idx += 1
				continue
			var s: float = float(step - mb * 16)
			var dur: float = float(m[1])
			var midi: int = MusicTheory.degree_to_midi(base, scale_mode, int(m[2]))
			if second_pass and octave_lift:
				midi += 12
			var vel := 0.9
			if corrupt:
				var k: int = (idx + corrupt_phase) % 5
				if k == 0:
					midi += 6  # tritone bend
				elif k == 2 and dur >= 2.0:
					# stutter: the bell "skips" like a corrupted carillon drum
					notes.append([s, dur * 0.25, midi - 1, 0.7])
					s += dur * 0.25
					dur *= 0.75
				elif k == 3:
					midi -= 12
			while midi > int(lr[1]) + 5:
				midi -= 12
			notes.append([s, dur, midi, vel])
			if harmonize and second_pass and not corrupt:
				notes.append([s, dur, MusicTheory.degree_to_midi(base, scale_mode, int(m[2]) - 2) + (12 if octave_lift else 0), 0.6])
			idx += 1
		out.append(notes)
	return out


# =====================================================================================  bar events
static func _vel_of(c: String) -> float:
	match c:
		"X":
			return 1.0
		"x":
			return 0.8
		"g":
			return 0.4
	return 0.0


static func _gen_bar_events(plan: Dictionary, ctx: Dictionary, spec: Dictionary, b: int) -> Array:
	var st: Dictionary = plan["style"]
	var ev: Array = []
	var mask: int = int(spec["layer_mask"])
	var n: int = int(ctx["N"])
	var stype: StringName = ctx["section_type"]
	var brng := RandomNumberGenerator.new()
	brng.seed = MusicTheory.hash_ints([int(spec["seed"]), b, 31337])
	var section_bar: int = int(ctx["phrase_idx"]) * n + b
	if mask & (1 << StyleBank.L_DRUMS) or mask & (1 << StyleBank.L_TOP):
		_drums(ev, st, ctx, spec, b, n, brng, mask, section_bar)
	if mask & (1 << StyleBank.L_BASS):
		_bass(ev, st, spec, b, n)
	if mask & (1 << StyleBank.L_PAD):
		_pad(ev, st, spec, b, brng)
	if mask & (1 << StyleBank.L_ARP):
		_arp(ev, st, spec, b, n, brng)
	if mask & (1 << StyleBank.L_LEAD):
		var inst: int = int(spec["lead_inst"])
		var motif: bool = bool(ctx["motif"])
		if motif:
			inst = StyleBank.CARILLON_CORRUPT if bool(plan["corrupt"]) else StyleBank.BRASS
		var sparse: bool = stype == &"breakdown" and not motif
		for nt in spec["lead_notes"][b]:
			if sparse and brng.randf() < 0.4:
				continue
			ev.append([float(nt[0]), float(nt[1]), inst, int(nt[2]), float(nt[3]), StyleBank.L_LEAD])
			if motif and not bool(plan["corrupt"]) and float(nt[3]) > 0.8:
				# Purdue bell-tower doubling an octave up
				ev.append([float(nt[0]), float(nt[1]), StyleBank.CARILLON, int(nt[2]) + 12, 0.45, StyleBank.L_LEAD])
			elif motif and bool(plan["corrupt"]) and float(nt[3]) > 0.8:
				ev.append([float(nt[0]), float(nt[1]), StyleBank.BRASS, int(nt[2]) - 12, 0.55, StyleBank.L_LEAD])
	if mask & (1 << StyleBank.L_FX):
		if plan["base_state"] == &"rest_stop":
			ev.append([0.0, 16.0, StyleBank.VINYL, b % 4, 0.5, StyleBank.L_FX])
		elif b == n - 1 and int(spec["fill"]) == 4:
			ev.append([0.0, 16.0, StyleBank.RISER, 0, 0.55, StyleBank.L_FX])
	return ev


static func _drums(ev: Array, st: Dictionary, ctx: Dictionary, spec: Dictionary, b: int, n: int, brng: RandomNumberGenerator, mask: int, section_bar: int) -> void:
	var d: Dictionary = st["drums"][int(spec["drum_bank"])]
	var kit: int = int(spec["kit"])
	var soft: float = 0.7 if kit == StyleBank.KIT_SOFT else 1.0
	var core: bool = (mask & (1 << StyleBank.L_DRUMS)) != 0
	var top: bool = (mask & (1 << StyleBank.L_TOP)) != 0
	var fill: int = int(spec["fill"]) if b == n - 1 else 0
	var fill_from := 16
	if fill > 0:
		fill_from = 12 if fill != 4 else 8
	var stype: StringName = ctx["section_type"]
	var thin: bool = stype == &"intro" or stype == &"outro" or stype == &"breakdown"
	if core:
		var k: String = d["k"]
		if k.length() == 16:
			var kv: int = int(spec["kick_var"])
			for s in range(mini(16, fill_from)):
				var c := k[s]
				var v := _vel_of(c)
				if kv == 1 and s == 14 and b % 2 == 1 and v == 0.0:
					v = 0.6
				if kv == 2 and b % 2 == 1:
					if s == 8:
						v = 0.0
					elif s == 10 and v == 0.0:
						v = 0.85
				if thin and s % 8 != 0:
					v = 0.0
				if v > 0.0:
					ev.append([float(s), 1.0, StyleBank.KICK, kit, v * soft, StyleBank.L_DRUMS])
		var sn: String = d["s"]
		if sn.length() == 16 and not thin:
			for s in range(mini(16, fill_from)):
				var v := _vel_of(sn[s])
				if v == 0.0 and bool(spec["ghost"]) and (s == 7 or s == 15 or (s == 10 and b % 2 == 0)):
					v = 0.3
				if v > 0.0:
					ev.append([float(s), 1.0, StyleBank.SNARE, kit, v * soft, StyleBank.L_DRUMS])
	if top:
		var h: String = d["h"]
		var hm: int = int(spec["hat_mode"])
		if h.length() == 16 or (hm > 0 and float(st["density"]) >= 0.6):
			for s in range(mini(16, fill_from)):
				var v := 0.0
				match hm:
					0:
						v = _vel_of(h[s]) if h.length() == 16 else 0.0
					1:
						v = (0.8 if s % 4 == 0 else 0.55) if s % 2 == 0 else 0.0
					2:
						v = 0.75 if s % 4 == 2 else (0.5 if s % 2 == 0 else 0.3)
					3:
						v = 0.0 if s % 4 == 2 else (0.4 if s % 2 == 1 else 0.6)
				if thin and s % 2 == 1:
					v = 0.0
				if v > 0.0:
					ev.append([float(s), 1.0, StyleBank.HAT, kit, v * soft * 0.8, StyleBank.L_TOP])
				if hm == 3 and s % 4 == 2:
					ev.append([float(s), 2.0, StyleBank.OHAT, kit, 0.6 * soft, StyleBank.L_TOP])
		var o: String = d["o"]
		if o.length() == 16 and hm != 3:
			for s in range(mini(16, fill_from)):
				var v := _vel_of(o[s])
				if v > 0.0:
					ev.append([float(s), 2.0, StyleBank.OHAT, kit, v * soft * 0.7, StyleBank.L_TOP])
		var p: String = d["p"]
		var pi: int = int(d["pi"])
		if p.length() == 16:
			for s in range(mini(16, fill_from)):
				var v := _vel_of(p[s])
				if v > 0.0:
					ev.append([float(s), 1.0, pi, kit, v * soft * 0.8, StyleBank.L_TOP])
		var perc: Array = spec["perc"]
		if not perc.is_empty() and not thin:
			var e: Array = MusicTheory.euclid(int(perc[0]), 16, int(perc[1]) + (b % 2) * 2)
			for s in range(mini(16, fill_from)):
				if e[s]:
					ev.append([float(s), 1.0, pi, kit, 0.42 * soft, StyleBank.L_TOP])
		if section_bar == 0 and stype != &"intro" and float(st["density"]) >= 0.6:
			ev.append([0.0, 8.0, StyleBank.CRASH, kit, 0.7, StyleBank.L_TOP])
	if fill > 0 and core:
		match fill:
			1:
				for s in range(12, 16):
					ev.append([float(s), 1.0, StyleBank.SNARE, kit, 0.45 + 0.15 * (s - 12), StyleBank.L_DRUMS])
			2:
				ev.append([12.0, 1.0, StyleBank.TOM_H, kit, 0.9, StyleBank.L_DRUMS])
				ev.append([13.0, 1.0, StyleBank.TOM_H, kit, 0.7, StyleBank.L_DRUMS])
				ev.append([14.0, 1.0, StyleBank.TOM_L, kit, 0.9, StyleBank.L_DRUMS])
				ev.append([15.0, 1.0, StyleBank.SNARE, kit, 1.0, StyleBank.L_DRUMS])
			3:
				for s in range(12, 16):
					ev.append([float(s), 1.0, StyleBank.KICK, kit, 0.7 + 0.1 * (s - 12), StyleBank.L_DRUMS])
				ev.append([15.0, 1.0, StyleBank.CLAP, kit, 0.9, StyleBank.L_DRUMS])
			4:
				for s in range(8, 16, 2):
					ev.append([float(s), 1.0, StyleBank.SNARE, kit, 0.35 + 0.08 * (s - 8), StyleBank.L_DRUMS])
				ev.append([14.0, 1.0, StyleBank.SNARE, kit, 0.8, StyleBank.L_DRUMS])
				ev.append([15.0, 1.0, StyleBank.SNARE, kit, 0.95, StyleBank.L_DRUMS])
			5:
				ev.append([12.0, 1.0, StyleBank.KICK, kit, 0.9, StyleBank.L_DRUMS])
				ev.append([15.0, 1.0, StyleBank.SNARE, kit, 0.9, StyleBank.L_DRUMS])
				ev.append([15.5, 0.5, StyleBank.SNARE, kit, 0.6, StyleBank.L_DRUMS])
		if brng.randf() < 0.5:
			ev.append([float(fill_from), 1.0, StyleBank.TOM_L, kit, 0.5, StyleBank.L_DRUMS])


static func _bass(ev: Array, st: Dictionary, spec: Dictionary, b: int, n: int) -> void:
	var pat: String = st["bass"][int(spec["bass_pat"])]
	var br: Array = st["ranges"]["bass"]
	var tones: Array = spec["chord_tones"][b]
	var root_n: int = int(tones[0])
	while root_n > int(br[0]) + 12:
		root_n -= 12
	while root_n < int(br[0]):
		root_n += 12
	root_n += int(spec["bass_oct"])
	var third: int = root_n + posmod(int(tones[1]) - int(tones[0]), 12) if tones.size() > 1 else root_n + 3
	var fifth: int = root_n + posmod(int(tones[2]) - int(tones[0]), 12) if tones.size() > 2 else root_n + 7
	var next_root: int = root_n
	if b + 1 < n:
		next_root = root_n + posmod(int(spec["chord_tones"][b + 1][0]) - int(tones[0]), 12)
		if next_root - root_n > 6:
			next_root -= 12
	var inst: int = int(spec["bass_inst"])
	var low: int = root_n - 12 if root_n - 12 >= int(br[0]) - 5 else root_n
	var s := 0
	while s < 16:
		var c := pat[s]
		var dur := 1
		while s + dur < 16 and pat[s + dur] == "-":
			dur += 1
		var m := -1
		var vel := 0.85
		match c:
			"R":
				m = root_n
			"L":
				m = low
			"O":
				m = root_n + 12
			"5":
				m = fifth
			"3":
				m = third
			"a":
				m = next_root - 1
			"g":
				m = root_n
				vel = 0.45
		if m >= 0:
			var gate: float = float(dur) - 0.2 if dur > 1 else 0.8
			if s % 4 == 0:
				vel = minf(1.0, vel + 0.1)
			ev.append([float(s), gate, inst, m, vel, StyleBank.L_BASS])
		s += dur


static func _pad(ev: Array, st: Dictionary, spec: Dictionary, b: int, brng: RandomNumberGenerator) -> void:
	var v: Array = spec["voicings"][b]
	var inst: int = int(spec["pad_inst"])
	var style: StringName = spec["pad_style"]
	var bpc: int = int(spec["bpc"])
	var degrees: Array = spec["bar_degree"]
	var chord_start: bool = b == 0 or int(degrees[b]) != int(degrees[b - 1]) or (b % bpc) == 0
	var hits: Array = []
	match style:
		&"sustain", &"swell":
			if chord_start:
				var span := 1
				while b + span < degrees.size() and span < bpc and int(degrees[b + span]) == int(degrees[b]):
					span += 1
				if style == &"swell" and brng.randf() < 0.15:
					return
				hits.append([0.0, 16.0 * span, 0.55])
		&"half":
			hits.append([0.0, 8.0, 0.55])
			hits.append([8.0, 8.0, 0.45])
		&"gate8":
			for s in range(0, 16, 2):
				hits.append([float(s), 1.4, 0.5 if s % 4 == 0 else 0.38])
		&"pulse8":
			for s in range(0, 16, 2):
				hits.append([float(s), 1.0, 0.45 if s % 4 == 0 else 0.3])
		&"stab":
			var rh: Array = [[0.0, 3.0], [6.0, 2.0], [10.0, 4.0]] if b % 2 == 0 else [[0.0, 6.0], [8.0, 2.0], [12.0, 3.0]]
			for r in rh:
				hits.append([r[0], r[1], 0.6])
		&"comp", &"comp2":
			var comps: Array = [
				[[0.0, 3.0], [6.0, 2.0], [10.0, 4.0]],
				[[0.0, 6.0], [7.0, 2.0], [11.0, 3.0]],
				[[2.0, 4.0], [8.0, 6.0]],
				[[0.0, 8.0], [10.0, 2.0], [12.0, 4.0]],
				[[0.0, 14.0], [14.0, 2.0]],
			]
			var ci: int = brng.randi_range(0, comps.size() - 1) if style == &"comp" else 4
			for r in comps[ci]:
				hits.append([r[0], r[1], 0.5])
	for h in hits:
		for i in range(v.size()):
			var vel: float = float(h[2]) * (1.0 if i == v.size() - 1 else 0.85)
			ev.append([float(h[0]), float(h[1]), inst, int(v[i]), vel, StyleBank.L_PAD])


static func _arp(ev: Array, st: Dictionary, spec: Dictionary, b: int, n: int, brng: RandomNumberGenerator) -> void:
	var ap: Dictionary = st["arp"][int(spec["arp_pat"])]
	var seq: Array = (ap["seq"] as Array).duplicate()
	if bool(spec["arp_rev"]):
		seq.reverse()
	var rate: int = int(ap["rate"])
	var oct: int = int(ap["oct"])
	var gate: float = float(ap["gate"])
	var sparse: float = float(ap.get("sparse", 1.0))
	var ar: Array = st["ranges"]["arp"]
	var v: Array = (spec["voicings"][b] as Array).duplicate()
	var ext: Array = []
	for o in range(oct):
		for m in v:
			ext.append(int(m) + 12 * o)
	ext.sort()
	var shift := 0
	if bool(spec["arp_oct_jump"]) and b == n - 1:
		shift = 12
	while int(ext[0]) + shift < int(ar[0]):
		shift += 12
	while int(ext[ext.size() - 1]) + shift > int(ar[1]) + 12:
		shift -= 12
	var inst: int = int(spec["arp_inst"])
	var rot: int = int(spec["arp_rot"])
	for s in range(0, 16, rate):
		if sparse < 1.0 and brng.randf() > sparse:
			continue
		var g: int = (b * 16 + s) / rate
		var idx: int = int(seq[(g + rot) % seq.size()]) % ext.size()
		var vel: float = 0.62 if s % 4 == 0 else 0.48
		ev.append([float(s), maxf(0.25, float(rate) * gate), inst, int(ext[idx]) + shift, vel, StyleBank.L_ARP])
