extends SceneTree
## SYNTH: AudioSynthesizer is a low-level backend only.
## A fresh instance must create no music player / generator / sequencer, start no processing, forward no
## music request and play nothing over >= 2 s of real frames. The already-running autoload is checked too.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_synth_no_autostart.gd

const SYNTH_PATH: String = "res://autoload/AudioSynthesizer.gd"
const WAIT_MS: int = 2000

var _fails: int = 0
var _passes: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _collect(node: Node, out: Array[Node]) -> void:
	for c: Node in node.get_children():
		out.append(c)
		_collect(c, out)


func _script_path(n: Node) -> String:
	var s: Script = n.get_script() as Script
	return s.resource_path if s != null else ""


## Returns a list of human-readable problems found under `host` (music players, generators, sequencers,
## anything playing).
func _audit_subtree(host: Node) -> Array[String]:
	var problems: Array[String] = []
	var nodes: Array[Node] = []
	_collect(host, nodes)
	for n: Node in nodes:
		var sp: String = _script_path(n)
		if sp.contains("SynthwaveSequencer") or String(n.name).contains("Synthwave") or String(n.name).contains("Music"):
			problems.append("music node %s (%s)" % [n.get_path(), sp])
		var stream: AudioStream = null
		var playing: bool = false
		var bus: StringName = &""
		if n is AudioStreamPlayer:
			stream = (n as AudioStreamPlayer).stream
			playing = (n as AudioStreamPlayer).playing
			bus = (n as AudioStreamPlayer).bus
		elif n is AudioStreamPlayer3D:
			stream = (n as AudioStreamPlayer3D).stream
			playing = (n as AudioStreamPlayer3D).playing
			bus = (n as AudioStreamPlayer3D).bus
		elif n is AudioStreamPlayer2D:
			stream = (n as AudioStreamPlayer2D).stream
			playing = (n as AudioStreamPlayer2D).playing
			bus = (n as AudioStreamPlayer2D).bus
		else:
			continue
		if stream is AudioStreamGenerator:
			problems.append("generator player %s" % n.get_path())
		if playing:
			problems.append("playing %s" % n.get_path())
		if bus == &"Music" or bus == &"Music_Synthwave":
			problems.append("player on music bus %s" % n.get_path())
	return problems


func _run() -> void:
	var script: GDScript = load(SYNTH_PATH) as GDScript
	_check(script != null, "AudioSynthesizer.gd loads")
	if script == null:
		quit(1)
		return

	# Static guard: the backend must not reference the sequencer for runtime playback.
	var src: String = script.source_code
	_check(not src.contains("SynthwaveSequencerScript.new()") and not src.contains("_sequencer"), "source has no runtime SynthwaveSequencer member")

	var inst: Node = script.new()
	inst.name = "TestSynthNoAutostart"
	# Isolate from the director so nothing forwarded could be mistaken for local playback.
	inst.set(&"forward_to_director", false)
	root.add_child(inst)

	_check(inst.get_child_count() == 0, "no children created in _ready (got %d)" % inst.get_child_count())
	_check(not inst.is_processing(), "instance is not processing after _ready")

	var start_ms: int = Time.get_ticks_msec()
	var frames: int = 0
	while Time.get_ticks_msec() - start_ms < WAIT_MS:
		await process_frame
		frames += 1
	print("INFO: waited %d ms over %d frames" % [Time.get_ticks_msec() - start_ms, frames])
	_check(frames >= 10, "ran real frames (%d)" % frames)

	_check(inst.get_child_count() == 0, "still no children after 2 s (got %d)" % inst.get_child_count())
	var problems: Array[String] = _audit_subtree(inst)
	_check(problems.is_empty(), "fresh instance: no music player/generator/sequencer, nothing playing %s" % str(problems))
	_check(not inst.is_processing(), "instance still not processing after 2 s")

	var stats: Dictionary = inst.call(&"get_forward_stats")
	_check(int(stats.get("local_sfx", -1)) == 0 and int(stats.get("local_voice", -1)) == 0, "no local playback happened %s" % str(stats))
	_check(int(stats.get("forwarded_music", -1)) == 0 and int(stats.get("forwarded_sfx", -1)) == 0 and int(stats.get("forwarded_voice", -1)) == 0, "no forwarded request either (no music autostart)")
	_check(is_zero_approx(float(inst.call(&"get_music_duck_db"))), "get_music_duck_db() == 0")
	_check(inst.get(&"is_music_ducked") == false, "is_music_ducked is false")
	_check(int(inst.get(&"current_music_intensity")) == 0, "current_music_intensity stays 0")

	# duck/unduck are no-ops now.
	inst.call(&"duck_music", -12.0, 0.1)
	await process_frame
	_check(is_zero_approx(float(inst.call(&"get_music_duck_db"))) and inst.get(&"is_music_ducked") == false, "duck_music() is a no-op")
	inst.call(&"unduck_music", 0.1)
	_check(inst.get_child_count() == 0, "duck/unduck created nothing")

	# set_music_intensity with no director: must not create any local music.
	inst.call(&"set_music_intensity", 5)
	inst.call(&"set_heat_intensity", 5)
	for i: int in 5:
		await process_frame
	var problems2: Array[String] = _audit_subtree(inst)
	_check(problems2.is_empty() and inst.get_child_count() == 0, "set_music_intensity/set_heat_intensity without director create no local music %s" % str(problems2))

	# Offline buffers still work (preview/test API kept) without adding nodes.
	var buf: PackedVector2Array = inst.call(&"generate_test_buffer", &"vocoder", 512)
	_check(buf.size() == 512, "generate_test_buffer(vocoder) still renders offline (%d frames)" % buf.size())
	if FileAccess.file_exists("res://audio/SynthwaveSequencer.gd"):
		var mbuf: PackedVector2Array = inst.call(&"generate_test_buffer", &"synthwave", 256)
		_check(mbuf.size() == 256, "generate_test_buffer(synthwave) renders offline via legacy sequencer (%d)" % mbuf.size())
	_check(inst.get_child_count() == 0, "offline render added no nodes")

	# The real autoload (already running in this process) must also be clean.
	var auto: Node = root.get_node_or_null(^"AudioSynthesizer")
	_check(auto != null, "AudioSynthesizer autoload present")
	if auto != null:
		var p3: Array[String] = _audit_subtree(auto)
		_check(p3.is_empty(), "autoload: no music player/generator/sequencer, nothing playing %s" % str(p3))
		_check(not auto.is_processing(), "autoload not processing")

	root.remove_child(inst)
	inst.free()
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
