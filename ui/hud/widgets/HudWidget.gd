extends Control
## Base for every PveHUD widget. Widgets draw procedurally in _draw (original art, no imported textures).
## Layout contract (handled by PveHUD._layout):
##   screen_anchor  — normalized point on the visible screen (e.g. Vector2(0,1) = bottom-left)
##   anchor_offset  — px offset from that point at 1440p reference (scaled by hud_scale)
##   design_size    — widget size in px at 1440p (before hud_scale)
##   fullscreen     — true: covers the whole visible rect, never scaled (overlays/FX)
## The widget's own pivot is the same normalized point as screen_anchor, so a bottom-left widget grows up/right.

const HS := preload("res://ui/hud/HudStyle.gd")

var screen_anchor := Vector2.ZERO
var anchor_offset := Vector2.ZERO
var design_size := Vector2(100, 100)
var fullscreen := false
var hud: Node = null            # back-reference to PveHUD (may be null in isolated tests)
var _t := 0.0                   # local animation clock

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

## Called every frame by PveHUD with the merged HUD model (see PveHUD.gd header for the schema).
func apply_state(_s: Dictionary) -> void:
	pass

## Called whenever accessibility/settings change (colorblind, high contrast, hud_scale, crosshair...).
func on_settings_changed() -> void:
	queue_redraw()

func _process(delta: float) -> void:
	_t += delta

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		HS.draw_count += 1
