extends Control
## Mountable crosshair for the HUD (or anything else). Owner: Settings team.
## Draws the player's crosshair from `Settings` (gameplay/crosshair, accessibility/high_contrast_hud)
## at the center of its rect and redraws whenever those settings change. Full-rect, ignores mouse.
##
##   var ch: Control = preload("res://ui/settings/widgets/CrosshairNode.gd").new()
##   hud_root.add_child(ch)          # e.g. under the HUD CanvasLayer
##   ch.spread = 3.0                 # optional dynamic bloom (crosshair units), redraws itself
##   ch.visible = not aiming_down_sights
##
## No dependency on menu code; only on CrosshairRenderer.gd and the optional /root/Settings.

const CR := preload("res://ui/settings/widgets/CrosshairRenderer.gd")

## Multiply crosshair size by `gameplay/hud_scale` (off by default: crosshair has its own size).
@export var use_hud_scale: bool = false
## Extra multiplier (e.g. 2.0 for a magnified preview).
@export var extra_scale: float = 1.0

## Dynamic spread added to the gap / circle radius, in crosshair units.
var spread: float = 0.0:
	set(v):
		v = maxf(v, 0.0)
		if not is_equal_approx(v, spread):
			spread = v
			queue_redraw()

## When non-empty, drawn instead of the Settings value (previews, tests).
var cfg_override: Dictionary = {}:
	set(v):
		cfg_override = v if v != null else {}
		queue_redraw()

var _cfg: Dictionary = {}
var _high_contrast: bool = false
var _hud_scale: float = 1.0


func _init() -> void:
	name = "Crosshair"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	var s: Node = get_node_or_null(^"/root/Settings")
	if s != null and s.has_signal(&"changed"):
		s.connect(&"changed", _on_settings_changed)
	reload()


func reload() -> void:
	var s: Node = get_node_or_null(^"/root/Settings") if is_inside_tree() else null
	if s != null and s.has_method(&"get_value"):
		var v: Variant = s.call(&"get_value", "gameplay", "crosshair")
		_cfg = v if v is Dictionary else {}
		_high_contrast = bool(s.call(&"get_value", "accessibility", "high_contrast_hud", false))
		_hud_scale = float(s.call(&"get_value", "gameplay", "hud_scale", 1.0))
	else:
		_cfg = CR.DEFAULT_CFG.duplicate()
	queue_redraw()


## The exact cfg being drawn (after accessibility overrides).
func get_effective_cfg() -> Dictionary:
	return CR.effective_cfg(cfg_override if not cfg_override.is_empty() else _cfg, _high_contrast)


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if (section == &"gameplay" and (key == &"crosshair" or key == &"hud_scale")) \
			or (section == &"accessibility" and key == &"high_contrast_hud"):
		reload()


func _draw() -> void:
	var sc: float = extra_scale * (_hud_scale if use_hud_scale else 1.0)
	CR.draw(self, size * 0.5, get_effective_cfg(), sc, spread)
