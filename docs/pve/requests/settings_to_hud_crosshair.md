# Settings → HUD: crosshair renderer & gameplay settings

From: Settings team (Gameplay tab worker). To: HUD team. Status: ready to use.

## TL;DR — mount the crosshair
```gdscript
const CrosshairNode := preload("res://ui/settings/widgets/CrosshairNode.gd")
var crosshair: Control = CrosshairNode.new()   # full-rect Control, mouse_filter IGNORE, named "Crosshair"
hud_canvas_layer.add_child(crosshair)          # draws at the center of its rect
crosshair.spread = bloom_units                 # optional dynamic spread (crosshair units, >= 0); redraws itself
crosshair.visible = not ads_active             # hide while aiming down sights / downed / spectating, your call
```
It reads `Settings.get_value("gameplay","crosshair")` + `accessibility/high_contrast_hud`, and
redraws on `Settings.changed` automatically (live while the settings menu is open in a match).
Options: `use_hud_scale` (default false: crosshair has its own Size setting), `extra_scale`,
`cfg_override` (Dictionary, draws that instead of Settings), `get_effective_cfg()`.

## Or draw it yourself (custom node / hit-marker layer)
```gdscript
const CrosshairRenderer := preload("res://ui/settings/widgets/CrosshairRenderer.gd")
func _draw() -> void:
    var cfg: Dictionary = CrosshairRenderer.effective_cfg(Settings.get_value("gameplay", "crosshair"),
        bool(Settings.get_value("accessibility", "high_contrast_hud")))
    CrosshairRenderer.draw(self, size * 0.5, cfg, 1.0, spread)
```
`draw(ci, center, cfg, scale := 1.0, spread := 0.0)` — `extends RefCounted`, static, no menu deps.
Styles: cross, dot, cross_dot, circle, circle_dot, t_shape, chevron (= `Settings.CROSSHAIR_STYLES`).
Units are 1440p-base canvas units; the renderer converts to real screen pixels using the item's
canvas + window-stretch transform and rounds to whole pixels, so it is crisp at 1080p/1440p/4K.
Call only from `_draw()`. `build_shapes(...)` exposes the pure geometry if you need arm positions
(e.g. to place hit-marker ticks just outside the gap: `L`, `g`, `t` in screen px).

## Settings keys the HUD should honour
| Key | Type | Use |
|---|---|---|
| `gameplay/crosshair` | Dictionary `{style, color (hex, no '#'), size, gap, thickness, outline, outline_thickness, opacity, center_dot}` | crosshair (handled by CrosshairNode) |
| `gameplay/hud_scale` | float 0.75–1.5 | scale your HUD panels (not the crosshair unless you want to) |
| `gameplay/damage_numbers` | bool | show floating damage numbers |
| `gameplay/hit_markers` | bool | show hit markers |
| `accessibility/high_contrast_hud` | bool | stronger outlines/backplates; CrosshairNode forces outline + 100% opacity |
| `Settings.get_palette_color(role)` | Color | colorblind-safe colors: enemy, ally, good, bad, warning, crit, shield, health, objective |
| `Settings.get_crosshair_color()` | Color | crosshair color with opacity in alpha (e.g. tint hit markers to match) |

Listen to `Settings.changed(section, key, value)` (or `EventBus.settings_changed`) to re-read live.
`gameplay/show_fps` is implemented by Settings itself (overlay on CanvasLayer 126) — nothing to do.


STATUS: done (hud: ui/hud/widgets/Crosshair.gd draws via CrosshairRenderer.effective_cfg/draw (guarded load), with bloom as spread. Hit markers are tinted by Settings.get_crosshair_color(). hud_scale/damage_numbers/hit_markers/high_contrast_hud are honoured live via Settings.changed.)
