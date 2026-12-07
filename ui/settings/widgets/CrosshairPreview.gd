extends PanelContainer
## Live crosshair preview for the Gameplay tab. Owner: Settings team.
## A ~460x460 (1440p-base) canvas with a switchable backdrop (Dark / Bright Sky / Busy Campus) so
## players can judge contrast, the crosshair drawn by CrosshairRenderer at 1:1 (exactly as in a match
## at the current resolution) or magnified 2x, plus a small toolbar to switch backdrop/zoom.
##
## API: set_cfg(cfg), get_cfg(), set_backdrop(id), set_zoom(z), set_high_contrast(on),
##      get_preview_canvas(), get_backdrop_buttons(), get_zoom_button(), draw_count

const ST := preload("res://ui/settings/SettingsTheme.gd")
const CR := preload("res://ui/settings/widgets/CrosshairRenderer.gd")

signal backdrop_changed(id: String)
signal zoom_changed(zoom: float)

const CANVAS_SIZE: float = 460.0
const TEX_SIZE: int = 230
const BACKDROPS: Array = [["dark", "Dark"], ["sky", "Bright Sky"], ["campus", "Busy Campus"]]

static var _tex_cache: Dictionary = {}
static var _last_backdrop: String = "campus"

var cfg: Dictionary = {}
var backdrop: String = "campus"
var zoom: float = 1.0
var high_contrast: bool = false
var draw_count: int = 0

var _canvas: Control = null
var _caption: Label = null
var _bd_buttons: Dictionary = {}
var _zoom_btn: Button = null


func _init() -> void:
	name = "CrosshairPreview"
	backdrop = _last_backdrop
	add_theme_stylebox_override(&"panel", ST._sb(ST.BG_WELL, Color(1, 1, 1, 0.12), 1, 8, 14, 14))
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 12)
	add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 10)
	vb.add_child(head)
	var title := ST.make_label("LIVE PREVIEW", ST.FONT_HEADER, ST.GOLD)
	head.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_caption = ST.make_label("1:1", ST.FONT_DESC, ST.TEXT_MUTED)
	head.add_child(_caption)

	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.custom_minimum_size = Vector2(CANVAS_SIZE, CANVAS_SIZE)
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_canvas.draw.connect(_on_canvas_draw)
	vb.add_child(_canvas)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 8)
	vb.add_child(bar)
	var group := ButtonGroup.new()
	for b: Array in BACKDROPS:
		var id: String = b[0]
		var btn := Button.new()
		btn.name = "Backdrop_%s" % id
		btn.text = String(b[1])
		btn.toggle_mode = true
		btn.button_group = group
		btn.focus_mode = Control.FOCUS_ALL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override(&"font_size", ST.FONT_DESC)
		btn.tooltip_text = "Preview the crosshair over a %s background." % String(b[1]).to_lower()
		btn.button_pressed = id == backdrop
		btn.toggled.connect(func(on: bool) -> void:
			if on:
				set_backdrop(id))
		ST.wire_sounds(btn)
		bar.add_child(btn)
		_bd_buttons[id] = btn
	_zoom_btn = Button.new()
	_zoom_btn.name = "ZoomToggle"
	_zoom_btn.text = "2x Zoom"
	_zoom_btn.toggle_mode = true
	_zoom_btn.focus_mode = Control.FOCUS_ALL
	_zoom_btn.custom_minimum_size = Vector2(120, 44)
	_zoom_btn.add_theme_font_size_override(&"font_size", ST.FONT_DESC)
	_zoom_btn.tooltip_text = "Magnify the crosshair 2x to inspect thickness and outline."
	_zoom_btn.toggled.connect(func(on: bool) -> void: set_zoom(2.0 if on else 1.0))
	ST.wire_sounds(_zoom_btn)
	bar.add_child(_zoom_btn)
	var hint := ST.make_label("Shown at in-game size for your resolution.", ST.FONT_DESC, ST.TEXT_DIM)
	vb.add_child(hint)


func set_cfg(c: Dictionary) -> void:
	cfg = c.duplicate(true) if c != null else {}
	_canvas.queue_redraw()


func get_cfg() -> Dictionary:
	return cfg.duplicate(true)


func set_high_contrast(on: bool) -> void:
	high_contrast = on
	_canvas.queue_redraw()


func set_backdrop(id: String) -> void:
	if not _bd_buttons.has(id):
		return
	backdrop = id
	_last_backdrop = id
	# set_pressed_no_signal() does not release the other ButtonGroup members: sync all explicitly.
	for k: Variant in _bd_buttons.keys():
		var bb: Button = _bd_buttons[k]
		if bb.button_pressed != (String(k) == id):
			bb.set_pressed_no_signal(String(k) == id)
	_canvas.queue_redraw()
	backdrop_changed.emit(id)


func set_zoom(z: float) -> void:
	zoom = 2.0 if z > 1.5 else 1.0
	if _zoom_btn.button_pressed != (zoom > 1.5):
		_zoom_btn.set_pressed_no_signal(zoom > 1.5)
	_caption.text = "2x ZOOM" if zoom > 1.5 else "1:1"
	_canvas.queue_redraw()
	zoom_changed.emit(zoom)


func get_preview_canvas() -> Control:
	return _canvas


func get_backdrop_buttons() -> Dictionary:
	return _bd_buttons


func get_zoom_button() -> Button:
	return _zoom_btn


func _on_canvas_draw() -> void:
	var sz: Vector2 = _canvas.size
	var tex: Texture2D = get_backdrop_texture(backdrop)
	if tex != null:
		_canvas.draw_texture_rect(tex, Rect2(Vector2.ZERO, sz), false)
	else:
		_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.06, 0.08))
	CR.draw(_canvas, sz * 0.5, CR.effective_cfg(cfg, high_contrast), zoom)
	draw_count += 1


# ---------------------------------------------------------------------------
# Procedural backdrops (generated once, cached for the session)
# ---------------------------------------------------------------------------

static func get_backdrop_texture(id: String) -> Texture2D:
	if _tex_cache.has(id):
		return _tex_cache[id]
	var img: Image
	match id:
		"sky":
			img = _make_sky()
		"campus":
			img = _make_campus()
		_:
			img = _make_dark()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[id] = tex
	return tex


static func _make_dark() -> Image:
	var n: int = TEX_SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var c := Vector2(n, n) * 0.5
	for y: int in n:
		for x: int in n:
			var d: float = Vector2(x, y).distance_to(c) / (n * 0.72)
			var v: float = lerpf(0.13, 0.035, clampf(d, 0.0, 1.0))
			img.set_pixel(x, y, Color(v * 0.85, v * 0.92, v * 1.15))
	return img


static func _make_sky() -> Image:
	var n: int = TEX_SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 17
	noise.frequency = 0.018
	noise.fractal_octaves = 4
	var top := Color(0.42, 0.66, 0.95)
	var bottom := Color(0.86, 0.93, 1.0)
	var sun := Vector2(n * 0.62, n * 0.38)
	for y: int in n:
		var base: Color = top.lerp(bottom, float(y) / n)
		for x: int in n:
			var cloud: float = clampf((noise.get_noise_2d(x, y * 1.8) + 0.05) * 2.2, 0.0, 1.0)
			var col: Color = base.lerp(Color(0.98, 0.98, 1.0), cloud * 0.9)
			var glare: float = clampf(1.0 - Vector2(x, y).distance_to(sun) / (n * 0.35), 0.0, 1.0)
			col = col.lerp(Color(1.0, 1.0, 0.96), glare * glare * 0.85)
			img.set_pixel(x, y, col)
	return img


## Busy campus collage: red-brick facade with windows, limestone trim, foliage, a hazard-striped
## barrier and grain: the high-frequency, mixed-color clutter a crosshair must survive.
static func _make_campus() -> Image:
	var n: int = TEX_SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 42
	noise.frequency = 0.05
	noise.fractal_octaves = 3
	var grain := FastNoiseLite.new()
	grain.seed = 7
	grain.frequency = 0.9
	var rng := RandomNumberGenerator.new()
	rng.seed = 1869
	var brick_a := Color(0.56, 0.22, 0.16)
	var brick_b := Color(0.68, 0.30, 0.20)
	var mortar := Color(0.78, 0.74, 0.66)
	var limestone := Color(0.84, 0.80, 0.70)
	var glass := Color(0.12, 0.16, 0.22)
	var glass_lit := Color(0.95, 0.85, 0.55)
	for y: int in n:
		for x: int in n:
			var col: Color
			var fx: float = float(x) / n
			var fy: float = float(y) / n
			# Sky strip at the top with a far roofline.
			var roof: float = 0.16 + 0.04 * sin(fx * 9.0) + (0.05 if fmod(fx, 0.31) < 0.08 else 0.0)
			if fy < roof:
				col = Color(0.62, 0.74, 0.88).lerp(Color(0.9, 0.92, 0.95), fy / maxf(roof, 0.01))
			elif fy < roof + 0.025:
				col = limestone
			else:
				# Brick courses (running bond).
				var bh: int = 6
				var bw: int = 14
				var row: int = floori(float(y) / bh)
				var off: int = 7 if row % 2 == 1 else 0
				var in_mortar: bool = (y % bh == 0) or ((x + off) % bw == 0)
				if in_mortar:
					col = mortar
				else:
					var cell: int = floori(float(x + off) / bw) * 131 + row * 71
					col = brick_a.lerp(brick_b, float(cell % 17) / 16.0)
				# Window grid.
				var wx: int = x % 46
				var wy: int = y % 44
				if wx > 10 and wx < 36 and wy > 12 and wy < 38:
					var lit: bool = (floori(x / 46.0) * 7 + floori(y / 44.0) * 3) % 4 == 0
					col = glass_lit if lit else glass.lerp(Color(0.5, 0.6, 0.7), float(wy - 12) / 40.0)
					if wx == 23 or wy == 25:
						col = limestone
			# Foliage blob bottom-left, lamp post, hazard barrier bottom-right.
			var leaf: float = noise.get_noise_2d(x, y)
			var tree_d: float = Vector2(fx, fy).distance_to(Vector2(0.18, 0.8))
			if tree_d < 0.26 + leaf * 0.12:
				col = Color(0.12, 0.32, 0.12).lerp(Color(0.45, 0.68, 0.22), clampf(leaf * 1.6 + 0.5, 0.0, 1.0))
			if fy > 0.82 and fx > 0.5:
				var stripe: bool = floori((x + y) / 9.0) % 2 == 0
				col = Color(0.95, 0.78, 0.1) if stripe else Color(0.08, 0.08, 0.08)
			if absf(fx - 0.44) < 0.012 and fy > 0.35:
				col = Color(0.15, 0.15, 0.17)
			# Grain.
			var gn: float = grain.get_noise_2d(x, y) * 0.07
			col = Color(clampf(col.r + gn, 0, 1), clampf(col.g + gn, 0, 1), clampf(col.b + gn, 0, 1))
			img.set_pixel(x, y, col)
	return img
