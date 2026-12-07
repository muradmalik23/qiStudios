extends CanvasLayer
## BOILER DOWN in-match overlay (layer 60, above the HUD). Mounted on every peer by
## gameplay/mounts/hud_mount.gd (see docs/pve/requests/frontend_to_hud_mount_match_overlay.md).
## Children (MatchOverlay.tscn):
##   Transcript  - Results.tscn instance (overlay_mode), hidden until match_state_changed(results|failed)
##   PauseMenu   - ui/MenusOverlay.gd (primary instance: owns Esc)
##   Toasts      - ui/frontend/Toasts.gd (Net.toast etc.)
## No class_name on purpose.

const FeStyle := preload("res://ui/frontend/FeStyle.gd")
const FeApi := preload("res://ui/frontend/FeApi.gd")

@onready var transcript: Control = $Transcript
@onready var pause_menu: Control = $PauseMenu
@onready var toasts: Control = $Toasts

var _demo_layer: CanvasLayer


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"match_overlay")
	pause_menu.set(&"primary", true)
	transcript.visible = false
	FeApi.connect_safe(FeApi.event_bus(), &"match_state_changed", _on_match_state_changed)
	FeApi.connect_safe(FeApi.match_node(), &"results_ready", _on_results_ready)


func _exit_tree() -> void:
	_set_modal(false)
	FeApi.disconnect_safe(FeApi.event_bus(), &"match_state_changed", _on_match_state_changed)
	FeApi.disconnect_safe(FeApi.match_node(), &"results_ready", _on_results_ready)


func _on_match_state_changed(state: StringName) -> void:
	match state:
		&"results":
			show_transcript(&"victory")
		&"failed":
			show_transcript(&"defeat")
		&"lobby", &"intro", &"sector":
			if transcript.visible:
				hide_transcript()


func _on_results_ready(r: Dictionary) -> void:
	if transcript.visible and not r.is_empty():
		transcript.call(&"set_results", r)


# =============================================================== public API
func show_transcript(outcome: StringName = &"victory", r: Dictionary = {}) -> void:
	pause_menu.call(&"set_overlay_open", true)
	transcript.call(&"show_results", outcome, r)
	_set_modal(true)


func hide_transcript() -> void:
	transcript.visible = false
	_set_modal(false)
	if transcript.has_method(&"clear_pending_results"):
		transcript.call(&"clear_pending_results")
	pause_menu.call(&"set_overlay_open", false)


## Gameplay input is gated on group "modal_ui" (docs/pve/requests/settings_to_all_modal_input_gating.md).
## The transcript joins it while shown; the overlay node itself is the member.
func _set_modal(on: bool) -> void:
	if on and not is_in_group(&"modal_ui"):
		add_to_group(&"modal_ui")
	elif not on and is_in_group(&"modal_ui"):
		remove_from_group(&"modal_ui")


func is_transcript_open() -> bool:
	return transcript.visible


func toast(text: String, kind: StringName = &"info") -> void:
	toasts.call(&"show_toast", text, kind)


func get_pause_menu() -> Control:
	return pause_menu


func get_transcript() -> Control:
	return transcript


# =============================================================== demo
func fe_demo(state: String) -> void:
	_ensure_demo_world()
	var squad := {
		1: {"name": "Boilermurad", "color": 0, "ping": -1},
		2: {"name": "SlideRuleSal", "color": 2, "ping": 18},
		3: {"name": "TrainWhistle", "color": 1, "ping": 74},
		4: {"name": "PeteThePilot", "color": 3, "ping": 143},
	}
	match state:
		"pause_online", "pause_client", "confirm_host", "confirm_client":
			pause_menu.set(&"force_online", 1)
			pause_menu.set(&"force_host", 0 if state.ends_with("client") else 1)
			pause_menu.set(&"demo_local_peer", 3 if state.ends_with("client") else 1)
			pause_menu.set(&"demo_players", squad)
			pause_menu.set(&"demo_options", {"mode": "full", "difficulty": "normal"})
			pause_menu.call(&"open_menu")
			if state.begins_with("confirm"):
				pause_menu.call(&"_show_confirm")
		"pause_solo":
			pause_menu.set(&"force_online", 0)
			pause_menu.set(&"force_host", 1)
			pause_menu.set(&"demo_local_peer", 1)
			pause_menu.set(&"demo_players", {1: {"name": "Boilermurad", "color": 0, "ping": -1}})
			pause_menu.set(&"demo_options", {"mode": "short", "difficulty": "easy"})
			pause_menu.call(&"open_menu")
		"toast":
			toast("PeteThePilot joined the squad", &"ok")
			toast("Sector liberated: Engineering Mall", &"info")
			toast("TrainWhistle is bleeding out. Revive them!", &"warn")
			toast("Krannert_Kid lost connection", &"error")
		"results", "victory":
			pause_menu.call(&"set_overlay_open", true)
			transcript.visible = true
			_set_modal(true)
			transcript.call(&"fe_demo", "victory")
		"defeat":
			pause_menu.call(&"set_overlay_open", true)
			transcript.visible = true
			_set_modal(true)
			transcript.call(&"fe_demo", "defeat")


func _ensure_demo_world() -> void:
	if _demo_layer != null:
		return
	_demo_layer = CanvasLayer.new()
	_demo_layer.name = "DemoWorld"
	_demo_layer.layer = 0
	add_child(_demo_layer)
	var w := DemoWorld.new()
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demo_layer.add_child(w)
	# Stand-in game HUD on its own layer in group "hud", so the pause menu's HUD-hide shows up.
	var hl := CanvasLayer.new()
	hl.name = "DemoHud"
	hl.layer = 1
	hl.add_to_group(&"hud")
	add_child(hl)
	var hud := DemoHud.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hl.add_child(hud)


## Stand-in "live game" so translucency reads in screenshots: dusk campus street in fake
## perspective, a robot silhouette with red eyes, and minimal HUD furniture.
class DemoWorld extends Control:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var s := size
		var hz := s.y * 0.56
		# sky
		var steps := 40
		for i in steps:
			var t := float(i) / steps
			var c := Color("#16182b").lerp(Color("#3a2a3f"), t).lerp(Color("#c4693a"), pow(t, 3.0))
			draw_rect(Rect2(0, hz * t, s.x, hz / steps + 1), c)
		# sun glow
		for i in 12:
			draw_circle(Vector2(s.x * 0.62, hz - 10), 420 - i * 32, Color(1.0, 0.62, 0.3, 0.025))
		# far skyline
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var x := 0.0
		while x < s.x:
			var bw := rng.randf_range(90, 220)
			var bh := rng.randf_range(80, 260)
			draw_rect(Rect2(x, hz - bh, bw, bh), Color("#1d1a24"))
			for wy in range(int(hz - bh + 20), int(hz - 10), 28):
				for wx in range(int(x + 12), int(x + bw - 12), 26):
					if rng.randf() < 0.22:
						draw_rect(Rect2(wx, wy, 10, 12), Color(1.0, 0.78, 0.45, 0.5))
			x += bw + rng.randf_range(4, 30)
		# bell tower
		var bt := Vector2(s.x * 0.30, hz)
		draw_rect(Rect2(bt.x - 34, bt.y - 520, 68, 520), Color("#141219"))
		draw_colored_polygon(PackedVector2Array([bt + Vector2(-44, -520), bt + Vector2(44, -520), bt + Vector2(0, -640)]), Color("#141219"))
		draw_rect(Rect2(bt.x - 22, bt.y - 470, 44, 50), Color(1.0, 0.7, 0.3, 0.35))
		# water tower
		var wt := Vector2(s.x * 0.80, hz)
		for lx in [-60, -20, 20, 60]:
			draw_line(wt + Vector2(lx, 0), wt + Vector2(lx * 0.6, -300), Color("#141219"), 8.0)
		draw_rect(Rect2(wt.x - 110, wt.y - 420, 220, 130), Color("#141219"))
		draw_colored_polygon(PackedVector2Array([wt + Vector2(-120, -420), wt + Vector2(120, -420), wt + Vector2(0, -470)]), Color("#141219"))
		# ground
		draw_rect(Rect2(0, hz, s.x, s.y - hz), Color("#141317"))
		var vp := Vector2(s.x * 0.5, hz)
		for i in range(-14, 15):
			draw_line(vp, Vector2(s.x * 0.5 + i * 260, s.y), Color(1, 1, 1, 0.05), 2.0)
		var yy := 0.0
		for i in 14:
			yy = hz + pow(float(i) / 14.0, 2.0) * (s.y - hz)
			draw_line(Vector2(0, yy), Vector2(s.x, yy), Color(1, 1, 1, 0.04), 2.0)
		# road stripes
		for i in 8:
			var t0 := pow(float(i) / 8.0, 2.0)
			var t1 := pow((float(i) + 0.5) / 8.0, 2.0)
			var y0 := hz + t0 * (s.y - hz)
			var y1 := hz + t1 * (s.y - hz)
			var w0 := 4 + t0 * 30
			var w1 := 4 + t1 * 30
			draw_colored_polygon(PackedVector2Array([Vector2(vp.x - w0, y0), Vector2(vp.x + w0, y0), Vector2(vp.x + w1, y1), Vector2(vp.x - w1, y1)]), Color(0.85, 0.67, 0.0, 0.55))
		# robot silhouette
		var rb := Vector2(s.x * 0.63, hz + 120)
		draw_rect(Rect2(rb.x - 70, rb.y - 300, 140, 170), Color("#0b0b0e"))
		draw_rect(Rect2(rb.x - 50, rb.y - 380, 100, 72), Color("#0b0b0e"))
		draw_rect(Rect2(rb.x - 60, rb.y - 130, 40, 130), Color("#0b0b0e"))
		draw_rect(Rect2(rb.x + 20, rb.y - 130, 40, 130), Color("#0b0b0e"))
		draw_rect(Rect2(rb.x - 120, rb.y - 290, 44, 140), Color("#0b0b0e"))
		draw_rect(Rect2(rb.x + 76, rb.y - 290, 44, 140), Color("#0b0b0e"))
		for ex in [-22, 22]:
			for g in 6:
				draw_circle(rb + Vector2(ex, -348), 22 - g * 3, Color(1.0, 0.15, 0.1, 0.08 + g * 0.03))
			draw_circle(rb + Vector2(ex, -348), 6, Color(1.0, 0.4, 0.3))


## Minimal stand-in HUD (crosshair, health, ammo). Hidden by the pause menu via group "hud".
class DemoHud extends Control:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var s := size
		var c := s * 0.5
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * 10, c + d * 26, Color(1, 1, 1, 0.9), 3.0)
		var hb := Rect2(80, s.y - 120, 520, 22)
		draw_rect(hb, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(hb.position, Vector2(hb.size.x * 0.72, hb.size.y)), Color("#5BE3A8"))
		var f := ThemeDB.fallback_font
		draw_string(f, Vector2(s.x - 360, s.y - 90), "24 / 120", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(1, 1, 1, 0.9))
