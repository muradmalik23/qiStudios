class_name BoilerKeyBreachMinigame
extends "res://ui/minigames/MinigameModalBase.gd"
## Minigame 1: BoilerKey Authentication Breach (M_REMASTER_UI — Plate 10 Showcase).
## Guaranteed-solvable 4x4 / 5x5 alternating Row & Column hex-matrix buffer hack across 3 Tiers
## (FRESHMAN / JUNIOR / ROOT) paired with an oscillating Duo-Token Push timing bar.
## Awards Grit Tokens + temporary +50% Cyber-RAM regen boost and optional terminal unlock.

const MINIGAME_ID: StringName = &"boilerkey_breach"
const AXIS_ROW: int = 0
const AXIS_COL: int = 1

const HEX_POOL: Array[String] = ["BD", "1C", "55", "E9", "7A", "FF", "A4", "0F"]

# Editorial puzzle surface & state tints (Control x GTA VI — ZERO neon cyan)
const COL_AXIS_COL_FILL: Color = Color(0.953, 0.941, 0.918, 0.10)
const COL_AXIS_COL_BORDER: Color = Color(0.953, 0.941, 0.918, 0.45)
const COL_CELL_OFF_BG: Color = Color(0.063, 0.078, 0.106, 0.72)
const COL_CELL_ON_BG: Color = Color(0.106, 0.129, 0.165, 0.94)
const COL_SAGE_SUBTLE_FILL: Color = Color(0.420, 0.690, 0.565, 0.16)
const COL_CRIMSON_SUBTLE_FILL: Color = Color(0.788, 0.275, 0.275, 0.14)
const COL_TIMER_TRACK_BG: Color = Color(1.000, 1.000, 1.000, 0.08)

const TIER_CONFIGS: Dictionary = {
	1: {
		"tier": 1,
		"short_label": "T1 FRESHMAN",
		"label": "TIER 1  ·  FRESHMAN",
		"grid_size": 4,
		"buffer_slots": 5,
		"daemon_lens": [3],
		"daemon_names": ["01  ·  BOILERKEY BYPASS"],
		"timer_sec": 45.0,
		"duo_min": 0.38,
		"duo_max": 0.62,
		"duo_speed": 2.4,
		"base_grit": 120,
		"buff_sec": 45.0,
		"tier_mult": 1.0,
	},
	2: {
		"tier": 2,
		"short_label": "T2 JUNIOR",
		"label": "TIER 2  ·  JUNIOR",
		"grid_size": 5,
		"buffer_slots": 6,
		"daemon_lens": [3, 3],
		"daemon_names": ["01  ·  PAL-9000 TOKEN", "02  ·  RAM SIPHON"],
		"timer_sec": 40.0,
		"duo_min": 0.42,
		"duo_max": 0.58,
		"duo_speed": 3.1,
		"base_grit": 220,
		"buff_sec": 60.0,
		"tier_mult": 1.25,
	},
	3: {
		"tier": 3,
		"short_label": "T3 ROOT",
		"label": "TIER 3  ·  ROOT",
		"grid_size": 5,
		"buffer_slots": 6,
		"daemon_lens": [4, 3],
		"daemon_names": ["01  ·  ANVIL ROOTKIT", "02  ·  OPTIC OVERRIDE"],
		"timer_sec": 30.0,
		"duo_min": 0.44,
		"duo_max": 0.56,
		"duo_speed": 3.8,
		"base_grit": 350,
		"buff_sec": 75.0,
		"tier_mult": 1.55,
	},
}


class DuoTimingBarCanvas extends Control:
	const TRACK_BG: Color = Color(0.043, 0.055, 0.075, 0.94)
	const TICK_MINOR: Color = Color(1.000, 1.000, 1.000, 0.07)
	const TICK_MAJOR: Color = Color(1.000, 1.000, 1.000, 0.10)
	const BORDER_SUBTLE: Color = Color(1.000, 1.000, 1.000, 0.12)
	const GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
	const GOLD_FILL: Color = Color(0.812, 0.655, 0.322, 0.14)
	const SAGE_MATTE: Color = Color(0.420, 0.690, 0.565, 1.00)
	const NEEDLE_WHITE: Color = Color(0.953, 0.941, 0.918, 1.00)

	var cursor_norm: float = 0.5
	var prev_cursor_norm: float = 0.46
	var window_min: float = 0.42
	var window_max: float = 0.58
	var cooldown_ratio: float = 0.0
	var flash_alpha: float = 0.0
	var flash_color: Color = SAGE_MATTE
	var active: bool = true

	func _init() -> void:
		name = "DuoBarCanvas"
		custom_minimum_size = Vector2(360.0, 40.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 4.0 or h <= 4.0:
			return
		var track := Rect2(2.0, 4.0, w - 4.0, h - 8.0)

		# Matte deep charcoal track
		draw_rect(track, TRACK_BG, true)

		# Ultra-subtle editorial graduation ticks
		var tick_count: int = 24
		for i: int in range(1, tick_count):
			var tx: float = track.position.x + track.size.x * (float(i) / float(tick_count))
			var is_major: bool = (i % 4 == 0)
			var th: float = 6.0 if is_major else 3.5
			var t_col: Color = TICK_MAJOR if is_major else TICK_MINOR
			draw_line(
				Vector2(tx, track.position.y + 1.0),
				Vector2(tx, track.position.y + 1.0 + th),
				t_col,
				1.0
			)
			draw_line(
				Vector2(tx, track.end.y - 1.0 - th),
				Vector2(tx, track.end.y - 1.0),
				t_col,
				1.0
			)

		# Sweet-spot sync window: restrained gold -> muted sage when needle enters
		var w_min: float = clampf(window_min, 0.05, 0.90)
		var w_max: float = clampf(window_max, w_min + 0.04, 0.95)
		var sx_min: float = track.position.x + track.size.x * w_min
		var sx_max: float = track.position.x + track.size.x * w_max
		var sweet_rect := Rect2(sx_min, track.position.y + 2.0, sx_max - sx_min, track.size.y - 4.0)
		var in_sweet: bool = cursor_norm >= w_min and cursor_norm <= w_max

		var sweet_fill: Color = Color(SAGE_MATTE.r, SAGE_MATTE.g, SAGE_MATTE.b, 0.24) if in_sweet else GOLD_FILL
		var sweet_border: Color = Color(SAGE_MATTE.r, SAGE_MATTE.g, SAGE_MATTE.b, 0.92) if in_sweet else Color(GOLD_MATTE.r, GOLD_MATTE.g, GOLD_MATTE.b, 0.85)
		draw_rect(sweet_rect, sweet_fill, true)
		draw_rect(sweet_rect, sweet_border, false, 1.0)

		# Subtle center alignment hairline inside sweet spot
		var sx_mid: float = 0.5 * (sx_min + sx_max)
		var mid_col: Color = Color(SAGE_MATTE.r, SAGE_MATTE.g, SAGE_MATTE.b, 0.50) if in_sweet else Color(GOLD_MATTE.r, GOLD_MATTE.g, GOLD_MATTE.b, 0.36)
		draw_line(
			Vector2(sx_mid, sweet_rect.position.y + 1.0),
			Vector2(sx_mid, sweet_rect.end.y - 1.0),
			mid_col,
			1.0
		)

		# Subtle warm fade trail behind needle
		var cx: float = track.position.x + track.size.x * clampf(cursor_norm, 0.0, 1.0)
		var px: float = track.position.x + track.size.x * clampf(prev_cursor_norm, 0.0, 1.0)
		var dir_sign: float = 1.0 if cx >= px else -1.0
		var trail_len: float = clampf(absf(cx - px) * 1.4, 14.0, 42.0)
		var trail_base: Color = SAGE_MATTE if in_sweet else (GOLD_MATTE if cooldown_ratio > 0.01 else NEEDLE_WHITE)
		var trail_steps: int = 4
		for step_i: int in range(trail_steps):
			var t0: float = float(step_i) / float(trail_steps)
			var t1: float = float(step_i + 1) / float(trail_steps)
			var seg_a: float = cx - dir_sign * trail_len * t0
			var seg_b: float = cx - dir_sign * trail_len * t1
			var rx0: float = clampf(minf(seg_a, seg_b), track.position.x + 1.0, track.end.x - 1.0)
			var rx1: float = clampf(maxf(seg_a, seg_b), track.position.x + 1.0, track.end.x - 1.0)
			if rx1 - rx0 > 0.5:
				var seg_alpha: float = (1.0 - t0) * 0.14
				draw_rect(
					Rect2(rx0, track.position.y + 5.0, rx1 - rx0, track.size.y - 10.0),
					Color(trail_base.r, trail_base.g, trail_base.b, seg_alpha),
					true
				)

		# Crisp off-white 2px vertical hairline + minimal diamond (matte gold on cooldown)
		var needle_col: Color = NEEDLE_WHITE
		if cooldown_ratio > 0.01:
			needle_col = Color(GOLD_MATTE.r, GOLD_MATTE.g, GOLD_MATTE.b, 0.82)
		draw_line(
			Vector2(cx, track.position.y - 1.5),
			Vector2(cx, track.end.y + 1.5),
			needle_col,
			2.0
		)
		var cy: float = track.position.y + track.size.y * 0.5
		var diamond := PackedVector2Array([
			Vector2(cx, cy - 6.5),
			Vector2(cx + 5.0, cy),
			Vector2(cx, cy + 6.5),
			Vector2(cx - 5.0, cy),
		])
		draw_colored_polygon(diamond, needle_col)

		# Subtle flash feedback overlay on verify/miss
		if flash_alpha > 0.01:
			draw_rect(track, Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha * 0.26), true)

		# Crisp 1px perimeter hairline
		var border_col: Color = Color(SAGE_MATTE.r, SAGE_MATTE.g, SAGE_MATTE.b, 0.55) if in_sweet else BORDER_SUBTLE
		draw_rect(track, border_col, false, 1.0)


var _tier: int = 1
var _grid_size: int = 4
var _buffer_slots: int = 5
var _timer_max: float = 45.0
var _time_remaining: float = 45.0
var _duo_min: float = 0.38
var _duo_max: float = 0.62
var _duo_speed: float = 2.4
var _base_grit: int = 120
var _buff_sec: float = 45.0
var _tier_mult: float = 1.0

var _grid: Array = []  # Array of Array[String]
var _used: Array = []  # Array of Array[bool]
var _solution_path: Array[Vector2i] = []  # Array of Vector2i(row, col)
var _daemons: Array[Dictionary] = []  # {"name", "bytes", "uploaded", "matched_prefix"}
var _buffer_bytes: Array[String] = []
var _picked_cells: Array[Vector2i] = []

var _active_axis: int = AXIS_ROW
var _active_index: int = 0
var _score: int = 0
var _step_combo: int = 0
var _combo_streak: int = 0
var _best_streak: int = 0
var _duo_streak: int = 0
var _duo_mult: float = 1.0
var _duo_elapsed: float = 0.0
var _duo_cursor: float = 0.5
var _duo_cooldown: float = 0.0
var _time_extends_used: int = 0
var _duo_feedback: String = "ALIGN NEEDLE IN SYNC WINDOW  ·  PRESS [SPACE]"
var _duo_feedback_color: Color = COL_SLATE_MUTED
var _status_message: String = "SELECT ANY BYTE ON ROW 0 TO BEGIN AUTHENTICATION"
var _status_color: Color = COL_OFF_WHITE

var _finished: bool = false
var _won: bool = false
var _medal: String = "none"
var _reward_grit: int = 0
var _last_seed: int = -1
var _last_timer_color_tier: int = -1
var _source_npc: StringName = &""
var _terminal_ref: Variant = null
var _terminal_notified: bool = false
var _rng := RandomNumberGenerator.new()

# UI References
var _heading_lbl: Label = null
var _subheading_lbl: Label = null
var _tier_buttons: Dictionary = {}  # int -> Button
var _timer_val_lbl: Label = null
var _timer_bar: ProgressBar = null
var _score_val_lbl: Label = null
var _streak_val_lbl: Label = null
var _reward_val_lbl: Label = null
var _matrix_cap_lbl: Label = null
var _axis_pill: PanelContainer = null
var _axis_pill_lbl: Label = null
var _matrix_grid: GridContainer = null
var _cell_buttons: Dictionary = {}  # Vector2i(row, col) -> Button
var _row_headers: Array[Label] = []
var _col_headers: Array[Label] = []
var _buffer_head_lbl: Label = null
var _buffer_row: HBoxContainer = null
var _buffer_slot_panels: Array[PanelContainer] = []
var _buffer_slot_labels: Array[Label] = []
var _daemon_list: VBoxContainer = null
var _status_panel: PanelContainer = null
var _status_feed_lbl: Label = null
var _result_detail_lbl: Label = null
var _duo_feedback_lbl: Label = null
var _duo_extends_lbl: Label = null
var _duo_canvas: DuoTimingBarCanvas = null
var _duo_push_btn: Button = null
var _next_tier_btn: Button = null


func _init() -> void:
	super._init()
	name = "BoilerKeyBreachMinigame"
	minigame_id = MINIGAME_ID
	_accent_color = COL_PURDUE_GOLD_MATTE


func _process(delta: float) -> void:
	if not visible or _finished or _showcase_mode:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	# Countdown timer
	_time_remaining = maxf(0.0, _time_remaining - dt)
	if _duo_cooldown > 0.0:
		_duo_cooldown = maxf(0.0, _duo_cooldown - dt)

	# Oscillating Duo-Token timing cursor
	var prev_c: float = _duo_cursor
	_duo_elapsed += dt
	_duo_cursor = 0.5 + 0.5 * sin(_duo_elapsed * _duo_speed)

	if _duo_canvas != null:
		_duo_canvas.prev_cursor_norm = prev_c
		_duo_canvas.cursor_norm = _duo_cursor
		_duo_canvas.cooldown_ratio = clampf(_duo_cooldown / 1.2, 0.0, 1.0)
		if _duo_canvas.flash_alpha > 0.0:
			_duo_canvas.flash_alpha = maxf(0.0, _duo_canvas.flash_alpha - dt * 2.4)
		_duo_canvas.queue_redraw()

	_update_timer_display()
	if _time_remaining <= 0.0:
		_finish_round(false, "AUTHENTICATION WINDOW EXPIRED")


func _get_card_size_for_viewport(vp_size: Vector2) -> Vector2:
	var w: float = clampf(vp_size.x * 0.64, 880.0, 1260.0)
	var h: float = clampf(vp_size.y * 0.76, 620.0, 840.0)
	return Vector2(w, h)


func _on_modal_input(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var kev: InputEventKey = event as InputEventKey
	var kc: int = kev.physical_keycode
	if kc == KEY_SPACE:
		if not _finished:
			trigger_duo_push(false)
			return true
		return false
	if kc == KEY_R and _finished:
		_start_tier(_tier, -1)
		return true
	# Consume gameplay keys while modal is visible so hotkeys never leak underneath
	if kc in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_E, KEY_F, KEY_Q, KEY_G, KEY_X, KEY_H]:
		return true
	return false


func _on_modal_closed() -> void:
	_terminal_ref = null
	_terminal_notified = false


# ==============================================================================
# Public & Deterministic API
# ==============================================================================

func open_minigame(config: Dictionary = {}) -> void:
	var tier_req: int = clampi(int(config.get("tier", 1)), 1, 3)
	var seed_req: int = int(config.get("seed", -1))
	var should_pause: bool = bool(config.get("pause_tree", true))
	_source_npc = StringName(str(config.get("source_npc", "")))
	_terminal_ref = config.get("terminal_ref", null)
	_terminal_notified = false
	_showcase_mode = false

	open_modal(should_pause)
	_start_tier(tier_req, seed_req)
	_play_sfx(&"hack_visor", -5.0, 1.0)


func get_solution_path() -> Array[Vector2i]:
	return _solution_path.duplicate()


func pick_cell(row: int, col: int) -> bool:
	if not visible or _finished:
		return false
	if (
		_used.is_empty()
		or _grid.is_empty()
		or row < 0
		or row >= _grid_size
		or row >= _used.size()
		or row >= _grid.size()
		or col < 0
		or col >= _grid_size
		or col >= (_used[row] as Array).size()
		or col >= (_grid[row] as Array).size()
	):
		return false
	if _used[row][col]:
		return false
	if _active_axis == AXIS_ROW and row != _active_index:
		_play_sfx(&"hack_error", -6.0, 1.05)
		return false
	if _active_axis == AXIS_COL and col != _active_index:
		_play_sfx(&"hack_error", -6.0, 1.05)
		return false

	_used[row][col] = true
	var byte_str: String = str(_grid[row][col])
	_buffer_bytes.append(byte_str)
	_picked_cells.append(Vector2i(row, col))
	_step_combo += 1

	# Flip alternating Row <-> Col axis
	if _active_axis == AXIS_ROW:
		_active_axis = AXIS_COL
		_active_index = col
	else:
		_active_axis = AXIS_ROW
		_active_index = row

	_play_sfx(&"sfx_quickhack_select", -4.5, clampf(1.0 + 0.06 * float(_step_combo - 1), 0.9, 1.55))

	# Evaluate daemon contiguous substring & prefix matches
	var newly_uploaded: int = _evaluate_daemons()
	if newly_uploaded > 0:
		_play_sfx(&"hack_execute", -3.0, 1.04)

	# Check completion conditions
	var uploaded_count: int = _count_uploaded_daemons()
	if uploaded_count >= _daemons.size():
		var full_bonus: int = 300 * _tier + int(round(_time_remaining * 8.0))
		_score += full_bonus
		_finish_round(true, "ALL SEQUENCES VERIFIED  ·  FULL CLEAR (+%d SPEED BONUS)" % full_bonus)
	elif _buffer_bytes.size() >= _buffer_slots or not _has_available_cell_on_active_axis():
		if uploaded_count >= 1:
			_finish_round(true, "PARTIAL VERIFICATION (%d/%d)  ·  ACCESS GRANTED" % [uploaded_count, _daemons.size()])
		else:
			_finish_round(false, "BUFFER EXHAUSTED  ·  NO SEQUENCES VERIFIED")
	else:
		var axis_str: String = ("ROW %d" % _active_index) if _active_axis == AXIS_ROW else ("COL %d" % _active_index)
		_status_message = "BYTE %s LOCKED  ·  SELECT NEXT BYTE ON %s" % [byte_str, axis_str]
		_status_color = COL_OFF_WHITE if _active_axis == AXIS_COL else COL_PURDUE_GOLD_MATTE
		_refresh_ui()

	return true


func trigger_duo_push(force_perfect: bool = false) -> bool:
	if not visible or _finished:
		return false
	if not force_perfect and _duo_cooldown > 0.0:
		return false

	var hit: bool = force_perfect or (_duo_cursor >= _duo_min and _duo_cursor <= _duo_max)
	if hit:
		_duo_streak += 1
		_combo_streak += 1
		_best_streak = maxi(_best_streak, _combo_streak)
		_duo_mult = minf(2.5, _duo_mult + 0.35)
		var bonus_pts: int = int(round(120.0 * _tier_mult))
		_score += bonus_pts
		var time_tag: String = ""
		if _time_extends_used < 2:
			_time_remaining = minf(_timer_max + 8.0, _time_remaining + 4.0)
			_time_extends_used += 1
			time_tag = "  ·  +4.0s"
		_duo_cooldown = 0.65
		_duo_feedback = "DUO VERIFIED  ·  +0.35× MULT%s (+%d PTS)" % [time_tag, bonus_pts]
		_duo_feedback_color = COL_SAGE_OK
		if _duo_canvas != null:
			_duo_canvas.flash_color = COL_SAGE_OK
			_duo_canvas.flash_alpha = 1.0
		_play_sfx(&"sfx_brightspace_chime", -3.5, clampf(1.0 + 0.05 * float(_duo_streak - 1), 1.0, 1.35))
		_refresh_ui()
		return true

	_duo_streak = 0
	_time_remaining = maxf(0.0, _time_remaining - 2.0)
	_duo_cooldown = 1.2
	_duo_feedback = "DUO DESYNC  ·  -2.0s PENALTY"
	_duo_feedback_color = COL_CRIMSON_MUTED
	if _duo_canvas != null:
		_duo_canvas.flash_color = COL_CRIMSON_MUTED
		_duo_canvas.flash_alpha = 1.0
	_play_sfx(&"hack_error", -4.0, 0.92)
	if _time_remaining <= 0.0:
		_finish_round(false, "DUO DESYNC TIMEOUT")
	else:
		_refresh_ui()
	return false


func get_state_snapshot() -> Dictionary:
	var daemon_snaps: Array[Dictionary] = []
	for d: Dictionary in _daemons:
		daemon_snaps.append({
			"name": str(d.get("name", "")),
			"bytes": (d.get("bytes", []) as Array).duplicate(),
			"uploaded": bool(d.get("uploaded", false)),
			"matched_prefix": int(d.get("matched_prefix", 0)),
		})
	return {
		"minigame_id": MINIGAME_ID,
		"is_open": visible,
		"tier": _tier,
		"grid_size": _grid_size,
		"buffer_slots": _buffer_slots,
		"buffer_bytes": _buffer_bytes.duplicate(),
		"picked_cells": _picked_cells.duplicate(),
		"daemons": daemon_snaps,
		"active_axis": "row" if _active_axis == AXIS_ROW else "col",
		"active_index": _active_index,
		"score": _score,
		"combo_streak": _combo_streak,
		"best_streak": _best_streak,
		"duo_streak": _duo_streak,
		"duo_mult": _duo_mult,
		"duo_cursor": _duo_cursor,
		"duo_window_min": _duo_min,
		"duo_window_max": _duo_max,
		"time_extends_used": _time_extends_used,
		"time_remaining": _time_remaining,
		"finished": _finished,
		"won": _won,
		"medal": _medal,
		"reward_grit": _reward_grit,
		"showcase_mode": _showcase_mode,
		"solution_path": _solution_path.duplicate(),
	}


func stage_showcase_state() -> void:
	# Vibrant mid-solve Tier 2 (5x5) board for Plate 10_minigames_ui_showcase.png
	# Unpaused (pause_tree = false) over live wet-night Bell Tower vista.
	_showcase_mode = true
	open_modal(false)
	_start_tier(2, 20261)
	_showcase_mode = true

	# Pick first 2 guaranteed solution cells:
	# Pick 0 (Row 0) -> flips to Col c0; Pick 1 (Col c0) -> flips back to active Row r1!
	if _solution_path.size() >= 2:
		var c0: Vector2i = _solution_path[0]
		var c1: Vector2i = _solution_path[1]
		pick_cell(c0.x, c0.y)
		pick_cell(c1.x, c1.y)

	_time_remaining = 26.4
	_score = 1450
	_combo_streak = 3
	_best_streak = 3
	_duo_streak = 3
	_duo_mult = 1.70
	_time_extends_used = 1
	_duo_cursor = 0.485
	_duo_cooldown = 0.0
	_duo_feedback = "DUO WINDOW READY  ·  PRESS [SPACE] FOR +0.35× & +4.0s"
	_duo_feedback_color = COL_SAGE_OK
	_status_message = "2 BYTES LOCKED  ·  SELECT NEXT BYTE ON ROW %d" % _active_index
	_status_color = COL_PURDUE_GOLD_MATTE

	if _duo_canvas != null:
		_duo_canvas.prev_cursor_norm = 0.415
		_duo_canvas.cursor_norm = _duo_cursor
		_duo_canvas.cooldown_ratio = 0.0
		_duo_canvas.flash_alpha = 0.0
		_duo_canvas.queue_redraw()

	_refresh_ui()


# ==============================================================================
# Puzzle Generation & Core Logic
# ==============================================================================

func _start_tier(tier_num: int, rng_seed: int = -1) -> void:
	_tier = clampi(tier_num, 1, 3)
	var cfg: Dictionary = TIER_CONFIGS[_tier] as Dictionary
	_grid_size = int(cfg["grid_size"])
	_buffer_slots = int(cfg["buffer_slots"])
	_timer_max = float(cfg["timer_sec"])
	_time_remaining = _timer_max
	_last_timer_color_tier = -1
	_duo_min = float(cfg["duo_min"])
	_duo_max = float(cfg["duo_max"])
	_duo_speed = float(cfg["duo_speed"])
	_base_grit = int(cfg["base_grit"])
	_buff_sec = float(cfg["buff_sec"])
	_tier_mult = float(cfg["tier_mult"])

	_last_seed = rng_seed
	if rng_seed >= 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()

	_buffer_bytes.clear()
	_picked_cells.clear()
	_active_axis = AXIS_ROW
	_active_index = 0
	_score = 0
	_step_combo = 0
	_combo_streak = 0
	_best_streak = 0
	_duo_streak = 0
	_duo_mult = 1.0
	_duo_elapsed = 0.35
	_duo_cursor = 0.5 + 0.5 * sin(_duo_elapsed * _duo_speed)
	_duo_cooldown = 0.0
	_time_extends_used = 0
	_finished = false
	_won = false
	_medal = "none"
	_reward_grit = 0
	_duo_feedback = "ALIGN NEEDLE IN SYNC WINDOW  ·  PRESS [SPACE]"
	_duo_feedback_color = COL_SLATE_MUTED
	_status_message = "SELECT ANY BYTE ON ROW 0 TO BEGIN AUTHENTICATION"
	_status_color = COL_PURDUE_GOLD_MATTE

	_generate_solvable_puzzle(cfg)
	_rebuild_dynamic_board_widgets()
	_refresh_ui()


func _generate_solvable_puzzle(cfg: Dictionary) -> void:
	_grid.clear()
	_used.clear()
	for r: int in range(_grid_size):
		var row_vals: Array = []
		var row_used: Array = []
		for c: int in range(_grid_size):
			row_vals.append(HEX_POOL[_rng.randi_range(0, HEX_POOL.size() - 1)])
			row_used.append(false)
		_grid.append(row_vals)
		_used.append(row_used)

	var d_lens: Array = cfg["daemon_lens"] as Array
	var d_names: Array = cfg["daemon_names"] as Array
	var path_len: int = int(d_lens[0])
	if d_lens.size() >= 2:
		# 1-byte overlap so both daemons fit comfortably within the buffer
		path_len = int(d_lens[0]) + int(d_lens[1]) - 1

	_solution_path.clear()
	var built: bool = false
	for _attempt: int in range(32):
		var path: Array[Vector2i] = []
		var visited: Dictionary = {}
		var c0: int = _rng.randi_range(0, _grid_size - 1)
		var cur := Vector2i(0, c0)
		path.append(cur)
		visited[cur] = true
		var ok: bool = true

		for step: int in range(1, path_len):
			var candidates: Array[Vector2i] = []
			if (step % 2) == 1:
				# Pick unused row in current column cur.y
				for r_cand: int in range(_grid_size):
					var cand := Vector2i(r_cand, cur.y)
					if not visited.has(cand):
						candidates.append(cand)
			else:
				# Pick unused col in current row cur.x
				for c_cand: int in range(_grid_size):
					var cand := Vector2i(cur.x, c_cand)
					if not visited.has(cand):
						candidates.append(cand)
			if candidates.is_empty():
				ok = false
				break
			cur = candidates[_rng.randi_range(0, candidates.size() - 1)]
			path.append(cur)
			visited[cur] = true

		if ok and path.size() == path_len:
			_solution_path = path
			built = true
			break

	if not built:
		# Deterministic guaranteed fallback zigzag path on NxN grid
		_solution_path.clear()
		var r_f: int = 0
		var c_f: int = 0
		for step: int in range(path_len):
			_solution_path.append(Vector2i(r_f, c_f))
			if (step % 2) == 0:
				r_f = (r_f + 1) % _grid_size
			else:
				c_f = (c_f + 1) % _grid_size

	# Ensure rich non-monotone hex bytes along solution path
	var path_bytes: Array[String] = []
	for idx: int in range(_solution_path.size()):
		var pt: Vector2i = _solution_path[idx]
		var chosen: String = str(_grid[pt.x][pt.y])
		if idx > 0 and chosen == path_bytes[idx - 1]:
			var pool_idx: int = (HEX_POOL.find(chosen) + 1 + _rng.randi_range(0, HEX_POOL.size() - 3)) % HEX_POOL.size()
			chosen = HEX_POOL[pool_idx]
			_grid[pt.x][pt.y] = chosen
		path_bytes.append(chosen)

	_daemons.clear()
	var d1_len: int = int(d_lens[0])
	var d1_bytes: Array[String] = []
	for i: int in range(d1_len):
		d1_bytes.append(path_bytes[i])
	_daemons.append({
		"name": str(d_names[0]),
		"bytes": d1_bytes,
		"uploaded": false,
		"matched_prefix": 0,
	})

	if d_lens.size() >= 2:
		var d2_len: int = int(d_lens[1])
		var start_idx: int = d1_len - 1
		var d2_bytes: Array[String] = []
		for i: int in range(d2_len):
			d2_bytes.append(path_bytes[start_idx + i])
		_daemons.append({
			"name": str(d_names[1]),
			"bytes": d2_bytes,
			"uploaded": false,
			"matched_prefix": 0,
		})


func _evaluate_daemons() -> int:
	var newly_uploaded: int = 0
	for i: int in range(_daemons.size()):
		var d: Dictionary = _daemons[i]
		if bool(d["uploaded"]):
			continue
		var seq: Array = d["bytes"] as Array
		if _is_contiguous_subsequence(_buffer_bytes, seq):
			d["uploaded"] = true
			d["matched_prefix"] = seq.size()
			_combo_streak += 1
			_best_streak = maxi(_best_streak, _combo_streak)
			var pts: int = int(round(400.0 * _tier_mult * _get_score_multiplier()))
			_score += pts
			newly_uploaded += 1
		else:
			d["matched_prefix"] = _compute_suffix_prefix_overlap(_buffer_bytes, seq)
	return newly_uploaded


func _is_contiguous_subsequence(buf: Array[String], seq: Array) -> bool:
	var m: int = seq.size()
	var n: int = buf.size()
	if m <= 0 or n < m:
		return false
	for start: int in range(n - m + 1):
		var matched: bool = true
		for k: int in range(m):
			if buf[start + k] != str(seq[k]):
				matched = false
				break
		if matched:
			return true
	return false


func _compute_suffix_prefix_overlap(buf: Array[String], seq: Array) -> int:
	var max_k: int = mini(buf.size(), seq.size() - 1)
	for k: int in range(max_k, 0, -1):
		var ok: bool = true
		for j: int in range(k):
			if buf[buf.size() - k + j] != str(seq[j]):
				ok = false
				break
		if ok:
			return k
	return 0


func _count_uploaded_daemons() -> int:
	var count: int = 0
	for d: Dictionary in _daemons:
		if bool(d["uploaded"]):
			count += 1
	return count


func _has_available_cell_on_active_axis() -> bool:
	for idx: int in range(_grid_size):
		var r: int = _active_index if _active_axis == AXIS_ROW else idx
		var c: int = idx if _active_axis == AXIS_ROW else _active_index
		if not _used[r][c]:
			return true
	return false


func _get_score_multiplier() -> float:
	var streak_bonus: float = minf(0.45, float(maxi(0, _combo_streak - 1)) * 0.15)
	return clampf(_duo_mult + streak_bonus, 1.0, 2.75)


func _evaluate_medal(score_val: int, did_win: bool) -> String:
	if not did_win:
		return "none"
	if score_val >= 1350:
		return "gold"
	if score_val >= 900:
		return "silver"
	if score_val >= 500:
		return "bronze"
	return "none"


func _finish_round(did_win: bool, reason: String) -> void:
	if _finished:
		return
	_finished = true
	_won = did_win
	_medal = _evaluate_medal(_score, did_win)

	var uploaded_count: int = _count_uploaded_daemons()
	var full_clear: bool = uploaded_count >= _daemons.size()
	if did_win:
		var scale: float = 1.0 if full_clear else 0.65
		if _medal == "gold":
			scale *= 1.25
		elif _medal == "silver":
			scale *= 1.10
		_reward_grit = int(round(float(_base_grit) * scale))
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"activate_cyber_ram_regen_boost"):
			gs.call(&"activate_cyber_ram_regen_boost", _buff_sec, 1.50)
		_status_message = "AUTHENTICATION CLEARED  ·  %s" % reason
		_status_color = COL_SAGE_OK
		_play_sfx(&"sfx_mission_complete", -2.5, 1.0)
	else:
		_reward_grit = 0
		_status_message = "AUTHENTICATION FAILED  ·  %s" % reason
		_status_color = COL_CRIMSON_MUTED
		_play_sfx(&"sfx_player_damaged_emp", -3.0, 0.96)

	var extra: Dictionary = {
		"tier": _tier,
		"daemons_uploaded": uploaded_count,
		"daemons_total": _daemons.size(),
		"duo_streak": _duo_streak,
		"source_npc": String(_source_npc),
		"buff_applied": did_win,
		"buff_sec": _buff_sec if did_win else 0.0,
	}
	if not _showcase_mode:
		_commit_minigame_result(MINIGAME_ID, _score, _medal, did_win, _reward_grit, _best_streak, extra)

	# Notify paired campus HackableTerminal if launched via [H] Deep Breach
	if did_win and _terminal_ref != null and not _terminal_notified:
		_terminal_notified = true
		var term_obj: Object = null
		if _terminal_ref is WeakRef:
			term_obj = (_terminal_ref as WeakRef).get_ref()
		elif _terminal_ref is Object:
			term_obj = _terminal_ref as Object
		if term_obj != null and is_instance_valid(term_obj) and term_obj.has_method(&"complete_breach_minigame"):
			term_obj.call(&"complete_breach_minigame", true, _score)

	_refresh_ui()


# ==============================================================================
# UI Construction & Visual Refresh
# ==============================================================================

func _build_content(root_vbox: VBoxContainer) -> void:
	_last_timer_color_tier = -1

	# 1. Editorial Header Row
	var header_row := HBoxContainer.new()
	header_row.name = "HeaderRow"
	header_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header_row)

	var head_left := VBoxContainer.new()
	head_left.name = "HeaderLeft"
	head_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_left.add_theme_constant_override("separation", 3)
	header_row.add_child(head_left)

	_heading_lbl = Label.new()
	_heading_lbl.name = "HeadingLbl"
	_heading_lbl.text = "BOILERKEY AUTHENTICATION"
	_style_label(_heading_lbl, &"display_bold", 22, COL_OFF_WHITE)
	head_left.add_child(_heading_lbl)

	_subheading_lbl = Label.new()
	_subheading_lbl.name = "SubHeadingLbl"
	_subheading_lbl.text = "ALTERNATING ROW & COLUMN MATRIX  ·  DUO-TOKEN TIMING"
	_style_label(_subheading_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	head_left.add_child(_subheading_lbl)

	var tier_row := HBoxContainer.new()
	tier_row.name = "TierRow"
	tier_row.add_theme_constant_override("separation", 6)
	tier_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(tier_row)

	_tier_buttons.clear()
	for t_idx: int in [1, 2, 3]:
		var t_cfg: Dictionary = TIER_CONFIGS[t_idx] as Dictionary
		var t_btn := Button.new()
		t_btn.name = "TierBtn_%d" % t_idx
		t_btn.text = str(t_cfg["short_label"])
		t_btn.custom_minimum_size = Vector2(106.0, 32.0)
		_style_tier_button(t_btn, t_idx == _tier)
		t_btn.pressed.connect(_on_tier_btn_pressed.bind(t_idx))
		tier_row.add_child(t_btn)
		_tier_buttons[t_idx] = t_btn

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "ESC"
	close_btn.custom_minimum_size = Vector2(54.0, 32.0)
	_style_close_button(close_btn)
	close_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	tier_row.add_child(close_btn)

	root_vbox.add_child(_make_hairline_divider("HeaderDivider", COL_HAIRLINE_SUBTLE, 1.0, false))

	# 2. Unified Matte Editorial Telemetry Strip (Vertical 1px Hairlines)
	var telem_bar := PanelContainer.new()
	telem_bar.name = "TelemetryBar"
	telem_bar.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 10.0)
	)
	root_vbox.add_child(telem_bar)

	var telem_row := HBoxContainer.new()
	telem_row.name = "TelemetryRow"
	telem_row.add_theme_constant_override("separation", 16)
	telem_bar.add_child(telem_row)

	# Timer Cell
	var timer_card := VBoxContainer.new()
	timer_card.name = "TimerCard"
	timer_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timer_card.size_flags_stretch_ratio = 1.20
	timer_card.add_theme_constant_override("separation", 5)
	telem_row.add_child(timer_card)

	var timer_top := HBoxContainer.new()
	timer_top.name = "TimerTop"
	timer_card.add_child(timer_top)

	var timer_cap := Label.new()
	timer_cap.name = "TimerCapLbl"
	timer_cap.text = "BREACH CLOCK"
	timer_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timer_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(timer_cap, &"micro", 10, COL_SLATE_MUTED, false)
	timer_top.add_child(timer_cap)

	_timer_val_lbl = Label.new()
	_timer_val_lbl.name = "TimerValLbl"
	_timer_val_lbl.text = "40.0s"
	_style_label(_timer_val_lbl, &"mono_bold", 20, COL_OFF_WHITE)
	timer_top.add_child(_timer_val_lbl)

	_timer_bar = ProgressBar.new()
	_timer_bar.name = "TimerBar"
	_timer_bar.custom_minimum_size = Vector2(0.0, 4.0)
	_timer_bar.min_value = 0.0
	_timer_bar.max_value = 40.0
	_timer_bar.value = 40.0
	_style_progress_bar(_timer_bar, COL_OFF_WHITE, COL_TIMER_TRACK_BG, 1)
	timer_card.add_child(_timer_bar)

	telem_row.add_child(_make_hairline_divider("TelemDiv_0", COL_HAIRLINE_SUBTLE, 1.0, true))

	# Score Cell
	var score_card: Control = _make_stat_card("ScoreCard", "SCORE", "0", COL_OFF_WHITE, 0.80, 20)
	_score_val_lbl = score_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(score_card)

	telem_row.add_child(_make_hairline_divider("TelemDiv_1", COL_HAIRLINE_SUBTLE, 1.0, true))

	# Streak Cell
	var streak_card: Control = _make_stat_card("StreakCard", "STREAK  ·  MULT", "×0  ·  1.00×", COL_PURDUE_GOLD_MATTE, 0.95, 18)
	_streak_val_lbl = streak_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(streak_card)

	telem_row.add_child(_make_hairline_divider("TelemDiv_2", COL_HAIRLINE_SUBTLE, 1.0, true))

	# Payout Cell
	var reward_card: Control = _make_stat_card("RewardCard", "PAYOUT", "+220 GRIT  ·  +50% RAM REGEN", COL_SAGE_OK, 1.45, 14)
	_reward_val_lbl = reward_card.get_meta(&"val_lbl") as Label
	telem_row.add_child(reward_card)

	# 3. Main Two-Column Workspace
	var ws_row := HBoxContainer.new()
	ws_row.name = "WorkspaceRow"
	ws_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ws_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ws_row.add_theme_constant_override("separation", 16)
	root_vbox.add_child(ws_row)

	# Left Column: Code Matrix
	var matrix_panel := PanelContainer.new()
	matrix_panel.name = "MatrixPanel"
	matrix_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	matrix_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	matrix_panel.size_flags_stretch_ratio = 1.08
	matrix_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 18.0, 14.0)
	)
	ws_row.add_child(matrix_panel)

	var matrix_vb := VBoxContainer.new()
	matrix_vb.name = "MatrixVBox"
	matrix_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	matrix_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	matrix_vb.add_theme_constant_override("separation", 10)
	matrix_panel.add_child(matrix_vb)

	var m_head_row := HBoxContainer.new()
	m_head_row.name = "MatrixHeadRow"
	m_head_row.add_theme_constant_override("separation", 8)
	matrix_vb.add_child(m_head_row)

	_matrix_cap_lbl = Label.new()
	_matrix_cap_lbl.name = "MatrixCapLbl"
	_matrix_cap_lbl.text = "CODE MATRIX  ·  5×5"
	_matrix_cap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_matrix_cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_matrix_cap_lbl, &"display_semibold", 13, COL_OFF_WHITE)
	m_head_row.add_child(_matrix_cap_lbl)

	_axis_pill = PanelContainer.new()
	_axis_pill.name = "AxisPill"
	_axis_pill.add_theme_stylebox_override(&"panel", _make_cell_stylebox(COL_GOLD_SUBTLE_FILL, COL_PURDUE_GOLD_MATTE, 1, 2, 10.0, 3.0))
	m_head_row.add_child(_axis_pill)

	_axis_pill_lbl = Label.new()
	_axis_pill_lbl.name = "AxisPillLbl"
	_axis_pill_lbl.text = "ACTIVE  ·  ROW 0"
	_style_label(_axis_pill_lbl, &"mono_bold", 11, COL_PURDUE_GOLD_MATTE, false)
	_axis_pill.add_child(_axis_pill_lbl)

	matrix_vb.add_child(_make_hairline_divider("MatrixHeaderRule", COL_HAIRLINE_SUBTLE, 1.0, false))

	var m_center := CenterContainer.new()
	m_center.name = "MatrixCenter"
	m_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	matrix_vb.add_child(m_center)

	_matrix_grid = GridContainer.new()
	_matrix_grid.name = "MatrixGrid"
	_matrix_grid.add_theme_constant_override("h_separation", 8)
	_matrix_grid.add_theme_constant_override("v_separation", 8)
	m_center.add_child(_matrix_grid)

	# Right Column: Buffer + Target Sequences + Status
	var side_col := VBoxContainer.new()
	side_col.name = "SideCol"
	side_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.size_flags_stretch_ratio = 0.96
	side_col.add_theme_constant_override("separation", 12)
	ws_row.add_child(side_col)

	# Buffer Panel
	var buf_panel := PanelContainer.new()
	buf_panel.name = "BufferPanel"
	buf_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 12.0)
	)
	side_col.add_child(buf_panel)

	var buf_vb := VBoxContainer.new()
	buf_vb.name = "BufferVBox"
	buf_vb.add_theme_constant_override("separation", 8)
	buf_panel.add_child(buf_vb)

	_buffer_head_lbl = Label.new()
	_buffer_head_lbl.name = "BufferHeadLbl"
	_buffer_head_lbl.text = "UPLOAD BUFFER  ·  0 / 6"
	_style_label(_buffer_head_lbl, &"display_semibold", 13, COL_OFF_WHITE)
	buf_vb.add_child(_buffer_head_lbl)

	_buffer_row = HBoxContainer.new()
	_buffer_row.name = "BufferRow"
	_buffer_row.add_theme_constant_override("separation", 8)
	buf_vb.add_child(_buffer_row)

	# Target Sequences Panel
	var daemons_panel := PanelContainer.new()
	daemons_panel.name = "DaemonsPanel"
	daemons_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	daemons_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 12.0)
	)
	side_col.add_child(daemons_panel)

	var daemons_vb := VBoxContainer.new()
	daemons_vb.name = "DaemonsVBox"
	daemons_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	daemons_vb.add_theme_constant_override("separation", 8)
	daemons_panel.add_child(daemons_vb)

	var d_head := Label.new()
	d_head.name = "DaemonsHeadLbl"
	d_head.text = "TARGET SEQUENCES"
	_style_label(d_head, &"display_semibold", 13, COL_OFF_WHITE)
	daemons_vb.add_child(d_head)

	_daemon_list = VBoxContainer.new()
	_daemon_list.name = "DaemonList"
	_daemon_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_daemon_list.add_theme_constant_override("separation", 8)
	daemons_vb.add_child(_daemon_list)

	# Status Feed Panel
	_status_panel = PanelContainer.new()
	_status_panel.name = "StatusPanel"
	_status_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, COL_PURDUE_GOLD_MATTE, 2, 2, 14.0, 10.0)
	)
	side_col.add_child(_status_panel)

	var st_vb := VBoxContainer.new()
	st_vb.name = "StatusVBox"
	st_vb.add_theme_constant_override("separation", 4)
	_status_panel.add_child(st_vb)

	_status_feed_lbl = Label.new()
	_status_feed_lbl.name = "StatusFeedLbl"
	_status_feed_lbl.text = _status_message
	_status_feed_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_status_feed_lbl, &"display_semibold", 13, COL_PURDUE_GOLD_MATTE)
	st_vb.add_child(_status_feed_lbl)

	_result_detail_lbl = Label.new()
	_result_detail_lbl.name = "ResultDetailLbl"
	_result_detail_lbl.text = "Match contiguous target bytes by alternating Row and Column selections."
	_result_detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_result_detail_lbl, &"body_regular", 12, COL_SLATE_MUTED, false)
	st_vb.add_child(_result_detail_lbl)

	# 4. Bottom Duo-Token Sync Panel
	var duo_panel := PanelContainer.new()
	duo_panel.name = "DuoPanel"
	duo_panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_panel_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 16.0, 12.0)
	)
	root_vbox.add_child(duo_panel)

	var duo_vb := VBoxContainer.new()
	duo_vb.name = "DuoVBox"
	duo_vb.add_theme_constant_override("separation", 8)
	duo_panel.add_child(duo_vb)

	var duo_top := HBoxContainer.new()
	duo_top.name = "DuoTopRow"
	duo_top.add_theme_constant_override("separation", 10)
	duo_vb.add_child(duo_top)

	var duo_head := Label.new()
	duo_head.name = "DuoHeadLbl"
	duo_head.text = "DUO-TOKEN SYNC"
	_style_label(duo_head, &"display_semibold", 13, COL_OFF_WHITE)
	duo_top.add_child(duo_head)

	_duo_feedback_lbl = Label.new()
	_duo_feedback_lbl.name = "DuoFeedbackLbl"
	_duo_feedback_lbl.text = _duo_feedback
	_duo_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duo_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_duo_feedback_lbl, &"mono_bold", 12, COL_SLATE_MUTED, false)
	duo_top.add_child(_duo_feedback_lbl)

	_duo_extends_lbl = Label.new()
	_duo_extends_lbl.name = "DuoExtendsLbl"
	_duo_extends_lbl.text = "STREAK ×0  ·  +4s EXTENDS 2/2"
	_style_label(_duo_extends_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	duo_top.add_child(_duo_extends_lbl)

	_duo_canvas = DuoTimingBarCanvas.new()
	duo_vb.add_child(_duo_canvas)

	var footer_row := HBoxContainer.new()
	footer_row.name = "FooterBtnRow"
	footer_row.add_theme_constant_override("separation", 10)
	duo_vb.add_child(footer_row)

	_duo_push_btn = Button.new()
	_duo_push_btn.name = "DuoPushBtn"
	_duo_push_btn.text = "VERIFY DUO PUSH  [SPACE]"
	_duo_push_btn.custom_minimum_size = Vector2(260.0, 38.0)
	_duo_push_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_duo_push_btn, COL_PURDUE_GOLD_MATTE, true, false, 13)
	_duo_push_btn.pressed.connect(func() -> void: trigger_duo_push(false))
	footer_row.add_child(_duo_push_btn)

	var retry_btn := Button.new()
	retry_btn.name = "RetryBtn"
	retry_btn.text = "RETRY  [R]"
	retry_btn.custom_minimum_size = Vector2(136.0, 38.0)
	_style_button(retry_btn, COL_PURDUE_GOLD_MATTE, false, false, 13)
	retry_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 1.0)
		_showcase_mode = false
		_start_tier(_tier, -1)
	)
	footer_row.add_child(retry_btn)

	_next_tier_btn = Button.new()
	_next_tier_btn.name = "NextTierBtn"
	_next_tier_btn.text = "NEXT TIER"
	_next_tier_btn.custom_minimum_size = Vector2(130.0, 38.0)
	_next_tier_btn.visible = false
	_style_button(_next_tier_btn, COL_PURDUE_GOLD_MATTE, true, false, 13)
	_next_tier_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 1.08)
		_showcase_mode = false
		_start_tier(mini(3, _tier + 1), -1)
	)
	footer_row.add_child(_next_tier_btn)

	var exit_btn := Button.new()
	exit_btn.name = "ExitBtn"
	exit_btn.text = "CLOSE  [ESC]"
	exit_btn.custom_minimum_size = Vector2(140.0, 38.0)
	_style_button(exit_btn, COL_CRIMSON_MUTED, false, false, 13)
	exit_btn.pressed.connect(func() -> void:
		_play_sfx(&"sfx_ui_click", -5.0, 0.94)
		close_modal()
	)
	footer_row.add_child(exit_btn)


func _make_stat_card(node_name: String, cap: String, val_text: String, accent: Color, stretch: float, val_px: int = 19) -> Control:
	var cell := VBoxContainer.new()
	cell.name = node_name
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_stretch_ratio = stretch
	cell.add_theme_constant_override("separation", 3)

	var cap_lbl := Label.new()
	cap_lbl.name = node_name + "_Cap"
	cap_lbl.text = cap
	_style_label(cap_lbl, &"micro", 10, COL_SLATE_MUTED, false)
	cell.add_child(cap_lbl)

	var val_lbl := Label.new()
	val_lbl.name = node_name + "_Val"
	val_lbl.text = val_text
	val_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(val_lbl, &"mono_bold", val_px, accent)
	cell.add_child(val_lbl)

	cell.set_meta(&"val_lbl", val_lbl)
	return cell


func _make_cell_stylebox(
	bg: Color,
	border: Color,
	border_w: int = 1,
	radius_px: int = 2,
	pad_h: float = 4.0,
	pad_v: float = 4.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	var safe_bw: int = clampi(border_w, 0, 3)
	sb.border_width_left = safe_bw
	sb.border_width_top = safe_bw
	sb.border_width_right = safe_bw
	sb.border_width_bottom = safe_bw
	var safe_r: int = clampi(radius_px, 0, 4)
	sb.corner_detail = 4
	sb.corner_radius_top_left = safe_r
	sb.corner_radius_top_right = safe_r
	sb.corner_radius_bottom_left = safe_r
	sb.corner_radius_bottom_right = safe_r
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _style_tier_button(btn: Button, is_active: bool) -> void:
	if btn == null:
		return
	var font_res: Font = _get_theme_font(&"body_medium")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", 11)

	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = COL_GOLD_SUBTLE_FILL if is_active else Color(0.071, 0.086, 0.110, 0.36)
	normal_sb.border_color = COL_PURDUE_GOLD_MATTE if is_active else COL_HAIRLINE_SUBTLE
	normal_sb.border_width_left = 0
	normal_sb.border_width_top = 0
	normal_sb.border_width_right = 0
	normal_sb.border_width_bottom = 2 if is_active else 1
	normal_sb.corner_detail = 4
	normal_sb.corner_radius_top_left = 2
	normal_sb.corner_radius_top_right = 2
	normal_sb.content_margin_left = 10.0
	normal_sb.content_margin_right = 10.0
	normal_sb.content_margin_top = 6.0
	normal_sb.content_margin_bottom = 6.0

	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = COL_SURFACE_HOVER
	hover_sb.border_color = COL_PURDUE_GOLD_MATTE if is_active else COL_HAIRLINE_STRONG
	hover_sb.border_width_left = 0
	hover_sb.border_width_top = 0
	hover_sb.border_width_right = 0
	hover_sb.border_width_bottom = 2
	hover_sb.corner_detail = 4
	hover_sb.corner_radius_top_left = 2
	hover_sb.corner_radius_top_right = 2
	hover_sb.content_margin_left = 10.0
	hover_sb.content_margin_right = 10.0
	hover_sb.content_margin_top = 6.0
	hover_sb.content_margin_bottom = 6.0

	btn.add_theme_stylebox_override(&"normal", normal_sb)
	btn.add_theme_stylebox_override(&"hover", hover_sb)
	btn.add_theme_stylebox_override(&"pressed", hover_sb)
	btn.add_theme_stylebox_override(&"focus", hover_sb)
	btn.add_theme_color_override(&"font_color", COL_OFF_WHITE if is_active else COL_SLATE_MUTED)
	btn.add_theme_color_override(&"font_hover_color", Color.WHITE)
	btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	btn.add_theme_color_override(&"font_focus_color", COL_OFF_WHITE)


func _style_close_button(btn: Button) -> void:
	if btn == null:
		return
	var font_res: Font = _get_theme_font(&"mono_bold")
	if font_res != null:
		btn.add_theme_font_override(&"font", font_res)
	btn.add_theme_font_size_override(&"font_size", 11)
	var norm_sb: StyleBoxFlat = _make_cell_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, 1, 2, 10.0, 6.0)
	var hov_sb: StyleBoxFlat = _make_cell_stylebox(COL_CRIMSON_SUBTLE_FILL, COL_CRIMSON_MUTED, 1, 2, 10.0, 6.0)
	btn.add_theme_stylebox_override(&"normal", norm_sb)
	btn.add_theme_stylebox_override(&"hover", hov_sb)
	btn.add_theme_stylebox_override(&"pressed", hov_sb)
	btn.add_theme_stylebox_override(&"focus", hov_sb)
	btn.add_theme_color_override(&"font_color", COL_SLATE_MUTED)
	btn.add_theme_color_override(&"font_hover_color", COL_OFF_WHITE)
	btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	btn.add_theme_color_override(&"font_focus_color", COL_OFF_WHITE)


func _rebuild_dynamic_board_widgets() -> void:
	if _matrix_grid == null or _buffer_row == null or _daemon_list == null:
		return

	# Clear and rebuild MatrixGrid (N+1 columns: left row index + N hex cells)
	for ch: Node in _matrix_grid.get_children():
		_matrix_grid.remove_child(ch)
		ch.queue_free()
	_cell_buttons.clear()
	_row_headers.clear()
	_col_headers.clear()

	_matrix_grid.columns = _grid_size + 1
	var cell_w: float = 72.0 if _grid_size == 4 else 64.0
	var cell_h: float = 58.0 if _grid_size == 4 else 52.0

	var corner := Label.new()
	corner.name = "CornerAxisLbl"
	corner.text = "R·C"
	corner.custom_minimum_size = Vector2(32.0, 22.0)
	corner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	corner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(corner, &"micro", 10, COL_SLATE_MUTED, false)
	_matrix_grid.add_child(corner)

	for c: int in range(_grid_size):
		var chdr := Label.new()
		chdr.name = "ColHdr_%d" % c
		chdr.text = "C%d" % c
		chdr.custom_minimum_size = Vector2(cell_w, 22.0)
		chdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chdr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_style_label(chdr, &"mono_regular", 11, COL_SLATE_MUTED, false)
		_matrix_grid.add_child(chdr)
		_col_headers.append(chdr)

	for r: int in range(_grid_size):
		var rhdr := Label.new()
		rhdr.name = "RowHdr_%d" % r
		rhdr.text = "R%d" % r
		rhdr.custom_minimum_size = Vector2(32.0, cell_h)
		rhdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rhdr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_style_label(rhdr, &"mono_regular", 11, COL_SLATE_MUTED, false)
		_matrix_grid.add_child(rhdr)
		_row_headers.append(rhdr)

		for c: int in range(_grid_size):
			var btn := Button.new()
			btn.name = "HexCell_%d_%d" % [r, c]
			btn.text = str(_grid[r][c])
			btn.custom_minimum_size = Vector2(cell_w, cell_h)
			btn.focus_mode = Control.FOCUS_NONE
			btn.pressed.connect(_on_cell_btn_pressed.bind(r, c))
			_matrix_grid.add_child(btn)
			_cell_buttons[Vector2i(r, c)] = btn

	# Rebuild Buffer Slots
	for ch: Node in _buffer_row.get_children():
		_buffer_row.remove_child(ch)
		ch.queue_free()
	_buffer_slot_panels.clear()
	_buffer_slot_labels.clear()

	for i: int in range(_buffer_slots):
		var slot := PanelContainer.new()
		slot.name = "BufSlot_%d" % i
		slot.custom_minimum_size = Vector2(54.0, 44.0)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := Label.new()
		lbl.name = "BufSlotLbl_%d" % i
		lbl.text = "--"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_style_label(lbl, &"mono_regular", 15, COL_SLATE_MUTED, false)
		slot.add_child(lbl)
		_buffer_row.add_child(slot)
		_buffer_slot_panels.append(slot)
		_buffer_slot_labels.append(lbl)


func _refresh_ui() -> void:
	if not _ui_built:
		return

	# Tier selector underlines
	for t_key: Variant in _tier_buttons.keys():
		var t_idx: int = int(t_key)
		var tb: Button = _tier_buttons[t_key] as Button
		_style_tier_button(tb, t_idx == _tier)

	var cfg: Dictionary = TIER_CONFIGS[_tier] as Dictionary
	if _heading_lbl != null:
		_heading_lbl.text = "BOILERKEY AUTHENTICATION  ·  %s" % str(cfg["short_label"])
	if _matrix_cap_lbl != null:
		_matrix_cap_lbl.text = "CODE MATRIX  ·  %d×%d" % [_grid_size, _grid_size]

	# Telemetry values
	_update_timer_display()
	if _score_val_lbl != null:
		_score_val_lbl.text = _format_int_commas(_score)
	if _streak_val_lbl != null:
		_streak_val_lbl.text = "×%d  ·  %.2f×" % [_combo_streak, _get_score_multiplier()]
	if _reward_val_lbl != null:
		if _finished and _won:
			_reward_val_lbl.text = "+%d GRIT  ·  +50%% RAM REGEN (%ds)" % [_reward_grit, int(_buff_sec)]
		else:
			_reward_val_lbl.text = "+%d GRIT  ·  +50%% RAM REGEN" % _base_grit

	# Active axis badge & coordinate headers (gold for Row, warm off-white wash for Column)
	if _axis_pill != null and _axis_pill_lbl != null:
		if _finished:
			var end_col: Color = COL_SAGE_OK if _won else COL_CRIMSON_MUTED
			var end_fill: Color = COL_SAGE_SUBTLE_FILL if _won else COL_CRIMSON_SUBTLE_FILL
			_axis_pill_lbl.text = "VERIFIED" if _won else "LOCKED OUT"
			_style_label(_axis_pill_lbl, &"mono_bold", 11, end_col, false)
			_axis_pill.add_theme_stylebox_override(&"panel", _make_cell_stylebox(end_fill, end_col, 1, 2, 10.0, 3.0))
		elif _active_axis == AXIS_ROW:
			_axis_pill_lbl.text = "ACTIVE  ·  ROW %d" % _active_index
			_style_label(_axis_pill_lbl, &"mono_bold", 11, COL_PURDUE_GOLD_MATTE, false)
			_axis_pill.add_theme_stylebox_override(&"panel", _make_cell_stylebox(COL_GOLD_SUBTLE_FILL, COL_PURDUE_GOLD_MATTE, 1, 2, 10.0, 3.0))
		else:
			_axis_pill_lbl.text = "ACTIVE  ·  COL %d" % _active_index
			_style_label(_axis_pill_lbl, &"mono_bold", 11, COL_OFF_WHITE, false)
			_axis_pill.add_theme_stylebox_override(&"panel", _make_cell_stylebox(COL_AXIS_COL_FILL, COL_AXIS_COL_BORDER, 1, 2, 10.0, 3.0))

	for r: int in range(_row_headers.size()):
		var active_r: bool = not _finished and _active_axis == AXIS_ROW and r == _active_index
		_style_label(
			_row_headers[r],
			&"mono_bold" if active_r else &"mono_regular",
			12 if active_r else 11,
			COL_PURDUE_GOLD_MATTE if active_r else COL_SLATE_MUTED,
			false
		)
	for c: int in range(_col_headers.size()):
		var active_c: bool = not _finished and _active_axis == AXIS_COL and c == _active_index
		_style_label(
			_col_headers[c],
			&"mono_bold" if active_c else &"mono_regular",
			12 if active_c else 11,
			COL_OFF_WHITE if active_c else COL_SLATE_MUTED,
			false
		)

	# Hex cell buttons
	var mono_bold: Font = _get_theme_font(&"mono_bold")
	var mono_reg: Font = _get_theme_font(&"mono_regular")
	var off_text_col := Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.72)
	for r: int in range(_grid_size):
		for c: int in range(_grid_size):
			var key := Vector2i(r, c)
			var btn: Button = _cell_buttons.get(key, null) as Button
			if btn == null:
				continue
			var is_used: bool = bool(_used[r][c])
			var on_axis: bool = (not _finished) and ((_active_axis == AXIS_ROW and r == _active_index) or (_active_axis == AXIS_COL and c == _active_index))
			var byte_str: String = str(_grid[r][c])
			btn.text = ("✓ " + byte_str) if is_used else byte_str
			btn.disabled = _finished or is_used or (not on_axis)
			var cell_font: Font = mono_bold if (is_used or on_axis) else mono_reg
			if cell_font != null:
				btn.add_theme_font_override(&"font", cell_font)
			btn.add_theme_font_size_override(&"font_size", 15 if is_used else 17)

			if is_used:
				var locked_sb: StyleBoxFlat = _make_cell_stylebox(COL_SAGE_SUBTLE_FILL, COL_SAGE_OK, 1, 2, 4.0, 4.0)
				btn.add_theme_stylebox_override(&"normal", locked_sb)
				btn.add_theme_stylebox_override(&"disabled", locked_sb)
				btn.add_theme_color_override(&"font_color", COL_SAGE_OK)
				btn.add_theme_color_override(&"font_disabled_color", COL_SAGE_OK)
			elif on_axis:
				var active_sb: StyleBoxFlat = _make_cell_stylebox(COL_CELL_ON_BG, COL_PURDUE_GOLD_MATTE, 1, 2, 4.0, 4.0)
				var hover_sb: StyleBoxFlat = _make_cell_stylebox(COL_GOLD_SUBTLE_FILL, COL_PURDUE_GOLD_MATTE, 2, 2, 4.0, 4.0)
				btn.add_theme_stylebox_override(&"normal", active_sb)
				btn.add_theme_stylebox_override(&"hover", hover_sb)
				btn.add_theme_stylebox_override(&"pressed", hover_sb)
				btn.add_theme_color_override(&"font_color", COL_OFF_WHITE)
				btn.add_theme_color_override(&"font_hover_color", Color.WHITE)
				btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
			else:
				var dim_sb: StyleBoxFlat = _make_cell_stylebox(COL_CELL_OFF_BG, COL_HAIRLINE_SUBTLE, 1, 2, 4.0, 4.0)
				btn.add_theme_stylebox_override(&"normal", dim_sb)
				btn.add_theme_stylebox_override(&"disabled", dim_sb)
				btn.add_theme_color_override(&"font_color", off_text_col)
				btn.add_theme_color_override(&"font_disabled_color", off_text_col)

	# Buffer slots
	if _buffer_head_lbl != null:
		_buffer_head_lbl.text = "UPLOAD BUFFER  ·  %d / %d" % [_buffer_bytes.size(), _buffer_slots]
	for i: int in range(_buffer_slot_panels.size()):
		var slot: PanelContainer = _buffer_slot_panels[i]
		var lbl: Label = _buffer_slot_labels[i]
		if i < _buffer_bytes.size():
			lbl.text = _buffer_bytes[i]
			_style_label(lbl, &"mono_bold", 16, COL_SAGE_OK, false)
			slot.add_theme_stylebox_override(&"panel", _make_cell_stylebox(COL_SAGE_SUBTLE_FILL, COL_SAGE_OK, 1, 2, 4.0, 4.0))
		elif i == _buffer_bytes.size() and not _finished:
			lbl.text = "__"
			_style_label(lbl, &"mono_bold", 16, COL_PURDUE_GOLD_MATTE, false)
			slot.add_theme_stylebox_override(&"panel", _make_cell_stylebox(COL_GOLD_SUBTLE_FILL, COL_PURDUE_GOLD_MATTE, 1, 2, 4.0, 4.0))
		else:
			lbl.text = "--"
			_style_label(lbl, &"mono_regular", 15, COL_SLATE_MUTED, false)
			slot.add_theme_stylebox_override(&"panel", _make_cell_stylebox(COL_MATTE_BG_DEEP, COL_HAIRLINE_SUBTLE, 1, 2, 4.0, 4.0))

	# Target sequence cards
	_refresh_daemon_cards()

	# Status & Outcome feedback
	if _status_panel != null:
		var st_accent: Color = COL_PURDUE_GOLD_MATTE
		if _finished:
			st_accent = COL_SAGE_OK if _won else COL_CRIMSON_MUTED
		_status_panel.add_theme_stylebox_override(
			&"panel",
			_make_editorial_panel_stylebox(COL_MATTE_BG_ELEVATED, COL_HAIRLINE_SUBTLE, st_accent, 2, 2, 14.0, 10.0)
		)
	if _status_feed_lbl != null:
		_status_feed_lbl.text = _status_message
		_style_label(_status_feed_lbl, &"display_semibold", 13, _status_color)
	if _result_detail_lbl != null:
		if _finished:
			var medal_str: String = _medal.to_upper()
			if _won:
				_result_detail_lbl.text = "%s MEDAL  ·  SCORE %s  ·  +%d GRIT  ·  +50%% RAM REGEN (%ds)" % [
					medal_str,
					_format_int_commas(_score),
					_reward_grit,
					int(_buff_sec),
				]
				_style_label(_result_detail_lbl, &"mono_bold", 12, _medal_color(_medal))
			else:
				_result_detail_lbl.text = "NO CREDITS AWARDED  ·  PRESS [R] TO RETRY SESSION"
				_style_label(_result_detail_lbl, &"mono_regular", 12, COL_SLATE_MUTED, false)
		else:
			_result_detail_lbl.text = "Trigger Duo Push [SPACE] inside the gold sync zone for +0.35× score multiplier and +4.0s clock."
			_style_label(_result_detail_lbl, &"body_regular", 12, COL_SLATE_MUTED, false)

	# Duo section
	if _duo_feedback_lbl != null:
		_duo_feedback_lbl.text = _duo_feedback
		_style_label(_duo_feedback_lbl, &"mono_bold", 12, _duo_feedback_color, false)
	if _duo_extends_lbl != null:
		_duo_extends_lbl.text = "STREAK ×%d  ·  +4s EXTENDS %d/2" % [_duo_streak, maxi(0, 2 - _time_extends_used)]
	if _duo_canvas != null:
		_duo_canvas.window_min = _duo_min
		_duo_canvas.window_max = _duo_max
		_duo_canvas.active = not _finished
		_duo_canvas.queue_redraw()
	if _duo_push_btn != null:
		_duo_push_btn.disabled = _finished
		_style_button(_duo_push_btn, COL_PURDUE_GOLD_MATTE, not _finished, _finished, 13)
	if _next_tier_btn != null:
		_next_tier_btn.visible = _finished and _won and _tier < 3


func _refresh_daemon_cards() -> void:
	if _daemon_list == null:
		return
	for ch: Node in _daemon_list.get_children():
		_daemon_list.remove_child(ch)
		ch.queue_free()

	for idx: int in range(_daemons.size()):
		var d: Dictionary = _daemons[idx]
		var uploaded: bool = bool(d["uploaded"])
		var matched_p: int = int(d["matched_prefix"])
		var seq: Array = d["bytes"] as Array

		var card := PanelContainer.new()
		card.name = "DaemonCard_%d" % idx
		var card_bg: Color = Color(0.420, 0.690, 0.565, 0.12) if uploaded else COL_MATTE_BG_ELEVATED
		var card_border: Color = COL_SAGE_OK if uploaded else (COL_PURDUE_GOLD_MATTE if matched_p > 0 else COL_HAIRLINE_SUBTLE)
		card.add_theme_stylebox_override(&"panel", _make_cell_stylebox(card_bg, card_border, 1, 2, 12.0, 9.0))
		_daemon_list.add_child(card)

		var vb := VBoxContainer.new()
		vb.name = "DaemonVBox_%d" % idx
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top := HBoxContainer.new()
		top.name = "DaemonTop_%d" % idx
		vb.add_child(top)

		var name_lbl := Label.new()
		name_lbl.name = "DaemonName_%d" % idx
		name_lbl.text = str(d["name"])
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_label(name_lbl, &"display_semibold", 13, COL_SAGE_OK if uploaded else COL_OFF_WHITE, false)
		top.add_child(name_lbl)

		var st_lbl := Label.new()
		st_lbl.name = "DaemonStat_%d" % idx
		if uploaded:
			st_lbl.text = "VERIFIED ✓"
			_style_label(st_lbl, &"mono_bold", 11, COL_SAGE_OK, false)
		elif matched_p > 0:
			st_lbl.text = "MATCH %d/%d" % [matched_p, seq.size()]
			_style_label(st_lbl, &"mono_bold", 11, COL_PURDUE_GOLD_MATTE, false)
		else:
			st_lbl.text = "PENDING"
			_style_label(st_lbl, &"micro", 10, COL_SLATE_MUTED, false)
		top.add_child(st_lbl)

		var chips := HBoxContainer.new()
		chips.name = "DaemonChips_%d" % idx
		chips.add_theme_constant_override("separation", 6)
		vb.add_child(chips)

		for b_idx: int in range(seq.size()):
			var is_prefix_match: bool = (not uploaded) and (b_idx < matched_p)
			var chip := PanelContainer.new()
			chip.name = "DaemonByte_%d_%d" % [idx, b_idx]
			chip.custom_minimum_size = Vector2(46.0, 30.0)
			var c_bg: Color
			var c_brd: Color
			var c_txt: Color
			if uploaded:
				c_bg = COL_SAGE_SUBTLE_FILL
				c_brd = COL_SAGE_OK
				c_txt = COL_SAGE_OK
			elif is_prefix_match:
				c_bg = COL_GOLD_SUBTLE_FILL
				c_brd = COL_PURDUE_GOLD_MATTE
				c_txt = COL_PURDUE_GOLD_MATTE
			else:
				c_bg = COL_MATTE_BG_DEEP
				c_brd = COL_HAIRLINE_SUBTLE
				c_txt = COL_OFF_WHITE
			chip.add_theme_stylebox_override(&"panel", _make_cell_stylebox(c_bg, c_brd, 1, 2, 4.0, 2.0))
			var c_lbl := Label.new()
			c_lbl.name = "DaemonByteLbl_%d_%d" % [idx, b_idx]
			c_lbl.text = str(seq[b_idx])
			c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_style_label(c_lbl, &"mono_bold", 14, c_txt, false)
			chip.add_child(c_lbl)
			chips.add_child(chip)


func _update_timer_display() -> void:
	if _timer_val_lbl != null:
		_timer_val_lbl.text = "%.1fs" % _time_remaining
	var color_tier: int = 0
	if _time_remaining <= 8.0:
		color_tier = 2
	elif _time_remaining <= 16.0:
		color_tier = 1
	if _timer_bar != null:
		_timer_bar.max_value = maxf(_timer_max, _time_remaining)
		_timer_bar.value = _time_remaining
	if color_tier != _last_timer_color_tier:
		_last_timer_color_tier = color_tier
		var t_col: Color = COL_OFF_WHITE
		if color_tier == 2:
			t_col = COL_CRIMSON_MUTED
		elif color_tier == 1:
			t_col = COL_PURDUE_GOLD_MATTE
		if _timer_val_lbl != null:
			_style_label(_timer_val_lbl, &"mono_bold", 20, t_col)
		if _timer_bar != null:
			_style_progress_bar(_timer_bar, t_col, COL_TIMER_TRACK_BG, 1)


func _on_cell_btn_pressed(row: int, col: int) -> void:
	if _showcase_mode:
		_showcase_mode = false
	pick_cell(row, col)


func _on_tier_btn_pressed(tier_num: int) -> void:
	_play_sfx(&"sfx_ui_click", -5.0, 1.04)
	_showcase_mode = false
	_terminal_ref = null
	_terminal_notified = false
	_start_tier(tier_num, -1)
