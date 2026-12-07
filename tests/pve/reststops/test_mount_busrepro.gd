extends SceneTree
## Repro (no rest-stop code at all): emit EventBus.rest_stop_state_changed like stop transitions, then quit.
## Shows whether the exit crash 0xC0000005 lives in the bus listeners (audio EventRouter music/barks/announce, Match...).
## RESTSTOPS_BISECT flags: waitframes (30 frames before quit), drop_audio / drop_match / drop_other (disconnect listeners).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var eb: Node = root.get_node_or_null("EventBus")
	if eb == null or not eb.has_signal(&"rest_stop_state_changed"):
		print("FAIL: no EventBus.rest_stop_state_changed")
		print("RESULT: FAIL (1 failures)")
		quit(1)
		return
	var bis: PackedStringArray = OS.get_environment("RESTSTOPS_BISECT").split(",")
	for c: Dictionary in eb.get_signal_connection_list(&"rest_stop_state_changed"):
		var cb: Callable = c["callable"]
		var o: Object = cb.get_object()
		var path: String = ""
		if o != null and o.get_script() != null:
			path = (o.get_script() as Script).resource_path
		var is_audio: bool = path.contains("audio")
		var is_match: bool = path.contains("Match") or path.contains("match/")
		print("INFO: listener %s.%s" % [path, cb.get_method()])
		if (bis.has("drop_audio") and is_audio) or (bis.has("drop_match") and is_match) \
				or (bis.has("drop_other") and not is_audio and not is_match):
			eb.disconnect(&"rest_stop_state_changed", cb)
			print("INFO: dropped ", path)
	for i: int in 23:
		var sid := StringName("stop%d" % i)
		for st: StringName in [&"open", &"raided", &"occupied", &"capturing", &"open"]:
			eb.emit_signal(&"rest_stop_state_changed", sid, st)
	if bis.has("waitframes"):
		for i: int in 30:
			await process_frame
	print("PASS: emitted rest_stop_state_changed x115")
	print("RESULT: PASS (0 failures)")
	quit(0)
