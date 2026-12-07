extends Control
## Visual check of the shared kit (buttons, panels, toasts). Used only for capture.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeButton := preload("res://ui/frontend/FeButton.gd")
const Toasts := preload("res://ui/frontend/Toasts.gd")

var _toasts: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = FeStyle.theme()
	var bg := ColorRect.new()
	bg.color = Color("#15140f")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := PanelContainer.new()
	panel.position = Vector2(120, 120)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	panel.add_child(v)
	v.add_child(FeStyle.kicker("Shared kit"))
	v.add_child(FeStyle.heading("Boiler Down", 72, FeStyle.GOLD))
	for st in [&"primary", &"secondary", &"danger", &"ghost"]:
		var b: Button = FeButton.new()
		b.setup(String(st) + " button", st)
		v.add_child(b)
	var hovered: Button = FeButton.new()
	hovered.setup("hovered secondary", &"secondary")
	v.add_child(hovered)
	var dis: Button = FeButton.new()
	dis.setup("disabled", &"primary")
	dis.disabled = true
	v.add_child(dis)
	for t in ["Play", "Settings", "Quit"]:
		var m: Button = FeButton.new()
		m.sublabel = "witty sublabel here"
		m.setup(t, &"menu", 64)
		v.add_child(m)
	var le := LineEdit.new()
	le.placeholder_text = "192.168.1.23"
	v.add_child(le)
	_toasts = Toasts.new()
	_toasts.bind_net = false
	add_child(_toasts)
	await get_tree().process_frame
	hovered._set_h(1.0)
	v.get_child(v.get_child_count() - 2)._set_h(1.0)
	_toasts.show_toast("Bob left the squad", &"warn")
	_toasts.show_toast("Copied 192.168.1.23:24565", &"ok")
	_toasts.show_toast("Host disconnected", &"error")
