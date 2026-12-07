extends RefCounted
## BOILER DOWN music synth: renders individual notes into mono PackedFloat32Array buffers and caches them
## (a note-level lookup cache: identical (instrument, pitch, length) notes are synthesized once and then only
## mixed). Rendering is done by resumable jobs so the MusicDeck can spread synthesis across frames with a
## microsecond budget (no frame hitches); `ensure()` completes a job synchronously when audio needs it now.
##
## Oscillators: 4096-entry sine lookup table (sine/FM/additive voices), PolyBLEP saws (band-limited, no
## aliasing), Chamberlin state-variable filter, parametric drum kernel with LCG noise.
## No class_name (project rule).

const StyleBank := preload("res://audio/music/StyleBank.gd")

const SR := 32000
const CHUNK := 2048
const LUT_SIZE := 4096
const LUT_MASK := 4095
const MAX_CACHE_SAMPLES := 8000000  # ~32 MB of float32 at most
const DUR_QUANT := 64

const INST := {
	StyleBank.BASS_SAW: {"k": "sub", "saws": 1, "det": 0.0, "sub": 0.55, "pulse": 0.0, "c0": 2400.0, "c1": 420.0, "ctau": 0.12, "q": 0.55, "a": 0.003, "d": 0.25, "s": 0.65, "r": 0.06, "drive": 1.4, "gain": 0.40},
	StyleBank.BASS_SUB: {"k": "sub", "saws": 0, "det": 0.0, "sub": 0.0, "sine": 1.0, "pulse": 0.0, "c0": 1200.0, "c1": 700.0, "ctau": 0.3, "q": 1.0, "a": 0.008, "d": 0.6, "s": 0.8, "r": 0.14, "drive": 1.1, "gain": 0.55},
	StyleBank.BASS_DIST: {"k": "sub", "saws": 2, "det": 9.0, "sub": 0.6, "pulse": 0.0, "c0": 2000.0, "c1": 520.0, "ctau": 0.18, "q": 0.5, "a": 0.003, "d": 0.4, "s": 0.7, "r": 0.06, "drive": 3.2, "gain": 0.34},
	StyleBank.PAD_WARM: {"k": "sub", "saws": 2, "det": 11.0, "sub": 0.0, "pulse": 0.0, "c0": 900.0, "c1": 1700.0, "ctau": 1.4, "q": 0.9, "a": 0.45, "d": 1.2, "s": 0.85, "r": 0.9, "drive": 1.0, "gain": 0.13},
	StyleBank.PAD_CHOIR: {"k": "sub", "saws": 2, "det": 14.0, "sub": 0.0, "pulse": 0.0, "c0": 1100.0, "c1": 800.0, "ctau": 1.0, "q": 0.35, "a": 0.35, "d": 1.0, "s": 0.9, "r": 0.8, "drive": 1.0, "vib_rate": 5.0, "vib_depth": 0.004, "vib_delay": 0.2, "gain": 0.12},
	StyleBank.PLUCK: {"k": "sub", "saws": 1, "det": 0.0, "sub": 0.0, "pulse": 0.6, "c0": 4800.0, "c1": 500.0, "ctau": 0.08, "q": 0.6, "a": 0.002, "d": 0.22, "s": 0.0, "r": 0.08, "drive": 1.0, "gain": 0.20},
	StyleBank.LEAD_SAW: {"k": "sub", "saws": 2, "det": 7.0, "sub": 0.0, "pulse": 0.0, "c0": 3600.0, "c1": 2400.0, "ctau": 0.3, "q": 0.6, "a": 0.012, "d": 0.4, "s": 0.8, "r": 0.16, "drive": 1.0, "vib_rate": 5.5, "vib_depth": 0.006, "vib_delay": 0.25, "gain": 0.15},
	StyleBank.BRASS: {"k": "sub", "saws": 2, "det": 6.0, "sub": 0.0, "pulse": 0.0, "c0": 600.0, "c1": 2800.0, "ctau": 0.08, "q": 0.8, "a": 0.03, "d": 0.5, "s": 0.85, "r": 0.18, "drive": 1.3, "gain": 0.17},
	StyleBank.PAD_GLASS: {"k": "fm", "ratio": 2.0, "index": 0.9, "itau": 2.5, "a": 0.7, "d": 2.5, "s": 0.7, "r": 1.6, "tine": 0.0, "gain": 0.15},
	StyleBank.BELL: {"k": "fm", "ratio": 3.5, "index": 1.8, "itau": 0.3, "a": 0.002, "d": 1.4, "s": 0.0, "r": 0.6, "tine": 0.0, "gain": 0.16},
	StyleBank.EPIANO: {"k": "fm", "ratio": 1.0, "index": 1.5, "itau": 0.45, "a": 0.002, "d": 1.8, "s": 0.12, "r": 0.25, "tine": 0.18, "gain": 0.19},
	StyleBank.CARILLON: {"k": "add", "partials": [[0.5, 0.35, 3.0], [1.0, 0.5, 2.2], [1.19, 0.32, 1.6], [1.5, 0.22, 1.4], [2.0, 0.3, 1.0], [2.51, 0.14, 0.6], [3.0, 0.1, 0.45]], "a": 0.001, "r": 0.4, "crush": 0.0, "drift": 0.0, "gain": 0.17},
	StyleBank.CARILLON_CORRUPT: {"k": "add", "partials": [[0.47, 0.35, 3.0], [1.0, 0.5, 2.0], [1.13, 0.3, 1.6], [1.41, 0.3, 1.2], [2.07, 0.25, 0.9], [2.83, 0.18, 0.6], [3.3, 0.12, 0.4]], "a": 0.001, "r": 0.4, "crush": 24.0, "drift": -0.03, "gain": 0.17},
}

var _cache: Dictionary = {}
var _lru: Dictionary = {}
var _tick: int = 0
var _cache_samples: int = 0
var _jobs: Array = []
var _job_by_key: Dictionary = {}
var _sine: PackedFloat32Array
var _noise_seed: int = 0x1234567
var work_usec_total: int = 0
var samples_synthesized: int = 0
var cache_hits: int = 0
var cache_misses: int = 0


func _init() -> void:
	_sine = PackedFloat32Array()
	_sine.resize(LUT_SIZE)
	for i in range(LUT_SIZE):
		_sine[i] = sin(TAU * float(i) / float(LUT_SIZE))


# =====================================================================================  cache API
static func make_key(inst: int, midi: int, dur_samples: int) -> int:
	var dq: int = 0
	if not StyleBank.is_drum(inst) or inst == StyleBank.RISER:
		dq = int(dur_samples / DUR_QUANT)
	return (inst << 44) | ((midi & 0xFFFF) << 28) | (dq & 0xFFFFFFF)


## Queue synthesis of a note (no-op if cached or already queued). Returns its cache key.
func request(inst: int, midi: int, dur_samples: int) -> int:
	var key := make_key(inst, midi, dur_samples)
	if _cache.has(key) or _job_by_key.has(key):
		return key
	var job := _make_job(key, inst, midi, int(dur_samples / DUR_QUANT) * DUR_QUANT)
	_jobs.append(job)
	_job_by_key[key] = job
	return key


func has_buffer(key: int) -> bool:
	return _cache.has(key)


## Returns the buffer, synthesizing it synchronously if needed (only when it was requested before).
func ensure(key: int) -> PackedFloat32Array:
	if _cache.has(key):
		_tick += 1
		_lru[key] = _tick
		cache_hits += 1
		return _cache[key]
	var job: Dictionary = _job_by_key.get(key, {})
	if job.is_empty():
		# evicted (LRU) or never requested: the key encodes (inst, midi, duration), so rebuild it
		var inst: int = key >> 44
		var midi: int = (key >> 28) & 0xFFFF
		var dq: int = key & 0xFFFFFFF
		if not INST.has(inst) and not StyleBank.is_drum(inst):
			return PackedFloat32Array()
		request(inst, midi, dq * DUR_QUANT)
		job = _job_by_key.get(key, {})
		if job.is_empty():
			return PackedFloat32Array()
	cache_misses += 1
	var t0 := Time.get_ticks_usec()
	while int(job["i"]) < int(job["n"]):
		_step_job(job)
	work_usec_total += Time.get_ticks_usec() - t0
	_finish_job(job)
	return _cache[key]


## Progressive access: returns the note's (full-length, preallocated) buffer with at least the
## first [param n_needed] samples synthesized. Avoids synthesizing a whole multi-second pad
## synchronously the moment it starts (that was a 200-500 ms frame hitch). The returned array
## shares storage with the job, so later steps fill it in place.
func buffer_upto(key: int, n_needed: int) -> PackedFloat32Array:
	if _cache.has(key):
		_tick += 1
		_lru[key] = _tick
		cache_hits += 1
		return _cache[key]
	var job: Dictionary = _job_by_key.get(key, {})
	if job.is_empty():
		var inst: int = key >> 44
		var midi: int = (key >> 28) & 0xFFFF
		var dq: int = key & 0xFFFFFFF
		if not INST.has(inst) and not StyleBank.is_drum(inst):
			return PackedFloat32Array()
		request(inst, midi, dq * DUR_QUANT)
		job = _job_by_key.get(key, {})
		if job.is_empty():
			return PackedFloat32Array()
	var target: int = mini(n_needed, int(job["n"]))
	if int(job["i"]) < target:
		cache_misses += 1
		var t0 := Time.get_ticks_usec()
		while int(job["i"]) < target:
			_step_job(job)
		work_usec_total += Time.get_ticks_usec() - t0
	var buf: PackedFloat32Array = job["buf"]
	if int(job["i"]) >= int(job["n"]):
		_finish_job(job)
	return buf


## Number of samples of [param key] that are already valid (full size when cached).
func valid_samples(key: int) -> int:
	if _cache.has(key):
		return (_cache[key] as PackedFloat32Array).size()
	var job: Dictionary = _job_by_key.get(key, {})
	return 0 if job.is_empty() else int(job["i"])


## Background synthesis with a time budget (microseconds). Returns true if work remains.
func work(budget_usec: int) -> bool:
	if _jobs.is_empty():
		return false
	var t0 := Time.get_ticks_usec()
	while not _jobs.is_empty():
		var job: Dictionary = _jobs[0]
		_step_job(job)
		if int(job["i"]) >= int(job["n"]):
			_finish_job(job)
		if Time.get_ticks_usec() - t0 >= budget_usec:
			break
	work_usec_total += Time.get_ticks_usec() - t0
	return not _jobs.is_empty()


func pending_jobs() -> int:
	return _jobs.size()


func cache_bytes() -> int:
	return _cache_samples * 4


func clear() -> void:
	_cache.clear()
	_lru.clear()
	_jobs.clear()
	_job_by_key.clear()
	_cache_samples = 0


func _finish_job(job: Dictionary) -> void:
	var key: int = job["key"]
	_jobs.erase(job)
	_job_by_key.erase(key)
	var buf: PackedFloat32Array = job["buf"]
	_cache[key] = buf
	_tick += 1
	_lru[key] = _tick
	_cache_samples += buf.size()
	samples_synthesized += buf.size()
	if _cache_samples > MAX_CACHE_SAMPLES:
		_evict()


func _evict() -> void:
	var items: Array = []
	for k in _lru.keys():
		items.append([int(_lru[k]), k])
	items.sort()
	var i := 0
	while _cache_samples > int(MAX_CACHE_SAMPLES * 0.75) and i < items.size():
		var k = items[i][1]
		_cache_samples -= (_cache[k] as PackedFloat32Array).size()
		_cache.erase(k)
		_lru.erase(k)
		i += 1


# =====================================================================================  jobs
func _make_job(key: int, inst: int, midi: int, dur: int) -> Dictionary:
	var job := {"key": key, "inst": inst, "midi": midi, "dur": maxi(dur, 64), "i": 0}
	if StyleBank.is_drum(inst):
		_setup_drum(job, inst, midi, dur)
	else:
		var p: Dictionary = INST.get(inst, INST[StyleBank.PLUCK])
		job["p"] = p
		job["kind"] = p["k"]
		var rel: float = float(p.get("r", 0.2))
		# release is exponential with tau = r/3, so 2.4*r reaches about -62 dB (the end fade covers the rest)
		var tail: int = int(rel * 2.4 * SR)
		if p["k"] == "add":
			tail = int(2.5 * SR)
		elif p["k"] == "fm" and float(p["s"]) <= 0.01:
			tail = int(minf(float(p["d"]) * 2.0, 2.5) * SR)
		job["n"] = int(job["dur"]) + tail
		job["hz"] = 440.0 * pow(2.0, (float(midi) - 69.0) / 12.0)
		job["e"] = 0.0
		job["ed"] = 1.0
		job["er"] = 1.0
		job["eoff"] = -1.0
		job["p1"] = 0.0
		job["p2"] = 0.37
		job["p3"] = 0.71
		job["low"] = 0.0
		job["band"] = 0.0
		job["noise"] = _noise_seed + key
		if p["k"] == "add":
			var ph := PackedFloat32Array()
			ph.resize((p["partials"] as Array).size())
			job["phs"] = ph
	var buf := PackedFloat32Array()
	buf.resize(int(job["n"]))
	job["buf"] = buf
	return job


func _step_job(job: Dictionary) -> void:
	var a: int = job["i"]
	var b: int = mini(a + CHUNK, int(job["n"]))
	match String(job["kind"]):
		"sub":
			_k_sub(job, a, b)
		"fm":
			_k_fm(job, a, b)
		"add":
			_k_add(job, a, b)
		"drum":
			_k_drum(job, a, b)
	job["i"] = b


## Fills env for [a,b) with an ADSR (linear attack, exponential decay to sustain, exponential release).
func _env(job: Dictionary, a: int, b: int) -> PackedFloat32Array:
	var p: Dictionary = job["p"]
	var out := PackedFloat32Array()
	out.resize(b - a)
	var att: int = maxi(1, int(float(p["a"]) * SR))
	var dur: int = job["dur"]
	var sus: float = float(p["s"])
	var kd: float = exp(-1.0 / maxf(1.0, float(p["d"]) * SR * 0.33))
	var kr: float = exp(-1.0 / maxf(1.0, float(p["r"]) * SR * 0.33))
	var ed: float = job["ed"]
	var er: float = job["er"]
	var eoff: float = job["eoff"]
	var inv_att: float = 1.0 / float(att)
	var e: float = job["e"]
	for i in range(a, b):
		if i >= dur:
			if eoff < 0.0:
				eoff = e
			er *= kr
			e = eoff * er
		elif i < att:
			e = float(i) * inv_att
		else:
			ed *= kd
			e = sus + (1.0 - sus) * ed
		out[i - a] = e
	# short anti-click fade at the very end of the buffer
	var n: int = job["n"]
	var fade: int = 256
	for i in range(maxi(a, n - fade), b):
		out[i - a] *= float(n - i) / float(fade)
	job["e"] = e
	job["ed"] = ed
	job["er"] = er
	job["eoff"] = eoff
	return out


func _k_sub(job: Dictionary, a: int, b: int) -> void:
	var p: Dictionary = job["p"]
	var env := _env(job, a, b)
	var buf: PackedFloat32Array = job["buf"]
	var hz: float = job["hz"]
	var det: float = pow(2.0, float(p["det"]) / 1200.0)
	var saws: int = p["saws"]
	var inc1: float = hz / SR
	var inc2: float = inc1 * det
	var inc3: float = inc1 / det
	var subm: float = p["sub"]
	var sinem: float = p.get("sine", 0.0)
	var pulsem: float = p["pulse"]
	var sawm: float = 1.0 / maxf(1.0, float(saws)) if saws > 0 else 0.0
	var c0: float = p["c0"]
	var c1: float = p["c1"]
	var ctau: float = maxf(0.001, float(p["ctau"])) * SR
	var q: float = p["q"]
	var drive: float = p["drive"]
	var gain: float = p["gain"]
	var vib_rate: float = p.get("vib_rate", 0.0)
	var vib_depth: float = p.get("vib_depth", 0.0)
	var vib_delay: int = int(float(p.get("vib_delay", 0.0)) * SR)
	var p1: float = job["p1"]
	var p2: float = job["p2"]
	var p3: float = job["p3"]
	var low: float = job["low"]
	var band: float = job["band"]
	var f: float = 0.1
	var vib: float = 1.0
	var lut := _sine
	var i := a
	while i < b:
		# control rate: every 32 samples update cutoff + vibrato
		var cb: int = mini(i + 32, b)
		var fc: float = c1 + (c0 - c1) * exp(-float(i) / ctau)
		fc = minf(fc, SR * 0.16)
		f = 2.0 * sin(PI * fc / SR)
		if vib_depth > 0.0 and i > vib_delay:
			var vd: float = minf(1.0, float(i - vib_delay) / (0.4 * SR))
			vib = 1.0 + vib_depth * vd * lut[int(float(i) * vib_rate / SR * LUT_SIZE) & LUT_MASK]
		var i1: float = inc1 * vib
		var i2: float = inc2 * vib
		var i3: float = inc3 * vib
		for j in range(i, cb):
			var x: float = 0.0
			if saws > 0:
				# PolyBLEP saw 1
				var s1: float = 2.0 * p1 - 1.0
				if p1 < i1:
					var t: float = p1 / i1
					s1 -= t + t - t * t - 1.0
				elif p1 > 1.0 - i1:
					var t2: float = (p1 - 1.0) / i1
					s1 -= t2 * t2 + t2 + t2 + 1.0
				x = s1
				if pulsem > 0.0:
					var ph: float = p1 + 0.5
					if ph >= 1.0:
						ph -= 1.0
					var s4: float = 2.0 * ph - 1.0
					if ph < i1:
						var t4: float = ph / i1
						s4 -= t4 + t4 - t4 * t4 - 1.0
					elif ph > 1.0 - i1:
						var t5: float = (ph - 1.0) / i1
						s4 -= t5 * t5 + t5 + t5 + 1.0
					x = s1 * (1.0 - pulsem) + (s1 - s4) * pulsem * 0.5
				if saws > 1:
					var s2: float = 2.0 * p2 - 1.0
					if p2 < i2:
						var u: float = p2 / i2
						s2 -= u + u - u * u - 1.0
					elif p2 > 1.0 - i2:
						var u2: float = (p2 - 1.0) / i2
						s2 -= u2 * u2 + u2 + u2 + 1.0
					x = (x + s2) * sawm
					p2 += i2
					if p2 >= 1.0:
						p2 -= 1.0
			if subm > 0.0 or sinem > 0.0:
				var sv: float = lut[int(p3 * LUT_SIZE) & LUT_MASK]
				x += sv * (subm + sinem)
				p3 += i1 * (0.5 if subm > 0.0 else 1.0)
				if p3 >= 1.0:
					p3 -= 1.0
			p1 += i1
			if p1 >= 1.0:
				p1 -= 1.0
			# Chamberlin SVF lowpass
			low += f * band
			var high: float = x - low - q * band
			band += f * high
			var y: float = low * env[j - a] * drive
			if drive > 1.05:
				y = y / (1.0 + absf(y))
			buf[j] = y * gain
		i = cb
	job["p1"] = p1
	job["p2"] = p2
	job["p3"] = p3
	job["low"] = low
	job["band"] = band


func _k_fm(job: Dictionary, a: int, b: int) -> void:
	var p: Dictionary = job["p"]
	var env := _env(job, a, b)
	var buf: PackedFloat32Array = job["buf"]
	var hz: float = job["hz"]
	var inc_c: float = hz / SR
	var inc_m: float = inc_c * float(p["ratio"])
	var inc_t: float = inc_c * 14.0
	var index0: float = p["index"]
	var itau: float = maxf(0.001, float(p["itau"])) * SR
	var tine: float = p["tine"]
	var gain: float = p["gain"]
	var pc: float = job["p1"]
	var pm: float = job["p2"]
	var pt: float = job["p3"]
	var lut := _sine
	var i := a
	while i < b:
		var cb: int = mini(i + 32, b)
		var idx: float = 0.15 + index0 * exp(-float(i) / itau)
		var tg: float = tine * exp(-float(i) / (0.03 * SR))
		for j in range(i, cb):
			var m: float = lut[int(pm * LUT_SIZE) & LUT_MASK]
			var c: float = lut[int((pc + idx * m * 0.25) * LUT_SIZE) & LUT_MASK]
			var y: float = c
			if tg > 0.0005:
				y += tg * lut[int(pt * LUT_SIZE) & LUT_MASK]
				pt += inc_t
				if pt >= 1.0:
					pt -= 1.0
			pc += inc_c
			if pc >= 1.0:
				pc -= 1.0
			pm += inc_m
			if pm >= 1.0:
				pm -= 1.0
			buf[j] = y * env[j - a] * gain
		i = cb
	job["p1"] = pc
	job["p2"] = pm
	job["p3"] = pt


func _k_add(job: Dictionary, a: int, b: int) -> void:
	var p: Dictionary = job["p"]
	var buf: PackedFloat32Array = job["buf"]
	var hz: float = job["hz"]
	var parts: Array = p["partials"]
	var phs: PackedFloat32Array = job["phs"]
	var gain: float = p["gain"]
	var crush: float = p["crush"]
	var drift: float = p["drift"]
	var att: int = maxi(1, int(float(p["a"]) * SR))
	var dur: int = job["dur"]
	var n: int = job["n"]
	var lut := _sine
	for i in range(a, b):
		buf[i] = 0.0
	for k in range(parts.size()):
		var pr: Array = parts[k]
		var inc: float = hz * float(pr[0]) / SR
		if inc >= 0.45:
			continue
		var amp: float = float(pr[1])
		var kd: float = exp(-1.0 / (float(pr[2]) * SR * 0.4))
		var e: float = amp * pow(kd, float(a))
		if e < 0.0002:
			continue   # partial has decayed below -74 dB: skip it (big saving on long bell tails)
		var ph: float = phs[k]
		var i := a
		while i < b:
			var cb: int = mini(i + 64, b)
			var ii: float = inc
			if drift != 0.0:
				ii = inc * (1.0 + drift * minf(1.0, float(i) / (1.5 * SR)))
			var rel: float = 1.0
			if i > dur:
				rel = exp(-float(i - dur) / (float(p["r"]) * SR))
			for j in range(i, cb):
				buf[j] += lut[int(ph * LUT_SIZE) & LUT_MASK] * e * rel
				e *= kd
				ph += ii
				if ph >= 1.0:
					ph -= 1.0
			i = cb
		phs[k] = ph
	for i in range(a, b):
		var y: float = buf[i]
		if i < att:
			y *= float(i) / float(att)
		if i > n - 256:
			y *= float(n - i) / 256.0
		if crush > 0.0:
			y = round(y * crush) / crush
		buf[i] = y * gain
	job["phs"] = phs


# =====================================================================================  drums
func _setup_drum(job: Dictionary, inst: int, kit: int, dur: int) -> void:
	# Parametric drum voice: tone (sine w/ pitch sweep) + noise (SVF bandpass/hp) + optional metal partials.
	var d := {
		"f0": 0.0, "f1": 0.0, "ptau": 0.03, "ttau": 0.1, "tl": 0.0,
		"nl": 0.0, "ntau": 0.05, "nfc": 6000.0, "nq": 1.0, "nmode": 0, "nfc_end": -1.0,
		"len": 0.4, "drive": 1.0, "metal": 0.0, "claps": 0, "gain": 0.8, "attack": 0.0, "crackle": 0.0,
	}
	match inst:
		StyleBank.KICK:
			d.merge({"f0": 160.0, "f1": 46.0, "ptau": 0.04, "ttau": 0.32, "tl": 1.0, "nl": 0.15, "ntau": 0.006, "nfc": 3000.0, "nmode": 1, "len": 0.6, "gain": 0.95}, true)
			if kit == StyleBank.KIT_INDUSTRIAL or kit == StyleBank.KIT_HEAVY:
				d.merge({"f0": 200.0, "f1": 42.0, "ptau": 0.03, "ttau": 0.38, "drive": 2.6, "len": 0.7, "gain": 0.8}, true)
			elif kit == StyleBank.KIT_LOFI:
				d.merge({"f0": 120.0, "f1": 52.0, "ttau": 0.22, "nl": 0.05, "len": 0.45, "gain": 0.85}, true)
			elif kit == StyleBank.KIT_SOFT:
				d.merge({"f0": 90.0, "f1": 44.0, "ttau": 0.45, "nl": 0.0, "len": 0.9, "gain": 0.7}, true)
		StyleBank.SNARE:
			d.merge({"f0": 240.0, "f1": 180.0, "ptau": 0.02, "ttau": 0.06, "tl": 0.45, "nl": 0.8, "ntau": 0.13, "nfc": 4200.0, "nq": 0.8, "nmode": 1, "len": 0.45, "gain": 0.55}, true)
			if kit == StyleBank.KIT_SYNTHWAVE:
				d.merge({"ntau": 0.32, "len": 0.9, "nfc": 3600.0}, true)  # big gated-verb style tail
			elif kit == StyleBank.KIT_LOFI:
				d.merge({"nfc": 2600.0, "ntau": 0.1, "tl": 0.3, "gain": 0.45}, true)
			elif kit == StyleBank.KIT_INDUSTRIAL or kit == StyleBank.KIT_HEAVY:
				d.merge({"drive": 2.2, "ntau": 0.18, "gain": 0.5}, true)
		StyleBank.CLAP:
			d.merge({"nl": 0.9, "ntau": 0.12, "nfc": 1500.0, "nq": 0.5, "nmode": 1, "claps": 3, "len": 0.5, "gain": 0.5}, true)
		StyleBank.HAT:
			d.merge({"nl": 0.6, "ntau": 0.035, "nfc": 9000.0, "nmode": 2, "len": 0.12, "metal": 0.25, "gain": 0.35}, true)
			if kit == StyleBank.KIT_LOFI:
				d.merge({"nfc": 6500.0, "ntau": 0.03, "gain": 0.28}, true)
		StyleBank.OHAT:
			d.merge({"nl": 0.55, "ntau": 0.22, "nfc": 8500.0, "nmode": 2, "len": 0.6, "metal": 0.3, "gain": 0.28}, true)
		StyleBank.TOM_L:
			d.merge({"f0": 140.0, "f1": 82.0, "ptau": 0.08, "ttau": 0.3, "tl": 1.0, "nl": 0.1, "ntau": 0.02, "nfc": 2000.0, "nmode": 1, "len": 0.6, "gain": 0.6}, true)
		StyleBank.TOM_H:
			d.merge({"f0": 220.0, "f1": 140.0, "ptau": 0.07, "ttau": 0.22, "tl": 1.0, "nl": 0.1, "ntau": 0.02, "nfc": 2500.0, "nmode": 1, "len": 0.5, "gain": 0.55}, true)
		StyleBank.CRASH:
			d.merge({"nl": 0.6, "ntau": 0.7, "nfc": 7000.0, "nmode": 2, "len": 2.0, "metal": 0.4, "gain": 0.26}, true)
		StyleBank.METAL:
			d.merge({"f0": 520.0, "f1": 380.0, "ptau": 0.05, "ttau": 0.12, "tl": 0.4, "nl": 0.5, "ntau": 0.09, "nfc": 3200.0, "nq": 0.3, "nmode": 1, "metal": 0.9, "drive": 2.0, "len": 0.4, "gain": 0.32}, true)
		StyleBank.SHAKER:
			d.merge({"nl": 0.5, "ntau": 0.05, "nfc": 7000.0, "nq": 0.7, "nmode": 1, "attack": 0.012, "len": 0.14, "gain": 0.25}, true)
		StyleBank.RIM:
			d.merge({"f0": 1700.0, "f1": 1600.0, "ttau": 0.012, "tl": 0.7, "nl": 0.3, "ntau": 0.01, "nfc": 3000.0, "nmode": 1, "len": 0.08, "gain": 0.32}, true)
			if kit >= 1000:
				d["gain"] = 0.02
		StyleBank.RISER:
			var secs: float = clampf(float(dur) / SR, 0.5, 6.0)
			d.merge({"nl": 0.5, "ntau": 99.0, "nfc": 300.0, "nfc_end": 6500.0, "nq": 0.4, "nmode": 1, "attack": secs * 0.95, "len": secs + 0.05, "gain": 0.22}, true)
		StyleBank.VINYL:
			d.merge({"nl": 0.06, "ntau": 99.0, "nfc": 2500.0, "nq": 1.0, "nmode": 1, "len": 2.0, "crackle": 1.0, "gain": 0.35}, true)
	job["kind"] = "drum"
	job["d"] = d
	job["n"] = int(float(d["len"]) * SR)
	job["dur"] = job["n"]
	job["pt"] = 0.0
	job["low"] = 0.0
	job["band"] = 0.0
	job["mph"] = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	job["noise"] = 0x2545F491 + inst * 7919 + kit * 104729


func _k_drum(job: Dictionary, a: int, b: int) -> void:
	var d: Dictionary = job["d"]
	var buf: PackedFloat32Array = job["buf"]
	var n: int = job["n"]
	var f0: float = d["f0"]
	var f1: float = d["f1"]
	var ptau: float = maxf(0.0005, float(d["ptau"])) * SR
	var kt: float = exp(-1.0 / maxf(1.0, float(d["ttau"]) * SR))
	var kn: float = exp(-1.0 / maxf(1.0, float(d["ntau"]) * SR))
	var tl: float = d["tl"]
	var nl: float = d["nl"]
	var nmode: int = d["nmode"]
	var nq: float = d["nq"]
	var drive: float = d["drive"]
	var metal: float = d["metal"]
	var claps: int = d["claps"]
	var gain: float = d["gain"]
	var att: int = int(float(d["attack"]) * SR)
	var crackle: float = d["crackle"]
	var nfc0: float = d["nfc"]
	var nfc1: float = d["nfc_end"]
	var et: float = pow(kt, float(a))
	var en: float = pow(kn, float(a))
	var pt: float = job["pt"]
	var low: float = job["low"]
	var band: float = job["band"]
	var ns: int = job["noise"]
	var mph: PackedFloat32Array = job["mph"]
	var m0: float = mph[0]
	var m1: float = mph[1]
	var m2: float = mph[2]
	var m3: float = mph[3]
	var lut := _sine
	var i := a
	while i < b:
		var cb: int = mini(i + 32, b)
		var fcn: float = nfc0
		if nfc1 > 0.0:
			fcn = nfc0 + (nfc1 - nfc0) * (float(i) / float(n))
		var fn: float = 2.0 * sin(PI * minf(fcn, SR * 0.2) / SR)
		var hz: float = f1 + (f0 - f1) * exp(-float(i) / ptau)
		var inc: float = hz / SR
		for j in range(i, cb):
			var y: float = 0.0
			if tl > 0.0:
				y += lut[int(pt * LUT_SIZE) & LUT_MASK] * et * tl
				pt += inc
				if pt >= 1.0:
					pt -= 1.0
				et *= kt
			if nl > 0.0:
				ns = (ns * 1103515245 + 12345) & 0x7FFFFFFF
				var nz: float = float(ns) / 1073741824.0 - 1.0
				if metal > 0.0:
					m0 += 0.0921
					m1 += 0.1307
					m2 += 0.1693
					m3 += 0.2311
					if m0 >= 1.0:
						m0 -= 1.0
					if m1 >= 1.0:
						m1 -= 1.0
					if m2 >= 1.0:
						m2 -= 1.0
					if m3 >= 1.0:
						m3 -= 1.0
					var sq: float = (1.0 if m0 < 0.5 else -1.0) + (1.0 if m1 < 0.5 else -1.0) + (1.0 if m2 < 0.5 else -1.0) + (1.0 if m3 < 0.5 else -1.0)
					nz = nz * (1.0 - metal) + sq * 0.25 * metal
				low += fn * band
				var high: float = nz - low - nq * band
				band += fn * high
				var filt: float = band
				if nmode == 2:
					filt = high
				var ne: float = en
				if claps > 0:
					var ms: float = float(j) / SR
					if ms < 0.03:
						ne = exp(-fmod(ms, 0.01) / 0.003)
					else:
						ne = en * 0.9
				if att > 0 and j < att:
					ne *= float(j) / float(att)
				if crackle > 0.0:
					filt *= 0.5
					if (ns & 0x3FFF) == 7:
						filt += (float((ns >> 14) & 0xFF) / 128.0 - 1.0) * 6.0
				y += filt * ne * nl
				en *= kn
			if drive > 1.05:
				y = y * drive
				y = y / (1.0 + absf(y))
			if j > n - 128:
				y *= float(n - j) / 128.0
			buf[j] = y * gain
		i = cb
	job["pt"] = pt
	job["low"] = low
	job["band"] = band
	job["noise"] = ns
	mph[0] = m0
	mph[1] = m1
	mph[2] = m2
	mph[3] = m3
	job["mph"] = mph
