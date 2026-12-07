extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Host freed while a VIDEO Keep/Revert countdown is pending.


func run_tests() -> void:
	test_name = "review_hostfree"
	var p: String = temp_path("hf")
	use_temp_config("hf")
	S.call("save_now")
	var host := Control.new()
	root.add_child(host)
	var m: Control = S.open_menu(host)
	await wait_frames(3)
	m.call("open_tab", &"video")
	await wait_frames(3)
	var vt: Control = m.call("get_tab_node", &"video")
	var before: String = str(S.get_value("video", "window_mode"))
	var target: String = "windowed" if before != "windowed" else "borderless"
	vt.call("stage_value", "window_mode", target)
	check(bool(vt.call("apply_display")), "apply_display started countdown")
	host.free()
	await wait_frames(3)
	check(not S.is_menu_open(), "menu gone with host")
	check_eq(str(S.get_value("video", "window_mode")), before, "unconfirmed display reverted when host freed mid-countdown")
	var cfg := read_cfg(p)
	var on_disk: String = str(cfg.get_value("video", "window_mode", "<absent>")) if cfg != null else "<no file>"
	info("on-disk window_mode after host free: %s (before=%s, unconfirmed=%s)" % [on_disk, before, target])
	check(on_disk != target, "unconfirmed display mode NOT persisted to disk")
