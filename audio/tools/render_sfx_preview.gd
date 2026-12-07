extends SceneTree
## Renders every SFXPatches patch variant to build/logs/audio/sfx_preview/<id>_v<k>.wav for listening.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://audio/tools/render_sfx_preview.gd
## Optional user args (after `--`): --filter=<substring>  --count=<n>  (n = variants; default = per-patch default)
## Also writes index.txt (id, variant, duration, peak dBFS, bake ms).

const SFX := preload("res://audio/SFXPatches.gd")
const OUT_DIR := "res://build/logs/audio/sfx_preview"


func _initialize() -> void:
	var filter: String = ""
	var count: int = 0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.substr(9)
		elif arg.begins_with("--count="):
			count = int(arg.substr(8))
	var out_abs: String = ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(out_abs)
	var lines: PackedStringArray = ["id\tvariant\tdur_s\tpeak_dbfs\tbake_ms_patch"]
	var files: int = 0
	var errors: int = 0
	var t_all: int = Time.get_ticks_usec()
	for id: StringName in SFX.get_all_patch_ids():
		var sid: String = String(id)
		if filter != "" and sid.find(filter) < 0:
			continue
		var c: int = count if count > 0 else SFX.get_variant_count_default(id)
		var t0: int = Time.get_ticks_usec()
		var streams: Array[AudioStreamWAV] = SFX.get_variant_streams(id, c)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		for k: int in range(streams.size()):
			var wav: AudioStreamWAV = streams[k]
			var path: String = "%s/%s_v%d.wav" % [out_abs, sid, k]
			var err: Error = wav.save_to_wav(path)
			if err != OK:
				errors += 1
				printerr("render_sfx_preview: save failed ", path, " err=", err)
				continue
			files += 1
			var ints: PackedInt32Array = wav.data.to_int32_array()
			var pk: int = 0
			for w: int in ints:
				var l: int = w & 0xFFFF
				var r: int = (w >> 16) & 0xFFFF
				if l >= 32768:
					l -= 65536
				if r >= 32768:
					r -= 65536
				pk = maxi(pk, maxi(absi(l), absi(r)))
			var pk_db: float = 20.0 * log(maxf(float(pk) / 32767.0, 1e-9)) / log(10.0)
			lines.append("%s\t%d\t%.3f\t%.2f\t%.1f" % [sid, k, float(ints.size()) / 44100.0, pk_db, ms])
	var f := FileAccess.open(out_abs + "/index.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()
	print("render_sfx_preview: wrote %d wav files (%d errors) to %s in %.1f s" % [
		files, errors, out_abs, float(Time.get_ticks_usec() - t_all) / 1e6])
	quit(0 if errors == 0 else 1)
