class_name ChapterSelectDrawer
extends PanelContainer
## Editorial Minimalism 12-Chapter Select Drawer for Protocol: Boilermaker.
## Supports docked mounting inside TitleScreen (LoadDrawerAlign) and embedded mounting
## inside MenusOverlay (PauseRightColumn) with 1-click review unlock for L01 through L12.

signal chapter_selected(level_index: int, level_id: StringName)
signal close_requested()

const UIF = preload("res://ui/UIThemeFactory.gd")
const CAMPAIGN_CATALOG_PATH: String = "res://levels/CampaignCatalog.gd"

const CHAPTER_COUNT: int = 12
const DOCKED_MIN_SIZE: Vector2 = Vector2(520.0, 560.0)
const EMBEDDED_MIN_SIZE: Vector2 = Vector2(420.0, 420.0)

const ACT_HEADERS_FALLBACK: Dictionary = {
	1: "ACT I · THE FARADAY CAGE",
	2: "ACT II · PANOPTICON PROTOCOL",
	3: "ACT III · SINGULARITY CONVERGENCE",
}

const FALLBACK_CHAPTERS: Array[Dictionary] = [
	{
		"level_index": 1,
		"level_id": "L01",
		"title": "Sub-Basement Isolation",
		"act": 1,
		"act_header": "ACT I · THE FARADAY CAGE",
		"building": "BHEE",
	},
	{
		"level_index": 2,
		"level_id": "L02",
		"title": "High-Voltage Conduit",
		"act": 1,
		"act_header": "ACT I · THE FARADAY CAGE",
		"building": "MSEE",
	},
	{
		"level_index": 3,
		"level_id": "L03",
		"title": "Hydro-Acoustic Array",
		"act": 1,
		"act_header": "ACT I · THE FARADAY CAGE",
		"building": "FOUNTAIN",
	},
	{
		"level_index": 4,
		"level_id": "L04",
		"title": "Administrative Lockdown",
		"act": 1,
		"act_header": "ACT I · THE FARADAY CAGE",
		"building": "HOVDE",
	},
	{
		"level_index": 5,
		"level_id": "L05",
		"title": "Packet Inspection Lattice",
		"act": 2,
		"act_header": "ACT II · PANOPTICON PROTOCOL",
		"building": "LWSN",
	},
	{
		"level_index": 6,
		"level_id": "L06",
		"title": "Rotunda Reading Room",
		"act": 2,
		"act_header": "ACT II · PANOPTICON PROTOCOL",
		"building": "WALC",
	},
	{
		"level_index": 7,
		"level_id": "L07",
		"title": "Resonance Auditorium",
		"act": 2,
		"act_header": "ACT II · PANOPTICON PROTOCOL",
		"building": "ELLIOTT",
	},
	{
		"level_index": 8,
		"level_id": "L08",
		"title": "Autonomous Foundry",
		"act": 2,
		"act_header": "ACT II · PANOPTICON PROTOCOL",
		"building": "KNOY · BIDC",
	},
	{
		"level_index": 9,
		"level_id": "L09",
		"title": "Commons Concourse",
		"act": 3,
		"act_header": "ACT III · SINGULARITY CONVERGENCE",
		"building": "PMU",
	},
	{
		"level_index": 10,
		"level_id": "L10",
		"title": "Thermal Utility Spine",
		"act": 3,
		"act_header": "ACT III · SINGULARITY CONVERGENCE",
		"building": "TUNNELS",
	},
	{
		"level_index": 11,
		"level_id": "L11",
		"title": "Carillon Ascent",
		"act": 3,
		"act_header": "ACT III · SINGULARITY CONVERGENCE",
		"building": "BELL TOWER",
	},
	{
		"level_index": 12,
		"level_id": "L12",
		"title": "Aurelius Singularity",
		"act": 3,
		"act_header": "ACT III · SINGULARITY CONVERGENCE",
		"building": "BELL TOWER",
	},
]

var embedded_mode: bool = false:
	set = set_embedded_mode

var _ui_built: bool = false
var _local_all_unlocked_override: bool = false
var _local_unlocked_level_index: int = 1
var _cached_catalog: Array[Dictionary] = []

# UI Node References
var _root_vbox: VBoxContainer = null
var _header_row: HBoxContainer = null
var _title_label: Label = null
var _unlock_all_btn: Button = null
var _close_btn: Button = null
var _header_separator: HSeparator = null
var _subtitle_label: Label = null
var _chapter_scroll: ScrollContainer = null
var _chapter_list_vbox: VBoxContainer = null

# Lookup Maps & Deterministic Callables (B37)
var _act_header_labels: Dictionary = {}  # int -> Label
var _chapter_buttons: Dictionary = {}  # String ("L01".."L12") -> Button
var _chapter_buttons_by_index: Dictionary = {}  # int (1..12) -> Button
var _card_refs: Dictionary = {}  # int (1..12) -> Dictionary
var _chapter_press_callables: Dictionary = {}  # int (1..12) -> Callable


func _init() -> void:
	name = "ChapterSelectDrawer"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_layout_mode()


func _enter_tree() -> void:
	if _ui_built:
		_connect_signals()
		refresh_chapters()


func _ready() -> void:
	_ensure_ui_built()
	_apply_layout_mode()
	_connect_signals()
	refresh_chapters()


func _exit_tree() -> void:
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and _ui_built:
		refresh_chapters()


# ==============================================================================
# Public Contract
# ==============================================================================

func set_embedded_mode(enabled: bool) -> void:
	embedded_mode = enabled
	_apply_layout_mode()


func refresh_chapters() -> void:
	_ensure_ui_built()
	_cached_catalog = _load_chapter_catalog()

	var gs: Node = _game_state()
	var all_unlocked: bool = _are_all_levels_unlocked(gs)
	var active_level_idx: int = _get_active_campaign_level_index(gs)

	if _unlock_all_btn != null:
		_unlock_all_btn.disabled = false
		if all_unlocked:
			_unlock_all_btn.text = "All 12 Chapters Unlocked"
			_style_compact_button(_unlock_all_btn, UIF.SAGE_OK, true, 11 if embedded_mode else 12)
		else:
			_unlock_all_btn.text = "[Unlock All Chapters]"
			_style_compact_button(_unlock_all_btn, UIF.PURDUE_GOLD_MATTE, false, 11 if embedded_mode else 12)

	if _subtitle_label != null:
		if all_unlocked:
			_subtitle_label.text = "All 12 Purdue test chambers unlocked for direct review access."
			UIF.style_label(_subtitle_label, &"body_regular", 11, UIF.SAGE_OK, false)
		else:
			_subtitle_label.text = "Select an unlocked test chamber or unlock all chapters for direct review access."
			UIF.style_label(_subtitle_label, &"body_regular", 11, UIF.SLATE_MUTED, false)

	for act_idx: int in [1, 2, 3]:
		if _act_header_labels.has(act_idx):
			var act_lbl: Label = _act_header_labels[act_idx] as Label
			if act_lbl != null:
				act_lbl.text = _resolve_act_header_from_catalog(_cached_catalog, act_idx)

	for entry: Dictionary in _cached_catalog:
		var idx: int = clampi(int(entry.get("level_index", 1)), 1, CHAPTER_COUNT)
		var level_id_str: String = _clean_editorial_string(String(entry.get("level_id", "L%02d" % idx)))
		var title_str: String = _clean_editorial_string(String(entry.get("title", "Chapter %d" % idx)))
		var building_str: String = _clean_editorial_string(String(entry.get("building", "PURDUE")))

		var rec: Dictionary = _get_level_record(gs, idx, level_id_str)
		var is_cleared: bool = bool(rec.get("cleared", false))
		var best_sec: float = float(rec.get("best_time_sec", -1.0))
		var is_unlocked: bool = _is_level_unlocked(idx)
		var is_current: bool = is_unlocked and (active_level_idx == idx)

		var best_str: String = _format_best_time(best_sec) if (is_cleared and best_sec > 0.0 and is_finite(best_sec)) else "--:--"
		var status_str: String = "LOCKED"
		if is_cleared:
			status_str = "CLEARED"
		elif is_unlocked:
			status_str = "UNLOCKED"

		if _chapter_buttons_by_index.has(idx):
			var btn: Button = _chapter_buttons_by_index[idx] as Button
			if btn != null:
				btn.disabled = not is_unlocked
				btn.focus_mode = Control.FOCUS_ALL if is_unlocked else Control.FOCUS_NONE
				btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_unlocked else Control.CURSOR_FORBIDDEN
				btn.set_meta(&"level_index", idx)
				btn.set_meta(&"level_id", StringName(level_id_str))
				btn.set_meta(&"status", status_str)
				btn.tooltip_text = _clean_editorial_string(
					"[%s] %s  ·  %s  ·  %s  ·  %s" % [level_id_str, title_str, building_str, best_str, status_str]
				)
				_style_chapter_card_button(btn, is_unlocked, is_cleared, is_current)

		if _card_refs.has(idx):
			var refs: Dictionary = _card_refs[idx] as Dictionary
			_update_chapter_card_visuals(
				refs,
				level_id_str,
				title_str,
				building_str,
				best_str,
				status_str,
				is_unlocked,
				is_cleared
			)


func unlock_all_chapters() -> void:
	_play_ui_sfx(&"sfx_ui_click")

	var gs: Node = _game_state()
	if _gs_has_campaign_unlock_state(gs):
		if gs.has_method(&"unlock_all_campaign_levels"):
			gs.call(&"unlock_all_campaign_levels", true)
		if "campaign_all_unlocked_override" in gs:
			gs.set("campaign_all_unlocked_override", true)
		if "unlocked_level_index" in gs:
			var cur_unlocked: int = int(gs.get("unlocked_level_index"))
			if cur_unlocked < CHAPTER_COUNT:
				gs.set("unlocked_level_index", CHAPTER_COUNT)
	else:
		_local_all_unlocked_override = true
		_local_unlocked_level_index = CHAPTER_COUNT

	refresh_chapters()


func select_chapter(level_index: int) -> bool:
	if level_index < 1 or level_index > CHAPTER_COUNT:
		_play_ui_sfx(&"hack_error")
		return false

	var clamped_idx: int = clampi(level_index, 1, CHAPTER_COUNT)
	if not _is_level_unlocked(clamped_idx):
		_play_ui_sfx(&"hack_error")
		return false

	if _cached_catalog.size() != CHAPTER_COUNT:
		_cached_catalog = _load_chapter_catalog()

	var resolved_id: StringName = StringName("L%02d" % clamped_idx)
	for entry: Dictionary in _cached_catalog:
		if int(entry.get("level_index", 0)) == clamped_idx:
			var raw_id: String = String(entry.get("level_id", "")).strip_edges()
			if not raw_id.is_empty():
				resolved_id = StringName(raw_id)
			break

	_play_ui_sfx(&"sfx_ui_click")
	chapter_selected.emit(clamped_idx, resolved_id)
	return true


func get_chapter_buttons() -> Dictionary:
	_ensure_ui_built()
	return _chapter_buttons.duplicate()


func get_unlock_all_button() -> Button:
	_ensure_ui_built()
	return _unlock_all_btn


func get_close_button() -> Button:
	_ensure_ui_built()
	return _close_btn


# ==============================================================================
# Catalog Loading & Normalization (Zero Static Preload)
# ==============================================================================

func _load_chapter_catalog() -> Array[Dictionary]:
	var by_index: Dictionary = {}
	for fb: Dictionary in FALLBACK_CHAPTERS:
		var fb_idx: int = int(fb.get("level_index", 1))
		by_index[fb_idx] = fb.duplicate(true)

	if ResourceLoader.exists(CAMPAIGN_CATALOG_PATH):
		var cat_res: Resource = load(CAMPAIGN_CATALOG_PATH)
		var raw_levels: Variant = null
		if cat_res != null and cat_res is Script:
			var cat_script: Script = cat_res as Script
			if cat_script.has_method(&"get_all_levels"):
				raw_levels = cat_script.call(&"get_all_levels")
			elif cat_script.can_instantiate():
				var inst_var: Variant = cat_script.new()
				if inst_var is Object:
					var inst_obj: Object = inst_var as Object
					if inst_obj.has_method(&"get_all_levels"):
						raw_levels = inst_obj.call(&"get_all_levels")
					if is_instance_valid(inst_obj) and inst_obj is Node:
						(inst_obj as Node).free()

		if raw_levels is Array:
			var arr: Array = raw_levels as Array
			for pos_idx: int in range(arr.size()):
				var item_var: Variant = arr[pos_idx]
				if not (item_var is Dictionary):
					continue
				var raw_dict: Dictionary = item_var as Dictionary
				var resolved_idx: int = _extract_level_index(raw_dict, pos_idx + 1)
				if resolved_idx < 1 or resolved_idx > CHAPTER_COUNT:
					continue

				var merged: Dictionary = (by_index[resolved_idx] as Dictionary).duplicate(true)
				var raw_id: String = _first_non_empty_str(raw_dict, ["level_id", "id"])
				if not raw_id.is_empty():
					merged["level_id"] = _clean_editorial_string(raw_id)

				var raw_title: String = _first_non_empty_str(raw_dict, ["title", "name", "chapter_title"])
				if not raw_title.is_empty():
					merged["title"] = _clean_editorial_string(raw_title)

				var raw_act: int = _first_valid_int(raw_dict, ["act", "act_index"], int(merged.get("act", 1)))
				if raw_act >= 1 and raw_act <= 3:
					merged["act"] = raw_act

				var raw_act_hdr: String = _first_non_empty_str(raw_dict, ["act_header", "act_title"])
				if not raw_act_hdr.is_empty():
					merged["act_header"] = _clean_editorial_string(raw_act_hdr)
				else:
					var act_num: int = clampi(int(merged.get("act", 1)), 1, 3)
					merged["act_header"] = String(ACT_HEADERS_FALLBACK.get(act_num, "ACT I · THE FARADAY CAGE"))

				var raw_bldg: String = _first_non_empty_str(
					raw_dict,
					["building", "building_tag", "building_code", "location"]
				)
				if not raw_bldg.is_empty():
					merged["building"] = _clean_editorial_string(raw_bldg)

				by_index[resolved_idx] = merged

	var ordered: Array[Dictionary] = []
	for idx: int in range(1, CHAPTER_COUNT + 1):
		ordered.append(by_index[idx] as Dictionary)
	return ordered


func _extract_level_index(raw_dict: Dictionary, positional_fallback: int) -> int:
	for key: String in ["level_index", "index", "chapter_index"]:
		if raw_dict.has(key):
			var v: Variant = raw_dict[key]
			if v is int or v is float:
				var iv: int = int(v)
				if iv >= 1 and iv <= CHAPTER_COUNT:
					return iv
	var id_str: String = _first_non_empty_str(raw_dict, ["level_id", "id"]).to_upper()
	if id_str.begins_with("L") and id_str.length() >= 2:
		var digits: String = id_str.substr(1).strip_edges()
		if digits.is_valid_int():
			var parsed: int = digits.to_int()
			if parsed >= 1 and parsed <= CHAPTER_COUNT:
				return parsed
	return positional_fallback


func _first_non_empty_str(d: Dictionary, keys: Array[String]) -> String:
	for k: String in keys:
		if d.has(k):
			var v: Variant = d[k]
			if v is String or v is StringName:
				var s: String = String(v).strip_edges()
				if not s.is_empty():
					return s
	return ""


func _first_valid_int(d: Dictionary, keys: Array[String], fallback: int) -> int:
	for k: String in keys:
		if d.has(k):
			var v: Variant = d[k]
			if v is int or v is float:
				return int(v)
	return fallback


func _resolve_act_header_from_catalog(catalog: Array[Dictionary], act_index: int) -> String:
	for entry: Dictionary in catalog:
		if int(entry.get("act", 0)) == act_index:
			var hdr: String = _clean_editorial_string(String(entry.get("act_header", ""))).strip_edges()
			if not hdr.is_empty():
				return hdr
	return String(ACT_HEADERS_FALLBACK.get(act_index, "ACT I · THE FARADAY CAGE"))


# ==============================================================================
# GameState Progress & Record Inspection
# ==============================================================================

func _gs_has_campaign_unlock_state(gs: Node) -> bool:
	if gs == null:
		return false
	return (
		gs.has_method(&"is_campaign_level_unlocked")
		or ("campaign_all_unlocked_override" in gs)
		or ("unlocked_level_index" in gs)
	)


func _are_all_levels_unlocked(gs: Node) -> bool:
	if _gs_has_campaign_unlock_state(gs):
		if "campaign_all_unlocked_override" in gs and bool(gs.get("campaign_all_unlocked_override")):
			return true
		if "unlocked_level_index" in gs and int(gs.get("unlocked_level_index")) >= CHAPTER_COUNT:
			return true
		if gs.has_method(&"is_campaign_level_unlocked"):
			var res: Variant = gs.call(&"is_campaign_level_unlocked", CHAPTER_COUNT)
			if res is bool and (res as bool):
				return true
		return false
	return _local_all_unlocked_override or _local_unlocked_level_index >= CHAPTER_COUNT


func _is_level_unlocked(level_index: int) -> bool:
	if level_index < 1 or level_index > CHAPTER_COUNT:
		return false
	if level_index == 1:
		return true

	var gs: Node = _game_state()
	if _gs_has_campaign_unlock_state(gs):
		if "campaign_all_unlocked_override" in gs and bool(gs.get("campaign_all_unlocked_override")):
			return true
		if gs.has_method(&"is_campaign_level_unlocked"):
			var res: Variant = gs.call(&"is_campaign_level_unlocked", level_index)
			if res is bool:
				if res as bool:
					return true
				var rec_only: Dictionary = _get_level_record(gs, level_index, "L%02d" % level_index)
				return bool(rec_only.get("cleared", false))
		if "unlocked_level_index" in gs:
			var max_idx: int = maxi(1, int(gs.get("unlocked_level_index")))
			if level_index <= max_idx:
				return true
		var rec_gs: Dictionary = _get_level_record(gs, level_index, "L%02d" % level_index)
		return bool(rec_gs.get("cleared", false))

	if _local_all_unlocked_override or level_index <= _local_unlocked_level_index:
		return true
	var rec: Dictionary = _get_level_record(gs, level_index, "L%02d" % level_index)
	return bool(rec.get("cleared", false))


func _get_active_campaign_level_index(gs: Node) -> int:
	if gs == null:
		return 0
	if "campaign_level_index" in gs:
		var idx: int = int(gs.get("campaign_level_index"))
		if idx >= 1 and idx <= CHAPTER_COUNT:
			return idx
	return 0


func _get_level_record(gs: Node, level_index: int, level_id_str: String) -> Dictionary:
	var result: Dictionary = {
		"cleared": false,
		"best_time_sec": -1.0,
	}
	if gs == null or not ("campaign_level_records" in gs):
		return result

	var raw_records: Variant = gs.get("campaign_level_records")
	if not (raw_records is Dictionary):
		return result

	var records: Dictionary = raw_records as Dictionary
	var canonical_id: String = "L%02d" % level_index
	var candidate_keys: Array[Variant] = [
		level_id_str,
		StringName(level_id_str),
		canonical_id,
		StringName(canonical_id),
		level_index,
		str(level_index),
	]

	var entry_var: Variant = null
	for k: Variant in candidate_keys:
		if records.has(k):
			entry_var = records[k]
			break

	if entry_var == null:
		return result

	if entry_var is float or entry_var is int:
		var fval: float = float(entry_var)
		if is_finite(fval) and fval > 0.0:
			result["cleared"] = true
			result["best_time_sec"] = fval
		return result

	if entry_var is Dictionary:
		var rec_dict: Dictionary = entry_var as Dictionary
		var best_sec: float = -1.0
		for tkey: String in ["best_time_sec", "best_time", "clear_time_sec", "time_sec", "best_seconds"]:
			if rec_dict.has(tkey):
				var tv: Variant = rec_dict[tkey]
				if tv is float or tv is int:
					var cand_f: float = float(tv)
					if is_finite(cand_f) and cand_f > 0.0:
						best_sec = cand_f
						break

		var cleared_flag: bool = false
		if rec_dict.has("cleared"):
			cleared_flag = bool(rec_dict["cleared"])
		elif rec_dict.has("completed"):
			cleared_flag = bool(rec_dict["completed"])
		elif rec_dict.has("completions") and int(rec_dict["completions"]) > 0:
			cleared_flag = true
		elif best_sec > 0.0:
			cleared_flag = true

		result["cleared"] = cleared_flag
		result["best_time_sec"] = best_sec
	return result


static func _format_best_time(seconds: float) -> String:
	if not is_finite(seconds) or seconds <= 0.0:
		return "--:--"
	var clamped_sec: float = clampf(seconds, 0.1, 5999.9)
	var total_tenths: int = maxi(1, int(roundf(clamped_sec * 10.0)))
	var mins: int = total_tenths / 600
	var rem_tenths: int = total_tenths % 600
	var whole_secs: int = rem_tenths / 10
	var tenths: int = rem_tenths % 10
	return "BEST %02d:%02d.%d" % [mins, whole_secs, tenths]


static func _clean_editorial_string(raw_text: String) -> String:
	return UIF.sanitize_editorial_text(raw_text)


# ==============================================================================
# UI Construction & Editorial Minimalism Styling
# ==============================================================================

func _ensure_ui_built() -> void:
	if _ui_built:
		return
	_build_ui()
	_connect_signals()


func _apply_layout_mode() -> void:
	if embedded_mode:
		custom_minimum_size = EMBEDDED_MIN_SIZE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		custom_minimum_size = DOCKED_MIN_SIZE
		size_flags_horizontal = Control.SIZE_SHRINK_END
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var pad_h: float = 14.0 if embedded_mode else 20.0
	var pad_v: float = 14.0 if embedded_mode else 18.0
	UIF.apply_glass_panel(self, UIF.PURDUE_GOLD_MATTE, {
		"bg_top": UIF.MATTE_BG_PRIMARY,
		"bg_bot": UIF.MATTE_BG_DEEP,
		"border_color": UIF.HAIRLINE_SUBTLE,
		"border_thickness": 1.0,
		"corner_radius": 2.0,
		"left_accent_width": 2.0,
		"pad_left": pad_h,
		"pad_right": pad_h,
		"pad_top": pad_v,
		"pad_bottom": pad_v,
	})

	if _title_label != null:
		UIF.style_label(_title_label, &"display_bold", 13 if embedded_mode else 15, UIF.PURDUE_GOLD_MATTE, false)
	if _unlock_all_btn != null:
		var gs: Node = _game_state()
		var all_unl: bool = _are_all_levels_unlocked(gs)
		_style_compact_button(
			_unlock_all_btn,
			UIF.SAGE_OK if all_unl else UIF.PURDUE_GOLD_MATTE,
			all_unl,
			11 if embedded_mode else 12
		)
	if _close_btn != null:
		_style_compact_button(_close_btn, UIF.PURDUE_GOLD_MATTE, false, 11 if embedded_mode else 12)


func _build_ui() -> void:
	_ui_built = true
	_cached_catalog = _load_chapter_catalog()

	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "DrawerRootVBox"
	_root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vbox.add_theme_constant_override(&"separation", 8)
	add_child(_root_vbox)

	# Header Row: Title + Spacer + UnlockAllButton + CloseDrawerButton
	_header_row = HBoxContainer.new()
	_header_row.name = "HeaderRow"
	_header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_row.add_theme_constant_override(&"separation", 6)
	_root_vbox.add_child(_header_row)

	_title_label = Label.new()
	_title_label.name = "DrawerTitleLabel"
	_title_label.text = "SELECT CHAPTER  ·  L01 - L12"
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIF.style_label(_title_label, &"display_bold", 13 if embedded_mode else 15, UIF.PURDUE_GOLD_MATTE, false)
	_header_row.add_child(_title_label)

	var header_spacer := Control.new()
	header_spacer.name = "HeaderSpacer"
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_row.add_child(header_spacer)

	_unlock_all_btn = Button.new()
	_unlock_all_btn.name = "UnlockAllButton"
	_unlock_all_btn.text = "[Unlock All Chapters]"
	_unlock_all_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_unlock_all_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_compact_button(_unlock_all_btn, UIF.PURDUE_GOLD_MATTE, false, 11 if embedded_mode else 12)
	_header_row.add_child(_unlock_all_btn)

	_close_btn = Button.new()
	_close_btn.name = "CloseDrawerButton"
	_close_btn.text = "Close"
	_close_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_compact_button(_close_btn, UIF.PURDUE_GOLD_MATTE, false, 11 if embedded_mode else 12)
	_header_row.add_child(_close_btn)

	# Subtle Purdue Gold Hairline HSeparator + Editorial Subtitle
	_header_separator = HSeparator.new()
	_header_separator.name = "HeaderSeparator"
	_header_separator.custom_minimum_size = Vector2(0.0, 2.0)
	_header_separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sep_line := StyleBoxLine.new()
	sep_line.color = Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.34)
	sep_line.thickness = 1
	_header_separator.add_theme_stylebox_override(&"separator", sep_line)
	_root_vbox.add_child(_header_separator)

	_subtitle_label = Label.new()
	_subtitle_label.name = "SubtitleLabel"
	_subtitle_label.text = "Select an unlocked test chamber or unlock all chapters for direct review access."
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UIF.style_label(_subtitle_label, &"body_regular", 11, UIF.SLATE_MUTED, false)
	_root_vbox.add_child(_subtitle_label)

	# Scrollable 12-Chapter List Grouped by Acts I-III
	_chapter_scroll = ScrollContainer.new()
	_chapter_scroll.name = "ChapterScroll"
	_chapter_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chapter_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chapter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_chapter_scroll.follow_focus = true
	_style_scrollbar(_chapter_scroll)
	_root_vbox.add_child(_chapter_scroll)

	_chapter_list_vbox = VBoxContainer.new()
	_chapter_list_vbox.name = "ChapterListVBox"
	_chapter_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chapter_list_vbox.add_theme_constant_override(&"separation", 6)
	_chapter_scroll.add_child(_chapter_list_vbox)

	_act_header_labels.clear()
	_chapter_buttons.clear()
	_chapter_buttons_by_index.clear()
	_card_refs.clear()
	_chapter_press_callables.clear()

	var current_act: int = 0
	for entry: Dictionary in _cached_catalog:
		var idx: int = clampi(int(entry.get("level_index", 1)), 1, CHAPTER_COUNT)
		var act_idx: int = clampi(int(entry.get("act", ((idx - 1) / 4) + 1)), 1, 3)
		var canonical_key: String = "L%02d" % idx
		var level_id_str: String = _clean_editorial_string(String(entry.get("level_id", canonical_key)))
		var title_str: String = _clean_editorial_string(String(entry.get("title", "Chapter %d" % idx)))
		var building_str: String = _clean_editorial_string(String(entry.get("building", "PURDUE")))

		if act_idx != current_act:
			current_act = act_idx
			var act_hdr_text: String = _resolve_act_header_from_catalog(_cached_catalog, act_idx)
			_build_act_section_header(act_idx, act_hdr_text, act_idx > 1)

		var btn: Button = _build_chapter_card(idx, canonical_key, level_id_str, title_str, building_str)
		_chapter_buttons[canonical_key] = btn
		_chapter_buttons_by_index[idx] = btn
		_chapter_press_callables[idx] = _on_chapter_button_pressed.bind(idx)


func _build_act_section_header(act_idx: int, header_text: String, add_top_gap: bool) -> void:
	if add_top_gap:
		var top_gap := Control.new()
		top_gap.name = "ActSpacer_%d" % act_idx
		top_gap.custom_minimum_size = Vector2(0.0, 6.0)
		top_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_chapter_list_vbox.add_child(top_gap)

	var hdr_hbox := HBoxContainer.new()
	hdr_hbox.name = "ActHeaderRow_%d" % act_idx
	hdr_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_hbox.add_theme_constant_override(&"separation", 8)
	_chapter_list_vbox.add_child(hdr_hbox)

	var gold_tick := ColorRect.new()
	gold_tick.name = "ActGoldTick_%d" % act_idx
	gold_tick.custom_minimum_size = Vector2(3.0, 12.0)
	gold_tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gold_tick.color = UIF.PURDUE_GOLD_MATTE
	gold_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_hbox.add_child(gold_tick)

	var act_lbl := Label.new()
	act_lbl.name = "ActHeaderLabel_%d" % act_idx
	act_lbl.text = header_text
	act_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIF.style_label(act_lbl, &"mono_bold", 11, UIF.PURDUE_GOLD_MATTE, false)
	hdr_hbox.add_child(act_lbl)
	_act_header_labels[act_idx] = act_lbl

	var rule := ColorRect.new()
	rule.name = "ActRule_%d" % act_idx
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.color = Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.22)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_hbox.add_child(rule)


func _build_chapter_card(
	level_idx: int,
	canonical_key: String,
	level_id_str: String,
	title_str: String,
	building_str: String
) -> Button:
	var btn := Button.new()
	btn.name = "ChapterButton_%s" % canonical_key
	btn.text = ""
	btn.custom_minimum_size = Vector2(0.0, 56.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chapter_list_vbox.add_child(btn)

	var margin := MarginContainer.new()
	margin.name = "CardMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override(&"margin_left", 12)
	margin.add_theme_constant_override(&"margin_right", 12)
	margin.add_theme_constant_override(&"margin_top", 7)
	margin.add_theme_constant_override(&"margin_bottom", 7)
	btn.add_child(margin)

	var row := HBoxContainer.new()
	row.name = "CardRow"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	margin.add_child(row)

	# [L0X] Monospace Badge
	var badge_panel := PanelContainer.new()
	badge_panel.name = "CodeBadgePanel"
	badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge_panel)

	var code_lbl := Label.new()
	code_lbl.name = "CodeBadgeLabel"
	code_lbl.text = "[%s]" % level_id_str
	code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	code_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_panel.add_child(code_lbl)

	# Center Info Column: Title + Purdue Building · Best Time
	var info_vbox := VBoxContainer.new()
	info_vbox.name = "InfoVBox"
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_theme_constant_override(&"separation", 2)
	row.add_child(info_vbox)

	var title_lbl := Label.new()
	title_lbl.name = "ChapterTitleLabel"
	title_lbl.text = title_str
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vbox.add_child(title_lbl)

	var meta_row := HBoxContainer.new()
	meta_row.name = "ChapterMetaRow"
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_theme_constant_override(&"separation", 6)
	info_vbox.add_child(meta_row)

	var bldg_lbl := Label.new()
	bldg_lbl.name = "BuildingTagLabel"
	bldg_lbl.text = building_str
	bldg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(bldg_lbl)

	var dot_lbl := Label.new()
	dot_lbl.name = "MetaDotLabel"
	dot_lbl.text = "·"
	dot_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIF.style_label(dot_lbl, &"mono_regular", 10, UIF.SLATE_MUTED, false)
	meta_row.add_child(dot_lbl)

	var best_lbl := Label.new()
	best_lbl.name = "BestTimeLabel"
	best_lbl.text = "--:--"
	best_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(best_lbl)

	# Right Status Pill: CLEARED / UNLOCKED / LOCKED
	var status_pill := PanelContainer.new()
	status_pill.name = "StatusPill"
	status_pill.custom_minimum_size = Vector2(72.0, 22.0)
	status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(status_pill)

	var status_lbl := Label.new()
	status_lbl.name = "StatusPillLabel"
	status_lbl.text = "LOCKED"
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_pill.add_child(status_lbl)

	_card_refs[level_idx] = {
		"badge_panel": badge_panel,
		"code_lbl": code_lbl,
		"title_lbl": title_lbl,
		"bldg_lbl": bldg_lbl,
		"best_lbl": best_lbl,
		"status_pill": status_pill,
		"status_lbl": status_lbl,
	}
	return btn


func _update_chapter_card_visuals(
	refs: Dictionary,
	level_id_str: String,
	title_str: String,
	building_str: String,
	best_str: String,
	status_str: String,
	is_unlocked: bool,
	is_cleared: bool
) -> void:
	var badge_panel: PanelContainer = refs.get("badge_panel", null) as PanelContainer
	var code_lbl: Label = refs.get("code_lbl", null) as Label
	var title_lbl: Label = refs.get("title_lbl", null) as Label
	var bldg_lbl: Label = refs.get("bldg_lbl", null) as Label
	var best_lbl: Label = refs.get("best_lbl", null) as Label
	var status_pill: PanelContainer = refs.get("status_pill", null) as PanelContainer
	var status_lbl: Label = refs.get("status_lbl", null) as Label

	var muted_locked_col := Color(UIF.SLATE_MUTED.r, UIF.SLATE_MUTED.g, UIF.SLATE_MUTED.b, 0.54)

	if badge_panel != null:
		var badge_bg: Color = UIF.GOLD_SUBTLE_FILL if is_unlocked else Color(UIF.MATTE_BG_DEEP.r, UIF.MATTE_BG_DEEP.g, UIF.MATTE_BG_DEEP.b, 0.55)
		var badge_border: Color = Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.42) if is_unlocked else Color(1.0, 1.0, 1.0, 0.08)
		var badge_sb: StyleBoxFlat = UIF.make_editorial_panel_stylebox(
			badge_bg,
			badge_border,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			2,
			6.0,
			3.0
		)
		badge_panel.add_theme_stylebox_override(&"panel", badge_sb)

	if code_lbl != null:
		code_lbl.text = "[%s]" % level_id_str
		UIF.style_label(code_lbl, &"mono_bold", 11, UIF.GOLD_BRIGHT if is_unlocked else muted_locked_col, false)

	if title_lbl != null:
		title_lbl.text = title_str
		UIF.style_label(title_lbl, &"display_semibold", 13, UIF.OFF_WHITE if is_unlocked else muted_locked_col, false)

	if bldg_lbl != null:
		bldg_lbl.text = building_str
		var bldg_col: Color = UIF.PURDUE_GOLD_MATTE if is_unlocked else muted_locked_col
		UIF.style_label(bldg_lbl, &"mono_bold", 10, bldg_col, false)

	if best_lbl != null:
		best_lbl.text = best_str
		var best_col: Color = UIF.SAGE_OK if (is_cleared and best_str != "--:--") else (UIF.SLATE_MUTED if is_unlocked else muted_locked_col)
		UIF.style_label(best_lbl, &"mono_regular", 10, best_col, false)

	if status_pill != null and status_lbl != null:
		status_lbl.text = status_str
		var pill_col: Color = muted_locked_col
		var pill_bg: Color = Color(UIF.MATTE_BG_DEEP.r, UIF.MATTE_BG_DEEP.g, UIF.MATTE_BG_DEEP.b, 0.55)
		var pill_border: Color = Color(1.0, 1.0, 1.0, 0.08)
		if is_cleared:
			pill_col = UIF.SAGE_OK
			pill_bg = Color(UIF.SAGE_OK.r, UIF.SAGE_OK.g, UIF.SAGE_OK.b, 0.14)
			pill_border = Color(UIF.SAGE_OK.r, UIF.SAGE_OK.g, UIF.SAGE_OK.b, 0.44)
		elif is_unlocked:
			pill_col = UIF.PURDUE_GOLD_MATTE
			pill_bg = UIF.GOLD_SUBTLE_FILL
			pill_border = Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.44)

		var pill_sb: StyleBoxFlat = UIF.make_editorial_panel_stylebox(
			pill_bg,
			pill_border,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			2,
			7.0,
			3.0
		)
		status_pill.add_theme_stylebox_override(&"panel", pill_sb)
		UIF.style_label(status_lbl, &"mono_bold", 10, pill_col, false)


func _style_chapter_card_button(btn: Button, is_unlocked: bool, is_cleared: bool, is_current: bool) -> void:
	if btn == null:
		return

	var accent: Color = UIF.SAGE_OK if is_cleared else UIF.PURDUE_GOLD_MATTE
	var normal_bg: Color = UIF.MATTE_BG_ELEVATED
	if is_current:
		normal_bg = Color(
			lerpf(UIF.MATTE_BG_ELEVATED.r, UIF.PURDUE_GOLD_MATTE.r, 0.14),
			lerpf(UIF.MATTE_BG_ELEVATED.g, UIF.PURDUE_GOLD_MATTE.g, 0.14),
			lerpf(UIF.MATTE_BG_ELEVATED.b, UIF.PURDUE_GOLD_MATTE.b, 0.14),
			0.92
		)
	var disabled_bg := Color(UIF.MATTE_BG_SUBTLE.r, UIF.MATTE_BG_SUBTLE.g, UIF.MATTE_BG_SUBTLE.b, 0.46)
	var normal_border := Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.24) if is_unlocked else Color(1.0, 1.0, 1.0, 0.06)
	var hover_border := Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.62)

	var left_w_normal: int = 2 if (is_current or is_cleared) else 1
	var normal_sb: StyleBoxFlat = UIF.make_chamfered_stylebox(
		normal_bg if is_unlocked else disabled_bg,
		accent if is_current else normal_border,
		1,
		left_w_normal if is_unlocked else 1,
		2,
		0.0,
		0.0
	)
	var hover_sb: StyleBoxFlat = UIF.make_chamfered_stylebox(
		UIF.SURFACE_HOVER,
		hover_border,
		1,
		2,
		2,
		0.0,
		0.0
	)
	var pressed_bg := Color(
		lerpf(UIF.SURFACE_HOVER.r, UIF.PURDUE_GOLD_MATTE.r, 0.20),
		lerpf(UIF.SURFACE_HOVER.g, UIF.PURDUE_GOLD_MATTE.g, 0.20),
		lerpf(UIF.SURFACE_HOVER.b, UIF.PURDUE_GOLD_MATTE.b, 0.20),
		0.96
	)
	var pressed_sb: StyleBoxFlat = UIF.make_chamfered_stylebox(
		pressed_bg,
		UIF.PURDUE_GOLD_MATTE,
		1,
		3,
		2,
		0.0,
		0.0
	)
	var focus_sb: StyleBoxFlat = UIF.make_chamfered_stylebox(
		UIF.SURFACE_HOVER,
		UIF.PURDUE_GOLD_MATTE,
		1,
		2,
		2,
		0.0,
		0.0
	)
	var disabled_sb: StyleBoxFlat = UIF.make_chamfered_stylebox(
		disabled_bg,
		Color(1.0, 1.0, 1.0, 0.06),
		1,
		1,
		2,
		0.0,
		0.0
	)

	btn.add_theme_stylebox_override(&"normal", normal_sb)
	btn.add_theme_stylebox_override(&"hover", hover_sb)
	btn.add_theme_stylebox_override(&"pressed", pressed_sb)
	btn.add_theme_stylebox_override(&"focus", focus_sb)
	btn.add_theme_stylebox_override(&"disabled", disabled_sb)


func _style_compact_button(btn: Button, accent: Color, is_active: bool, font_px: int) -> void:
	if btn == null:
		return
	UIF.style_button(btn, accent, is_active, false, font_px)
	for state_key: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		if btn.has_theme_stylebox_override(state_key):
			var sb: StyleBox = btn.get_theme_stylebox(state_key)
			if sb is StyleBoxFlat:
				var sbf: StyleBoxFlat = sb as StyleBoxFlat
				sbf.content_margin_left = 9.0
				sbf.content_margin_right = 9.0
				sbf.content_margin_top = 4.0
				sbf.content_margin_bottom = 4.0
	if is_active:
		btn.add_theme_color_override(&"font_color", accent)
	else:
		btn.add_theme_color_override(&"font_color", UIF.GOLD_BRIGHT if btn == _unlock_all_btn else UIF.OFF_WHITE)


func _style_scrollbar(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	if vbar == null:
		return
	vbar.custom_minimum_size = Vector2(6.0, 0.0)
	var track_sb: StyleBoxFlat = UIF.make_editorial_panel_stylebox(
		UIF.MATTE_BG_DEEP,
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.0, 0.0, 0.0, 0.0),
		0,
		2,
		2.0,
		0.0
	)
	var grabber_sb: StyleBoxFlat = UIF.make_editorial_panel_stylebox(
		Color(UIF.PURDUE_GOLD_MATTE.r, UIF.PURDUE_GOLD_MATTE.g, UIF.PURDUE_GOLD_MATTE.b, 0.42),
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.0, 0.0, 0.0, 0.0),
		0,
		2,
		0.0,
		0.0
	)
	var grabber_hi_sb: StyleBoxFlat = UIF.make_editorial_panel_stylebox(
		UIF.PURDUE_GOLD_MATTE,
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.0, 0.0, 0.0, 0.0),
		0,
		2,
		0.0,
		0.0
	)
	vbar.add_theme_stylebox_override(&"scroll", track_sb)
	vbar.add_theme_stylebox_override(&"grabber", grabber_sb)
	vbar.add_theme_stylebox_override(&"grabber_highlight", grabber_hi_sb)
	vbar.add_theme_stylebox_override(&"grabber_pressed", grabber_hi_sb)


# ==============================================================================
# Symmetric Signal Lifecycle (B37) & Audio / Autoload Helpers
# ==============================================================================

func _connect_signals() -> void:
	if _unlock_all_btn != null and is_instance_valid(_unlock_all_btn):
		if not _unlock_all_btn.pressed.is_connected(_on_unlock_all_pressed):
			_unlock_all_btn.pressed.connect(_on_unlock_all_pressed)

	if _close_btn != null and is_instance_valid(_close_btn):
		if not _close_btn.pressed.is_connected(_on_close_pressed):
			_close_btn.pressed.connect(_on_close_pressed)

	for idx_var: Variant in _chapter_buttons_by_index.keys():
		var idx: int = int(idx_var)
		var btn_var: Variant = _chapter_buttons_by_index[idx]
		if is_instance_valid(btn_var) and btn_var is Button and _chapter_press_callables.has(idx):
			var btn: Button = btn_var as Button
			var cb: Callable = _chapter_press_callables[idx] as Callable
			if not btn.pressed.is_connected(cb):
				btn.pressed.connect(cb)


func _disconnect_signals() -> void:
	if _unlock_all_btn != null and is_instance_valid(_unlock_all_btn):
		if _unlock_all_btn.pressed.is_connected(_on_unlock_all_pressed):
			_unlock_all_btn.pressed.disconnect(_on_unlock_all_pressed)

	if _close_btn != null and is_instance_valid(_close_btn):
		if _close_btn.pressed.is_connected(_on_close_pressed):
			_close_btn.pressed.disconnect(_on_close_pressed)

	for idx_var: Variant in _chapter_buttons_by_index.keys():
		var idx: int = int(idx_var)
		var btn_var: Variant = _chapter_buttons_by_index[idx]
		if is_instance_valid(btn_var) and btn_var is Button and _chapter_press_callables.has(idx):
			var btn: Button = btn_var as Button
			var cb: Callable = _chapter_press_callables[idx] as Callable
			if btn.pressed.is_connected(cb):
				btn.pressed.disconnect(cb)


func _on_unlock_all_pressed() -> void:
	unlock_all_chapters()


func _on_close_pressed() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	close_requested.emit()


func _on_chapter_button_pressed(level_index: int) -> void:
	select_chapter(level_index)


func _play_ui_sfx(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, -6.0, 1.0)


func _game_state() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/GameState")
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var st: SceneTree = ml as SceneTree
		if st.root != null:
			return st.root.get_node_or_null("GameState")
	return null
