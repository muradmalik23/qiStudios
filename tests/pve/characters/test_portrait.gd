extends SceneTree
## Headless test: OperatorPortrait (lobby card portrait) API + cost rules (Characters integration worker).
## Checks setup/set_state/set_live -> SubViewport update mode, transparent bg, MSAA <= 2x, own world,
## empty state hides + disables, operator built with the variant/weapon when OperatorCharacter exists.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/characters/test_portrait.gd

const PORTRAIT_PATH := "res://entities/characters/OperatorPortrait.gd"
const OPERATOR_PATH := "res://entities/characters/OperatorCharacter.gd"

var _fails := 0
var _passes := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scr := load(PORTRAIT_PATH) as Script
	_check(scr != null, "OperatorPortrait.gd loads")
	if scr == null:
		_finish()
		return
	var host := Control.new()
	host.size = Vector2(320, 360)
	root.add_child(host)
	var pt: Control = scr.new()
	_check(pt is SubViewportContainer, "portrait extends SubViewportContainer")
	pt.size = Vector2(240, 300)
	host.add_child(pt)
	var vp: SubViewport = pt.call(&"get_sub_viewport")
	_check(vp != null and vp.get_parent() == pt, "SubViewport child exists")
	_check(vp.transparent_bg, "transparent background")
	_check(vp.own_world_3d, "own World3D (isolated lighting)")
	_check(int(vp.msaa_3d) <= int(Viewport.MSAA_2X), "MSAA <= 2x (%d)" % int(vp.msaa_3d))
	_check(pt.mouse_filter == Control.MOUSE_FILTER_IGNORE, "portrait ignores mouse (card stays clickable)")
	_check(pt.call(&"get_camera") is Camera3D, "camera present")
	var lights := vp.find_children("*", "Light3D", true, false)
	_check(lights.size() >= 3, "3-point+rim light rig (%d lights)" % lights.size())
	var shadowed := 0
	for l in lights:
		if (l as Light3D).shadow_enabled:
			shadowed += 1
	_check(shadowed == 0, "no shadow-casting lights (cost)")

	pt.call(&"setup", 2, Color(0.2, 0.6, 1.0), "Tester", {})
	await process_frame
	var have_op := ResourceLoader.exists(OPERATOR_PATH)
	if have_op:
		_check(bool(pt.call(&"is_operator_ready")), "operator built after setup")
		var op: Node3D = pt.call(&"get_operator")
		_check(op != null and op.find_children("*", "Skeleton3D", true, false).size() > 0, "operator has a skeleton")
		_check(op != null and op.find_children("*", "GeometryInstance3D", true, false).size() > 0, "operator has geometry")
		_check(vp.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE, "idle + live + visible -> UPDATE_WHEN_VISIBLE")
	else:
		print("INFO: OperatorCharacter.gd absent - operator checks skipped")
		_check(not bool(pt.call(&"is_operator_ready")), "no operator -> not ready (card keeps 2D bust)")
		_check(vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "no operator -> viewport disabled")

	pt.call(&"set_state", &"ready")
	_check(StringName(pt.get("state")) == &"ready", "set_state(ready)")
	pt.call(&"set_state", &"bogus")
	_check(StringName(pt.get("state")) == &"idle", "unknown state falls back to idle")
	pt.call(&"set_state", &"empty")
	_check(vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "empty -> UPDATE_DISABLED")
	if have_op:
		_check(not (pt.call(&"get_operator") as Node3D).visible, "empty -> operator hidden")
	pt.call(&"set_state", &"host")
	pt.call(&"set_live", false)
	_check(vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and not pt.is_processing(), "set_live(false) -> disabled, no _process")
	pt.call(&"set_live", true)
	if have_op:
		_check(vp.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE, "set_live(true) -> updates again")
	pt.visible = false
	await process_frame
	_check(vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "hidden -> UPDATE_DISABLED")
	pt.visible = true
	await process_frame
	# re-setup with the same variant must not rebuild (per-peer reuse)
	if have_op:
		var op1: Node3D = pt.call(&"get_operator")
		pt.call(&"setup", 2, Color(0.2, 0.6, 1.0), "Tester", {})
		_check(pt.call(&"get_operator") == op1, "same setup reuses the operator node")
		var t0 := Time.get_ticks_usec()
		pt.call(&"setup", 4, Color(1.0, 0.4, 0.2), "Other", {})
		var us := Time.get_ticks_usec() - t0
		print("INFO: variant rebuild %.2f ms" % (float(us) / 1000.0))
		_check(int(pt.get("variant")) == 4, "variant switch applied")
	host.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("RESULT: %d passed / %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
