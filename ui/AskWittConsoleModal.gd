class_name AskWittConsoleModal
extends CanvasLayer
## Editorial Control x GTA VI Interactive [K] Ask-Witt Console Modal (Squad 5D).
## Mounts as a child of ProfessorWittAdvisor (layer = 96, PROCESS_MODE_ALWAYS, default hidden).
## Joins group &"blocking_ui_modal" (along with internal full-rect _root_control at z_index = 96)
## with ZERO EventBus signal connections and ZERO double-slash UI strings.

signal console_opened()
signal console_closed()
signal question_submitted(query_text: String, mode: StringName)

const BLOCKING_MODAL_GROUP: StringName = &"blocking_ui_modal"
const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"
const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"
const PORTRAIT_PATH_PATTERN: String = "res://assets/textures/advisor/witt_%s.jpg"

const WITT_DIALOGUE_CANDIDATE_PATHS: Array[String] = [
	"res://audio/WittGenerativeDialogue.gd",
	"res://core/WittGenerativeDialogue.gd",
	"res://ai/WittGenerativeDialogue.gd",
	"res://autoload/WittGenerativeDialogue.gd",
	"res://ui/WittGenerativeDialogue.gd",
]

# Canonical Professor Witt Expression IDs
const EXPR_CALM: StringName = &"calm"
const EXPR_ENCOURAGING: StringName = &"encouraging"
const EXPR_CONCERNED: StringName = &"concerned"
const EXPR_SKEPTICAL: StringName = &"skeptical"
const EXPR_PROFILE_LEFT: StringName = &"profile_left"
const EXPR_PROFILE_RIGHT: StringName = &"profile_right"

const CANONICAL_EXPRESSIONS: Array[StringName] = [
	EXPR_CALM,
	EXPR_ENCOURAGING,
	EXPR_CONCERNED,
	EXPR_SKEPTICAL,
	EXPR_PROFILE_LEFT,
	EXPR_PROFILE_RIGHT,
]

# Editorial Minimalism Palette (Control x GTA VI — #0B0D10 charcoal, #CFA752 Purdue Gold, 1px hairlines)
const COL_SCRIM: Color = Color(0.031, 0.039, 0.055, 0.72)
const COL_CARD_TOP: Color = Color(0.051, 0.061, 0.076, 0.96)
const COL_CARD_BG: Color = Color(0.043, 0.051, 0.063, 0.96)
const COL_WELL_BG: Color = Color(0.067, 0.082, 0.106, 0.90)
const COL_DEEP_WELL: Color = Color(0.035, 0.043, 0.055, 0.94)
const COL_SURFACE_HOVER: Color = Color(0.118, 0.141, 0.180, 0.94)
const COL_GOLD_ACCENT: Color = Color(0.812, 0.655, 0.322, 1.00)
const COL_GOLD_SUBTLE: Color = Color(0.812, 0.655, 0.322, 0.16)
const COL_GOLD_DIM: Color = Color(0.812, 0.655, 0.322, 0.42)
const COL_HAIRLINE: Color = Color(1.000, 1.000, 1.000, 0.12)
const COL_HAIRLINE_STRONG: Color = Color(1.000, 1.000, 1.000, 0.22)
const COL_TEXT_PRIMARY: Color = Color(0.953, 0.941, 0.918, 1.00)
const COL_TEXT_MUTED: Color = Color(0.608, 0.639, 0.686, 1.00)
const COL_STEEL: Color = Color(0.569, 0.635, 0.710, 1.00)
const COL_SAGE_OK: Color = Color(0.420, 0.690, 0.565, 1.00)
const COL_CRIMSON: Color = Color(0.788, 0.275, 0.275, 1.00)

const EXPRESSION_META: Dictionary = {
	&"calm": {"badge": "CALM", "accent": COL_GOLD_ACCENT, "profile_mode": 0.0},
	&"encouraging": {"badge": "ENCOURAGING", "accent": COL_SAGE_OK, "profile_mode": 0.0},
	&"concerned": {"badge": "CONCERNED", "accent": COL_CRIMSON, "profile_mode": 0.0},
	&"skeptical": {"badge": "SKEPTICAL", "accent": COL_STEEL, "profile_mode": 0.0},
	&"profile_left": {"badge": "TACTICAL L", "accent": COL_GOLD_ACCENT, "profile_mode": 1.0},
	&"profile_right": {"badge": "TACTICAL R", "accent": COL_GOLD_ACCENT, "profile_mode": 1.0},
}

const HINT_TIER_LABELS: Array[String] = [
	"T0 OBSERVATION",
	"T1 SUBTLE NUDGE",
	"T2 ECE PRINCIPLE",
	"T3 FULL SOLUTION",
]

const QUICK_ASK_SPECS: Array[Dictionary] = [
	{
		"index": 0,
		"mode": &"subtle_hint",
		"label": "[1] Subtle Puzzle Hint",
		"prompt": "Give me a subtle puzzle hint for this sector.",
	},
	{
		"index": 1,
		"mode": &"full_solution",
		"label": "[2] Full ECE Solution",
		"prompt": "Walk me through the full ECE solution step by step.",
	},
	{
		"index": 2,
		"mode": &"building_lore",
		"label": "[3] Purdue Building Lore",
		"prompt": "Tell me the history and lore of this Purdue building.",
	},
	{
		"index": 3,
		"mode": &"roast_morale",
		"label": "[4] Roast AURELIUS · Morale Boost",
		"prompt": "Roast AURELIUS and give me a Boilermaker morale boost.",
	},
]

const SECTOR_LANDMARKS: Array[Dictionary] = [
	{"name": "BHEE ECE LABS", "pos": Vector3(145.0, 0.0, -155.0)},
	{"name": "KNOY · BIDC MOTOR POOL", "pos": Vector3(235.0, 0.0, -140.0)},
	{"name": "ENGINEERING FOUNTAIN", "pos": Vector3(35.0, 0.0, -175.0)},
	{"name": "PURDUE BELL TOWER", "pos": Vector3(0.0, 0.0, 0.0)},
	{"name": "HOVDE HALL ADMIN", "pos": Vector3(-25.0, 0.0, -135.0)},
	{"name": "WALC ROTUNDA", "pos": Vector3(105.0, 0.0, 55.0)},
	{"name": "MEMORIAL MALL", "pos": Vector3(-20.0, 0.0, 120.0)},
	{"name": "MATH · ANVIL-X", "pos": Vector3(-105.0, 0.0, 145.0)},
	{"name": "ELLIOTT HALL", "pos": Vector3(-135.0, 0.0, -55.0)},
	{"name": "LAWSON CS COMMONS", "pos": Vector3(-245.0, 0.0, -45.0)},
	{"name": "STEWART · PMU PLAZA", "pos": Vector3(150.0, 0.0, 230.0)},
	{"name": "BIRCK NANOTECH", "pos": Vector3(-275.0, 0.0, 335.0)},
	{"name": "ARMORY ANNEX", "pos": Vector3(-190.0, 0.0, -285.0)},
]

const HEADER_TITLE_TEXT: String = "PROFESSOR WITT · ANALOG MENTOR CONSOLE"
const HEADER_SUBTITLE_TEXT: String = "CH 103.5 MHz · BHEE SHORTWAVE RELAY"
const CHANNEL_BADGE_TEXT: String = "CH 103.5 MHz · ANALOG MENTOR LINK"
const INPUT_PLACEHOLDER_TEXT: String = "Ask Professor Witt anything (cube, laser, fizzler, BHEE, Elena, PETE-OMEGA)..."
const FOOTER_HINT_TEXT: String = "[1]–[4] Quick-Ask · Click Text Box to Type · [ENTER] Ask · [ESC] Close"
const WELCOME_MESSAGE_TEXT: String = "Channel 103.5 is clear, Maya. Ask about any puzzle mechanism, Purdue landmark, or tactical bind — or use [1]–[4] below."

const CONSOLE_TARGET_WIDTH: float = 1040.0
const CONSOLE_TARGET_HEIGHT: float = 640.0
const CONSOLE_MIN_WIDTH: float = 680.0
const CONSOLE_MIN_HEIGHT: float = 470.0
const LEFT_COL_WIDTH: float = 296.0
const PORTRAIT_SIZE_STANDARD: Vector2 = Vector2(210.0, 280.0)
const PORTRAIT_SIZE_COMPACT: Vector2 = Vector2(165.0, 220.0)

const WAVEFORM_BAR_COUNT: int = 16
const WAVEFORM_BAR_WIDTH: float = 4.0
const WAVEFORM_IDLE_HEIGHT: float = 3.0
const WAVEFORM_PEAK_HEIGHT: float = 22.0
const MAX_LOG_MESSAGES: int = 24
const TELEMETRY_REFRESH_INTERVAL_SEC: float = 0.25
const VEHICLE_LOCK_COOLDOWN_SEC: float = 0.35

const BLOCKED_RUNNER_NAMES: Array[String] = [
	"SmokeTestRunner",
	"E2ERunner",
	"Tier5Runner",
	"VisualCaptureHarness",
]

const GAMEPLAY_BLOCKED_KEYS: Array[int] = [
	KEY_W,
	KEY_A,
	KEY_S,
	KEY_D,
	KEY_SPACE,
	KEY_F,
	KEY_Q,
	KEY_E,
	KEY_R,
	KEY_G,
	KEY_H,
	KEY_J,
	KEY_M,
	KEY_P,
	KEY_V,
	KEY_C,
	KEY_X,
	KEY_Z,
	KEY_B,
	KEY_T,
]

# Internal UI & state references
var _ui_built: bool = false
var _tf: GDScript = null
var _portrait_material: ShaderMaterial = null
var _fallback_portrait_cache: Dictionary = {}
var _fallback_dialogue_engine: Object = null
var _owns_fallback_dialogue_node: bool = false

var _root_control: Control = null
var _scrim: ColorRect = null
var _center_wrap: CenterContainer = null
var _console_card: PanelContainer = null
var _header_dot: ColorRect = null
var _header_title_lbl: Label = null
var _header_subtitle_lbl: Label = null
var _close_button: Button = null

var _left_col: VBoxContainer = null
var _portrait_frame: PanelContainer = null
var _portrait_rect: TextureRect = null
var _channel_lbl: Label = null
var _mood_dot: ColorRect = null
var _mood_lbl: Label = null
var _tx_state_lbl: Label = null
var _waveform_hbox: HBoxContainer = null
var _waveform_bars: Array[ColorRect] = []
var _waveform_heights: PackedFloat32Array = PackedFloat32Array()

var _telemetry_sector_lbl: Label = null
var _telemetry_tier_lbl: Label = null
var _telemetry_vitals_lbl: Label = null

var _log_scroll: ScrollContainer = null
var _log_vbox: VBoxContainer = null
var _quick_ask_grid: GridContainer = null
var _quick_ask_buttons: Array[Button] = []
var _question_input: LineEdit = null
var _ask_button: Button = null
var _footer_hint_lbl: Label = null

var _current_expression: StringName = EXPR_CALM
var _current_accent: Color = COL_GOLD_ACCENT
var _current_hint_tier: int = 0
var _last_sector_label: String = "BHEE ECE LABS"
var _last_vitals_label: String = "HP 100 · ARMOR 50 · RAM 8.0"

var _conversation_entries: Array[Dictionary] = []
var _welcome_seeded: bool = false
var _user_appended_seq: int = 0
var _witt_appended_seq: int = 0

var _wave_phase: float = 0.0
var _local_speak_timer: float = 0.0
var _telemetry_accum: float = 0.0

var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _mouse_mode_captured_on_open: bool = false
var _player_lock_applied: bool = false
var _player_had_move_override: bool = false
var _locked_player_ref: WeakRef = null


func _init() -> void:
	name = "AskWittConsoleModal"
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)


func _enter_tree() -> void:
	if not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)
	if _root_control != null and not _root_control.is_in_group(BLOCKING_MODAL_GROUP):
		_root_control.add_to_group(BLOCKING_MODAL_GROUP)
	if _ui_built:
		_connect_internal_ui_signals()
		_connect_viewport_resize()
		_sync_viewport_layout()
		_apply_expression_visuals(_current_expression)
		_refresh_telemetry()


func _ready() -> void:
	_ensure_input_actions()
	if not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)
	visible = false
	_ensure_ui_built()
	if _root_control != null:
		_root_control.visible = false
		_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not _root_control.is_in_group(BLOCKING_MODAL_GROUP):
			_root_control.add_to_group(BLOCKING_MODAL_GROUP)
	if _scrim != null:
		_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_connect_internal_ui_signals()
	_connect_viewport_resize()
	_sync_viewport_layout()
	_apply_expression_visuals(_current_expression)
	_refresh_telemetry()


func _exit_tree() -> void:
	_disconnect_viewport_resize()
	_disconnect_internal_ui_signals()
	var was_open: bool = visible or _player_lock_applied
	if _question_input != null and is_instance_valid(_question_input):
		if _question_input.has_focus():
			_question_input.release_focus()
	visible = false
	if _root_control != null and is_instance_valid(_root_control):
		_root_control.visible = false
		_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _scrim != null and is_instance_valid(_scrim):
		_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if was_open:
		_release_player_lock()
		_restore_mouse_mode_on_close(true)
	_locked_player_ref = null
	_fallback_portrait_cache.clear()
	if _owns_fallback_dialogue_node and is_instance_valid(_fallback_dialogue_engine) and _fallback_dialogue_engine is Node:
		var fb_node: Node = _fallback_dialogue_engine as Node
		if fb_node.get_parent() != null:
			fb_node.get_parent().remove_child(fb_node)
		fb_node.free()
	_owns_fallback_dialogue_node = false
	_fallback_dialogue_engine = null
	_portrait_material = null
	_tf = null


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	if _local_speak_timer > 0.0:
		_local_speak_timer = maxf(0.0, _local_speak_timer - dt)

	if visible:
		_refresh_locked_player_cooldown()
		_telemetry_accum += dt
		if _telemetry_accum >= TELEMETRY_REFRESH_INTERVAL_SEC:
			_telemetry_accum = 0.0
			_refresh_telemetry()
		_step_waveform(dt)
	elif not _waveform_bars.is_empty():
		_decay_waveform_to_idle(dt)


func _input(event: InputEvent) -> void:
	if event == null or not is_inside_tree():
		return

	if not is_open():
		if not (event is InputEventKey):
			return
		var closed_key: InputEventKey = event as InputEventKey
		if not closed_key.pressed or closed_key.echo:
			return
		var closed_kc: int = _effective_keycode(closed_key)
		var is_k_press: bool = (closed_kc == KEY_K or closed_key.keycode == KEY_K)
		var is_consult_action: bool = (
			InputMap.has_action(&"advisor_consult")
			and event.is_action_pressed(&"advisor_consult")
		)
		if is_k_press or is_consult_action:
			if _is_live_interactive_gameplay():
				open_console()
				_consume_input()
		return

	# Modal is currently OPEN:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		var kc: int = _effective_keycode(key_ev)
		var line_focused: bool = (
			is_instance_valid(_question_input)
			and _question_input != null
			and _question_input.has_focus()
		)

		if not key_ev.pressed:
			# Consume key releases when LineEdit is unfocused so held gameplay keys settle cleanly.
			if not line_focused:
				_consume_input()
			return

		if key_ev.echo:
			if not line_focused:
				_consume_input()
			return

		var is_esc: bool = (
			kc == KEY_ESCAPE
			or key_ev.keycode == KEY_ESCAPE
			or (InputMap.has_action(&"pause_menu") and event.is_action_pressed(&"pause_menu"))
		)
		if is_esc:
			_play_ui_sfx(&"sfx_ui_click", -5.0, 0.94)
			close_console()
			_consume_input()
			return

		if (kc == KEY_K or key_ev.keycode == KEY_K) and key_ev.shift_pressed:
			_play_ui_sfx(&"sfx_ui_click", -5.0, 0.94)
			close_console()
			_consume_input()
			return

		if kc >= KEY_F1 and kc <= KEY_F12:
			_consume_input()
			return

		if line_focused:
			if kc == KEY_TAB or key_ev.keycode == KEY_TAB:
				_question_input.release_focus()
				_consume_input()
			# Let all printable, editing, arrow, Backspace, Delete, and Enter keys
			# flow directly into _question_input._gui_input!
			return

		# LineEdit is NOT focused: route Quick-Ask [1]..[4], [K] close, [Tab]/[Enter] focus, and consume gameplay keys!
		if kc == KEY_1 or kc == KEY_KP_1:
			trigger_quick_ask(0)
			_consume_input()
			return
		if kc == KEY_2 or kc == KEY_KP_2:
			trigger_quick_ask(1)
			_consume_input()
			return
		if kc == KEY_3 or kc == KEY_KP_3:
			trigger_quick_ask(2)
			_consume_input()
			return
		if kc == KEY_4 or kc == KEY_KP_4:
			trigger_quick_ask(3)
			_consume_input()
			return
		if kc == KEY_K or key_ev.keycode == KEY_K:
			_play_ui_sfx(&"sfx_ui_click", -5.0, 0.94)
			close_console()
			_consume_input()
			return
		if kc == KEY_TAB or kc == KEY_SLASH or kc == KEY_ENTER or kc == KEY_KP_ENTER:
			focus_question_input()
			_consume_input()
			return
		if GAMEPLAY_BLOCKED_KEYS.has(kc) or GAMEPLAY_BLOCKED_KEYS.has(key_ev.keycode):
			_consume_input()
			return
		_consume_input()


func _unhandled_key_input(_event: InputEvent) -> void:
	if is_open():
		_consume_input()


func _unhandled_input(_event: InputEvent) -> void:
	if is_open():
		_consume_input()


# ==============================================================================
# Public API
# ==============================================================================

func is_open() -> bool:
	return visible


func open_console() -> void:
	_ensure_ui_built()
	if not is_in_group(BLOCKING_MODAL_GROUP):
		add_to_group(BLOCKING_MODAL_GROUP)
	if _root_control != null and not _root_control.is_in_group(BLOCKING_MODAL_GROUP):
		_root_control.add_to_group(BLOCKING_MODAL_GROUP)

	var was_already_open: bool = visible
	_close_hud_full_map()

	if not was_already_open and not _mouse_mode_captured_on_open:
		_saved_mouse_mode = Input.mouse_mode
		_mouse_mode_captured_on_open = true

	visible = true
	if _root_control != null:
		_root_control.visible = true
		_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	if _scrim != null:
		_scrim.mouse_filter = Control.MOUSE_FILTER_STOP

	if not _is_headless():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_apply_player_lock()
	_sync_viewport_layout()

	if not _welcome_seeded:
		_welcome_seeded = true
		if _conversation_entries.is_empty():
			append_witt_message(EXPR_CALM, WELCOME_MESSAGE_TEXT, &"", 0)

	_telemetry_accum = 0.0
	_apply_expression_visuals(_current_expression)
	_refresh_telemetry()
	call_deferred(&"_scroll_log_to_bottom")

	if not was_already_open:
		_play_ui_sfx(&"sfx_ui_click", -5.5, 1.06)
		console_opened.emit()


func open_modal() -> void:
	open_console()


func close_console() -> void:
	var was_open: bool = visible or _player_lock_applied
	if is_instance_valid(_question_input) and _question_input != null:
		if _question_input.has_focus():
			_question_input.release_focus()

	visible = false
	if is_instance_valid(_root_control) and _root_control != null:
		_root_control.visible = false
		_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_scrim) and _scrim != null:
		_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_release_player_lock()
	_restore_mouse_mode_on_close(false)

	if was_open:
		console_closed.emit()


func close_modal() -> void:
	close_console()


func toggle_console() -> void:
	if is_open():
		close_console()
	else:
		open_console()


func focus_question_input() -> void:
	_ensure_ui_built()
	if is_instance_valid(_question_input) and _question_input != null:
		_question_input.grab_focus()
		_question_input.caret_column = _question_input.text.length()


func trigger_quick_ask(index: int) -> Dictionary:
	_ensure_ui_built()
	if index < 0 or index >= QUICK_ASK_SPECS.size():
		return {"ok": false, "text": "", "mode": &""}
	var spec: Dictionary = QUICK_ASK_SPECS[index]
	var mode: StringName = spec.get("mode", &"subtle_hint") as StringName
	var prompt_text: String = _sanitize_editorial_text(str(spec.get("prompt", "")).strip_edges())
	if prompt_text.is_empty():
		return {"ok": false, "text": "", "mode": mode}
	_play_ui_sfx(&"sfx_ui_click", -5.0, 1.04)
	return _dispatch_query(prompt_text, mode)


func submit_free_text(override_text: String = "") -> Dictionary:
	_ensure_ui_built()
	var used_line_edit: bool = override_text.is_empty()
	var raw_query: String = override_text
	if used_line_edit and is_instance_valid(_question_input) and _question_input != null:
		raw_query = _question_input.text
	var clean_query: String = _sanitize_editorial_text(raw_query.strip_edges())
	if clean_query.is_empty():
		return {"ok": false, "text": "", "mode": &"free_text"}
	if used_line_edit and is_instance_valid(_question_input) and _question_input != null:
		_question_input.text = ""
	_play_ui_sfx(&"sfx_ui_click", -5.0, 1.08)
	return _dispatch_query(clean_query, &"free_text")


func record_qa_exchange(user_query: String, response: Dictionary) -> void:
	_ensure_ui_built()
	_welcome_seeded = true
	var clean_user: String = _sanitize_editorial_text(user_query.strip_edges())
	if not clean_user.is_empty():
		append_user_message(clean_user)

	var sector_raw_val: Variant = response.get("sector", response.get("sector_label", ""))
	var raw_sector: String = _sanitize_editorial_text(_safe_str(sector_raw_val, "").strip_edges())
	if not raw_sector.is_empty():
		_last_sector_label = raw_sector.to_upper()

	var expr_raw_val: Variant = response.get("expression", response.get("mood", EXPR_CALM))
	var expr: StringName = _normalize_expression(
		StringName(_safe_str(expr_raw_val, String(EXPR_CALM)))
	)
	var reply_text: String = _extract_response_text(response)
	var clip_raw_val: Variant = response.get("clip_id", response.get("audio_clip_id", response.get("cue_id", "")))
	var clip_id: StringName = StringName(_safe_str(clip_raw_val, ""))
	var tier_val: int = -1
	if response.has("hint_tier") and response.get("hint_tier") != null:
		var parsed_ht: int = _safe_int(response.get("hint_tier"), -1)
		if parsed_ht >= 0:
			tier_val = clampi(parsed_ht, 0, 3)
	elif response.has("tier") and response.get("tier") != null:
		var parsed_t: int = _safe_int(response.get("tier"), -1)
		if parsed_t >= 0:
			tier_val = clampi(parsed_t, 0, 3)

	if not reply_text.is_empty():
		append_witt_message(expr, reply_text, clip_id, tier_val)
	else:
		_refresh_telemetry()


func append_user_message(text: String) -> void:
	_ensure_ui_built()
	var clean_text: String = _sanitize_editorial_text(text.strip_edges())
	if clean_text.is_empty():
		return
	_welcome_seeded = true
	_user_appended_seq += 1

	var entry: Dictionary = {
		"role": &"user",
		"speaker": "MAYA CHEN",
		"expression": &"",
		"text": clean_text,
		"clip_id": &"",
		"hint_tier": -1,
	}
	_conversation_entries.append(entry)
	var card: PanelContainer = _make_message_card(true, clean_text, EXPR_CALM, -1)
	if _log_vbox != null:
		_log_vbox.add_child(card)
	_enforce_log_cap()
	call_deferred(&"_scroll_log_to_bottom")


func append_witt_message(
	expression: StringName,
	text: String,
	clip_id: StringName = &"",
	hint_tier: int = -1
) -> void:
	_ensure_ui_built()
	var clean_text: String = _sanitize_editorial_text(text.strip_edges())
	if clean_text.is_empty():
		return
	_welcome_seeded = true
	_witt_appended_seq += 1

	var resolved_expr: StringName = _normalize_expression(expression)
	_current_expression = resolved_expr
	if hint_tier >= 0:
		_current_hint_tier = clampi(hint_tier, 0, 3)

	var entry: Dictionary = {
		"role": &"witt",
		"speaker": "PROF. WITT",
		"expression": resolved_expr,
		"text": clean_text,
		"clip_id": clip_id,
		"hint_tier": hint_tier,
	}
	_conversation_entries.append(entry)
	var card: PanelContainer = _make_message_card(false, clean_text, resolved_expr, hint_tier)
	if _log_vbox != null:
		_log_vbox.add_child(card)
	_enforce_log_cap()

	_apply_expression_visuals(resolved_expr)
	_refresh_telemetry()
	call_deferred(&"_scroll_log_to_bottom")


func clear_conversation_log() -> void:
	_ensure_ui_built()
	_conversation_entries.clear()
	if _log_vbox != null:
		while _log_vbox.get_child_count() > 0:
			var child: Node = _log_vbox.get_child(0)
			_log_vbox.remove_child(child)
			child.free()


func get_message_count() -> int:
	_ensure_ui_built()
	if _log_vbox == null:
		return 0
	return _log_vbox.get_child_count()


func get_conversation_entries() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for item: Dictionary in _conversation_entries:
		copy.append(item.duplicate(false))
	return copy


func get_question_line_edit() -> LineEdit:
	_ensure_ui_built()
	return _question_input


func get_ask_button() -> Button:
	_ensure_ui_built()
	return _ask_button


func get_quick_ask_buttons() -> Array[Button]:
	_ensure_ui_built()
	var copy: Array[Button] = []
	copy.assign(_quick_ask_buttons)
	return copy


func get_waveform_bar_count() -> int:
	_ensure_ui_built()
	return _waveform_bars.size()


func get_portrait_texture_rect() -> TextureRect:
	_ensure_ui_built()
	return _portrait_rect


func get_current_expression() -> StringName:
	return _current_expression


func get_telemetry_snapshot() -> Dictionary:
	_ensure_ui_built()
	return {
		"sector": _last_sector_label,
		"hint_tier": _current_hint_tier,
		"hint_tier_label": _format_hint_tier(_current_hint_tier),
		"vitals": _last_vitals_label,
		"sector_text": _telemetry_sector_lbl.text if _telemetry_sector_lbl != null else "",
		"tier_text": _telemetry_tier_lbl.text if _telemetry_tier_lbl != null else "",
		"vitals_text": _telemetry_vitals_lbl.text if _telemetry_vitals_lbl != null else "",
	}


func get_state_snapshot() -> Dictionary:
	_ensure_ui_built()
	var quick_labels: Array[String] = []
	for btn: Button in _quick_ask_buttons:
		quick_labels.append(btn.text)
	var line_focused: bool = (
		is_instance_valid(_question_input)
		and _question_input != null
		and _question_input.has_focus()
	)
	return {
		"is_open": visible,
		"layer": layer,
		"expression": _current_expression,
		"mood_badge": _mood_lbl.text if _mood_lbl != null else "",
		"message_count": get_message_count(),
		"max_log_messages": MAX_LOG_MESSAGES,
		"waveform_bar_count": get_waveform_bar_count(),
		"quick_ask_count": _quick_ask_buttons.size(),
		"quick_ask_labels": quick_labels,
		"line_edit_focused": line_focused,
		"line_edit_text": _question_input.text if _question_input != null else "",
		"sector": _last_sector_label,
		"hint_tier": _current_hint_tier,
		"vitals": _last_vitals_label,
		"player_locked": _player_lock_applied,
	}


# ==============================================================================
# Query Routing & Standalone Fallback Engine
# ==============================================================================

func _dispatch_query(clean_query: String, mode: StringName) -> Dictionary:
	question_submitted.emit(clean_query, mode)

	var u_before: int = _user_appended_seq
	var w_before: int = _witt_appended_seq
	var advisor: Node = _get_advisor()

	if advisor != null and advisor.has_method(&"ask_witt_question"):
		var raw_res: Variant = advisor.call(&"ask_witt_question", clean_query, mode)
		var res_dict: Dictionary = {}
		if raw_res is Dictionary:
			res_dict = (raw_res as Dictionary).duplicate(false)
		else:
			res_dict = _generate_fallback_response(clean_query, mode)

		if not res_dict.has("ok"):
			res_dict["ok"] = true
		if not res_dict.has("mode"):
			res_dict["mode"] = mode
		var sanitized_reply: String = _extract_response_text(res_dict)
		res_dict["text"] = sanitized_reply

		# Guard against duplicate appends if ProfessorWittAdvisor already called record_qa_exchange,
		# while still recording cleanly if a mock advisor did not call back into the modal.
		if _user_appended_seq == u_before and _witt_appended_seq == w_before:
			record_qa_exchange(clean_query, res_dict)
		elif _user_appended_seq == u_before and _witt_appended_seq > w_before:
			append_user_message(clean_query)
			if _log_vbox != null and _log_vbox.get_child_count() >= 2:
				var last_idx: int = _log_vbox.get_child_count() - 1
				var user_node: Node = _log_vbox.get_child(last_idx)
				_log_vbox.move_child(user_node, maxi(0, last_idx - 1))
			if _conversation_entries.size() >= 2:
				var last_entry: Dictionary = _conversation_entries.pop_back()
				_conversation_entries.insert(maxi(0, _conversation_entries.size() - 1), last_entry)
		elif _user_appended_seq > u_before and _witt_appended_seq == w_before and not sanitized_reply.is_empty():
			var expr_only: StringName = _normalize_expression(
				StringName(_safe_str(res_dict.get("expression"), String(EXPR_CALM)))
			)
			var clip_only: StringName = StringName(_safe_str(res_dict.get("clip_id"), ""))
			var tier_only: int = _safe_int(res_dict.get("hint_tier"), -1)
			if tier_only >= 0:
				tier_only = clampi(tier_only, 0, 3)
			append_witt_message(expr_only, sanitized_reply, clip_only, tier_only)

		_refresh_telemetry()
		return res_dict

	# Standalone fallback when ProfessorWittAdvisor autoload is absent in isolated unit tests
	var fallback_res: Dictionary = _generate_fallback_response(clean_query, mode)
	_local_speak_timer = 3.2
	record_qa_exchange(clean_query, fallback_res)
	return fallback_res


func _generate_fallback_response(clean_query: String, mode: StringName) -> Dictionary:
	var sector: String = _resolve_sector_name()
	var engine: Object = _get_or_load_fallback_dialogue_engine()
	if is_instance_valid(engine):
		var ctx: Dictionary = {
			"sector": sector,
			"mode": mode,
			"hint_tier": _current_hint_tier,
		}
		var mode_low: String = String(mode).strip_edges().to_lower()
		if (mode_low == "free_text" or mode_low == "") and not clean_query.is_empty() and engine.has_method(&"ask_free_text"):
			var raw_free: Variant = engine.call(&"ask_free_text", clean_query, ctx)
			if raw_free is Dictionary:
				var df: Dictionary = (raw_free as Dictionary).duplicate(false)
				df["text"] = _extract_response_text(df)
				if not df.has("ok"):
					df["ok"] = true
				return df
		if engine.has_method(&"answer_question"):
			var raw_ans: Variant = engine.call(&"answer_question", clean_query, mode, ctx)
			if raw_ans is Dictionary:
				var d: Dictionary = (raw_ans as Dictionary).duplicate(false)
				d["text"] = _extract_response_text(d)
				if not d.has("ok"):
					d["ok"] = true
				return d
		if engine.has_method(&"generate_response"):
			var target_mode: Variant = &"auto" if (mode_low == "free_text" or mode_low == "") else mode
			var raw_gen: Variant = engine.call(&"generate_response", target_mode, ctx)
			if raw_gen is Dictionary:
				var dg: Dictionary = (raw_gen as Dictionary).duplicate(false)
				dg["text"] = _extract_response_text(dg)
				if not dg.has("ok"):
					dg["ok"] = true
				return dg

	var lower: String = clean_query.to_lower()
	var expr: StringName = EXPR_CALM
	var tier: int = _current_hint_tier
	var reply: String = ""

	if mode == &"subtle_hint":
		tier = maxi(1, mini(3, _current_hint_tier + 1)) if _current_hint_tier < 1 else 1
		expr = EXPR_CALM
		reply = "Look closely at the signal routing in %s, Maya. Trace every cable from power source to load before moving a single Weighted Lab Cube." % sector
	elif mode == &"full_solution":
		tier = 3
		expr = EXPR_PROFILE_RIGHT
		reply = "Full ECE breakdown for %s: anchor your Faraday Cube on the floor pad before crossing any fizzler gate, align the optical relay prism toward the receiver node, and verify KCL node balance." % sector
	elif mode == &"building_lore":
		expr = EXPR_ENCOURAGING
		reply = "%s stands on over a century of Boilermaker engineering grit — built from Indiana limestone and red brick long before AURELIUS hijacked PAL-9000." % sector
	elif mode == &"roast_morale":
		expr = EXPR_SKEPTICAL
		reply = "AURELIUS burns megawatts of Anvil-X liquid nitrogen just to enforce lawn etiquette, and it still cannot parse one determined Boilermaker with a 0x00000000 ghost UID. Boiler Up, Maya."
	elif lower.contains("cube") or lower.contains("fizzler") or lower.contains("laser"):
		tier = maxi(_current_hint_tier, 2)
		expr = EXPR_PROFILE_LEFT
		reply = "Remember lab safety: a Material Fizzler strips carried cubes on contact without harming you, while Redirection Cubes bend optical beams cleanly into photo-receivers."
	elif lower.contains("pete") or lower.contains("fountain") or lower.contains("cryo"):
		expr = EXPR_CONCERNED
		reply = "Vent the Engineering Fountain's minus-196C LN2 valves first — cryogenic shock turns PETE-OMEGA's armor brittle for 3x Lorentz Railgun shatter damage."
	elif lower.contains("elena") or lower.contains("vance") or lower.contains("walc"):
		expr = EXPR_CONCERNED
		reply = "Elena hid vance_override_rc4 inside WALC before dropping to Junction 4B twelve meters underground. Keep your decibels low and BoilerBreaker ready."
	else:
		expr = EXPR_ENCOURAGING
		reply = "Copy on CH 103.5 from %s, Maya. Check your visor sightlines, conserve Cyber-RAM for high-value relays, and take campus one circuit node at a time." % sector

	return {
		"ok": true,
		"query": clean_query,
		"mode": mode,
		"expression": expr,
		"text": _sanitize_editorial_text(reply),
		"clip_id": &"witt_landmark_tip",
		"hint_tier": tier,
		"sector": sector,
	}


func _get_or_load_fallback_dialogue_engine() -> Object:
	if is_instance_valid(_fallback_dialogue_engine):
		return _fallback_dialogue_engine
	_fallback_dialogue_engine = null
	_owns_fallback_dialogue_node = false
	for candidate_path: String in WITT_DIALOGUE_CANDIDATE_PATHS:
		if not ResourceLoader.exists(candidate_path):
			continue
		var loaded: Resource = ResourceLoader.load(candidate_path)
		if not (loaded is GDScript):
			continue
		var scr: GDScript = loaded as GDScript
		if scr.has_method(&"get_instance"):
			var singleton_inst: Variant = scr.call(&"get_instance")
			if is_instance_valid(singleton_inst) and singleton_inst is Object:
				_fallback_dialogue_engine = singleton_inst as Object
				_owns_fallback_dialogue_node = false
				return _fallback_dialogue_engine
		if scr.can_instantiate():
			var new_inst: Variant = scr.new()
			if is_instance_valid(new_inst) and new_inst is RefCounted:
				_fallback_dialogue_engine = new_inst as Object
				_owns_fallback_dialogue_node = false
				return _fallback_dialogue_engine
			if is_instance_valid(new_inst) and new_inst is Node:
				var new_node: Node = new_inst as Node
				new_node.name = "FallbackWittDialogue"
				add_child(new_node)
				_fallback_dialogue_engine = new_node
				_owns_fallback_dialogue_node = true
				return _fallback_dialogue_engine
			if is_instance_valid(new_inst) and new_inst is Object and not (new_inst is RefCounted):
				(new_inst as Object).free()
	return null


func _extract_response_text(response: Dictionary) -> String:
	for key: String in ["text", "line_text", "reply", "answer", "message"]:
		if response.has(key) and response.get(key) != null:
			var candidate: String = _sanitize_editorial_text(_safe_str(response.get(key), "").strip_edges())
			if not candidate.is_empty():
				return candidate
	return ""


# ==============================================================================
# Editorial Control x GTA VI UI Construction
# ==============================================================================

func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_ui_built = true

	_root_control = Control.new()
	_root_control.name = "ConsoleRootControl"
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_control.z_index = 96
	_root_control.visible = false
	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_to_group(BLOCKING_MODAL_GROUP)
	add_child(_root_control)

	_scrim = ColorRect.new()
	_scrim.name = "ModalScrim"
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = COL_SCRIM
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_scrim)

	_center_wrap = CenterContainer.new()
	_center_wrap.name = "ConsoleCenterWrap"
	_center_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	_root_control.add_child(_center_wrap)

	_console_card = PanelContainer.new()
	_console_card.name = "ConsoleMainCard"
	_console_card.custom_minimum_size = Vector2(CONSOLE_TARGET_WIDTH, CONSOLE_TARGET_HEIGHT)
	_console_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_console_card_surface(_console_card)
	_center_wrap.add_child(_console_card)

	var card_margin := MarginContainer.new()
	card_margin.name = "CardMargin"
	card_margin.add_theme_constant_override(&"margin_left", 22)
	card_margin.add_theme_constant_override(&"margin_right", 22)
	card_margin.add_theme_constant_override(&"margin_top", 16)
	card_margin.add_theme_constant_override(&"margin_bottom", 16)
	_console_card.add_child(card_margin)

	var outer_vbox := VBoxContainer.new()
	outer_vbox.name = "OuterVBox"
	outer_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_theme_constant_override(&"separation", 12)
	card_margin.add_child(outer_vbox)

	# 1. Top Header Strip
	var header_hbox := HBoxContainer.new()
	header_hbox.name = "HeaderStrip"
	header_hbox.add_theme_constant_override(&"separation", 12)
	outer_vbox.add_child(header_hbox)

	_header_dot = ColorRect.new()
	_header_dot.name = "HeaderAccentDot"
	_header_dot.custom_minimum_size = Vector2(8.0, 8.0)
	_header_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_dot.color = COL_GOLD_ACCENT
	_header_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_hbox.add_child(_header_dot)

	_header_title_lbl = Label.new()
	_header_title_lbl.name = "HeaderTitleLabel"
	_header_title_lbl.text = HEADER_TITLE_TEXT
	_header_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_header_title_lbl, &"display_bold", 16, COL_TEXT_PRIMARY, true)
	header_hbox.add_child(_header_title_lbl)

	var header_spacer := Control.new()
	header_spacer.name = "HeaderSpacer"
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_hbox.add_child(header_spacer)

	_header_subtitle_lbl = Label.new()
	_header_subtitle_lbl.name = "HeaderSubtitleLabel"
	_header_subtitle_lbl.text = HEADER_SUBTITLE_TEXT
	_header_subtitle_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_header_subtitle_lbl, &"mono_regular", 11, COL_GOLD_ACCENT, false)
	header_hbox.add_child(_header_subtitle_lbl)

	_close_button = Button.new()
	_close_button.name = "CloseConsoleButton"
	_close_button.text = "[ESC] CLOSE"
	_close_button.custom_minimum_size = Vector2(106.0, 30.0)
	_close_button.focus_mode = Control.FOCUS_NONE
	_style_button(_close_button, COL_GOLD_ACCENT, false, false, 12)
	header_hbox.add_child(_close_button)

	outer_vbox.add_child(_make_hairline_divider("HeaderHairline", false))

	# 2. Main Two-Column Body
	var body_hbox := HBoxContainer.new()
	body_hbox.name = "BodyColumnsHBox"
	body_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override(&"separation", 18)
	outer_vbox.add_child(body_hbox)

	_build_left_column(body_hbox)
	body_hbox.add_child(_make_hairline_divider("ColumnVerticalHairline", true))
	_build_right_column(body_hbox)

	_connect_internal_ui_signals()


func _build_left_column(parent_hbox: HBoxContainer) -> void:
	_left_col = VBoxContainer.new()
	_left_col.name = "LeftTelemetryColumn"
	_left_col.custom_minimum_size = Vector2(LEFT_COL_WIDTH, 0.0)
	_left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_col.add_theme_constant_override(&"separation", 8)
	parent_hbox.add_child(_left_col)

	# 3:4 Studio Portrait Frame
	_portrait_frame = PanelContainer.new()
	_portrait_frame.name = "PortraitFramePanel"
	_portrait_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait_frame.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(COL_DEEP_WELL, COL_HAIRLINE, COL_GOLD_ACCENT, 2, 2, 10.0, 10.0)
	)
	_left_col.add_child(_portrait_frame)

	var portrait_center := CenterContainer.new()
	portrait_center.name = "PortraitCenter"
	portrait_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.add_child(portrait_center)

	_portrait_rect = TextureRect.new()
	_portrait_rect.name = "WittPortraitTextureRect"
	_portrait_rect.custom_minimum_size = PORTRAIT_SIZE_STANDARD
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_portrait_shader_material()
	if _portrait_material != null:
		_portrait_rect.material = _portrait_material
	portrait_center.add_child(_portrait_rect)

	# Channel & Live Mood Badge Well
	var mood_well := PanelContainer.new()
	mood_well.name = "ChannelMoodWell"
	mood_well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mood_well.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(COL_WELL_BG, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 7.0)
	)
	_left_col.add_child(mood_well)

	var mood_vbox := VBoxContainer.new()
	mood_vbox.add_theme_constant_override(&"separation", 4)
	mood_well.add_child(mood_vbox)

	_channel_lbl = Label.new()
	_channel_lbl.name = "ChannelLinkLabel"
	_channel_lbl.text = CHANNEL_BADGE_TEXT
	_style_label(_channel_lbl, &"mono_regular", 10, COL_TEXT_MUTED, false)
	mood_vbox.add_child(_channel_lbl)

	var mood_row := HBoxContainer.new()
	mood_row.add_theme_constant_override(&"separation", 8)
	mood_vbox.add_child(mood_row)

	_mood_dot = ColorRect.new()
	_mood_dot.name = "MoodLiveDot"
	_mood_dot.custom_minimum_size = Vector2(6.0, 6.0)
	_mood_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mood_dot.color = COL_GOLD_ACCENT
	_mood_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mood_row.add_child(_mood_dot)

	var mood_prefix := Label.new()
	mood_prefix.text = "CARRIER MOOD ·"
	_style_label(mood_prefix, &"mono_regular", 11, COL_TEXT_MUTED, false)
	mood_row.add_child(mood_prefix)

	_mood_lbl = Label.new()
	_mood_lbl.name = "MoodBadgeLabel"
	_mood_lbl.text = "CALM"
	_style_label(_mood_lbl, &"mono_bold", 11, COL_GOLD_ACCENT, false)
	mood_row.add_child(_mood_lbl)

	# 16-Bar Live Procedural Audio Waveform Visualizer Well
	var wave_well := PanelContainer.new()
	wave_well.name = "WaveformWell"
	wave_well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wave_well.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(COL_WELL_BG, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 7.0)
	)
	_left_col.add_child(wave_well)

	var wave_vbox := VBoxContainer.new()
	wave_vbox.add_theme_constant_override(&"separation", 5)
	wave_well.add_child(wave_vbox)

	var wave_hdr := HBoxContainer.new()
	wave_vbox.add_child(wave_hdr)

	var wave_title := Label.new()
	wave_title.text = "VOICE WAVEFORM · 16-BAND"
	wave_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(wave_title, &"mono_regular", 10, COL_TEXT_MUTED, false)
	wave_hdr.add_child(wave_title)

	_tx_state_lbl = Label.new()
	_tx_state_lbl.name = "TxStateLabel"
	_tx_state_lbl.text = "STANDBY"
	_style_label(_tx_state_lbl, &"mono_bold", 10, COL_TEXT_MUTED, false)
	wave_hdr.add_child(_tx_state_lbl)

	_waveform_hbox = HBoxContainer.new()
	_waveform_hbox.name = "WaveformBarsHBox"
	_waveform_hbox.custom_minimum_size = Vector2(0.0, 24.0)
	_waveform_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_waveform_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_waveform_hbox.add_theme_constant_override(&"separation", 6)
	wave_vbox.add_child(_waveform_hbox)

	_waveform_bars.clear()
	_waveform_heights.resize(WAVEFORM_BAR_COUNT)
	for i: int in range(WAVEFORM_BAR_COUNT):
		var bar := ColorRect.new()
		bar.name = "WaveBar_%02d" % i
		bar.custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, WAVEFORM_IDLE_HEIGHT)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.color = COL_GOLD_DIM
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_waveform_hbox.add_child(bar)
		_waveform_bars.append(bar)
		_waveform_heights[i] = WAVEFORM_IDLE_HEIGHT

	# Live Telemetry Readout Card (4 Hz)
	var telem_well := PanelContainer.new()
	telem_well.name = "TelemetryReadoutCard"
	telem_well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	telem_well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	telem_well.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(COL_WELL_BG, COL_HAIRLINE, COL_GOLD_ACCENT, 2, 2, 12.0, 8.0)
	)
	_left_col.add_child(telem_well)

	var telem_vbox := VBoxContainer.new()
	telem_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	telem_vbox.add_theme_constant_override(&"separation", 5)
	telem_well.add_child(telem_vbox)

	_telemetry_sector_lbl = Label.new()
	_telemetry_sector_lbl.name = "TelemetrySectorLabel"
	_telemetry_sector_lbl.text = "SECTOR · BHEE ECE LABS"
	_telemetry_sector_lbl.clip_text = true
	_style_label(_telemetry_sector_lbl, &"mono_bold", 11, COL_TEXT_PRIMARY, false)
	telem_vbox.add_child(_telemetry_sector_lbl)

	_telemetry_tier_lbl = Label.new()
	_telemetry_tier_lbl.name = "TelemetryHintTierLabel"
	_telemetry_tier_lbl.text = "HINT TIER · T0 OBSERVATION"
	_telemetry_tier_lbl.clip_text = true
	_style_label(_telemetry_tier_lbl, &"mono_regular", 11, COL_GOLD_ACCENT, false)
	telem_vbox.add_child(_telemetry_tier_lbl)

	_telemetry_vitals_lbl = Label.new()
	_telemetry_vitals_lbl.name = "TelemetryVitalsLabel"
	_telemetry_vitals_lbl.text = "HP 100 · ARMOR 50 · RAM 8.0"
	_telemetry_vitals_lbl.clip_text = true
	_style_label(_telemetry_vitals_lbl, &"mono_regular", 11, COL_TEXT_MUTED, false)
	telem_vbox.add_child(_telemetry_vitals_lbl)


func _build_right_column(parent_hbox: HBoxContainer) -> void:
	var right_col := VBoxContainer.new()
	right_col.name = "RightConversationColumn"
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override(&"separation", 10)
	parent_hbox.add_child(right_col)

	# Scrollable Conversation Log Well
	var log_frame := PanelContainer.new()
	log_frame.name = "ConversationLogWell"
	log_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_frame.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(COL_DEEP_WELL, COL_HAIRLINE, Color(0.0, 0.0, 0.0, 0.0), 0, 2, 12.0, 10.0)
	)
	right_col.add_child(log_frame)

	_log_scroll = ScrollContainer.new()
	_log_scroll.name = "ConversationScroll"
	_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	log_frame.add_child(_log_scroll)

	_log_vbox = VBoxContainer.new()
	_log_vbox.name = "ConversationLogVBox"
	_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_vbox.add_theme_constant_override(&"separation", 8)
	_log_scroll.add_child(_log_vbox)

	# 4 Quick-Ask Editorial Buttons (2x2 GridContainer)
	_quick_ask_grid = GridContainer.new()
	_quick_ask_grid.name = "QuickAskGrid"
	_quick_ask_grid.columns = 2
	_quick_ask_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_ask_grid.add_theme_constant_override(&"h_separation", 8)
	_quick_ask_grid.add_theme_constant_override(&"v_separation", 6)
	right_col.add_child(_quick_ask_grid)

	_quick_ask_buttons.clear()
	for i: int in range(QUICK_ASK_SPECS.size()):
		var spec: Dictionary = QUICK_ASK_SPECS[i]
		var qbtn := Button.new()
		qbtn.name = "QuickAskButton_%d" % i
		qbtn.text = str(spec.get("label", ""))
		qbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.custom_minimum_size = Vector2(0.0, 34.0)
		qbtn.focus_mode = Control.FOCUS_NONE
		_style_button(qbtn, COL_GOLD_ACCENT, false, false, 13)
		_quick_ask_grid.add_child(qbtn)
		_quick_ask_buttons.append(qbtn)

	# Free-Text LineEdit + [ASK] Button Row
	var input_row := HBoxContainer.new()
	input_row.name = "QuestionInputRow"
	input_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_row.add_theme_constant_override(&"separation", 8)
	right_col.add_child(input_row)

	_question_input = LineEdit.new()
	_question_input.name = "QuestionLineEdit"
	_question_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_question_input.custom_minimum_size = Vector2(0.0, 38.0)
	_question_input.max_length = 280
	_question_input.placeholder_text = INPUT_PLACEHOLDER_TEXT
	_question_input.focus_mode = Control.FOCUS_ALL
	_question_input.caret_blink = true
	_style_line_edit(_question_input)
	input_row.add_child(_question_input)

	_ask_button = Button.new()
	_ask_button.name = "AskSubmitButton"
	_ask_button.text = "[ASK]"
	_ask_button.custom_minimum_size = Vector2(96.0, 38.0)
	_ask_button.focus_mode = Control.FOCUS_NONE
	_style_button(_ask_button, COL_GOLD_ACCENT, true, false, 13)
	input_row.add_child(_ask_button)

	# Editorial Hint Footer
	_footer_hint_lbl = Label.new()
	_footer_hint_lbl.name = "FooterHintLabel"
	_footer_hint_lbl.text = FOOTER_HINT_TEXT
	_style_label(_footer_hint_lbl, &"mono_regular", 11, COL_TEXT_MUTED, false)
	right_col.add_child(_footer_hint_lbl)


func _make_message_card(
	is_user: bool,
	clean_body: String,
	expression: StringName,
	hint_tier: int
) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "UserQueryCard" if is_user else "WittReplyCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var card_bg: Color = Color(0.055, 0.067, 0.086, 0.78) if is_user else COL_WELL_BG
	var left_col: Color = Color(COL_STEEL.r, COL_STEEL.g, COL_STEEL.b, 0.72) if is_user else COL_GOLD_ACCENT
	card.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(card_bg, COL_HAIRLINE, left_col, 2, 2, 12.0, 9.0)
	)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 4)
	card.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_theme_constant_override(&"separation", 8)
	vbox.add_child(hdr)

	var speaker_lbl := Label.new()
	speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_user:
		speaker_lbl.text = "MAYA CHEN · FIELD QUERY"
		_style_label(speaker_lbl, &"mono_bold", 11, COL_STEEL, false)
	else:
		speaker_lbl.text = "PROF. WITT · CH 103.5"
		_style_label(speaker_lbl, &"mono_bold", 11, COL_GOLD_ACCENT, false)
	hdr.add_child(speaker_lbl)

	if not is_user:
		var meta: Dictionary = EXPRESSION_META.get(expression, EXPRESSION_META[EXPR_CALM]) as Dictionary
		var badge_txt: String = str(meta.get("badge", "CALM"))
		if hint_tier >= 0 and hint_tier <= 3:
			badge_txt = "%s · T%d" % [badge_txt, hint_tier]
		var tag_col: Color = meta.get("accent", COL_GOLD_ACCENT) as Color
		var tag_lbl := Label.new()
		tag_lbl.text = badge_txt
		_style_label(tag_lbl, &"mono_regular", 10, tag_col, false)
		hdr.add_child(tag_lbl)

	var body_lbl := Label.new()
	body_lbl.name = "MessageBodyLabel"
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.text = clean_body
	var body_px: int = 13 if is_user else 14
	var body_col: Color = Color(0.902, 0.914, 0.933, 1.0) if is_user else COL_TEXT_PRIMARY
	_style_label(body_lbl, &"body_regular", body_px, body_col, false)
	vbox.add_child(body_lbl)

	return card


func _enforce_log_cap() -> void:
	if _log_vbox != null:
		while _log_vbox.get_child_count() > MAX_LOG_MESSAGES:
			var oldest: Node = _log_vbox.get_child(0)
			_log_vbox.remove_child(oldest)
			oldest.free()
	while _conversation_entries.size() > MAX_LOG_MESSAGES:
		_conversation_entries.pop_front()


func _scroll_log_to_bottom() -> void:
	if not is_instance_valid(_log_scroll) or _log_scroll == null:
		return
	var vbar: VScrollBar = _log_scroll.get_v_scroll_bar()
	if vbar != null and is_finite(vbar.max_value):
		_log_scroll.scroll_vertical = int(ceilf(vbar.max_value))


# ==============================================================================
# Live Portrait, Mood, Waveform & Telemetry Updates
# ==============================================================================

func _apply_expression_visuals(expression: StringName) -> void:
	var resolved: StringName = _normalize_expression(expression)
	_current_expression = resolved
	var meta: Dictionary = EXPRESSION_META.get(resolved, EXPRESSION_META[EXPR_CALM]) as Dictionary
	var badge_str: String = _safe_str(meta.get("badge"), "CALM")
	var accent: Color = meta.get("accent", COL_GOLD_ACCENT) as Color
	var profile_mode: float = _safe_float(meta.get("profile_mode"), 0.0)
	_current_accent = accent

	if _mood_lbl != null:
		_mood_lbl.text = badge_str
		_mood_lbl.add_theme_color_override(&"font_color", accent)
	if _mood_dot != null:
		_mood_dot.color = accent
	if _header_dot != null:
		_header_dot.color = accent

	if _portrait_rect != null:
		if _portrait_material == null:
			if _portrait_rect.material is ShaderMaterial:
				_portrait_material = _portrait_rect.material as ShaderMaterial
			else:
				_ensure_portrait_shader_material()
				if _portrait_material != null:
					_portrait_rect.material = _portrait_material
		var tex: Texture2D = _resolve_portrait_texture(resolved)
		if tex != null:
			_portrait_rect.texture = tex
		var tf: GDScript = _get_theme_factory()
		if _portrait_material != null and tf != null and tf.has_method(&"update_advisor_portrait_material"):
			tf.call(&"update_advisor_portrait_material", _portrait_material, accent, profile_mode)


func _resolve_portrait_texture(expression: StringName) -> Texture2D:
	var advisor: Node = _get_advisor()
	if advisor != null and advisor.has_method(&"get_portrait_texture"):
		var raw_tex: Variant = advisor.call(&"get_portrait_texture", expression)
		if raw_tex is Texture2D:
			return raw_tex as Texture2D

	if _fallback_portrait_cache.has(expression):
		var cached: Variant = _fallback_portrait_cache[expression]
		if cached is Texture2D:
			return cached as Texture2D

	var path: String = PORTRAIT_PATH_PATTERN % String(expression)
	if ResourceLoader.exists(path):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			_fallback_portrait_cache[expression] = loaded
			return loaded as Texture2D
	return null


func _ensure_portrait_shader_material() -> void:
	if _portrait_material != null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_advisor_portrait_material"):
		var raw_mat: Variant = tf.call(&"make_advisor_portrait_material", COL_GOLD_ACCENT, 0.0)
		if raw_mat is ShaderMaterial:
			_portrait_material = raw_mat as ShaderMaterial


func _step_waveform(dt: float) -> void:
	if _waveform_bars.is_empty():
		return
	var advisor: Node = _get_advisor()
	var speaking: bool = false
	if advisor != null and advisor.has_method(&"is_speaking"):
		speaking = _safe_bool(advisor.call(&"is_speaking"), false)
	elif advisor == null and _local_speak_timer > 0.0:
		speaking = true

	if _tx_state_lbl != null:
		_tx_state_lbl.text = "LIVE TX" if speaking else "STANDBY"
		_tx_state_lbl.add_theme_color_override(
			&"font_color",
			COL_GOLD_ACCENT if speaking else COL_TEXT_MUTED
		)

	if not speaking:
		_decay_waveform_to_idle(dt)
		return

	_wave_phase = fmod(_wave_phase + dt * 9.5, TAU * 64.0)
	var span: float = WAVEFORM_PEAK_HEIGHT - WAVEFORM_IDLE_HEIGHT
	var count: int = _waveform_bars.size()

	for i: int in range(count):
		var fi: float = float(i)
		var bell: float = 0.36 + 0.64 * sin(PI * float(i + 1) / float(count + 1))
		var h1: float = 0.5 + 0.5 * sin(_wave_phase * 1.15 + fi * 0.62)
		var h2: float = 0.5 + 0.5 * sin(_wave_phase * 2.08 - fi * 0.89)
		var h3: float = 0.5 + 0.5 * sin(_wave_phase * 3.35 + fi * 1.33)
		var env: float = clampf((0.46 * h1 + 0.34 * h2 + 0.20 * h3) * bell, 0.08, 1.0)
		var target_h: float = clampf(WAVEFORM_IDLE_HEIGHT + span * env, WAVEFORM_IDLE_HEIGHT, WAVEFORM_PEAK_HEIGHT)
		var prev_h: float = _waveform_heights[i] if i < _waveform_heights.size() else WAVEFORM_IDLE_HEIGHT
		var next_h: float = move_toward(prev_h, target_h, 68.0 * dt)
		if not is_finite(next_h):
			next_h = WAVEFORM_IDLE_HEIGHT
		_waveform_heights[i] = next_h

		var bar: ColorRect = _waveform_bars[i]
		bar.custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, next_h)
		var alpha: float = lerpf(0.55, 1.0, env)
		bar.color = Color(_current_accent.r, _current_accent.g, _current_accent.b, alpha)


func _decay_waveform_to_idle(dt: float) -> void:
	var count: int = _waveform_bars.size()
	for i: int in range(count):
		var prev_h: float = _waveform_heights[i] if i < _waveform_heights.size() else WAVEFORM_IDLE_HEIGHT
		if absf(prev_h - WAVEFORM_IDLE_HEIGHT) <= 0.01:
			_waveform_heights[i] = WAVEFORM_IDLE_HEIGHT
			continue
		var next_h: float = move_toward(prev_h, WAVEFORM_IDLE_HEIGHT, 44.0 * dt)
		if not is_finite(next_h):
			next_h = WAVEFORM_IDLE_HEIGHT
		_waveform_heights[i] = next_h
		var bar: ColorRect = _waveform_bars[i]
		bar.custom_minimum_size = Vector2(WAVEFORM_BAR_WIDTH, next_h)
		bar.color = COL_GOLD_DIM


func _refresh_telemetry() -> void:
	var advisor: Node = _get_advisor()
	if advisor != null:
		if advisor.has_method(&"get_current_hint_tier"):
			var parsed_adv_tier: int = _safe_int(advisor.call(&"get_current_hint_tier"), -1)
			if parsed_adv_tier >= 0:
				_current_hint_tier = clampi(parsed_adv_tier, 0, 3)
		elif advisor.has_method(&"get_telemetry_snapshot"):
			var snap_var: Variant = advisor.call(&"get_telemetry_snapshot")
			if snap_var is Dictionary:
				var snap: Dictionary = snap_var as Dictionary
				if snap.has("hint_tier") and snap.get("hint_tier") != null:
					var parsed_snap_tier: int = _safe_int(snap.get("hint_tier"), -1)
					if parsed_snap_tier >= 0:
						_current_hint_tier = clampi(parsed_snap_tier, 0, 3)

	var sector_str: String = _resolve_sector_name()
	_last_sector_label = sector_str
	var tier_str: String = _format_hint_tier(_current_hint_tier)

	var hp_val: float = 100.0
	var armor_val: float = 50.0
	var ram_val: float = 8.0
	var gs: Node = _get_game_state()
	if gs != null:
		hp_val = clampf(_safe_float(gs.get("hp"), 100.0), 0.0, 9999.0)
		armor_val = clampf(_safe_float(gs.get("armor"), 50.0), 0.0, 9999.0)
		ram_val = clampf(_safe_float(gs.get("cyber_ram"), 8.0), 0.0, 999.0)

	_last_vitals_label = "HP %d · ARMOR %d · RAM %.1f" % [
		int(roundf(hp_val)),
		int(roundf(armor_val)),
		ram_val,
	]

	if _telemetry_sector_lbl != null:
		_telemetry_sector_lbl.text = _sanitize_editorial_text("SECTOR · %s" % sector_str)
	if _telemetry_tier_lbl != null:
		_telemetry_tier_lbl.text = _sanitize_editorial_text("HINT TIER · %s" % tier_str)
	if _telemetry_vitals_lbl != null:
		_telemetry_vitals_lbl.text = _sanitize_editorial_text(_last_vitals_label)


func _resolve_sector_name() -> String:
	var advisor: Node = _get_advisor()
	if advisor != null:
		for method_name: StringName in [&"get_current_sector_label", &"get_current_sector_name", &"get_active_sector_label"]:
			if advisor.has_method(method_name):
				var raw_sec: String = _sanitize_editorial_text(_safe_str(advisor.call(method_name), "").strip_edges())
				if not raw_sec.is_empty():
					return raw_sec.to_upper()

	var gs: Node = _get_game_state()
	if gs != null:
		var in_tunnels: bool = _safe_bool(gs.get("is_in_steam_tunnels"), false)
		if in_tunnels:
			return "JUNCTION 4B STEAM TUNNELS"
		var raw_pos: Variant = gs.get("player_position")
		if raw_pos is Vector3:
			var pos: Vector3 = raw_pos as Vector3
			if pos.is_finite():
				if pos.y <= -6.0:
					return "JUNCTION 4B STEAM TUNNELS"
				var best_name: String = "BHEE ECE LABS"
				var best_dist_sq: float = INF
				for lm: Dictionary in SECTOR_LANDMARKS:
					var lm_pos: Vector3 = lm["pos"] as Vector3
					var dx: float = pos.x - lm_pos.x
					var dz: float = pos.z - lm_pos.z
					var d_sq: float = dx * dx + dz * dz
					if d_sq < best_dist_sq:
						best_dist_sq = d_sq
						best_name = str(lm["name"])
				return best_name
	return _last_sector_label if not _last_sector_label.is_empty() else "BHEE ECE LABS"


func _format_hint_tier(tier: int) -> String:
	var idx: int = clampi(tier, 0, HINT_TIER_LABELS.size() - 1)
	return HINT_TIER_LABELS[idx]


# ==============================================================================
# Live Gameplay Detection, Player Lock & Mouse Hygiene
# ==============================================================================

func _is_live_interactive_gameplay() -> bool:
	if _is_headless():
		return false
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return false

	var cur_scene: Node = tree.current_scene
	if cur_scene != null and _is_runner_or_title_node(cur_scene):
		return false

	for child: Node in tree.root.get_children():
		if not is_instance_valid(child):
			continue
		if _is_runner_or_title_node(child):
			return false
		if _is_cutscene_director_active(child):
			return false

	if cur_scene != null:
		for scene_child: Node in cur_scene.get_children():
			if not is_instance_valid(scene_child):
				continue
			if _is_runner_or_title_node(scene_child):
				return false
			if _is_cutscene_director_active(scene_child):
				return false

	if _has_other_visible_blocking_modal():
		return false

	return true


func _is_runner_or_title_node(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	var node_name: String = String(node.name)
	for blocked: String in BLOCKED_RUNNER_NAMES:
		if node_name == blocked:
			return true

	var scr_var: Variant = node.get_script()
	var scr_path: String = ""
	if scr_var is Script:
		scr_path = (scr_var as Script).resource_path
		for blocked_scr: String in BLOCKED_RUNNER_NAMES:
			if scr_path.ends_with(blocked_scr + ".gd"):
				return true

	var matches_title: bool = (node_name == "TitleScreen" or scr_path.ends_with("TitleScreen.gd"))
	if matches_title:
		if node is CanvasItem:
			return (node as CanvasItem).visible
		return true
	return false


func _is_cutscene_director_active(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	var matches_cd: bool = (String(node.name) == "CutsceneDirector")
	if not matches_cd:
		var scr_var: Variant = node.get_script()
		if scr_var is Script and (scr_var as Script).resource_path.ends_with("CutsceneDirector.gd"):
			matches_cd = true
	if not matches_cd:
		return false
	if node.has_method(&"is_playing") and _safe_bool(node.call(&"is_playing"), false):
		return true
	if node.has_method(&"is_cutscene_active") and _safe_bool(node.call(&"is_cutscene_active"), false):
		return true
	return false


func _has_other_visible_blocking_modal() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	for bnode: Node in tree.get_nodes_in_group(BLOCKING_MODAL_GROUP):
		if not is_instance_valid(bnode):
			continue
		if bnode == self or bnode == _root_control or bnode.is_queued_for_deletion():
			continue
		if is_ancestor_of(bnode):
			continue
		if bnode is CanvasItem and (bnode as CanvasItem).visible:
			return true
		if bnode is CanvasLayer and (bnode as CanvasLayer).visible:
			return true
		if bnode.has_method(&"is_open") and _safe_bool(bnode.call(&"is_open"), false):
			return true
	return false


func _apply_player_lock() -> void:
	var p: Node = _find_active_player()
	if not is_instance_valid(p) or p == null:
		return
	if not _player_lock_applied:
		_player_had_move_override = _safe_bool(p.get("_override_active"), false)
		_player_lock_applied = true
		_locked_player_ref = weakref(p)

	if p.has_method(&"set_move_input_override"):
		p.call(&"set_move_input_override", Vector2.ZERO, false, false, false, 0.0)
	if p.has_method(&"_set_combat_and_hacking_enabled"):
		p.call(&"_set_combat_and_hacking_enabled", false)
	p.set("_vehicle_toggle_cooldown", VEHICLE_LOCK_COOLDOWN_SEC)


func _refresh_locked_player_cooldown() -> void:
	var p: Node = _resolve_locked_or_active_player()
	if not is_instance_valid(p) or p == null:
		return
	p.set("_vehicle_toggle_cooldown", VEHICLE_LOCK_COOLDOWN_SEC)


func _release_player_lock() -> void:
	if not _player_lock_applied:
		return
	var p: Node = _resolve_locked_or_active_player()
	_player_lock_applied = false
	_locked_player_ref = null
	if not is_instance_valid(p) or p == null:
		_player_had_move_override = false
		return

	if not _player_had_move_override and p.has_method(&"clear_move_input_override"):
		p.call(&"clear_move_input_override")
	_player_had_move_override = false

	p.set("_vehicle_toggle_cooldown", 0.0)
	var in_veh: bool = _safe_bool(p.call(&"is_in_vehicle"), false) if p.has_method(&"is_in_vehicle") else false
	if not in_veh and p.has_method(&"_set_combat_and_hacking_enabled"):
		p.call(&"_set_combat_and_hacking_enabled", true)


func _resolve_locked_or_active_player() -> Node:
	if _locked_player_ref != null:
		var ref_obj: Object = _locked_player_ref.get_ref()
		if is_instance_valid(ref_obj) and ref_obj is Node:
			return ref_obj as Node
	return _find_active_player()


func _find_active_player() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	for p_cand: Node in tree.get_nodes_in_group(&"player"):
		if is_instance_valid(p_cand) and not p_cand.is_queued_for_deletion():
			return p_cand
	return null


func _restore_mouse_mode_on_close(exiting: bool) -> void:
	var had_saved: bool = _mouse_mode_captured_on_open
	var mode_to_restore: Input.MouseMode = _saved_mouse_mode
	_mouse_mode_captured_on_open = false
	if exiting or _is_headless():
		return
	if _has_other_visible_blocking_modal() or _is_title_screen_active():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if had_saved:
		Input.set_mouse_mode(mode_to_restore)


# ==============================================================================
# Layout, Signals & Editorial Theme Helpers
# ==============================================================================

func _connect_internal_ui_signals() -> void:
	if is_instance_valid(_close_button) and _close_button != null:
		if not _close_button.pressed.is_connected(close_console):
			_close_button.pressed.connect(close_console)
	if is_instance_valid(_ask_button) and _ask_button != null:
		if not _ask_button.pressed.is_connected(_on_ask_button_pressed):
			_ask_button.pressed.connect(_on_ask_button_pressed)
	if is_instance_valid(_question_input) and _question_input != null:
		if not _question_input.text_submitted.is_connected(_on_question_text_submitted):
			_question_input.text_submitted.connect(_on_question_text_submitted)
	var handlers: Array[Callable] = [
		_on_quick_ask_0,
		_on_quick_ask_1,
		_on_quick_ask_2,
		_on_quick_ask_3,
	]
	for i: int in range(mini(_quick_ask_buttons.size(), handlers.size())):
		var qbtn: Button = _quick_ask_buttons[i]
		var cb: Callable = handlers[i]
		if is_instance_valid(qbtn) and not qbtn.pressed.is_connected(cb):
			qbtn.pressed.connect(cb)


func _disconnect_internal_ui_signals() -> void:
	if is_instance_valid(_close_button) and _close_button != null:
		if _close_button.pressed.is_connected(close_console):
			_close_button.pressed.disconnect(close_console)
	if is_instance_valid(_ask_button) and _ask_button != null:
		if _ask_button.pressed.is_connected(_on_ask_button_pressed):
			_ask_button.pressed.disconnect(_on_ask_button_pressed)
	if is_instance_valid(_question_input) and _question_input != null:
		if _question_input.text_submitted.is_connected(_on_question_text_submitted):
			_question_input.text_submitted.disconnect(_on_question_text_submitted)
	var handlers: Array[Callable] = [
		_on_quick_ask_0,
		_on_quick_ask_1,
		_on_quick_ask_2,
		_on_quick_ask_3,
	]
	for i: int in range(mini(_quick_ask_buttons.size(), handlers.size())):
		var qbtn: Button = _quick_ask_buttons[i]
		var cb: Callable = handlers[i]
		if is_instance_valid(qbtn) and qbtn.pressed.is_connected(cb):
			qbtn.pressed.disconnect(cb)


func _connect_viewport_resize() -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.connect(_sync_viewport_layout)


func _disconnect_viewport_resize() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_viewport_layout):
		vp.size_changed.disconnect(_sync_viewport_layout)


func _sync_viewport_layout() -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	if not vp_size.is_finite() or vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return

	if _root_control != null:
		_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _console_card != null:
		var card_w: float = clampf(minf(CONSOLE_TARGET_WIDTH, vp_size.x - 56.0), minf(CONSOLE_MIN_WIDTH, vp_size.x - 24.0), CONSOLE_TARGET_WIDTH)
		var card_h: float = clampf(minf(CONSOLE_TARGET_HEIGHT, vp_size.y - 56.0), minf(CONSOLE_MIN_HEIGHT, vp_size.y - 24.0), CONSOLE_TARGET_HEIGHT)
		if is_finite(card_w) and is_finite(card_h):
			_console_card.custom_minimum_size = Vector2(maxf(320.0, card_w), maxf(260.0, card_h))
	if _portrait_rect != null:
		_portrait_rect.custom_minimum_size = (
			PORTRAIT_SIZE_COMPACT if vp_size.y < 680.0 else PORTRAIT_SIZE_STANDARD
		)


func _on_quick_ask_0() -> void:
	trigger_quick_ask(0)


func _on_quick_ask_1() -> void:
	trigger_quick_ask(1)


func _on_quick_ask_2() -> void:
	trigger_quick_ask(2)


func _on_quick_ask_3() -> void:
	trigger_quick_ask(3)


func _on_quick_ask_button_pressed(index: int) -> void:
	trigger_quick_ask(index)


func _on_ask_button_pressed() -> void:
	submit_free_text()


func _on_question_text_submitted(_submitted_text: String) -> void:
	submit_free_text()


func _close_hud_full_map() -> void:
	var hud: Node = _find_hud_controller()
	if hud != null and hud.has_method(&"is_full_map_open") and hud.has_method(&"set_full_map"):
		if _safe_bool(hud.call(&"is_full_map_open"), false):
			hud.call(&"set_full_map", false)


func _find_hud_controller() -> Node:
	if not is_inside_tree():
		return null
	var cur: Node = get_parent()
	while is_instance_valid(cur) and cur != null:
		if cur.has_method(&"set_full_map") and cur.has_method(&"is_full_map_open"):
			return cur
		cur = cur.get_parent()

	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var cs: Node = tree.current_scene
	if is_instance_valid(cs) and cs != null:
		if cs.has_method(&"set_full_map") and cs.has_method(&"is_full_map_open"):
			return cs
		var hud_child: Node = cs.get_node_or_null("HUD")
		if is_instance_valid(hud_child) and hud_child != null and hud_child.has_method(&"set_full_map"):
			return hud_child
	if tree.root != null:
		for rchild: Node in tree.root.get_children():
			if is_instance_valid(rchild) and rchild.has_method(&"set_full_map") and rchild.has_method(&"is_full_map_open"):
				return rchild
	return null


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		var loaded: Resource = ResourceLoader.load(UI_THEME_FACTORY_PATH)
		if loaded is GDScript:
			_tf = loaded as GDScript
	return _tf


func _sanitize_editorial_text(s: String) -> String:
	if s.is_empty():
		return s
	var work: String = s
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"sanitize_editorial_text"):
		work = _safe_str(tf.call(&"sanitize_editorial_text", work), work)

	var dbl_slash: String = "/" + "/"
	if work.contains(dbl_slash):
		var out: String = ""
		var n: int = work.length()
		var i: int = 0
		while i < n:
			if i + 1 < n and work[i] == "/" and work[i + 1] == "/":
				var is_res_uri: bool = (
					i >= 4
					and work.substr(i - 4, 4).to_lower() == "res:"
				)
				if is_res_uri:
					out += dbl_slash
					i += 2
					continue
				if i > 0 and work[i - 1] == ":" and out.ends_with(":"):
					out = out.left(out.length() - 1)
				while out.ends_with(" "):
					out = out.left(out.length() - 1)
				while i < n and work[i] == "/":
					i += 1
				while i < n and work[i] == " ":
					i += 1
				out += " · "
			else:
				out += work[i]
				i += 1
		work = out

	while work.contains("  ·"):
		work = work.replace("  ·", " ·")
	while work.contains("·  "):
		work = work.replace("·  ", "· ")
	while work.contains(" · · "):
		work = work.replace(" · · ", " · ")
	return work


func _safe_bool(val: Variant, fallback: bool = false) -> bool:
	if val is bool:
		return val as bool
	if val is int:
		return (val as int) != 0
	if val is float:
		var f: float = val as float
		return is_finite(f) and not is_zero_approx(f)
	return fallback


func _safe_int(val: Variant, fallback: int = 0) -> int:
	if val is int:
		return val as int
	if val is bool:
		return 1 if (val as bool) else 0
	if val is float:
		var f: float = val as float
		if is_finite(f):
			return int(roundf(f))
	return fallback


func _safe_float(val: Variant, fallback: float = 0.0) -> float:
	if val is float:
		var f: float = val as float
		if is_finite(f):
			return f
	elif val is int:
		return float(val as int)
	elif val is bool:
		return 1.0 if (val as bool) else 0.0
	return fallback


func _safe_str(val: Variant, fallback: String = "") -> String:
	if val == null:
		return fallback
	if val is String:
		return val as String
	if val is StringName:
		return String(val as StringName)
	return str(val)


func _apply_console_card_surface(panel: PanelContainer) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		var opts: Dictionary = {
			"bg_top": COL_CARD_TOP,
			"bg_bot": COL_CARD_BG,
			"border_color": COL_HAIRLINE,
			"border_thickness": 1.0,
			"corner_radius": 2.0,
			"left_accent_width": 2.0,
			"top_accent_width": 1.0,
			"pad_h": 0.0,
			"pad_v": 0.0,
		}
		tf.call(&"apply_glass_panel", panel, COL_GOLD_ACCENT, opts)
		return
	panel.add_theme_stylebox_override(
		&"panel",
		_make_editorial_box(COL_CARD_BG, COL_HAIRLINE, COL_GOLD_ACCENT, 2, 2, 0.0, 0.0)
	)


func _make_hairline_divider(node_name: String, vertical: bool) -> ColorRect:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_hairline_divider"):
		var raw_div: Variant = tf.call(&"make_hairline_divider", node_name, COL_HAIRLINE, 1.0, vertical)
		if raw_div is ColorRect:
			return raw_div as ColorRect
	var rect := ColorRect.new()
	rect.name = node_name
	rect.color = COL_HAIRLINE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		rect.custom_minimum_size = Vector2(1.0, 0.0)
		rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		rect.custom_minimum_size = Vector2(0.0, 1.0)
		rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rect


func _make_editorial_box(
	bg: Color,
	border: Color,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 8.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_editorial_panel_stylebox"):
		var raw_sb: Variant = tf.call(
			&"make_editorial_panel_stylebox",
			bg,
			border,
			left_accent,
			left_w,
			radius_px,
			pad_h,
			pad_v
		)
		if raw_sb is StyleBoxFlat:
			return raw_sb as StyleBoxFlat

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if left_w > 0 and left_accent.a > 0.005:
		sb.border_color = left_accent
		sb.border_width_left = maxi(1, left_w)
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	elif border.a > 0.005:
		sb.border_color = border
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.corner_detail = 4
	sb.set_corner_radius_all(clampi(radius_px, 0, 6))
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", maxi(1, font_px))
	lbl.add_theme_color_override(&"font_color", color)


func _style_button(btn: Button, accent: Color, active_style: bool, disabled_style: bool, font_px: int) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, active_style, disabled_style, font_px)
		return
	var normal_bg: Color = Color(0.11, 0.10, 0.08, 0.94) if active_style else COL_WELL_BG
	btn.add_theme_stylebox_override(
		&"normal",
		_make_editorial_box(normal_bg, COL_HAIRLINE, accent if active_style else Color(0.0, 0.0, 0.0, 0.0), 2 if active_style else 0, 2, 12.0, 6.0)
	)
	btn.add_theme_stylebox_override(
		&"hover",
		_make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 12.0, 6.0)
	)
	btn.add_theme_stylebox_override(
		&"pressed",
		_make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 12.0, 6.0)
	)
	btn.add_theme_font_size_override(&"font_size", maxi(1, font_px))
	btn.add_theme_color_override(&"font_color", COL_TEXT_MUTED if disabled_style else COL_TEXT_PRIMARY)


func _style_line_edit(le: LineEdit) -> void:
	if le == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"get_font"):
		var raw_font: Variant = tf.call(&"get_font", &"body_regular")
		if raw_font is Font:
			le.add_theme_font_override(&"font", raw_font as Font)

	le.add_theme_font_size_override(&"font_size", 14)
	le.add_theme_color_override(&"font_color", COL_TEXT_PRIMARY)
	le.add_theme_color_override(&"font_placeholder_color", COL_TEXT_MUTED)
	le.add_theme_color_override(&"caret_color", COL_GOLD_ACCENT)
	le.add_theme_color_override(&"selection_color", COL_GOLD_SUBTLE)

	var normal_sb: StyleBoxFlat = _make_editorial_box(
		COL_DEEP_WELL,
		COL_HAIRLINE,
		Color(0.0, 0.0, 0.0, 0.0),
		0,
		2,
		12.0,
		7.0
	)
	var focus_sb: StyleBoxFlat = _make_editorial_box(
		Color(0.047, 0.059, 0.078, 0.98),
		COL_HAIRLINE_STRONG,
		COL_GOLD_ACCENT,
		2,
		2,
		12.0,
		7.0
	)
	le.add_theme_stylebox_override(&"normal", normal_sb)
	le.add_theme_stylebox_override(&"focus", focus_sb)
	le.add_theme_stylebox_override(&"read_only", normal_sb)


func _normalize_expression(expression: StringName) -> StringName:
	if CANONICAL_EXPRESSIONS.has(expression):
		return expression
	var clean_str: String = String(expression).strip_edges().to_lower()
	if clean_str.begins_with("witt_"):
		clean_str = clean_str.trim_prefix("witt_")
	var candidate := StringName(clean_str)
	if CANONICAL_EXPRESSIONS.has(candidate):
		return candidate
	return EXPR_CALM


func _effective_keycode(ev: InputEventKey) -> int:
	if ev.physical_keycode != KEY_NONE:
		return ev.physical_keycode
	return ev.keycode


func _consume_input() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _ensure_input_actions() -> void:
	if ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		var scr: Resource = ResourceLoader.load(INPUT_BOOTSTRAP_PATH)
		if scr != null and scr.has_method(&"ensure_actions"):
			scr.call(&"ensure_actions")


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower() == "headless"


func _is_title_screen_active() -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null or tree.current_scene == null:
		return false
	return _is_runner_or_title_node(tree.current_scene)


func _get_advisor() -> Node:
	if is_inside_tree():
		var autoload_node: Node = get_node_or_null("/root/ProfessorWittAdvisor")
		if is_instance_valid(autoload_node) and autoload_node != null:
			return autoload_node
	var p: Node = get_parent()
	if is_instance_valid(p) and p != null and p.has_method(&"get_portrait_texture"):
		return p
	return null


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _play_ui_sfx(patch_id: StringName, vol_db: float = -5.0, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if is_instance_valid(synth) and synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, vol_db, pitch)
