extends SceneTree
## SFX: variant baking for every SFXPatches patch.
## Checks: 4-6 variants per patch, pairwise distinct PCM, no NaN, peak <= 0.95 (and reports -1 dBFS),
## no DC, no edge clicks, loudness consistency, contract weapon coverage, legacy API compatibility,
## determinism. Logs per-patch and total bake time to build/logs/audio/sfx_bake_times.txt.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_sfx_variants.gd

const SFX := preload("res://audio/SFXPatches.gd")

const CONTRACT_WEAPONS: Array[String] = [
	"zucrow_carbine", "coil_nailer_2k1", "cryo_scatter_12", "tesla_arc_rifle", "slide_rule_sidearm",
	"grade_curve_revolver", "train_whistle_cannon", "lorentz_railgun", "tailgate_grill", "drum_mortar",
	"boilermaker_sledge", "unfinished_p_boomerang", "pete_bot_drone", "textbook_grenade", "bluelight_emp",
	"detour_wall",
]
const CONTRACT_OTHER: Array[String] = [
	"wpn_generic_reload", "wpn_generic_equip", "wpn_generic_empty",
	"ui_hover", "ui_confirm", "ui_back", "ui_buy", "ui_deny", "ui_ready",
	"pickup_bb", "pickup_ammo", "pickup_health",
	"revive_tick", "revive_done", "player_downed_sting",
	"enemy_hit_hull", "enemy_hit_shield", "shield_break",
	"explosion_small", "explosion_large", "capture_tick", "capture_complete",
	"boss_roar_generic", "pa_chime", "bell_toll",
]
const CEIL_1DBFS: float = 0.8912509

var _fails: int = 0
var _passes: int = 0
var _quiet_pass: int = 0


func _check(cond: bool, label: String, verbose: bool = true) -> void:
	if cond:
		_passes += 1
		if verbose:
			print("PASS: ", label)
		else:
			_quiet_pass += 1
	else:
		_fails += 1
		print("FAIL: ", label)


## Decode a 16-bit stereo AudioStreamWAV into [L, R] PackedFloat32Arrays.
func _decode(wav: AudioStreamWAV) -> Array:
	var ints: PackedInt32Array = wav.data.to_int32_array()
	var n: int = ints.size()
	var L := PackedFloat32Array()
	var R := PackedFloat32Array()
	L.resize(n)
	R.resize(n)
	for i: int in range(n):
		var w: int = ints[i]
		var l: int = w & 0xFFFF
		var r: int = (w >> 16) & 0xFFFF
		if l >= 32768:
			l -= 65536
		if r >= 32768:
			r -= 65536
		L[i] = float(l) / 32767.0
		R[i] = float(r) / 32767.0
	return [L, R]


func _mono(lr: Array) -> PackedFloat32Array:
	var L: PackedFloat32Array = lr[0]
	var R: PackedFloat32Array = lr[1]
	var m := PackedFloat32Array()
	m.resize(L.size())
	for i: int in range(L.size()):
		m[i] = (L[i] + R[i]) * 0.5
	return m


func _corr(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var n: int = mini(a.size(), b.size())
	var sab: float = 0.0
	var saa: float = 0.0
	var sbb: float = 0.0
	for i: int in range(n):
		var x: float = a[i]
		var y: float = b[i]
		sab += x * y
		saa += x * x
		sbb += y * y
	if saa <= 1e-12 or sbb <= 1e-12:
		return 0.0
	return sab / sqrt(saa * sbb)


func _energy(a: PackedFloat32Array) -> float:
	var e: float = 0.0
	for i: int in range(a.size()):
		e += a[i] * a[i]
	return e


## 5 ms RMS envelope (informational "same envelope shape" metric).
func _env(a: PackedFloat32Array) -> PackedFloat32Array:
	var blk: int = 220
	var out := PackedFloat32Array()
	var i: int = 0
	while i + blk <= a.size():
		var e: float = 0.0
		for j: int in range(i, i + blk):
			e += a[j] * a[j]
		out.append(sqrt(e / float(blk)))
		i += blk
	return out


## Max RMS over 50 ms windows (same loudness proxy as the mastering stage).
func _loud(lr: Array) -> float:
	var L: PackedFloat32Array = lr[0]
	var R: PackedFloat32Array = lr[1]
	var win: int = 2205
	var n: int = L.size()
	var best: float = 0.0
	var i: int = 0
	while i < n:
		var e: float = 0.0
		var cnt: int = 0
		for j: int in range(i, mini(n, i + win)):
			e += (L[j] * L[j] + R[j] * R[j]) * 0.5
			cnt += 1
		if cnt > 0:
			best = maxf(best, e / float(cnt))
		i += win / 2
	return sqrt(best)


func _db(x: float) -> float:
	return 20.0 * log(maxf(x, 1e-9)) / log(10.0)


func _initialize() -> void:
	SFX.clear_cache()
	var t_all: int = Time.get_ticks_usec()

	# --- API presence ---
	var method_names: Dictionary = {}
	for md: Dictionary in (SFX as Script).get_script_method_list():
		method_names[String(md.get("name", ""))] = true
	for m: String in ["get_variant_streams", "has_patch", "get_variant_count_default", "get_all_patch_ids",
			"get_wav_stream", "generate_patch_pcm", "normalize_patch_id", "get_all_canonical_patch_ids",
			"bake_all_wavs", "clear_cache"]:
		_check(method_names.has(m), "API has " + m)

	var ids: Array[StringName] = SFX.get_all_patch_ids()
	print("INFO: get_all_patch_ids() -> ", ids.size(), " patches")
	var id_set: Dictionary = {}
	for id: StringName in ids:
		id_set[String(id)] = true

	# --- Contract coverage ---
	var required: Array[String] = []
	for w: String in CONTRACT_WEAPONS:
		required.append("wpn_%s_fire" % w)
	for w: String in ["tesla_arc_rifle", "train_whistle_cannon", "lorentz_railgun", "boilermaker_sledge"]:
		required.append("wpn_%s_charge" % w)
	required.append("wpn_coil_nailer_2k1_alt_fire")
	required.append_array(CONTRACT_OTHER)
	var missing: Array[String] = []
	for rid: String in required:
		if not (id_set.has(rid) and SFX.has_patch(StringName(rid))):
			missing.append(rid)
	_check(missing.is_empty(), "all %d contract patch ids present + has_patch (missing: %s)" % [required.size(), str(missing)])
	var no_fire: Array[String] = []
	for w: String in CONTRACT_WEAPONS:
		if not SFX.has_patch(StringName("wpn_%s_fire" % w)):
			no_fire.append(w)
	_check(no_fire.is_empty(), "every contract weapon (16) has a fire patch (missing: %s)" % str(no_fire))
	_check(not SFX.has_patch(&"definitely_not_a_patch"), "has_patch false for unknown id")
	var no_dur: Array[String] = []
	for id: StringName in ids:
		if not SFX.NATURAL_DURATIONS_SEC.has(id):
			no_dur.append(String(id))
	_check(no_dur.is_empty(), "NATURAL_DURATIONS_SEC entry for every patch (missing: %s)" % str(no_dur))

	# --- Per-patch variant checks ---
	var bake_lines: PackedStringArray = []
	var total_bake_ms: float = 0.0
	var worst_corr: float = -1.0
	var worst_corr_id: String = ""
	var worst_env_corr: float = -1.0
	var worst_env_id: String = ""
	var worst_peak: float = 0.0
	var worst_peak_id: String = ""
	var worst_loud_dev: float = 0.0
	var worst_loud_id: String = ""
	var count_bad: Array[String] = []
	var distinct_bad: Array[String] = []
	var nan_bad: Array[String] = []
	var peak_bad: Array[String] = []
	var peak_1db_bad: Array[String] = []
	var dc_bad: Array[String] = []
	var edge_bad: Array[String] = []
	var loud_bad: Array[String] = []
	var fmt_bad: Array[String] = []
	var silent_bad: Array[String] = []
	var total_variants: int = 0
	for id: StringName in ids:
		var sid: String = String(id)
		var defc: int = SFX.get_variant_count_default(id)
		var t0: int = Time.get_ticks_usec()
		var streams: Array[AudioStreamWAV] = SFX.get_variant_streams(id, defc)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		total_bake_ms += ms
		var s5: Array[AudioStreamWAV] = SFX.get_variant_streams(id)
		if defc < 4 or defc > 6 or streams.size() < 4 or streams.size() > 6 or s5.size() < 4 or s5.size() > 6:
			count_bad.append("%s(def=%d,got=%d,default_arg=%d)" % [sid, defc, streams.size(), s5.size()])
		total_variants += streams.size()
		var monos: Array = []
		var lens: Array[int] = []
		var energies: Array[float] = []
		var louds: Array[float] = []
		var pk_patch: float = 0.0
		for k: int in range(streams.size()):
			var wav: AudioStreamWAV = streams[k]
			if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS or not wav.stereo or wav.mix_rate != 44100:
				fmt_bad.append("%s#%d" % [sid, k])
				continue
			var lr: Array = _decode(wav)
			var L: PackedFloat32Array = lr[0]
			var R: PackedFloat32Array = lr[1]
			var n: int = L.size()
			var pk: float = 0.0
			var sl: float = 0.0
			var sr: float = 0.0
			for i: int in range(n):
				pk = maxf(pk, maxf(absf(L[i]), absf(R[i])))
				sl += L[i]
				sr += R[i]
			pk_patch = maxf(pk_patch, pk)
			if pk > 0.95:
				peak_bad.append("%s#%d=%.3f" % [sid, k, pk])
			if pk > CEIL_1DBFS + 0.0005:
				peak_1db_bad.append("%s#%d=%.4f" % [sid, k, pk])
			if pk < 0.05:
				silent_bad.append("%s#%d=%.3f" % [sid, k, pk])
			if n > 0 and (absf(sl / n) > 0.01 or absf(sr / n) > 0.01):
				dc_bad.append("%s#%d(%.4f,%.4f)" % [sid, k, sl / n, sr / n])
			if n > 0 and (absf(L[0]) > 0.02 or absf(R[0]) > 0.02 or absf(L[n - 1]) > 0.02 or absf(R[n - 1]) > 0.02):
				edge_bad.append("%s#%d" % [sid, k])
			var mono: PackedFloat32Array = _mono(lr)
			monos.append(mono)
			lens.append(n)
			energies.append(_energy(mono))
			louds.append(_loud(lr))
		# float PCM NaN check (variant 0 via generate_patch_pcm + one variant via get_variant_pcm)
		var has_nan: bool = false
		for pcm: PackedVector2Array in [SFX.generate_patch_pcm(id), SFX.get_variant_pcm(id, 2)]:
			for fr: Vector2 in pcm:
				if is_nan(fr.x) or is_nan(fr.y) or is_inf(fr.x) or is_inf(fr.y):
					has_nan = true
					break
		if has_nan:
			nan_bad.append(sid)
		# pairwise distinctness
		var pmax: float = -1.0
		var emax: float = -1.0
		var envs: Array = []
		for m: PackedFloat32Array in monos:
			envs.append(_env(m))
		for a: int in range(monos.size()):
			for b: int in range(a + 1, monos.size()):
				var c: float = _corr(monos[a], monos[b])
				var ec: float = _corr(envs[a], envs[b])
				var len_diff: float = absf(float(lens[a] - lens[b])) / float(maxi(lens[a], lens[b]))
				var e_db: float = absf(10.0 * log(maxf(energies[a], 1e-12) / maxf(energies[b], 1e-12)) / log(10.0))
				pmax = maxf(pmax, c)
				emax = maxf(emax, ec)
				if not (c < 0.98 or len_diff > 0.05 or e_db > 1.0):
					distinct_bad.append("%s(%d,%d corr=%.3f)" % [sid, a, b, c])
		if pmax > worst_corr:
			worst_corr = pmax
			worst_corr_id = sid
		if emax > worst_env_corr:
			worst_env_corr = emax
			worst_env_id = sid
		if pk_patch > worst_peak:
			worst_peak = pk_patch
			worst_peak_id = sid
		# loudness consistency vs variant 0
		var ldev: float = 0.0
		for k: int in range(1, louds.size()):
			ldev = maxf(ldev, absf(_db(louds[k]) - _db(louds[0])))
		if ldev > worst_loud_dev:
			worst_loud_dev = ldev
			worst_loud_id = sid
		if ldev > 2.0:
			loud_bad.append("%s(%.2f dB)" % [sid, ldev])
		var dur_s: float = float(lens[0]) / 44100.0 if lens.size() > 0 else 0.0
		bake_lines.append("%-44s variants=%d  bake_ms=%8.2f  dur0=%.3fs  peak=%.3f  max_corr=%.3f  env_corr=%.3f  loud_dev=%.2fdB" % [
			sid, streams.size(), ms, dur_s, pk_patch, pmax, emax, ldev])

	_check(count_bad.is_empty(), "every patch: default count and get_variant_streams return 4-6 (bad: %s)" % str(count_bad))
	_check(fmt_bad.is_empty(), "every variant is 16-bit stereo 44.1 kHz (bad: %s)" % str(fmt_bad))
	_check(distinct_bad.is_empty(), "variants pairwise distinct: corr<0.98 or len>5%% or energy>1 dB (bad: %s)" % str(distinct_bad))
	print("INFO: worst pairwise zero-lag correlation %.3f (%s); worst 5 ms envelope correlation %.3f (%s)" % [
		worst_corr, worst_corr_id, worst_env_corr, worst_env_id])
	_check(nan_bad.is_empty(), "no NaN/Inf in float PCM (bad: %s)" % str(nan_bad))
	_check(peak_bad.is_empty(), "peak <= 0.95 on every variant (bad: %s)" % str(peak_bad))
	_check(peak_1db_bad.is_empty(), "peak <= -1 dBFS on every variant (worst %.4f = %.2f dBFS, %s; bad: %s)" % [
		worst_peak, _db(worst_peak), worst_peak_id, str(peak_1db_bad)])
	_check(silent_bad.is_empty(), "no silent variants (peak >= 0.05) (bad: %s)" % str(silent_bad))
	_check(dc_bad.is_empty(), "no DC offset (|mean| < 0.01) (bad: %s)" % str(dc_bad))
	_check(edge_bad.is_empty(), "first/last sample |x| < 0.02 (no edge clicks) (bad: %s)" % str(edge_bad))
	_check(loud_bad.is_empty(), "variant loudness within 2 dB of variant 0 (worst %.2f dB, %s; bad: %s)" % [
		worst_loud_dev, worst_loud_id, str(loud_bad)])

	# --- Backward compatibility ---
	var w0: AudioStreamWAV = SFX.get_wav_stream(&"wpn_zucrow_carbine_fire")
	_check(w0 == SFX.get_variant_streams(&"wpn_zucrow_carbine_fire", 4)[0], "get_wav_stream returns variant 0 (same object)")
	var legacy_w: AudioStreamWAV = SFX.get_wav_stream(&"lorentz_railgun")
	_check(legacy_w != null and legacy_w.data.size() > 0, "legacy get_wav_stream(lorentz_railgun) works")
	_check(SFX.generate_patch_pcm(&"lorentz_railgun", 4096).size() == 4096, "generate_patch_pcm(lorentz_railgun, 4096).size() == 4096")
	var legacy_n: int = SFX.generate_patch_pcm(&"zucrow_carbine").size()
	_check(legacy_n == maxi(2048, int(round(0.20 * 44100.0))), "legacy generate_patch_pcm frame count unchanged (%d)" % legacy_n)
	_check(SFX.generate_patch_pcm(&"wpn_lorentz_railgun_fire", 2048).size() == 2048, "BOILER generate_patch_pcm honours frame_count")
	var baked: Dictionary = SFX.bake_all_wavs()
	_check(baked.size() == SFX.get_all_canonical_patch_ids().size(), "bake_all_wavs still bakes the %d legacy ids" % baked.size())
	_check(SFX.normalize_patch_id(&"WPN_DRUM_MORTAR_FIRE") == &"wpn_drum_mortar_fire", "normalize_patch_id lowercases BOILER ids")
	var unk: Array[AudioStreamWAV] = SFX.get_variant_streams(&"nope_unknown", 4)
	_check(unk.size() == 4 and unk[0] != null, "unknown id still returns fallback variants")

	# --- Determinism ---
	var before: PackedByteArray = SFX.get_variant_streams(&"wpn_coil_nailer_2k1_fire", 6)[4].data
	var before_bell: PackedByteArray = SFX.get_variant_streams(&"bell_toll", 4)[3].data
	SFX.clear_cache()
	var after: PackedByteArray = SFX.get_variant_streams(&"wpn_coil_nailer_2k1_fire", 6)[4].data
	var after_bell: PackedByteArray = SFX.get_variant_streams(&"bell_toll", 4)[3].data
	_check(before == after and before_bell == after_bell, "variants deterministic across clear_cache")
	var pre: PackedByteArray = SFX.get_variant_streams(&"ui_buy", 2)[1].data
	SFX.clear_cache()
	SFX.get_variant_streams(&"ui_buy", 6)
	_check(SFX.get_variant_streams(&"ui_buy", 6)[1].data == pre, "smaller counts are a prefix of larger counts")

	# --- Threaded prewarm (optional API) ---
	var sync_data: PackedByteArray = SFX.get_variant_streams(&"wpn_tesla_arc_rifle_fire", 6)[5].data
	SFX.clear_cache()
	var pw_ids: Array = [&"wpn_tesla_arc_rifle_fire", &"bell_toll", &"explosion_large", &"wpn_drum_mortar_fire",
		&"ui_confirm", &"zucrow_carbine"]
	var t_pw: int = Time.get_ticks_usec()
	var started: bool = SFX.prewarm_async(pw_ids, true)
	# Main thread keeps baking concurrently to exercise the mutex.
	SFX.get_variant_streams(&"wpn_drum_mortar_fire", 6)
	var done: bool = SFX.is_prewarm_done(true)
	var pw_ms: float = float(Time.get_ticks_usec() - t_pw) / 1000.0
	var st: Dictionary = SFX.get_bake_stats()
	_check(started and done and int(st["patches"]) >= pw_ids.size(), "prewarm_async bakes on WorkerThreadPool (%d patches in %.0f ms wall)" % [int(st["patches"]), pw_ms])
	_check(SFX.get_variant_streams(&"wpn_tesla_arc_rifle_fire", 6)[5].data == sync_data, "threaded bake output identical to synchronous bake")

	# --- Bake timing log ---
	var stats: Dictionary = SFX.get_bake_stats()
	var hdr: String = "SFX bake times (Godot %s, headless)\npatches=%d variants=%d total_bake_ms=%.1f (measured around get_variant_streams)\n" % [
		Engine.get_version_info().string, ids.size(), total_variants, total_bake_ms]
	var path: String = ProjectSettings.globalize_path("res://build/logs/audio")
	DirAccess.make_dir_recursive_absolute(path)
	var f := FileAccess.open(path + "/sfx_bake_times.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(hdr + "\n".join(bake_lines) + "\n")
		f.close()
	for line: String in bake_lines:
		print("BAKE: ", line)
	print("INFO: total bake %.1f ms for %d patches / %d variants (avg %.2f ms per variant); test wall %.1f s" % [
		total_bake_ms, ids.size(), total_variants, total_bake_ms / maxf(float(total_variants), 1.0),
		float(Time.get_ticks_usec() - t_all) / 1e6])
	_check(total_bake_ms > 0.0 and stats.has("total_ms"), "bake time logged (build/logs/audio/sfx_bake_times.txt)")

	print("RESULT: %d passed (%d quiet), %d failed" % [_passes, _quiet_pass, _fails])
	quit(0 if _fails == 0 else 1)
