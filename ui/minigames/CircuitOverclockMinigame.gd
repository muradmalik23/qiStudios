class_name CircuitOverclockMinigame
extends "res://ui/minigames/MinigameModalBase.gd"
## Minigame 2: ECE 2k1 Circuit Overclock (M_CONTENT_NPCS).
## Rotatable 4-bit port-mask PCB trace puzzle with real reciprocal-port BFS + 64-iteration
## Gauss-Seidel Kirchhoff Current Law (KCL) nodal analysis across 3 verified ECE 20001 lab boards.
## Awards Grit Tokens + temporary +25% Weapon Overcharge damage buff (60s).

const MINIGAME_ID: StringName = &"circuit_overclock"

const PORT_N: int = 1
const PORT_E: int = 2
const PORT_S: int = 4
const PORT_W: int = 8

const VOLTAGE_TOLERANCE_V: float = 0.25
const KCL_MAX_ITERS: int = 64
const OVERCHARGE_DURATION_SEC: float = 60.0
const OVERCHARGE_MULTIPLIER: float = 1.25

const DIR_SPECS: Array[Array] = [
	[PORT_N, -1, 0, PORT_S],
	[PORT_E, 0, 1, PORT_W],
	[PORT_S, 1, 0, PORT_N],
	[PORT_W, 0, -1, PORT_E],
]


class CircuitBoardCanvas extends Control:
	signal tile_clicked(row: int, col: int, steps: int)

	var grid_rows: int = 5
	var grid_cols: int = 5
	var tiles: Array = []  # Array of Array[Dictionary]
	var energized: Array = []  # Array of Array[bool]
	var voltages: Array = []  # Array of Array[float]
	var load_statuses: Dictionary = {}  # Vector2i(r, c) -> String
	var cursor_cell: Vector2i = Vector2i(2, 1)
	var hover_cell: Vector2i = Vector2i(-1, -1)
	var pulse_phase: float = 0.0
	var font_mono: Font = null
	var font_micro: Font = null

	func _init() -> void:
		name = "PcbCanvas"
		custom_minimum_size = Vector2(420.0, 400.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var cell: Vector2i = _pos_to_cell(mm.position)
			if cell != hover_cell:
				hover_cell = cell
				queue_redraw()
		elif event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if not mb.pressed:
				return
			var cell: Vector2i = _pos_to_cell(mb.position)
			if cell.x < 0 or cell.y < 0:
				return
			cursor_cell = cell
			if mb.button_index == MOUSE_BUTTON_LEFT:
				tile_clicked.emit(cell.x, cell.y, 1)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				tile_clicked.emit(cell.x, cell.y, 3)
				accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			hover_cell = Vector2i(-1, -1)
			queue_redraw()

	func _compute_board_rect() -> Rect2:
		var pad: float = 12.0
		var avail_w: float = maxf(64.0, size.x - pad * 2.0)
		var avail_h: float = maxf(64.0, size.y - pad * 2.0)
		var cell_s: float = floorf(minf(avail_w / float(maxi(1, grid_cols)), avail_h / float(maxi(1, grid_rows))))
		var bw: float = cell_s * float(grid_cols)
		var bh: float = cell_s * float(grid_rows)
		return Rect2((size.x - bw) * 0.5, (size.y - bh) * 0.5, bw, bh)

	func _pos_to_cell(pos: Vector2) -> Vector2i:
		var brect: Rect2 = _compute_board_rect()
		if not brect.has_point(pos):
			return Vector2i(-1, -1)
		var cell_w: float = brect.size.x / float(maxi(1, grid_cols))
		var cell_h: float = brect.size.y / float(maxi(1, grid_rows))
		var c: int = clampi(int(floorf((pos.x - brect.position.x) / cell_w)), 0, grid_cols - 1)
		var r: int = clampi(int(floorf((pos.y - brect.position.y) / cell_h)), 0, grid_rows - 1)
		return Vector2i(r, c)

	func _draw() -> void:
		if size.x <= 8.0 or size.y <= 8.0 or tiles.is_empty():
			return
		var f_mono: Font = font_mono if font_mono != null else ThemeDB.fallback_font
		var f_micro: Font = font_micro if font_micro != null else f_mono

		# Editorial architectural engineering blueprint substrate (#10141B)
		var full_rect := Rect2(Vector2.ZERO, size)
		draw_rect(full_rect, Color(0.063, 0.078, 0.106, 0.98), true)
		draw_rect(full_rect.grow(-0.5), Color(1.0, 1.0, 1.0, 0.12), false, 1.0)

		# Understated matte-brass corner mounting rings
		for corner: Vector2 in [
			Vector2(10.0, 10.0),
			Vector2(size.x - 10.0, 10.0),
			Vector2(10.0, size.y - 10.0),
			Vector2(size.x - 10.0, size.y - 10.0),
		]:
			draw_circle(corner, 4.0, Color(0.812, 0.655, 0.322, 0.44))
			draw_circle(corner, 2.0, Color(0.043, 0.055, 0.075, 1.0))

		var brect: Rect2 = _compute_board_rect()
		var cell_s: float = brect.size.x / float(maxi(1, grid_cols))

		# Subtle 1 px architectural blueprint grid
		var grid_col := Color(1.0, 1.0, 1.0, 0.08)
		for r: int in range(grid_rows + 1):
			var y: float = brect.position.y + float(r) * cell_s
			draw_line(Vector2(brect.position.x, y), Vector2(brect.end.x, y), grid_col, 1.0)
		for c: int in range(grid_cols + 1):
			var x: float = brect.position.x + float(c) * cell_s
			draw_line(Vector2(x, brect.position.y), Vector2(x, brect.end.y), grid_col, 1.0)

		for r: int in range(grid_rows):
			if r >= tiles.size() or not (tiles[r] is Array):
				continue
			var tile_row: Array = tiles[r] as Array
			var en_row: Array = (energized[r] as Array) if (r < energized.size() and energized[r] is Array) else []
			var v_row: Array = (voltages[r] as Array) if (r < voltages.size() and voltages[r] is Array) else []
			for c: int in range(grid_cols):
				if c >= tile_row.size() or not (tile_row[c] is Dictionary):
					continue
				var tile: Dictionary = tile_row[c] as Dictionary
				var cell_rect := Rect2(
					brect.position.x + float(c) * cell_s,
					brect.position.y + float(r) * cell_s,
					cell_s,
					cell_s
				)
				var is_en: bool = bool(en_row[c]) if c < en_row.size() else false
				var v_val: float = float(v_row[c]) if c < v_row.size() else 0.0
				_draw_tile(cell_rect, r, c, tile, is_en, v_val, f_mono, f_micro)

	func _draw_tile(
		rect: Rect2,
		r: int,
		c: int,
		tile: Dictionary,
		is_en: bool,
		v_val: float,
		f_mono: Font,
		f_micro: Font
	) -> void:
		var kind: StringName = tile.get("kind", &"empty") as StringName
		var mask: int = int(tile.get("mask", 0))
		var rotatable: bool = bool(tile.get("rotatable", false))
		var center: Vector2 = rect.get_center()
		var inner: Rect2 = rect.grow(-2.5)

		# Matte charcoal tile cell substrate (zero teal PCB)
		var tile_bg: Color = Color(0.082, 0.098, 0.129, 0.90) if rotatable else Color(0.055, 0.067, 0.090, 0.82)
		if kind == &"empty":
			tile_bg = Color(0.047, 0.059, 0.082, 0.62)
		elif kind == &"source":
			tile_bg = Color(0.110, 0.096, 0.064, 0.92)
		elif kind == &"load":
			var st: String = str(load_statuses.get(Vector2i(r, c), "DISCONNECTED"))
			if st == "LOCKED":
				tile_bg = Color(0.063, 0.114, 0.094, 0.92)
			elif st == "OVERVOLT":
				tile_bg = Color(0.141, 0.063, 0.067, 0.92)
			elif st == "UNDERVOLT":
				tile_bg = Color(0.125, 0.102, 0.063, 0.92)
			else:
				tile_bg = Color(0.063, 0.075, 0.098, 0.90)
		draw_rect(inner, tile_bg, true)

		# Silkscreen IC keep-out chip
		if kind == &"blocked":
			var ic_rect: Rect2 = rect.grow(-7.0)
			draw_rect(ic_rect, Color(0.075, 0.086, 0.110, 0.98), true)
			draw_rect(ic_rect, Color(1.0, 1.0, 1.0, 0.18), false, 1.0)
			# Subtle matte-slate IC pins
			for k: int in range(3):
				var py: float = ic_rect.position.y + ic_rect.size.y * (0.24 + 0.26 * float(k))
				draw_line(Vector2(ic_rect.position.x - 4.0, py), Vector2(ic_rect.position.x, py), Color(0.608, 0.639, 0.686, 0.56), 1.5)
				draw_line(Vector2(ic_rect.end.x, py), Vector2(ic_rect.end.x + 4.0, py), Color(0.608, 0.639, 0.686, 0.56), 1.5)
			var ic_lbl: String = str(tile.get("label", "IC"))
			_draw_centered_text(f_micro, ic_lbl, center + Vector2(0.0, 4.0), 10, Color(0.608, 0.639, 0.686, 0.88))
			return

		if kind == &"empty":
			draw_circle(center, 1.4, Color(1.0, 1.0, 1.0, 0.10))
			return

		# Copper/Gold architectural trace segments along open ports
		var trace_w: float = maxf(5.5, rect.size.x * 0.12)
		var trace_outer_col: Color = Color(0.812, 0.655, 0.322, 0.22) if is_en else Color(0.349, 0.302, 0.231, 0.50)
		var trace_core_col: Color = Color(0.812, 0.655, 0.322, 0.98) if is_en else Color(0.478, 0.416, 0.322, 0.92)
		if kind == &"source":
			trace_core_col = Color(0.812, 0.655, 0.322, 1.0)
			trace_outer_col = Color(0.812, 0.655, 0.322, 0.26)

		var endpoints: Array[Vector2] = []
		if (mask & PORT_N) != 0:
			endpoints.append(Vector2(center.x, rect.position.y))
		if (mask & PORT_E) != 0:
			endpoints.append(Vector2(rect.end.x, center.y))
		if (mask & PORT_S) != 0:
			endpoints.append(Vector2(center.x, rect.end.y))
		if (mask & PORT_W) != 0:
			endpoints.append(Vector2(rect.position.x, center.y))

		for ep: Vector2 in endpoints:
			draw_line(center, ep, trace_outer_col, trace_w + 4.0, true)
			draw_line(center, ep, trace_core_col, trace_w, true)
			# Subtle warm off-white (#F3F0EA) current-flow pulse bead along energized traces
			if is_en:
				var frac: float = fposmod(pulse_phase + float(r * 3 + c * 5) * 0.13, 1.0)
				var pt: Vector2 = center.lerp(ep, frac)
				draw_circle(pt, trace_w * 0.42, Color(0.953, 0.941, 0.918, 0.92))

		# Center via / junction pad
		draw_circle(center, trace_w * 0.72, trace_core_col)
		draw_circle(center, trace_w * 0.30, Color(0.055, 0.067, 0.086, 0.98))

		# Resistor component body & ohm readout
		var r_ohm: float = float(tile.get("r_ohm", 0.0))
		if r_ohm > 0.0:
			var is_horiz: bool = ((mask & PORT_E) != 0 and (mask & PORT_W) != 0)
			var rw: float = rect.size.x * (0.58 if is_horiz else 0.36)
			var rh: float = rect.size.y * (0.36 if is_horiz else 0.58)
			var r_rect := Rect2(center.x - rw * 0.5, center.y - rh * 0.5, rw, rh)
			var r_brd: Color = Color(0.812, 0.655, 0.322, 0.95) if is_en else Color(0.812, 0.655, 0.322, 0.60)
			draw_rect(r_rect, Color(0.075, 0.086, 0.110, 0.98), true)
			draw_rect(r_rect, r_brd, false, 1.0)
			# Precision warm brass & off-white tolerance bands
			var band_brass := Color(0.812, 0.655, 0.322, 0.90)
			var band_white := Color(0.953, 0.941, 0.918, 0.84)
			if is_horiz:
				draw_line(Vector2(r_rect.position.x + 5.0, r_rect.position.y + 2.0), Vector2(r_rect.position.x + 5.0, r_rect.end.y - 2.0), band_brass, 2.0)
				draw_line(Vector2(r_rect.end.x - 5.0, r_rect.position.y + 2.0), Vector2(r_rect.end.x - 5.0, r_rect.end.y - 2.0), band_white, 2.0)
			else:
				draw_line(Vector2(r_rect.position.x + 2.0, r_rect.position.y + 5.0), Vector2(r_rect.end.x - 2.0, r_rect.position.y + 5.0), band_brass, 2.0)
				draw_line(Vector2(r_rect.position.x + 2.0, r_rect.end.y - 5.0), Vector2(r_rect.end.x - 2.0, r_rect.end.y - 5.0), band_white, 2.0)
			_draw_centered_text(f_mono, "%dΩ" % int(round(r_ohm)), center + Vector2(0.0, 4.0), 11, Color(0.953, 0.941, 0.918, 1.0))

		# SOURCE terminal badge
		elif kind == &"source":
			var s_rect: Rect2 = rect.grow(-6.0)
			draw_rect(s_rect, Color(0.094, 0.086, 0.063, 0.96), true)
			draw_rect(s_rect, Color(0.812, 0.655, 0.322, 0.95), false, 1.5)
			var vs: float = float(tile.get("v_source", 10.0))
			_draw_centered_text(f_mono, "%.0fV" % vs, center + Vector2(0.0, -2.0), 14, Color(0.953, 0.941, 0.918, 1.0))
			_draw_centered_text(f_micro, "SRC", center + Vector2(0.0, 12.0), 9, Color(0.812, 0.655, 0.322, 0.95))

		# LOAD terminal badge & live voltage compliance
		elif kind == &"load":
			var l_rect: Rect2 = rect.grow(-5.0)
			var st: String = str(load_statuses.get(Vector2i(r, c), "DISCONNECTED"))
			var st_col: Color = Color(0.608, 0.639, 0.686, 0.88)
			if st == "LOCKED":
				st_col = Color(0.420, 0.690, 0.565, 1.0)
			elif st == "OVERVOLT":
				st_col = Color(0.788, 0.275, 0.275, 1.0)
			elif st == "UNDERVOLT":
				st_col = Color(0.812, 0.655, 0.322, 1.0)
			draw_rect(l_rect, Color(0.055, 0.067, 0.086, 0.94), true)
			draw_rect(l_rect, st_col, false, 1.5)
			# Status indicator dot top-right
			draw_circle(Vector2(l_rect.end.x - 6.0, l_rect.position.y + 6.0), 2.8, st_col)
			var lbl_id: String = str(tile.get("label", "L"))
			var vt: float = float(tile.get("v_target", 5.0))
			_draw_centered_text(f_mono, "%s %.0fV" % [lbl_id, vt], center + Vector2(0.0, -4.0), 11, Color(0.953, 0.941, 0.918, 1.0))
			var live_s: String = ("%.1fV" % v_val) if is_en else "0.0V"
			_draw_centered_text(f_mono, live_s, center + Vector2(0.0, 11.0), 11, st_col)

		# Live nodal voltage micro-badge on energized junctions
		elif is_en and (kind == &"tee" or kind == &"cross"):
			var badge_rect := Rect2(center.x - 19.0, rect.position.y + 4.0, 38.0, 14.0)
			draw_rect(badge_rect, Color(0.043, 0.055, 0.075, 0.94), true)
			draw_rect(badge_rect, Color(1.0, 1.0, 1.0, 0.14), false, 1.0)
			_draw_centered_text(f_micro, "%.1fV" % v_val, badge_rect.get_center() + Vector2(0.0, 3.5), 9, Color(0.953, 0.941, 0.918, 0.98))

		# Clean architectural square selection outline (hover / keyboard cursor — zero corner L-brackets)
		var is_hover: bool = (hover_cell.x == r and hover_cell.y == c)
		var is_cur: bool = (cursor_cell.x == r and cursor_cell.y == c)
		if rotatable and (is_hover or is_cur):
			var hl_col: Color = Color(0.812, 0.655, 0.322, 0.96) if is_hover else Color(0.953, 0.941, 0.918, 0.70)
			draw_rect(inner, hl_col, false, 1.5 if is_hover else 1.0)

	func _draw_centered_text(font: Font, txt: String, pos: Vector2, px: int, col: Color) -> void:
		var sz: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
		draw_string(font, Vector2(pos.x - sz.x * 0.5, pos.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


var _board_index: int = 1
var _board_label: String = ""
var _board_formula_hint: String = ""
var _rows: int = 5
var _cols: int = 5
var _par_rotations: int = 10
var _timer_max: float = 75.0
var _time_remaining: float = 75.0
var _base_grit: int = 140
var _v_source: float = 10.0

var _tiles: Array = []  # Array of Array[Dictionary]
var _initial_rotations: Array = []  # Array of Array[int]
var _energized: Array = []  # Array of Array[bool]
var _voltages: Array = []  # Array of Array[float]
var _load_statuses: Dictionary = {}  # Vector2i -> String
var _last_solve: Dictionary = {}

var _rotations_used: int = 0
var _prev_locked_loads: int = 0
var _boards_cleared_streak: int = 0
var _score: int = 0
var _medal: String = "none"
var _reward_grit: int = 0
var _finished: bool = false
var _won: bool = false
var _pulse_phase: float = 0.0
var _last_timer_color_tier: int = -1
var _rng := RandomNumberGenerator.new()

# UI References
var _heading_lbl: Label = null
var _subheading_lbl: Label = null
var _lab_buttons: Dictionary = {}  # int -> Button
var _timer_val_lbl: Label = null
var _rot_val_lbl: Label = null
var _loads_val_lbl: Label = null
var _buff_val_lbl: Label = null
var _pcb_cap_lbl: Label = null
var _pcb_canvas: CircuitBoardCanvas = null
var _load_list: VBoxContainer = null
var _formula_body_lbl: Label = null
var _status_panel: PanelContainer = null
var _status_lbl: Label = null
var _result_lbl: Label = null
var _next_lab_btn: Button = null


func _init() -> void:
	super._init()
	name = "CircuitOverclockMinigame"
	minigame_id = MINIGAME_ID
	_accent_color = COL_PURDUE_GOLD_MATTE


func _process(delta: float) -> void:
	if not visible:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	# Keep current pulses smoothly animated on energized traces
	_pulse_phase = fposmod(_pulse_phase + dt * 1.45, 1.0)
	if _pcb_canvas != null:
		_pcb_canvas.pulse_phase = _pulse_phase
		_pcb_canvas.queue_redraw()

	if _finished or _showcase_mode:
		return

	_time_remaining = maxf(0.0, _time_remaining - dt)
	_update_timer_label()
	if _time_remaining <= 0.0:
		_finish_round(false, "LAB BENCH TIMER EXPIRED")


func _get_card_size_for_viewport(vp_size: Vector2) -> Vector2:
	var w: float = clampf(vp_size.x * 0.64, 880.0, 1260.0)
	var h: float = clampf(vp_size.y * 0.76, 600.0, 840.0)
	return Vector2(w, h)


func _on_modal_input(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var kev: InputEventKey = event as InputEventKey
	var kc: int = kev.physical_keycode
	if _pcb_canvas != null and not _finished:
		var cur: Vector2i = _pcb_canvas.cursor_cell
		if kc == KEY_UP or kc == KEY_W:
			_pcb_canvas.cursor_cell = Vector2i(posmod(cur.x - 1, _rows), cur.y)
			_pcb_canvas.queue_redraw()
			return true
		if kc == KEY_DOWN or kc == KEY_S:
			_pcb_canvas.cursor_cell = Vector2i(posmod(cur.x + 1, _rows), cur.y)
			_pcb_canvas.queue_redraw()
			return true
		if kc == KEY_LEFT or kc == KEY_A:
			_pcb_canvas.cursor_cell = Vector2i(cur.x, posmod(cur.y - 1, _cols))
			_pcb_canvas.queue_redraw()
			return true
		if kc == KEY_RIGHT or kc == KEY_D:
			_pcb_canvas.cursor_cell = Vector2i(cur.x, posmod(cur.y + 1, _cols))
			_pcb_canvas.queue_redraw()
			return true
		if kc == KEY_SPACE or kc == KEY_R:
			rotate_tile(cur.x, cur.y, 1)
			return true
	if kc in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_E, KEY_F, KEY_Q, KEY_G, KEY_X, KEY_H]:
		return true
	return false


# ==============================================================================
# Public & Deterministic API
# ==============================================================================

static func rotate_mask_cw(mask: int, steps: int = 1) -> int:
	var m: int = mask & 15
	var s: int = posmod(steps, 4)
	for _i: int in range(s):
		m = (((m & PORT_N) << 1) | ((m & PORT_E) << 1) | ((m & PORT_S) << 1) | ((m & PORT_W) >> 3)) & 15
	return m


func open_minigame(config: Dictionary = {}) -> void:
	var board_req: int = clampi(int(config.get("board", 1)), 1, 3)
	var seed_req: int = int(config.get("seed", -1))
	var should_pause: bool = bool(config.get("pause_tree", true))
	_showcase_mode = false

	open_modal(should_pause)
	load_board(board_req, seed_req)
	_play_sfx(&"hack_visor", -5.0, 1.06)


func load_board(board_idx: int, rng_seed: int = -1) -> Dictionary:
	_board_index = clampi(board_idx, 1, 3)
	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()

	_build_board_spec(_board_index)
	_scramble_board()
	_rotations_used = 0
	_score = 0
	_medal = "none"
	_reward_grit = 0
	_finished = false
	_won = false
	_prev_locked_loads = 0

	var res: Dictionary = solve_circuit()
	_prev_locked_loads = int(res.get("loads_locked_count", 0))
	if _pcb_canvas != null:
		_pcb_canvas.cursor_cell = Vector2i(2, 1)
	_refresh_ui()
	return res


func rotate_tile(row: int, col: int, steps: int = 1) -> Dictionary:
	if (
		_finished
		or _tiles.is_empty()
		or row < 0
		or row >= _rows
		or row >= _tiles.size()
		or col < 0
		or col >= _cols
		or col >= (_tiles[row] as Array).size()
	):
		return _last_solve.duplicate(true)
	var tile: Dictionary = _tiles[row][col] as Dictionary
	if not bool(tile.get("rotatable", false)):
		_play_sfx(&"hack_error", -7.0, 1.0)
		return _last_solve.duplicate(true)

	var rot: int = posmod(int(tile["rot"]) + steps, 4)
	tile["rot"] = rot
	tile["mask"] = rotate_mask_cw(int(tile["base_mask"]), rot)
	_rotations_used += 1
	_play_sfx(&"sfx_ui_click", -5.0, 1.0 + 0.03 * float(rot))

	var res: Dictionary = solve_circuit()
	var locked_now: int = int(res.get("loads_locked_count", 0))
	var has_overvolt: bool = bool(res.get("has_overvolt", false))

	if bool(res.get("all_loads_locked", false)):
		_finish_round(true, "ALL KCL LOAD NODES LOCKED WITHIN +/-%.2fV" % VOLTAGE_TOLERANCE_V)
	else:
		if locked_now > _prev_locked_loads:
			_play_sfx(&"sfx_brightspace_chime", -4.0, 1.05)
		elif has_overvolt:
			_play_sfx(&"hack_error", -6.5, 0.95)
		_prev_locked_loads = locked_now
		_refresh_ui()
	return res


func reset_board() -> Dictionary:
	if _tiles.is_empty():
		return {}
	for r: int in range(_rows):
		if r >= _tiles.size():
			break
		var tile_row: Array = _tiles[r] as Array
		var has_init_row: bool = r < _initial_rotations.size() and (_initial_rotations[r] is Array)
		var init_row: Array = (_initial_rotations[r] as Array) if has_init_row else []
		for c: int in range(_cols):
			if c >= tile_row.size():
				break
			var tile: Dictionary = tile_row[c] as Dictionary
			if bool(tile.get("rotatable", false)):
				var init_rot: int = int(init_row[c]) if c < init_row.size() else int(tile.get("rot", 0))
				tile["rot"] = init_rot
				tile["mask"] = rotate_mask_cw(int(tile["base_mask"]), init_rot)
	_rotations_used = 0
	_finished = false
	_won = false
	_medal = "none"
	_reward_grit = 0
	_time_remaining = _timer_max
	var res: Dictionary = solve_circuit()
	_prev_locked_loads = int(res.get("loads_locked_count", 0))
	_play_sfx(&"sfx_ui_click", -5.0, 0.90)
	_refresh_ui()
	return res


func apply_known_solution() -> Dictionary:
	if _tiles.is_empty():
		_build_board_spec(_board_index)
		_initial_rotations.clear()
		for r: int in range(_rows):
			var init_row: Array = []
			if r < _tiles.size():
				var tile_row: Array = _tiles[r] as Array
				for c: int in range(_cols):
					if c < tile_row.size():
						var t: Dictionary = tile_row[c] as Dictionary
						init_row.append(int(t.get("target_rot", int(t.get("rot", 0)))))
					else:
						init_row.append(0)
			_initial_rotations.append(init_row)
	for r: int in range(_rows):
		if r >= _tiles.size():
			break
		var tile_row: Array = _tiles[r] as Array
		for c: int in range(_cols):
			if c >= tile_row.size():
				break
			var tile: Dictionary = tile_row[c] as Dictionary
			if bool(tile.get("rotatable", false)):
				var tgt: int = int(tile["target_rot"])
				tile["rot"] = tgt
				tile["mask"] = rotate_mask_cw(int(tile["base_mask"]), tgt)
	var res: Dictionary = solve_circuit()
	if bool(res.get("all_loads_locked", false)) and not _finished:
		_finish_round(true, "VERIFIED ECE 20001 KCL SOLUTION LOCKED")
	else:
		_refresh_ui()
	return res


func solve_circuit() -> Dictionary:
	if _tiles.is_empty() or _tiles.size() < _rows:
		return {}
	for r_chk: int in range(_rows):
		if not (_tiles[r_chk] is Array) or (_tiles[r_chk] as Array).size() < _cols:
			return {}
	# Step 1: Reciprocal-port BFS from SOURCE tiles
	_energized.clear()
	_voltages.clear()
	_load_statuses.clear()
	for r: int in range(_rows):
		var erow: Array = []
		var vrow: Array = []
		for c: int in range(_cols):
			erow.append(false)
			vrow.append(0.0)
		_energized.append(erow)
		_voltages.append(vrow)

	var queue: Array[Vector2i] = []
	var energized_list: Array[Vector2i] = []
	for r: int in range(_rows):
		for c: int in range(_cols):
			var t: Dictionary = _tiles[r][c] as Dictionary
			if (t["kind"] as StringName) == &"source":
				_energized[r][c] = true
				var p := Vector2i(r, c)
				queue.append(p)
				energized_list.append(p)

	var head: int = 0
	while head < queue.size():
		var u: Vector2i = queue[head]
		head += 1
		var tu: Dictionary = _tiles[u.x][u.y] as Dictionary
		var umask: int = int(tu["mask"])
		for ds: Array in DIR_SPECS:
			var dbit: int = int(ds[0])
			if (umask & dbit) == 0:
				continue
			var nr: int = u.x + int(ds[1])
			var nc: int = u.y + int(ds[2])
			if nr < 0 or nr >= _rows or nc < 0 or nc >= _cols:
				continue
			var tv: Dictionary = _tiles[nr][nc] as Dictionary
			var opp_bit: int = int(ds[3])
			if (int(tv["mask"]) & opp_bit) == 0:
				continue
			if not bool(_energized[nr][nc]):
				_energized[nr][nc] = true
				var vp := Vector2i(nr, nc)
				queue.append(vp)
				energized_list.append(vp)

	# Step 2: Build PCB equipotential copper nets via Union-Find over (tile, port) terminals.
	# Zero-ohm copper tiles merge all their open ports into one net; resistor tiles (r_ohm > 0)
	# keep separate port terminals bridged by exact conductance G = 1 / r_ohm.
	var parent: Dictionary = {}  # Vector3i(r, c, port_bit) -> Vector3i
	for u: Vector2i in energized_list:
		var tu: Dictionary = _tiles[u.x][u.y] as Dictionary
		var umask: int = int(tu["mask"])
		var open_ports: Array[int] = []
		for ds: Array in DIR_SPECS:
			var dbit: int = int(ds[0])
			if (umask & dbit) != 0:
				open_ports.append(dbit)
				var term := Vector3i(u.x, u.y, dbit)
				parent[term] = term
		if float(tu.get("r_ohm", 0.0)) <= 0.0 and open_ports.size() >= 2:
			var p0 := Vector3i(u.x, u.y, open_ports[0])
			for i: int in range(1, open_ports.size()):
				_uf_union(parent, p0, Vector3i(u.x, u.y, open_ports[i]))

	for u: Vector2i in energized_list:
		var tu: Dictionary = _tiles[u.x][u.y] as Dictionary
		var umask: int = int(tu["mask"])
		for ds: Array in DIR_SPECS:
			var dbit: int = int(ds[0])
			if (umask & dbit) == 0:
				continue
			var nr: int = u.x + int(ds[1])
			var nc: int = u.y + int(ds[2])
			if nr < 0 or nr >= _rows or nc < 0 or nc >= _cols:
				continue
			if not bool(_energized[nr][nc]):
				continue
			var tv: Dictionary = _tiles[nr][nc] as Dictionary
			var opp_bit: int = int(ds[3])
			if (int(tv["mask"]) & opp_bit) != 0:
				_uf_union(parent, Vector3i(u.x, u.y, dbit), Vector3i(nr, nc, opp_bit))

	# Collect unique nets, fixed source voltages, load ground conductances, and resistor edges
	var net_list: Array[Vector3i] = []
	var net_seen: Dictionary = {}
	var fixed_v: Dictionary = {}  # net_root -> float
	var g_gnd: Dictionary = {}  # net_root -> float
	var net_adj: Dictionary = {}  # net_root -> Array[Array] ([nb_root, conductance])

	for term_var: Variant in parent.keys():
		var root: Vector3i = _uf_find(parent, term_var as Vector3i)
		if not net_seen.has(root):
			net_seen[root] = true
			net_list.append(root)
			g_gnd[root] = 0.0
			net_adj[root] = []

	for u: Vector2i in energized_list:
		var tu: Dictionary = _tiles[u.x][u.y] as Dictionary
		var umask: int = int(tu["mask"])
		var open_ports: Array[int] = []
		for ds: Array in DIR_SPECS:
			var dbit: int = int(ds[0])
			if (umask & dbit) != 0:
				open_ports.append(dbit)
		if open_ports.is_empty():
			continue
		var kind: StringName = tu["kind"] as StringName
		if kind == &"source":
			var n_src: Vector3i = _uf_find(parent, Vector3i(u.x, u.y, open_ports[0]))
			fixed_v[n_src] = float(tu.get("v_source", _v_source))
		elif kind == &"load":
			var rl: float = float(tu.get("r_load", 200.0))
			if rl > 0.0:
				var n_ld: Vector3i = _uf_find(parent, Vector3i(u.x, u.y, open_ports[0]))
				g_gnd[n_ld] = float(g_gnd[n_ld]) + (1.0 / rl)
		elif float(tu.get("r_ohm", 0.0)) > 0.0 and open_ports.size() == 2:
			var na: Vector3i = _uf_find(parent, Vector3i(u.x, u.y, open_ports[0]))
			var nb: Vector3i = _uf_find(parent, Vector3i(u.x, u.y, open_ports[1]))
			var g_res: float = 1.0 / float(tu["r_ohm"])
			if na != nb:
				(net_adj[na] as Array).append([nb, g_res])
				(net_adj[nb] as Array).append([na, g_res])

	# Step 3: 64-Iteration Gauss-Seidel Kirchhoff Current Law (KCL) Nodal Solver
	var v_net: Dictionary = {}
	for n_root: Vector3i in net_list:
		v_net[n_root] = float(fixed_v.get(n_root, 0.0))

	var max_residual: float = 0.0
	for _iter: int in range(KCL_MAX_ITERS):
		max_residual = 0.0
		for n_root: Vector3i in net_list:
			if fixed_v.has(n_root):
				continue
			var num: float = 0.0
			var den: float = float(g_gnd[n_root])
			for edge: Array in (net_adj[n_root] as Array):
				var nb: Vector3i = edge[0] as Vector3i
				var g: float = float(edge[1])
				num += g * float(v_net[nb])
				den += g
			var new_v: float = (num / den) if den > 0.0 else 0.0
			var diff: float = absf(new_v - float(v_net[n_root]))
			if diff > max_residual:
				max_residual = diff
			v_net[n_root] = new_v

	# Map solved net voltages back onto every energized tile
	for u: Vector2i in energized_list:
		var tu: Dictionary = _tiles[u.x][u.y] as Dictionary
		var umask: int = int(tu["mask"])
		var open_ports: Array[int] = []
		for ds: Array in DIR_SPECS:
			var dbit: int = int(ds[0])
			if (umask & dbit) != 0:
				open_ports.append(dbit)
		if open_ports.is_empty():
			_voltages[u.x][u.y] = 0.0
		elif float(tu.get("r_ohm", 0.0)) > 0.0 and open_ports.size() == 2:
			var va: float = float(v_net.get(_uf_find(parent, Vector3i(u.x, u.y, open_ports[0])), 0.0))
			var vb: float = float(v_net.get(_uf_find(parent, Vector3i(u.x, u.y, open_ports[1])), 0.0))
			_voltages[u.x][u.y] = 0.5 * (va + vb)
		else:
			_voltages[u.x][u.y] = float(v_net.get(_uf_find(parent, Vector3i(u.x, u.y, open_ports[0])), 0.0))

	# Step 4: Load Compliance Check
	var loads_arr: Array[Dictionary] = []
	var loads_locked: int = 0
	var has_overvolt: bool = false
	for r: int in range(_rows):
		for c: int in range(_cols):
			var t: Dictionary = _tiles[r][c] as Dictionary
			if (t["kind"] as StringName) != &"load":
				continue
			var is_en: bool = bool(_energized[r][c])
			var v_actual: float = float(_voltages[r][c])
			var v_tgt: float = float(t.get("v_target", 5.0))
			var status: String = "DISCONNECTED"
			if is_en:
				if absf(v_actual - v_tgt) <= VOLTAGE_TOLERANCE_V:
					status = "LOCKED"
					loads_locked += 1
				elif v_actual > v_tgt + VOLTAGE_TOLERANCE_V:
					status = "OVERVOLT"
					has_overvolt = true
				else:
					status = "UNDERVOLT"
			_load_statuses[Vector2i(r, c)] = status
			loads_arr.append({
				"label": str(t.get("label", "L")),
				"row": r,
				"col": c,
				"energized": is_en,
				"voltage": v_actual,
				"target": v_tgt,
				"r_load": float(t.get("r_load", 200.0)),
				"status": status,
			})

	var all_locked: bool = (not loads_arr.is_empty()) and (loads_locked == loads_arr.size())
	_last_solve = {
		"board": _board_index,
		"all_loads_locked": all_locked,
		"loads_locked_count": loads_locked,
		"loads_total": loads_arr.size(),
		"has_overvolt": has_overvolt,
		"loads": loads_arr,
		"net_count": net_list.size(),
		"iterations": KCL_MAX_ITERS,
		"residual_v": max_residual,
	}
	return _last_solve.duplicate(true)


func get_state_snapshot() -> Dictionary:
	return {
		"minigame_id": MINIGAME_ID,
		"is_open": visible,
		"board": _board_index,
		"board_label": _board_label,
		"rows": _rows,
		"cols": _cols,
		"v_source": _v_source,
		"rotations_used": _rotations_used,
		"par_rotations": _par_rotations,
		"time_remaining": _time_remaining,
		"score": _score,
		"medal": _medal,
		"reward_grit": _reward_grit,
		"finished": _finished,
		"won": _won,
		"showcase_mode": _showcase_mode,
		"circuit": _last_solve.duplicate(true),
	}


func stage_showcase_state() -> void:
	_showcase_mode = true
	open_modal(false)
	load_board(2, 20001)
	_showcase_mode = true
	# Set Upper Branch solved (6.0V LOCKED) and Lower Branch 1 rotation away from 4.0V
	for r: int in range(_rows):
		for c: int in range(_cols):
			var tile: Dictionary = _tiles[r][c] as Dictionary
			if bool(tile.get("rotatable", false)):
				var tgt: int = int(tile["target_rot"])
				if r == 4 and c == 2:
					tile["rot"] = posmod(tgt + 1, 4)
				else:
					tile["rot"] = tgt
				tile["mask"] = rotate_mask_cw(int(tile["base_mask"]), int(tile["rot"]))
	_rotations_used = 9
	_time_remaining = 62.5
	solve_circuit()
	_refresh_ui()


# ==============================================================================
# Union-Find Helpers & 3 Verified ECE 20001 Lab Boards
# ==============================================================================

func _uf_find(parent: Dictionary, x: Vector3i) -> Vector3i:
	var cur: Vector3i = x
	while (parent[cur] as Vector3i) != cur:
		var nxt: Vector3i = parent[cur] as Vector3i
		parent[cur] = parent[nxt]
		cur = nxt
	return cur


func _uf_union(parent: Dictionary, a: Vector3i, b: Vector3i) -> void:
	var ra: Vector3i = _uf_find(parent, a)
	var rb: Vector3i = _uf_find(parent, b)
	if ra != rb:
		parent[rb] = ra


func _make_tile(
	kind: StringName,
	base_mask: int,
	target_rot: int = 0,
	rotatable: bool = false,
	r_ohm: float = 0.0,
	v_source: float = 0.0,
	r_load: float = 0.0,
	v_target: float = 0.0,
	label: String = ""
) -> Dictionary:
	var norm_rot: int = posmod(target_rot, 4)
	return {
		"kind": kind,
		"base_mask": base_mask,
		"target_rot": norm_rot,
		"rot": norm_rot,
		"mask": rotate_mask_cw(base_mask, norm_rot),
		"rotatable": rotatable,
		"r_ohm": r_ohm,
		"v_source": v_source,
		"r_load": r_load,
		"v_target": v_target,
		"label": label,
	}


func _build_board_spec(board_idx: int) -> void:
	_tiles.clear()
	if board_idx == 1:
		# LAB 01: 10V Voltage Divider -> 5.0V via 200R (100R lower distractor = 6.67V OVERVOLT)
		_rows = 5
		_cols = 5
		_v_source = 10.0
		_par_rotations = 10
		_timer_max = 75.0
		_time_remaining = 75.0
		_base_grit = 140
		_board_label = "LAB 01  ·  VOLTAGE DIVIDER (10V → 5.0V)"
		_board_formula_hint = "V_L1 = V_src * R_L / (R_series + R_L)\n10V * 200Ω / (200Ω + 200Ω) = 5.00V\nAvoid the 100Ω branch (6.67V OVERVOLT)!"
	elif board_idx == 2:
		# LAB 02: 12V Dual Kirchhoff Branch -> 6.0V + 4.0V
		_rows = 5
		_cols = 5
		_v_source = 12.0
		_par_rotations = 16
		_timer_max = 90.0
		_time_remaining = 90.0
		_base_grit = 240
		_board_label = "LAB 02  ·  DUAL KIRCHHOFF BRANCH (12V → 6.0V, 4.0V)"
		_board_formula_hint = "Split 12V via TEE bus into 2 parallel dividers:\nL1: 12V * 200Ω / (200Ω + 200Ω) = 6.00V\nL2: 12V * 100Ω / (200Ω + 100Ω) = 4.00V"
	else:
		# LAB 03: 24V Lorentz Railgun Bus -> 12.0V + 8.0V + 6.0V
		_rows = 6
		_cols = 6
		_v_source = 24.0
		_par_rotations = 24
		_timer_max = 110.0
		_time_remaining = 110.0
		_base_grit = 380
		_board_label = "LAB 03  ·  LORENTZ RAILGUN BUS (24V → 12V, 8V, 6V)"
		_board_formula_hint = "Cascade 2 TEE splitters for 3 railgun caps:\nL1: 24V * 200/(200+200) = 12.0V\nL2: 24V * 200/(400+200) = 8.0V\nL3: 24V * 100/(300+100) = 6.0V"

	for r: int in range(_rows):
		var row_arr: Array = []
		for c: int in range(_cols):
			row_arr.append(_make_tile(&"empty", 0))
		_tiles.append(row_arr)

	# Base masks: STRAIGHT=N|S(5), ELBOW=N|E(3), TEE=N|E|S(7), RES_STRAIGHT=N|S(5)
	# Rotations CW:
	# STRAIGHT(5): rot 0=N|S(5), rot 1=E|W(10)
	# ELBOW(3):    rot 0=N|E(3), rot 1=E|S(6), rot 2=S|W(12), rot 3=N|W(9)
	# TEE(7):      rot 0=N|E|S(7), rot 1=E|S|W(14), rot 2=N|S|W(13), rot 3=N|E|W(11)
	if board_idx == 1:
		_tiles[2][0] = _make_tile(&"source", PORT_E, 0, false, 0.0, 10.0)
		_tiles[2][1] = _make_tile(&"elbow", PORT_N | PORT_E, 3, true)  # N|W
		_tiles[1][1] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)  # N|S
		_tiles[0][1] = _make_tile(&"elbow", PORT_N | PORT_E, 1, true)  # E|S
		_tiles[0][2] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 200.0)  # E|W
		_tiles[0][3] = _make_tile(&"elbow", PORT_N | PORT_E, 2, true)  # S|W
		_tiles[1][3] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)  # N|S
		_tiles[2][3] = _make_tile(&"elbow", PORT_N | PORT_E, 0, true)  # N|E
		_tiles[2][4] = _make_tile(&"load", PORT_W, 0, false, 0.0, 0.0, 200.0, 5.0, "L1")
		_tiles[2][2] = _make_tile(&"blocked", 0, 0, false, 0.0, 0.0, 0.0, 0.0, "ECE-2K1")
		# Lower 100R distractor branch (produces 6.67V OVERVOLT if routed south)
		_tiles[3][1] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)
		_tiles[4][1] = _make_tile(&"elbow", PORT_N | PORT_E, 0, true)  # N|E
		_tiles[4][2] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 100.0)  # E|W
		_tiles[4][3] = _make_tile(&"elbow", PORT_N | PORT_E, 3, true)  # N|W
		_tiles[3][3] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)
	elif board_idx == 2:
		_tiles[2][0] = _make_tile(&"source", PORT_E, 0, false, 0.0, 12.0)
		_tiles[2][1] = _make_tile(&"tee", PORT_N | PORT_E | PORT_S, 2, true)  # N|S|W
		# Upper 6.0V branch
		_tiles[1][1] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)
		_tiles[0][1] = _make_tile(&"elbow", PORT_N | PORT_E, 1, true)  # E|S
		_tiles[0][2] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 200.0)
		_tiles[0][3] = _make_tile(&"straight", PORT_N | PORT_S, 1, true)
		_tiles[0][4] = _make_tile(&"load", PORT_W, 0, false, 0.0, 0.0, 200.0, 6.0, "L1")
		# Lower 4.0V branch
		_tiles[3][1] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)
		_tiles[4][1] = _make_tile(&"elbow", PORT_N | PORT_E, 0, true)  # N|E
		_tiles[4][2] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 200.0)
		_tiles[4][3] = _make_tile(&"straight", PORT_N | PORT_S, 1, true)
		_tiles[4][4] = _make_tile(&"load", PORT_W, 0, false, 0.0, 0.0, 100.0, 4.0, "L2")
		# Keep-outs & center decoy
		_tiles[2][2] = _make_tile(&"blocked", 0, 0, false, 0.0, 0.0, 0.0, 0.0, "KCL-IC")
		_tiles[2][3] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 100.0)
		_tiles[2][4] = _make_tile(&"blocked", 0, 0, false, 0.0, 0.0, 0.0, 0.0, "GND-0V")
	else:
		_tiles[2][0] = _make_tile(&"source", PORT_E, 0, false, 0.0, 24.0)
		_tiles[2][1] = _make_tile(&"tee", PORT_N | PORT_E | PORT_S, 2, true)  # N|S|W
		_tiles[1][1] = _make_tile(&"tee", PORT_N | PORT_E | PORT_S, 0, true)  # N|E|S
		# Branch A (12.0V)
		_tiles[0][1] = _make_tile(&"elbow", PORT_N | PORT_E, 1, true)  # E|S
		_tiles[0][2] = _make_tile(&"straight", PORT_N | PORT_S, 1, true)  # E|W
		_tiles[0][3] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 200.0)
		_tiles[0][4] = _make_tile(&"straight", PORT_N | PORT_S, 1, true)
		_tiles[0][5] = _make_tile(&"load", PORT_W, 0, false, 0.0, 0.0, 200.0, 12.0, "L1")
		# Branch B (8.0V via 200R + 200R = 400R series)
		_tiles[1][2] = _make_tile(&"elbow", PORT_N | PORT_E, 2, true)  # S|W
		_tiles[2][2] = _make_tile(&"elbow", PORT_N | PORT_E, 0, true)  # N|E
		_tiles[2][3] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 200.0)
		_tiles[2][4] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 200.0)
		_tiles[2][5] = _make_tile(&"load", PORT_W, 0, false, 0.0, 0.0, 200.0, 8.0, "L2")
		# Branch C (6.0V via 300R into 100R load)
		_tiles[3][1] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)
		_tiles[4][1] = _make_tile(&"straight", PORT_N | PORT_S, 0, true)
		_tiles[5][1] = _make_tile(&"elbow", PORT_N | PORT_E, 0, true)  # N|E
		_tiles[5][2] = _make_tile(&"straight", PORT_N | PORT_S, 1, true)
		_tiles[5][3] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 1, true, 300.0)
		_tiles[5][4] = _make_tile(&"straight", PORT_N | PORT_S, 1, true)
		_tiles[5][5] = _make_tile(&"load", PORT_W, 0, false, 0.0, 0.0, 100.0, 6.0, "L3")
		# Keep-outs & decoys
		_tiles[3][3] = _make_tile(&"blocked", 0, 0, false, 0.0, 0.0, 0.0, 0.0, "RAIL-IC")
		_tiles[4][3] = _make_tile(&"blocked", 0, 0, false, 0.0, 0.0, 0.0, 0.0, "CAP-BNK")
		_tiles[1][4] = _make_tile(&"blocked", 0, 0, false, 0.0, 0.0, 0.0, 0.0, "SHUNT")
		_tiles[3][4] = _make_tile(&"elbow", PORT_N | PORT_E, 1, true)
		_tiles[4][4] = _make_tile(&"resistor_straight", PORT_N | PORT_S, 0, true, 100.0)


func _scramble_board() -> void:
	_initial_rotations.clear()
	for r: int in range(_rows):
		var init_row: Array = []
		for c: int in range(_cols):
			var tile: Dictionary = _tiles[r][c] as Dictionary
			if bool(tile.get("rotatable", false)):
				var kind: StringName = tile["kind"] as StringName
				var tgt: int = int(tile["target_rot"])
				var offset: int = 1
				if kind == &"straight" or kind == &"resistor_straight":
					# 180-deg flip leaves straight unchanged; scramble 90 deg or leave ~25% aligned
					offset = 1 if (_rng.randf() < 0.78) else 0
				else:
					offset = _rng.randi_range(1, 3)
				var scram: int = posmod(tgt + offset, 4)
				tile["rot"] = scram
				tile["mask"] = rotate_mask_cw(int(tile["base_mask"]), scram)
				init_row.append(scram)
			else:
				init_row.append(int(tile["rot"]))
		_initial_rotations.append(init_row)

	# Guarantee scrambled starting board is NEVER already solved
	var check: Dictionary = solve_circuit()
	if bool(check.get("all_loads_locked", false)):
		var key_tile: Dictionary = _tiles[2][1] as Dictionary
		if bool(key_tile.get("rotatable", false)):
			var forced: int = posmod(int(key_tile["target_rot"]) + 1, 4)
			key_tile["rot"] = forced
			key_tile["mask"] = rotate_mask_cw(int(key_tile["base_mask"]), forced)
			_initial_rotations[2][1] = forced


func _evaluate_medal(score_val: int, did_win: bool) -> String:
	if not did_win:
		return "none"
	if score_val >= 1400:
		return "gold"
	if score_val >= 950:
		return "silver"
	if score_val >= 550:
		return "bronze"
	return "none"


func _finish_round(did_win: bool, reason: String) -> void:
	if _finished:
		return
	_finished = true
	_won = did_win

	if did_win:
		_boards_cleared_streak += 1
		var rot_bonus: int = clampi((_par_rotations - _rotations_used) * 25, -150, 250)
		var time_bonus: int = int(round(_time_remaining * 5.0))
		_score = maxi(100, 450 * _board_index + rot_bonus + time_bonus)
		_medal = _evaluate_medal(_score, true)
		var scale: float = 1.25 if _medal == "gold" else (1.10 if _medal == "silver" else 1.0)
		_reward_grit = int(round(float(_base_grit) * scale))

		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"activate_weapon_overcharge"):
			gs.call(&"activate_weapon_overcharge", OVERCHARGE_DURATION_SEC, OVERCHARGE_MULTIPLIER)
		_play_sfx(&"sfx_mission_complete", -2.5, 1.04)
	else:
		_boards_cleared_streak = 0
		_score = 0
		_medal = "none"
		_reward_grit = 0
		_play_sfx(&"sfx_player_damaged_emp", -3.0, 0.94)

	var extra: Dictionary = {
		"board": _board_index,
		"rotations_used": _rotations_used,
		"par_rotations": _par_rotations,
		"reason": reason,
		"weapon_overcharge_applied": did_win,
		"overcharge_sec": OVERCHARGE_DURATION_SEC if did_win else 0.0,
		"overcharge_mult": OVERCHARGE_MULTIPLIER if did_win else 1.0,
	}
	if not _showcase_mode:
		_commit_minigame_result(MINIGAME_ID, _score, _medal, did_win, _reward_grit, _boards_cleared_streak, extra)

	_refresh_ui()
	if _status_lbl != null:
		_status_lbl.text = ("CALIBRATION COMPLETE  ·  " + reason) if did_win else ("CALIBRATION FAILED  ·  " + reason)
		_style_label(_status_lbl, &"display_semibold", 13, COL_SAGE_OK if did_win else COL_CRIMSON_MUTED)
	if _status_panel != null:
		var fin_col: Color = COL_SAGE_OK if did_win else COL_CRIMSON_MUTED
		_status_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, fin_col, 2, 2, 14.0, 10.0))


# ==============================================================================
# UI Construction & Visual Refresh
# ==============================================================================

func _build_content(root_vbox: VBoxContainer) -> void:
	# 1. Header Row
	var header_row := HBoxContainer.new()
	header_row.name = "HeaderRow"
	header_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header_row)

	var head_left := VBoxContainer.new()
	head_left.name = "HeaderLeft"
	head_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_left.add_theme_constant_override("separation", 2)
	header_row.add_child(head_left)

	_heading_lbl = Label.new()
	_heading_lbl.name = "HeadingLbl"
	_heading_lbl.text = "ECE 20001 CIRCUIT OVERCLOCK"
	_style_label(_heading_lbl, &"display_bold", 22, COL_OFF_WHITE)
	head_left.add_child(_heading_lbl)

	_subheading_lbl = Label.new()
	_subheading_lbl.name = "SubHeadingLbl"
	_subheading_lbl.text = "LINEAR CIRCUIT ANALYSIS I  ·  KIRCHHOFF NODAL SOLVER"
	_style_label(_subheading_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	head_left.add_child(_subheading_lbl)

	var lab_row := HBoxContainer.new()
	lab_row.name = "BoardRow"
	lab_row.add_theme_constant_override("separation", 6)
	header_row.add_child(lab_row)

	_lab_buttons.clear()
	var lab_names: Array[String] = ["LAB 01 · 10V", "LAB 02 · 12V", "LAB 03 · 24V"]
	for idx: int in [1, 2, 3]:
		var lb := Button.new()
		lb.name = "LabBtn_%d" % idx
		lb.text = lab_names[idx - 1]
		lb.custom_minimum_size = Vector2(114.0, 34.0)
		_style_button(lb, COL_PURDUE_GOLD_MATTE, idx == _board_index, false, 12)
		lb.pressed.connect(_on_lab_btn_pressed.bind(idx))
		lab_row.add_child(lb)
		_lab_buttons[idx] = lb

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "ESC"
	close_btn.custom_minimum_size = Vector2(58.0, 34.0)
	_style_button(close_btn, COL_CRIMSON_MUTED, false, false, 12)
	close_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	lab_row.add_child(close_btn)

	root_vbox.add_child(_make_hairline_divider("HeaderDivider", COL_HAIRLINE_SUBTLE, 1.0, false))

	# 2. Telemetry Row
	var telem_row := HBoxContainer.new()
	telem_row.name = "TelemetryRow"
	telem_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(telem_row)

	var t_card := _make_stat_tile("TimerCard", "BENCH CLOCK", "75.0s", COL_OFF_WHITE, 0.9)
	_timer_val_lbl = t_card.get_meta(&"val_lbl") as Label
	_last_timer_color_tier = -1
	telem_row.add_child(t_card)

	var r_card := _make_stat_tile("RotCard", "ROTATIONS  ·  PAR", "0 / 10", COL_OFF_WHITE, 0.95)
	_rot_val_lbl = r_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(r_card)

	var l_card := _make_stat_tile("LoadsCard", "LOAD NODES LOCKED", "0 / 1", COL_OFF_WHITE, 0.95)
	_loads_val_lbl = l_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(l_card)

	var b_card := _make_stat_tile("BuffCard", "OVERCLOCK REWARD", "+140 GRIT  ·  +25% WEAPON DMG (60s)", COL_PURDUE_GOLD_MATTE, 1.6)
	_buff_val_lbl = b_card.get_meta(&"val_lbl") as Label
	_style_label(_buff_val_lbl, &"mono_bold", 13, COL_PURDUE_GOLD_MATTE)
	telem_row.add_child(b_card)

	# 3. Main Split Workspace
	var ws_row := HBoxContainer.new()
	ws_row.name = "WorkspaceRow"
	ws_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ws_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ws_row.add_theme_constant_override("separation", 14)
	root_vbox.add_child(ws_row)

	# Left: Architectural Schematic Canvas
	var pcb_panel := PanelContainer.new()
	pcb_panel.name = "PcbPanel"
	pcb_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pcb_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pcb_panel.size_flags_stretch_ratio = 1.25
	pcb_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 12.0))
	ws_row.add_child(pcb_panel)

	var pcb_vb := VBoxContainer.new()
	pcb_vb.name = "PcbVBox"
	pcb_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pcb_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pcb_vb.add_theme_constant_override("separation", 8)
	pcb_panel.add_child(pcb_vb)

	var pcb_head := HBoxContainer.new()
	pcb_head.name = "PcbHeadRow"
	pcb_vb.add_child(pcb_head)

	_pcb_cap_lbl = Label.new()
	_pcb_cap_lbl.name = "PcbCapLbl"
	_pcb_cap_lbl.text = "LAB 01  ·  VOLTAGE DIVIDER"
	_pcb_cap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(_pcb_cap_lbl, &"display_semibold", 14, COL_OFF_WHITE)
	pcb_head.add_child(_pcb_cap_lbl)

	var hint_lbl := Label.new()
	hint_lbl.name = "PcbHintLbl"
	hint_lbl.text = "LMB: CW 90°  ·  RMB: CCW 90°"
	_style_label(hint_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	pcb_head.add_child(hint_lbl)

	_pcb_canvas = CircuitBoardCanvas.new()
	_pcb_canvas.font_mono = _get_theme_font(&"mono_bold")
	_pcb_canvas.font_micro = _get_theme_font(&"micro")
	_pcb_canvas.tile_clicked.connect(_on_canvas_tile_clicked)
	pcb_vb.add_child(_pcb_canvas)

	# Right: Load Compliance + Schematic Reference + Status
	var side_col := VBoxContainer.new()
	side_col.name = "SideCol"
	side_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.size_flags_stretch_ratio = 0.85
	side_col.add_theme_constant_override("separation", 10)
	ws_row.add_child(side_col)

	var load_panel := PanelContainer.new()
	load_panel.name = "LoadPanel"
	load_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	load_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 12.0))
	side_col.add_child(load_panel)

	var load_vb := VBoxContainer.new()
	load_vb.name = "LoadVBox"
	load_vb.add_theme_constant_override("separation", 8)
	load_panel.add_child(load_vb)

	var load_head := Label.new()
	load_head.name = "LoadHeadLbl"
	load_head.text = "LOAD COMPLIANCE"
	_style_label(load_head, &"micro", 11, COL_PURDUE_GOLD_MATTE, false)
	load_vb.add_child(load_head)

	_load_list = VBoxContainer.new()
	_load_list.name = "LoadList"
	_load_list.add_theme_constant_override("separation", 8)
	load_vb.add_child(_load_list)

	var formula_panel := PanelContainer.new()
	formula_panel.name = "FormulaPanel"
	formula_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 14.0, 10.0))
	side_col.add_child(formula_panel)

	var f_vb := VBoxContainer.new()
	f_vb.name = "FormulaVBox"
	f_vb.add_theme_constant_override("separation", 4)
	formula_panel.add_child(f_vb)

	var f_head := Label.new()
	f_head.name = "FormulaHeadLbl"
	f_head.text = "SCHEMATIC REFERENCE"
	_style_label(f_head, &"micro", 10, COL_PURDUE_GOLD_MATTE, false)
	f_vb.add_child(f_head)

	_formula_body_lbl = Label.new()
	_formula_body_lbl.name = "FormulaBodyLbl"
	_formula_body_lbl.text = ""
	_formula_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_formula_body_lbl, &"mono_regular", 12, COL_OFF_WHITE, false)
	f_vb.add_child(_formula_body_lbl)

	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	_status_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, COL_PURDUE_GOLD_MATTE, 2, 2, 14.0, 10.0))
	side_col.add_child(_status_panel)

	var st_vb := VBoxContainer.new()
	st_vb.name = "StatusVBox"
	st_vb.add_theme_constant_override("separation", 4)
	_status_panel.add_child(st_vb)

	_status_lbl = Label.new()
	_status_lbl.name = "StatusLbl"
	_status_lbl.text = "ROTATE PCB TRACES TO MATCH EVERY LOAD TARGET VOLTAGE"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_status_lbl, &"display_semibold", 13, COL_PURDUE_GOLD_MATTE)
	st_vb.add_child(_status_lbl)

	_result_lbl = Label.new()
	_result_lbl.name = "ResultLbl"
	_result_lbl.text = "Tolerance: +/-0.25V per load. Solve to engage +25% Weapon Overcharge."
	_result_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_result_lbl, &"body_regular", 12, COL_SLATE_MUTED, false)
	st_vb.add_child(_result_lbl)

	# 4. Footer Actions
	var footer_row := HBoxContainer.new()
	footer_row.name = "FooterRow"
	footer_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(footer_row)

	var reset_btn := Button.new()
	reset_btn.name = "ResetBtn"
	reset_btn.text = "RESET BOARD"
	reset_btn.custom_minimum_size = Vector2(160.0, 38.0)
	_style_button(reset_btn, COL_PURDUE_GOLD_MATTE, false, false, 13)
	reset_btn.pressed.connect(func() -> void:
		_showcase_mode = false
		reset_board()
	)
	footer_row.add_child(reset_btn)

	var spacer := Control.new()
	spacer.name = "FooterSpacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(spacer)

	_next_lab_btn = Button.new()
	_next_lab_btn.name = "NextLabBtn"
	_next_lab_btn.text = "NEXT LAB BOARD"
	_next_lab_btn.custom_minimum_size = Vector2(180.0, 38.0)
	_next_lab_btn.visible = false
	_style_button(_next_lab_btn, COL_SAGE_OK, true, false, 13)
	_next_lab_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 1.08)
		_showcase_mode = false
		load_board(mini(3, _board_index + 1), -1)
	)
	footer_row.add_child(_next_lab_btn)

	var exit_btn := Button.new()
	exit_btn.name = "ExitBtn"
	exit_btn.text = "CLOSE BENCH  [ESC]"
	exit_btn.custom_minimum_size = Vector2(180.0, 38.0)
	_style_button(exit_btn, COL_CRIMSON_MUTED, false, false, 13)
	exit_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	footer_row.add_child(exit_btn)


func _make_stat_tile(node_name: String, cap: String, val_text: String, accent: Color, stretch: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = node_name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = stretch
	card.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 8.0))
	var vb := VBoxContainer.new()
	vb.name = node_name + "_VBox"
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)

	var cap_lbl := Label.new()
	cap_lbl.name = node_name + "_Cap"
	cap_lbl.text = cap
	_style_label(cap_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	vb.add_child(cap_lbl)

	var val_lbl := Label.new()
	val_lbl.name = node_name + "_Val"
	val_lbl.text = val_text
	_style_label(val_lbl, &"mono_bold", 18, accent)
	vb.add_child(val_lbl)

	card.set_meta(&"val_lbl", val_lbl)
	return card


func _refresh_ui() -> void:
	if not _ui_built:
		return

	for key: Variant in _lab_buttons.keys():
		var idx: int = int(key)
		var btn: Button = _lab_buttons[key] as Button
		_style_button(btn, COL_PURDUE_GOLD_MATTE, idx == _board_index, false, 12)

	if _pcb_cap_lbl != null:
		_pcb_cap_lbl.text = _board_label
	if _formula_body_lbl != null:
		_formula_body_lbl.text = _board_formula_hint
	_update_timer_label()
	if _rot_val_lbl != null:
		_rot_val_lbl.text = "%d / %d" % [_rotations_used, _par_rotations]
	var locked_c: int = int(_last_solve.get("loads_locked_count", 0))
	var total_c: int = int(_last_solve.get("loads_total", 1))
	if _loads_val_lbl != null:
		_loads_val_lbl.text = "%d / %d" % [locked_c, total_c]
		_style_label(_loads_val_lbl, &"mono_bold", 18, COL_SAGE_OK if locked_c == total_c else COL_OFF_WHITE)
	if _buff_val_lbl != null:
		if _finished and _won:
			_buff_val_lbl.text = "+%d GRIT  ·  +25%% WEAPON DMG (60s)" % _reward_grit
		else:
			_buff_val_lbl.text = "+%d GRIT  ·  +25%% WEAPON DMG (60s)" % _base_grit

	# Sync PCB canvas
	if _pcb_canvas != null:
		_pcb_canvas.grid_rows = _rows
		_pcb_canvas.grid_cols = _cols
		_pcb_canvas.tiles = _tiles
		_pcb_canvas.energized = _energized
		_pcb_canvas.voltages = _voltages
		_pcb_canvas.load_statuses = _load_statuses
		_pcb_canvas.queue_redraw()

	# Rebuild load compliance rows (detach before queue_free for same-frame child hygiene)
	if _load_list != null:
		for ch: Node in _load_list.get_children():
			_load_list.remove_child(ch)
			ch.queue_free()
		var loads_arr: Array = _last_solve.get("loads", []) as Array
		for i: int in range(loads_arr.size()):
			var ld: Dictionary = loads_arr[i] as Dictionary
			var st: String = str(ld.get("status", "DISCONNECTED"))
			var st_col: Color = COL_SLATE_MUTED
			var st_badge: String = "OPEN"
			if st == "LOCKED":
				st_col = COL_SAGE_OK
				st_badge = "LOCKED ✓"
			elif st == "OVERVOLT":
				st_col = COL_CRIMSON_MUTED
				st_badge = "OVERVOLT"
			elif st == "UNDERVOLT":
				st_col = COL_PURDUE_GOLD_MATTE
				st_badge = "UNDERVOLT"

			var row_card := PanelContainer.new()
			row_card.name = "LoadRow_%d" % i
			var is_active_load: bool = (st != "DISCONNECTED")
			var bg: Color = Color(
				lerpf(COL_MATTE_BG_ELEVATED.r, st_col.r, 0.10),
				lerpf(COL_MATTE_BG_ELEVATED.g, st_col.g, 0.10),
				lerpf(COL_MATTE_BG_ELEVATED.b, st_col.b, 0.10),
				0.90
			) if is_active_load else COL_MATTE_BG_ELEVATED
			row_card.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(
				bg,
				COL_HAIRLINE_SUBTLE,
				st_col if is_active_load else Color(0.0, 0.0, 0.0, 0.0),
				2 if is_active_load else 0,
				2,
				12.0,
				8.0
			))
			_load_list.add_child(row_card)

			var hb := HBoxContainer.new()
			hb.name = "LoadHBox_%d" % i
			hb.add_theme_constant_override("separation", 8)
			row_card.add_child(hb)

			var left_vb := VBoxContainer.new()
			left_vb.name = "LoadLeft_%d" % i
			left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			left_vb.add_theme_constant_override("separation", 2)
			hb.add_child(left_vb)

			var id_lbl := Label.new()
			id_lbl.name = "LoadId_%d" % i
			id_lbl.text = "NODE %s  (R_L = %dΩ)" % [str(ld.get("label", "L")), int(round(float(ld.get("r_load", 200.0))))]
			_style_label(id_lbl, &"display_semibold", 13, COL_OFF_WHITE)
			left_vb.add_child(id_lbl)

			var v_lbl := Label.new()
			v_lbl.name = "LoadVolt_%d" % i
			var v_act: float = float(ld.get("voltage", 0.0))
			var v_tgt: float = float(ld.get("target", 5.0))
			v_lbl.text = "MEASURED %.2fV  ·  TARGET %.2fV" % [v_act, v_tgt]
			_style_label(v_lbl, &"mono_bold", 12, st_col)
			left_vb.add_child(v_lbl)

			var badge := Label.new()
			badge.name = "LoadBadge_%d" % i
			badge.text = st_badge
			badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_style_label(badge, &"mono_bold", 12, st_col)
			hb.add_child(badge)

	# Status & footer buttons
	if _status_lbl != null and not _finished:
		if bool(_last_solve.get("has_overvolt", false)):
			_status_lbl.text = "WARNING: OVERVOLT DETECTED — ROUTE THROUGH HIGHER RESISTANCE"
			_style_label(_status_lbl, &"display_semibold", 13, COL_CRIMSON_MUTED)
			if _status_panel != null:
				_status_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, COL_CRIMSON_MUTED, 2, 2, 14.0, 10.0))
		else:
			_status_lbl.text = "ROTATE PCB TRACES TO LOCK ALL %d LOAD NODES" % total_c
			_style_label(_status_lbl, &"display_semibold", 13, COL_PURDUE_GOLD_MATTE)
			if _status_panel != null:
				_status_panel.add_theme_stylebox_override(&"panel", _make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, COL_PURDUE_GOLD_MATTE, 2, 2, 14.0, 10.0))
	if _result_lbl != null:
		if _finished and _won:
			_result_lbl.text = "%s MEDAL  ·  SCORE %s  ·  +%d GRIT  ·  +25%% WEAPON OVERCHARGE (60s)" % [
				_medal.to_upper(),
				_format_int_commas(_score),
				_reward_grit,
			]
			_style_label(_result_lbl, &"mono_bold", 12, _medal_color(_medal))
		elif _finished:
			_result_lbl.text = "SELECT RESET BOARD OR ANOTHER LAB TO TRY AGAIN"
			_style_label(_result_lbl, &"mono_regular", 12, COL_SLATE_MUTED, false)
		else:
			_result_lbl.text = "Tolerance: +/-0.25V per load. Solve to engage +25% Weapon Overcharge (60s)."
			_style_label(_result_lbl, &"body_regular", 12, COL_SLATE_MUTED, false)

	if _next_lab_btn != null:
		_next_lab_btn.visible = _finished and _won and _board_index < 3


func _update_timer_label() -> void:
	if _timer_val_lbl == null:
		return
	_timer_val_lbl.text = "%.1fs" % _time_remaining
	var tier: int = 2 if _time_remaining <= 10.0 else (1 if _time_remaining <= 20.0 else 0)
	if tier != _last_timer_color_tier:
		_last_timer_color_tier = tier
		var t_col: Color = COL_CRIMSON_MUTED if tier == 2 else (COL_PURDUE_GOLD_MATTE if tier == 1 else COL_OFF_WHITE)
		_style_label(_timer_val_lbl, &"mono_bold", 18, t_col)


func _on_canvas_tile_clicked(row: int, col: int, steps: int) -> void:
	if _showcase_mode:
		_showcase_mode = false
	rotate_tile(row, col, steps)


func _on_lab_btn_pressed(board_idx: int) -> void:
	_play_sfx(&"sfx_ui_click", -5.0, 1.04)
	_showcase_mode = false
	load_board(board_idx, -1)
