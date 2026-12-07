extends SceneTree
## Renders CutsceneOverlay (letterbox + PA subtitle + BOILER DOWN title card) over a busy dummy
## background at fixed animation times and saves PNGs. Needs a real renderer (not --headless).
## Run via test_overlay_capture.ps1 (holds .tools\capture.lock). Without --out=... it is a no-op
## so run_all / headless sweeps skip it.

const OVERLAY_PATH := "res://ui/CutsceneOverlay.gd"
const TIMES := [0.08, 0.2, 0.4, 1.2, 2.2]

var _out := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	_run.call_deferred()


func _run() -> void:
	if _out == "":
		print("INFO: test_overlay_capture needs --out=<dir> and a renderer; nothing to do")
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	# Dummy background: warm sky gradient, a tall orange tower, an orange fence band.
	var bg := CanvasLayer.new()
	bg.layer = 0
	root.add_child(bg)
	var vs := root.get_visible_rect().size
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.78, 0.68, 0.74), Color(0.93, 0.76, 0.62), Color(0.55, 0.45, 0.45)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var sky := TextureRect.new()
	sky.texture = gt
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.size = vs
	bg.add_child(sky)
	for spec in [
		[Rect2(vs.x * 0.42, 0, vs.x * 0.09, vs.y), Color(0.42, 0.22, 0.18)],
		[Rect2(vs.x * 0.51, 0, vs.x * 0.09, vs.y), Color(0.85, 0.40, 0.25)],
		[Rect2(0, vs.y * 0.47, vs.x * 0.36, vs.y * 0.24), Color(0.92, 0.40, 0.13)],
		[Rect2(vs.x * 0.33, vs.y * 0.45, vs.x * 0.08, vs.y * 0.45), Color(0.18, 0.32, 0.25)],
		[Rect2(vs.x * 0.7, vs.y * 0.52, vs.x * 0.06, vs.y * 0.06), Color(0.2, 0.17, 0.15)],
	]:
		var r := ColorRect.new()
		r.position = (spec[0] as Rect2).position
		r.size = (spec[0] as Rect2).size
		r.color = spec[1]
		bg.add_child(r)

	var ov: CanvasLayer = load(OVERLAY_PATH).new()
	root.add_child(ov)
	ov.set_process(false)
	ov.show_letterbox(true, 0.01)
	ov.advance(0.5)
	ov.show_subtitle("AURELIUS PA", "Attention. Four... unenrolled entities detected.", 0.0)
	ov.advance(0.5)
	ov.show_title_card("BOILER DOWN", "Take back campus.", 2.4)
	var t := 0.0
	for target in TIMES:
		ov.advance(float(target) - t)
		t = float(target)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path := "%s/overlay_title_t%03d.png" % [_out, int(round(t * 100.0))]
		img.save_png(path)
		print("CAPTURE: t=%.2f alpha=%.3f title=%s sub=%s -> %s" % [t, ov.get_title_alpha(), ov.get_title_rect(), ov.get_subtitle_rect(), path])
	quit(0)
