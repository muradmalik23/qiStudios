extends Control
## Toast stack (top-center). Shared by FrontEnd, Lobby and the in-match overlay.
##   const Toasts := preload("res://ui/frontend/Toasts.gd")
##   var t: Control = Toasts.new(); add_child(t)      # full-rect, ignores mouse
##   t.show_toast("Bob left the squad", &"warn")
## kinds: &"info" (gold), &"warn" (amber), &"error" (red), &"ok" (green)
## When `bind_net` is true (default) it also listens to Net.toast / peer_joined / peer_left,
## and pops Net.pop_pending_toast() once on ready (e.g. "Host disconnected" after a scene change).

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")

@export var bind_net: bool = true
@export var life_sec: float = 4.0
@export var max_toasts: int = 4
@export var top_margin: float = 96.0

var _stack: VBoxContainer
var _last_text: String = ""
var _last_t: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stack = VBoxContainer.new()
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_theme_constant_override("separation", 10)
	_stack.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stack.position.y = top_margin
	_stack.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_stack)
	if bind_net:
		var n := FeApi.net()
		FeApi.connect_safe(n, &"toast", _on_net_toast)
		var pending := FeApi.pop_pending_toast()
		if not pending.is_empty() and str(pending.get("text", "")) != "":
			show_toast.call_deferred(str(pending["text"]), StringName(str(pending.get("kind", "warn"))))


func _exit_tree() -> void:
	FeApi.disconnect_safe(FeApi.net(), &"toast", _on_net_toast)


func _on_net_toast(text: String, kind: Variant = &"info") -> void:
	# Match-option change notices are owned by the Lobby (one batched, better-worded toast on
	# clients; none on the host for its own change), so Net's raw versions are dropped here.
	if text.begins_with("Host changed"):
		return
	show_toast(text, StringName(str(kind)))


func show_toast(text: String, kind: StringName = &"info") -> void:
	if text.strip_edges() == "":
		return
	# de-dupe identical toasts fired within 1.5 s (e.g. signal + pending)
	var now := Time.get_ticks_msec()
	if text == _last_text and now - _last_t < 1500:
		return
	_last_text = text
	_last_t = now
	if _stack == null:
		return
	while _stack.get_child_count() >= max_toasts:
		var old := _stack.get_child(0)
		_stack.remove_child(old)
		old.queue_free()
	var accent := FeStyle.GOLD
	var icon := "i"
	match kind:
		&"warn":
			accent = FeStyle.WARN
			icon = "!"
		&"error":
			accent = FeStyle.ALERT
			icon = "×"
		&"ok":
			accent = FeStyle.READY
			icon = "✓"
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", FeStyle.box(Color(0.04, 0.04, 0.045, 0.92), Color(accent, 0.55), 1,
		[0, FeStyle.CHAMFER_SMALL, 0, FeStyle.CHAMFER_SMALL], Vector4(0, 0, 26, 0)))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var strip := ColorRect.new()
	strip.color = accent
	strip.custom_minimum_size = Vector2(6, 0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(strip)
	var ic := FeStyle.label(icon, 26, &"bold", accent)
	ic.custom_minimum_size = Vector2(26, 56)
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(ic)
	var lbl := FeStyle.label(text, 24, &"semibold", FeStyle.TEXT)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)
	_stack.add_child(card)
	FeApi.ui_sound(&"toast" if kind != &"error" else &"error")
	# animate in: slide down + fade (120 ms), hold, fade out (150 ms)
	card.modulate.a = 0.0
	card.pivot_offset = Vector2(0, 0)
	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 1.0, FeStyle.ANIM)
	tw.tween_interval(life_sec)
	tw.tween_property(card, "modulate:a", 0.0, 0.15)
	tw.tween_callback(card.queue_free)


func toast_count() -> int:
	return _stack.get_child_count() if _stack != null else 0
