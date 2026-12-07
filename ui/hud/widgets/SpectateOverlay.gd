extends "res://ui/hud/widgets/HudWidget.gd"
## Spectate overlay (fullscreen). Shown when life == 2 or spectate.active.
## Soft letterbox gradients top and bottom, a "SPECTATING <NAME>" block (in that player's color) under the
## compass, a "DROPPED THE CLASS" status chip, the respawn hint, and keycap hints to cycle teammates.
## It stays deliberately light so the squad cards and kill feed remain readable.

var _on := false
var _a := 0.0
var _name := "TEAMMATE"
var _color := 0
var _hint := ""

func apply_state(s: Dictionary) -> void:
	var sp = s.get("spectate", {})
	var active := bool(HS.g(sp, "active", false)) or int(s.get("life", 0)) == 2
	_on = active
	if active:
		_name = String(HS.g(sp, "target_name", "TEAMMATE"))
		if _name == "":
			_name = "TEAMMATE"
		_color = int(HS.g(sp, "target_color", 0))
		_hint = String(HS.g(sp, "respawn_hint", "Respawn at the next sector capture"))

func _process(delta: float) -> void:
	super(delta)
	var na := move_toward(_a, 1.0 if _on else 0.0, delta / 0.25)
	if na != _a or _a > 0.0:
		_a = na
		queue_redraw()

func _vgrad(r: Rect2, top_a: float, bot_a: float) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var k := Color(0.0, 0.0, 0.0)
	draw_polygon(pts, PackedColorArray([Color(k, top_a), Color(k, top_a), Color(k, bot_a), Color(k, bot_a)]))

func _eye(c: Vector2, w: float, col: Color) -> void:
	var up := PackedVector2Array()
	var dn := PackedVector2Array()
	for i in 13:
		var u := float(i) / 12.0
		var x := lerpf(-w, w, u)
		var y := sin(u * PI) * w * 0.55
		up.append(c + Vector2(x, -y))
		dn.append(c + Vector2(x, y))
	draw_polyline(up, Color(0, 0, 0, 0.5 * col.a), 4.5, true)
	draw_polyline(dn, Color(0, 0, 0, 0.5 * col.a), 4.5, true)
	draw_polyline(up, col, 2.0, true)
	draw_polyline(dn, col, 2.0, true)
	draw_circle(c, w * 0.32, col, true, -1.0, true)

func _draw() -> void:
	if _a <= 0.0:
		return
	var A := _a
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	# letterbox gradients (slide in)
	_vgrad(Rect2(0, 0, w, 260.0 * A), 0.5 * A, 0.0)
	_vgrad(Rect2(0, h - 300.0 * A, w, 300.0 * A), 0.0, 0.55 * A)
	# ---------------- top block (under the compass, clear of the announcer banner)
	var pc := HS.player_color(_color)
	var y0 := 134.0
	var lab := "SPECTATING"
	var lfs := 22
	var lw := HS.label_width(lab, lfs, 0.3, &"bold")
	var total_l := 30.0 + 12.0 + lw
	var lx := cx - total_l * 0.5
	_eye(Vector2(lx + 15.0, y0 - lfs * 0.36), 15.0, Color(1, 1, 1, 0.95 * A))
	HS.draw_label(self, Vector2(lx + 42.0, y0), lab, lfs, Color(1, 1, 1, 0.95 * A), 0.3, &"bold")
	var nm := _name.to_upper()
	var nfs := 56
	var nw := HS.label_width(nm, nfs, 0.04, &"bold")
	var ny := y0 + 58.0
	for sgn in [-1.0, 1.0]:
		var bx: float = cx + sgn * (nw * 0.5 + 26.0)
		var r := Rect2(bx - (0.0 if sgn > 0 else 7.0), ny - 40.0, 7.0, 42.0)
		draw_colored_polygon(HS.slant_rect(r, 7.0), Color(pc.r, pc.g, pc.b, A))
	HS.draw_label(self, Vector2(cx - nw * 0.5, ny), nm, nfs, Color(pc.r, pc.g, pc.b, A), 0.04, &"bold")
	# status chip
	var st := "DROPPED THE CLASS"
	var sfs := 18
	var sw := HS.label_width(st, sfs, 0.16, &"bold")
	var red := HS.sem(&"damage")
	var cr := Rect2(cx - sw * 0.5 - 20.0, ny + 14.0, sw + 40.0, 32.0)
	var chip := HS.chamfer_poly(cr, [8.0, 0.0, 8.0, 0.0])
	draw_colored_polygon(chip, Color(red.r * 0.5, red.g * 0.08, red.b * 0.1, 0.85 * A))
	var edge := chip.duplicate()
	edge.append(chip[0])
	draw_polyline(edge, Color(red.r, red.g, red.b, 0.9 * A), 1.5, true)
	HS.draw_label(self, Vector2(cx - sw * 0.5, cr.position.y + 23.0), st, sfs, Color(1, 1, 1, A), 0.16, &"bold")
	# ---------------- bottom block (above the ability bar)
	var k1 := HS.key_label_for_action(&"fire_primary", "LMB")
	var k2 := HS.key_label_for_action(&"fire_secondary", "RMB")
	var fs := 20
	var t_txt := "CYCLE TEAMMATE"
	var kw1 := maxf(HS.text_width(k1, fs, &"bold") + 14.0, fs + 12.0)
	var kw2 := maxf(HS.text_width(k2, fs, &"bold") + 14.0, fs + 12.0)
	var slash_w := HS.text_width("/", fs, &"bold")
	var tw := HS.label_width(t_txt, fs, 0.14, &"bold")
	var keys_w := kw1 + 8.0 + slash_w + 8.0 + kw2 + 14.0 + tw
	var hint_w := HS.text_width(_hint, 24, &"medium") if _hint != "" else 0.0
	var box_w := maxf(keys_w, hint_w) + 64.0
	var by := h - 262.0
	var box := Rect2(cx - box_w * 0.5, by - 34.0, box_w, 100.0 if _hint != "" else 56.0)
	HS.draw_panel(self, box, [10.0, 0.0, 10.0, 0.0], Color(0, 0, 0, 0), Color(0.02, 0.025, 0.035, 0.6 * A))
	var ky := by
	if _hint != "":
		HS.draw_text(self, Vector2(box.position.x, by), _hint, 24, Color(1, 1, 1, 0.92 * A), &"medium", HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
		ky = by + 46.0
	var x := cx - keys_w * 0.5
	HS.draw_keycap(self, Vector2(x + kw1 * 0.5, ky - fs * 0.36), k1, fs, Color(1, 1, 1, 0.95 * A))
	x += kw1 + 8.0
	HS.draw_text(self, Vector2(x, ky), "/", fs, Color(1, 1, 1, 0.6 * A), &"bold")
	x += slash_w + 8.0
	HS.draw_keycap(self, Vector2(x + kw2 * 0.5, ky - fs * 0.36), k2, fs, Color(1, 1, 1, 0.95 * A))
	x += kw2 + 14.0
	HS.draw_label(self, Vector2(x, ky), t_txt, fs, Color(1, 1, 1, 0.85 * A), 0.14, &"bold")
