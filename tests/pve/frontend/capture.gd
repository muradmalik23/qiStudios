extends SceneTree
## Front-end screenshot capture (Vulkan, NOT headless). Run under .tools\capture.lock via
## tests/pve/frontend/capture.ps1. User args (after `--`):
##   --scene=res://ui/frontend/FrontEnd.tscn   scene to instance
##   --out=C:/abs/path/shot.png                output PNG
##   --frames=45                               frames to wait before capture (animations settle)
##   --demo=<state>                            if the scene root has `fe_demo(state:String)`, call it
##                                             (lets each screen show fake players / servers / results)
##   --size=1920x1080                          output size. The window is forced windowed to this size
##                                             AFTER autoloads (Settings defaults to borderless
##                                             fullscreen). If the OS refuses, the scene is rendered
##                                             in a SubViewport that emulates canvas_items/expand.

const DESIGN := Vector2(2560, 1440)

var _sz := Vector2i.ZERO


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	var scene_path: String = args.get("scene", "res://ui/frontend/FrontEnd.tscn")
	var out: String = args.get("out", "user://fe_capture.png")
	var frames := int(args.get("frames", "45"))
	var demo: String = args.get("demo", "")
	if args.has("size"):
		var wh: PackedStringArray = str(args["size"]).split("x")
		if wh.size() == 2:
			_sz = Vector2i(int(wh[0]), int(wh[1]))
	_run.call_deferred(scene_path, out, frames, demo)


func _force_window() -> void:
	if _sz == Vector2i.ZERO:
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_sz)
	root.size = _sz


func _run(scene_path: String, out: String, frames: int, demo: String) -> void:
	# let autoloads (Settings) apply their window mode first, then override
	for i in 6:
		await process_frame
	_force_window()
	for i in 4:
		await process_frame
	var use_subvp := _sz != Vector2i.ZERO and DisplayServer.window_get_size() != _sz
	var ps := load(scene_path) as PackedScene
	if ps == null:
		print("FAIL: cannot load ", scene_path)
		quit(1)
		return
	var inst := ps.instantiate()
	var svp: SubViewport = null
	if use_subvp:
		svp = SubViewport.new()
		svp.size = _sz
		var scale := minf(_sz.x / DESIGN.x, _sz.y / DESIGN.y)
		svp.size_2d_override = Vector2i(roundi(_sz.x / scale), roundi(_sz.y / scale))
		svp.size_2d_override_stretch = true
		svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		svp.transparent_bg = false
		root.add_child(svp)
		svp.add_child(inst)
	else:
		root.add_child(inst)
	current_scene = inst
	await process_frame
	if demo != "" and inst.has_method(&"fe_demo"):
		inst.call(&"fe_demo", demo)
	for i in frames:
		await process_frame
	var img: Image = svp.get_texture().get_image() if svp != null else root.get_texture().get_image()
	print("CAPTURE_WINDOW ", DisplayServer.window_get_size(), " subviewport=", use_subvp)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err := img.save_png(out)
	print("CAPTURE %s %dx%d err=%d" % [out, img.get_width(), img.get_height(), err])
	print("PASS: captured" if err == OK else "FAIL: save error")
	quit(0 if err == OK else 1)
