extends SceneTree
## Diagnostic: after mounting + freeing World, are the storefront static caches really empty?
const Mount := preload("res://gameplay/mounts/reststop_mount.gd")
const BF := preload("res://gameplay/reststops/storefronts/BrandFront.gd")
const DC := preload("res://gameplay/reststops/storefronts/DiningCourtFront.gd")
const HF := preload("res://gameplay/reststops/storefronts/HfsRetailFront.gd")
const SK := preload("res://gameplay/reststops/storefronts/StorefrontKit.gd")

var fails: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _report(tag: String) -> void:
	print("%s: BF.prims=%d BF.font=%d DC.fonts=%d DC.vc=%d DC.unit=%s HF.mesh=%d HF.font=%d SK.mat=%d objs=%d res=%d" % [
		tag, BF._prims.size(), BF._font_cache.size(), DC._fonts.size(), DC._vc_mats.size(), str(DC._unit_box),
		HF._mesh_cache.size(), HF._font_cache.size(), SK._mat_cache.size(),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))])


func _run() -> void:
	_report("before")
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var sys: Node = Mount.mount(world)
	sys.process_mode = Node.PROCESS_MODE_DISABLED
	_report("mounted")
	var bis: PackedStringArray = OS.get_environment("RESTSTOPS_BISECT").split(",")
	var eb: Node = root.get_node_or_null("EventBus")
	if eb != null:
		for sig: StringName in [&"rest_stop_state_changed", &"bark", &"announcer_line"]:
			if not eb.has_signal(sig):
				continue
			for c: Dictionary in eb.get_signal_connection_list(sig):
				var cb: Callable = c["callable"]
				var o: Object = cb.get_object()
				var path: String = (o.get_script() as Script).resource_path if o != null and o.get_script() != null else ""
				var is_audio: bool = path.contains("audio")
				if (bis.has("drop_audio") and is_audio) or (bis.has("drop_match") and path.contains("Match")):
					eb.disconnect(sig, cb)
					print("INFO: dropped %s -> %s" % [sig, path])
	for ev: Array in [["eopen", &"open"], ["eraid", &"raided"], ["ecap", &"capturing"], ["eclosed", &"closed"]]:
		if bis.has(ev[0]) and eb != null:
			for s: Node in sys.call(&"get_stops"):
				if ev[0] == "eclosed":
					eb.emit_signal(&"rest_stop_state_changed", StringName(str(s.get("stop_id"))), &"open")
				eb.emit_signal(&"rest_stop_state_changed", StringName(str(s.get("stop_id"))), ev[1])
	var ad: Node = root.get_node_or_null("AudioDirector")
	if ad != null and bis.has("mmusic"):
		ad.call(&"set_music_state", &"rest_stop")
	if ad != null and bis.has("mbark"):
		for i: int in 5:
			print("INFO: bark -> ", ad.call(&"bark", &"reaction_rest_stop_arrival", &"", null, {"stop": "Ford Dining Court"}))
	if bis.has("dstate"):
		for s: Node in sys.call(&"get_stops"):
			for st: StringName in [&"open", &"raided", &"occupied", &"capturing", &"open"]:
				s.call(&"host_set_state", st)
	if bis.has("dtick"):
		var hd: Node = sys.get_node_or_null("HungerDirector")
		if hd != null:
			hd.call(&"host_tick", 300.0)
			hd.call(&"host_tick", 50.0)
	var bfs: Script = load("res://gameplay/reststops/storefronts/BrandFront.gd")
	var names: PackedStringArray = []
	for p: Dictionary in bfs.get_script_property_list():
		names.append(str(p.get("name", "")))
	print("INFO: BF script property list: ", ", ".join(names))
	print("INFO: BF.get(_font_cache) type = ", typeof(bfs.get(&"_font_cache")))
	world.free()
	_report("freed")
	var leftover: bool = BF._font_cache.size() + DC._fonts.size() + HF._font_cache.size() + SK._mat_cache.size() + BF._prims.size() + HF._mesh_cache.size() + DC._vc_mats.size() > 0
	if leftover:
		fails += 1
		print("FAIL: static caches still populated after World free")
	else:
		print("PASS: static caches cleared")
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
