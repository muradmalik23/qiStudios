extends Node
## Crash-Proof JSON Persistence Manager (Autoload #8 — Milestone M4C-5).
## Handles atomic slot writes (user://save_slot_%d.json), raw-byte UTF-8/NUL
## validation, zero-stderr JSON.new().parse() loading, strict envelope schema
## verification, GameState hydration, and non-destructive cross-autoload sync.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] SaveManager).

const SchemasScript = preload("res://core/Schemas.gd")

const SAVE_DIR: String = "user://"
const SAVE_FILE_PATTERN: String = "user://save_slot_%d.json"
const CAMPAIGN_PROGRESS_PATH: String = "user://campaign_progress.json"
const CAMPAIGN_PROGRESS_TMP_PATH: String = "user://campaign_progress.json.tmp"
const MAX_SLOTS: int = 3

const SAVE_FORMAT_ID: String = "protocol_boilermaker_save"
const SAVE_VERSION: int = 1
const SAVE_SCHEMA_VERSION: int = 1
const MAX_SAVE_FILE_BYTES: int = 4 * 1024 * 1024
const MAX_SAVE_BYTES: int = MAX_SAVE_FILE_BYTES
const MAX_JSON_SANITIZE_DEPTH: int = 32
const MAX_JSON_SANITIZE_NODES: int = 16384
const COMPACT_JSON_NODE_THRESHOLD: int = 1024
const MAX_SAFE_INT_STRING_DIGITS: int = 18
const MAX_SAFE_UNIX_TIMESTAMP: int = 9007199254740991
const MAX_SAFE_JSON_EXPONENT: int = 400
const MAX_SAFE_FLOAT_STRING_EXPONENT: int = 308
const MAX_SAFE_EXPONENT_RAW_DIGITS: int = 64
const POST_LOAD_HEAT_DECAY_HOLD_SEC: float = 0.25
const _ASCII_HIGH_BIT_MASK_I64: int = -9187201950435737472  # 0x8080808080808080

const _CANONICAL_GAME_STATE_KEYS: Dictionary = {
	"hp": true,
	"max_hp": true,
	"armor": true,
	"max_armor": true,
	"cyber_ram": true,
	"max_cyber_ram": true,
	"cyber_ram_regen_per_sec": true,
	"is_hack_mode_active": true,
	"heat_score": true,
	"heat_stars": true,
	"panopticon_lock_progress": true,
	"is_in_steam_tunnels": true,
	"is_in_cryo_fog": true,
	"grit_tokens": true,
	"grit_skill_points": true,
	"active_weapon_id": true,
	"unlocked_weapons": true,
	"weapon_ammo": true,
	"active_quickhack_id": true,
	"unlocked_quickhacks": true,
	"active_grenade_id": true,
	"grenade_count": true,
	"max_grenade_count": true,
	"unlocked_vehicles": true,
	"upgrades": true,
	"is_freeroam": true,
	"game_mode": true,
	"campaign_level_index": true,
	"unlocked_level_index": true,
	"campaign_checkpoint_id": true,
	"campaign_level_records": true,
	"current_mission_id": true,
	"current_objective_index": true,
	"completed_missions": true,
	"mission_flags": true,
	"collected_audio_logs": true,
	"ending_choice": true,
	"side_activity_records": true,
	"enemies_eliminated_total": true,
	"graphics_preset": true,
	"weather_state": true,
	"rain_wetness": true,
	"active_vehicle_id": true,
	"is_in_vehicle": true,
	"vehicle_third_person_camera": true,
	"player_position": true,
	"player_rotation_y": true,
	"active_radio_station": true,
	"radio_enabled": true,
	"advisor_cues_seen": true,
	"play_time_sec": true,
}

const _NUMERIC_FLOAT_GAME_STATE_KEYS: Dictionary = {
	"hp": true,
	"max_hp": true,
	"armor": true,
	"max_armor": true,
	"cyber_ram": true,
	"max_cyber_ram": true,
	"cyber_ram_regen_per_sec": true,
	"heat_score": true,
	"panopticon_lock_progress": true,
	"rain_wetness": true,
	"player_rotation_y": true,
	"play_time_sec": true,
}

const _NUMERIC_INT_GAME_STATE_KEYS: Dictionary = {
	"heat_stars": true,
	"grit_tokens": true,
	"grit_skill_points": true,
	"grenade_count": true,
	"max_grenade_count": true,
	"campaign_level_index": true,
	"unlocked_level_index": true,
	"current_objective_index": true,
	"enemies_eliminated_total": true,
}

const _CANONICAL_CAMPAIGN_LEVEL_IDS: Dictionary = {
	"L01": true,
	"L02": true,
	"L03": true,
	"L04": true,
	"L05": true,
	"L06": true,
	"L07": true,
	"L08": true,
	"L09": true,
	"L10": true,
	"L11": true,
	"L12": true,
}

const _UPGRADE_INT_KEYS: Dictionary = {
	"ram_capacitor_tier": true,
	"weapon_overclock_tier": true,
}

var last_error: String = ""
var last_error_code: Error = OK
var last_loaded_slot: int = -1
var _prefilter_regex: RegEx = null


func _ready() -> void:
	if FileAccess.file_exists(CAMPAIGN_PROGRESS_PATH):
		load_campaign_progress()


func _exit_tree() -> void:
	_prefilter_regex = null


# ==============================================================================
# Public API — Frozen M1 Contract (7 Methods, Strict TYPE_INT Slot Parameters)
# ==============================================================================

func get_save_path(slot_index: int = 0) -> String:
	if not is_valid_slot(slot_index):
		return ""
	return SAVE_FILE_PATTERN % slot_index


func save_slot(slot_index: int = 0) -> Error:
	if not is_valid_slot(slot_index):
		return _fail(
			ERR_INVALID_PARAMETER,
			"Invalid save slot index: %d (valid range: 0..%d)." % [slot_index, MAX_SLOTS - 1]
		)

	var dst_path: String = get_save_path(slot_index)
	var dst_abs: String = ProjectSettings.globalize_path(dst_path)
	if DirAccess.dir_exists_absolute(dst_abs):
		return _fail(ERR_FILE_CANT_OPEN, "Save path points to a directory: %s" % dst_path)

	var parent_dir: String = dst_abs.get_base_dir()
	if not parent_dir.is_empty() and not DirAccess.dir_exists_absolute(parent_dir):
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mk_err != OK:
			return _fail(mk_err, "Failed to create save directory: %s" % parent_dir)

	var gs: Node = _get_autoload("GameState")
	if gs == null or not gs.has_method(&"to_dict"):
		return _fail(ERR_UNAVAILABLE, "GameState autoload unavailable.")

	var node_counter: Array[int] = [0]
	var state_dict: Dictionary = _capture_game_state_dict(gs, node_counter)
	if state_dict.is_empty():
		return _fail(ERR_INVALID_DATA, "Failed to capture GameState dictionary for JSON.")

	var resolved_preset: StringName = _resolve_save_graphics_preset(gs, state_dict)
	state_dict["graphics_preset"] = String(resolved_preset)
	state_dict["schema_version"] = SAVE_SCHEMA_VERSION

	var saved_at_utc: String = Time.get_datetime_string_from_system(true, false) + "Z"
	var saved_at_unix: int = _safe_unix_timestamp(int(Time.get_unix_time_from_system()))
	var metadata: Dictionary = _build_metadata(
		slot_index,
		saved_at_utc,
		saved_at_unix,
		resolved_preset,
		state_dict
	)

	var envelope: Dictionary = {
		"format": SAVE_FORMAT_ID,
		"save_version": SAVE_VERSION,
		"schema_version": SAVE_SCHEMA_VERSION,
		"slot_index": slot_index,
		"saved_at_utc": saved_at_utc,
		"saved_at_unix": saved_at_unix,
		"graphics_preset": String(resolved_preset),
		"metadata": metadata,
		"game_state": state_dict,
	}

	var indent_str: String = "" if node_counter[0] >= COMPACT_JSON_NODE_THRESHOLD else "  "
	var json_text: String = JSON.stringify(envelope, indent_str)
	if json_text.is_empty():
		return _fail(ERR_INVALID_DATA, "JSON serialization produced empty output.")

	var utf8_bytes: PackedByteArray = json_text.to_utf8_buffer()
	if utf8_bytes.is_empty():
		return _fail(ERR_INVALID_DATA, "UTF-8 encoding produced empty buffer.")
	if utf8_bytes.size() > MAX_SAVE_FILE_BYTES:
		return _fail(
			ERR_FILE_CORRUPT,
			"Serialized save exceeds maximum allowed size (%d bytes)." % MAX_SAVE_FILE_BYTES
		)

	var tmp_abs: String = dst_abs + ".tmp"
	if DirAccess.dir_exists_absolute(tmp_abs):
		return _fail(ERR_FILE_CANT_WRITE, "Temporary save path is a directory: %s" % tmp_abs)
	_remove_file_if_exists(tmp_abs)

	var file: FileAccess = FileAccess.open(tmp_abs, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		return _fail(
			open_err if open_err != OK else ERR_FILE_CANT_WRITE,
			"Failed to open temporary save file for writing: %s" % tmp_abs
		)

	file.store_buffer(utf8_bytes)
	var write_err: Error = file.get_error()
	file.flush()
	file.close()

	if write_err != OK:
		_remove_file_if_exists(tmp_abs)
		return _fail(write_err, "Error writing temporary save file (err=%d)." % int(write_err))

	if not FileAccess.file_exists(tmp_abs):
		return _fail(ERR_FILE_CANT_WRITE, "Temporary save file missing after write.")

	var verify_file: FileAccess = FileAccess.open(tmp_abs, FileAccess.READ)
	var written_len: int = -1
	if verify_file != null:
		written_len = verify_file.get_length()
		verify_file.close()
	if written_len != utf8_bytes.size():
		_remove_file_if_exists(tmp_abs)
		return _fail(
			ERR_FILE_CANT_WRITE,
			"Temporary save byte count mismatch (expected %d, got %d)." % [utf8_bytes.size(), written_len]
		)

	var rename_err: Error = DirAccess.rename_absolute(tmp_abs, dst_abs)
	if rename_err != OK:
		_remove_file_if_exists(tmp_abs)
		return _fail(
			rename_err,
			"Atomic rename failed for slot %d (err=%d)." % [slot_index, int(rename_err)]
		)

	last_error = ""
	last_error_code = OK
	return OK


func load_slot(slot_index: int = 0) -> Error:
	if not is_valid_slot(slot_index):
		return _fail(
			ERR_INVALID_PARAMETER,
			"Invalid save slot index: %d (valid range: 0..%d)." % [slot_index, MAX_SLOTS - 1]
		)

	var gs: Node = _get_autoload("GameState")
	if gs == null or not gs.has_method(&"from_dict") or not gs.has_method(&"to_dict"):
		return _fail(ERR_UNAVAILABLE, "GameState autoload unavailable.")

	var read_result: Dictionary = _read_and_validate_slot(slot_index)
	var read_err: Error = read_result["error"]
	if read_err != OK:
		return _fail(read_err, String(read_result["error_msg"]))

	var envelope: Dictionary = read_result["envelope"]
	var sanitized_gs: Dictionary = read_result["game_state"]
	if sanitized_gs.is_empty():
		return _fail(ERR_INVALID_DATA, "Sanitized game_state dictionary is empty.")

	var rollback_snapshot: Dictionary = _capture_game_state_dict(gs)
	var has_rollback: bool = not rollback_snapshot.is_empty()

	gs.call(&"from_dict", sanitized_gs)

	var post_hp_var: Variant = gs.get("hp")
	if typeof(post_hp_var) == TYPE_FLOAT and not is_finite(float(post_hp_var)):
		if has_rollback:
			gs.call(&"from_dict", rollback_snapshot)
		return _fail(ERR_INVALID_DATA, "Loaded GameState produced non-finite vitals; rolled back.")

	_normalize_upgrades(gs)
	_sync_autoloads_after_load(gs, envelope)

	last_loaded_slot = slot_index
	last_error = ""
	last_error_code = OK
	return OK


func has_save_slot(slot_index: int = 0) -> bool:
	if not is_valid_slot(slot_index):
		return false
	var abs_path: String = ProjectSettings.globalize_path(get_save_path(slot_index))
	if DirAccess.dir_exists_absolute(abs_path):
		return false
	return FileAccess.file_exists(abs_path)


func delete_save_slot(slot_index: int = 0) -> Error:
	if not is_valid_slot(slot_index):
		return _fail(
			ERR_INVALID_PARAMETER,
			"Invalid save slot index: %d (valid range: 0..%d)." % [slot_index, MAX_SLOTS - 1]
		)

	var dst_path: String = get_save_path(slot_index)
	var dst_abs: String = ProjectSettings.globalize_path(dst_path)
	if DirAccess.dir_exists_absolute(dst_abs):
		return _fail(ERR_FILE_CANT_OPEN, "Save path points to a directory: %s" % dst_path)

	var remove_err: Error = OK
	if FileAccess.file_exists(dst_abs):
		remove_err = DirAccess.remove_absolute(dst_abs)

	_remove_file_if_exists(dst_abs + ".tmp")
	_remove_file_if_exists(dst_abs + ".bak")

	if remove_err != OK:
		return _fail(
			remove_err,
			"Failed to remove save slot %d (err=%d)." % [slot_index, int(remove_err)]
		)

	if last_loaded_slot == slot_index:
		last_loaded_slot = -1
	last_error = ""
	last_error_code = OK
	return OK


func get_slot_metadata(slot_index: int = 0) -> Dictionary:
	if not is_valid_slot(slot_index):
		return {}
	var read_result: Dictionary = _read_and_validate_slot(slot_index)
	var read_err: Error = read_result["error"]
	if read_err != OK:
		return {}
	var meta: Dictionary = read_result["metadata"]
	return meta.duplicate(true)


func list_save_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for idx: int in range(MAX_SLOTS):
		slots.append({
			"slot_index": idx,
			"path": get_save_path(idx),
			"exists": has_save_slot(idx),
			"metadata": get_slot_metadata(idx),
		})
	return slots


# ==============================================================================
# Public API — M4 SCOPE / UI Strictly-Typed Forwarding Aliases & Helpers
# ==============================================================================

func has_save(slot_index: int = 0) -> bool:
	return has_save_slot(slot_index)


func delete_slot(slot_index: int = 0) -> Error:
	return delete_save_slot(slot_index)


func list_slots() -> Array[Dictionary]:
	return list_save_slots()


func save_game(slot_index: int = 0) -> Error:
	return save_slot(slot_index)


func load_game(slot_index: int = 0) -> Error:
	return load_slot(slot_index)


func has_any_save() -> bool:
	for idx: int in range(MAX_SLOTS):
		if has_save_slot(idx):
			return true
	return false


func is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < MAX_SLOTS


func get_last_error() -> String:
	return last_error


# ==============================================================================
# Public API — Persistent 12-Chapter Campaign Progress (`user://campaign_progress.json`)
# ==============================================================================

func save_campaign_progress() -> bool:
	var gs: Node = _get_autoload("GameState")
	if gs == null:
		return false

	var dst_abs: String = ProjectSettings.globalize_path(CAMPAIGN_PROGRESS_PATH)
	if DirAccess.dir_exists_absolute(dst_abs):
		return false

	var parent_dir: String = dst_abs.get_base_dir()
	if not parent_dir.is_empty() and not DirAccess.dir_exists_absolute(parent_dir):
		if DirAccess.make_dir_recursive_absolute(parent_dir) != OK:
			return false

	var override_flag: bool = SchemasScript.safe_bool(gs.get("campaign_all_unlocked_override"), false)
	var unlocked_idx: int = (
		12
		if override_flag
		else clampi(_safe_int_no_overflow(gs.get("unlocked_level_index"), 1), 1, 12)
	)
	var records: Dictionary = _sanitize_campaign_level_records_dict(gs.get("campaign_level_records"))

	var payload: Dictionary = {
		"schema_version": SAVE_VERSION,
		"unlocked_level_index": unlocked_idx,
		"campaign_all_unlocked_override": override_flag,
		"campaign_level_records": records,
	}

	var json_text: String = JSON.stringify(payload, "  ")
	if json_text.is_empty():
		return false

	var utf8_bytes: PackedByteArray = json_text.to_utf8_buffer()
	if utf8_bytes.is_empty() or utf8_bytes.size() > MAX_SAVE_BYTES:
		return false

	var tmp_abs: String = ProjectSettings.globalize_path(CAMPAIGN_PROGRESS_TMP_PATH)
	if DirAccess.dir_exists_absolute(tmp_abs):
		return false
	_remove_file_if_exists(tmp_abs)

	var file: FileAccess = FileAccess.open(tmp_abs, FileAccess.WRITE)
	if file == null:
		return false

	file.store_buffer(utf8_bytes)
	var write_err: Error = file.get_error()
	file.flush()
	file.close()

	if write_err != OK or not FileAccess.file_exists(tmp_abs):
		_remove_file_if_exists(tmp_abs)
		return false

	var verify_file: FileAccess = FileAccess.open(tmp_abs, FileAccess.READ)
	var written_len: int = -1
	if verify_file != null:
		written_len = verify_file.get_length()
		verify_file.close()
	if written_len != utf8_bytes.size():
		_remove_file_if_exists(tmp_abs)
		return false

	var rename_err: Error = DirAccess.rename_absolute(tmp_abs, dst_abs)
	if rename_err != OK:
		_remove_file_if_exists(dst_abs)
		rename_err = DirAccess.rename_absolute(tmp_abs, dst_abs)
		if rename_err != OK:
			_remove_file_if_exists(tmp_abs)
			return false

	return true


func load_campaign_progress() -> Dictionary:
	if not FileAccess.file_exists(CAMPAIGN_PROGRESS_PATH):
		return {}

	var abs_path: String = ProjectSettings.globalize_path(CAMPAIGN_PROGRESS_PATH)
	if DirAccess.dir_exists_absolute(abs_path) or not FileAccess.file_exists(abs_path):
		return {}

	var file: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return {}

	var file_len: int = file.get_length()
	if file_len <= 0 or file_len > MAX_SAVE_BYTES:
		file.close()
		return {}

	var raw_bytes: PackedByteArray = file.get_buffer(file_len)
	var read_err: Error = file.get_error()
	file.close()

	if raw_bytes.size() != file_len or (read_err != OK and read_err != ERR_FILE_EOF):
		return {}

	if raw_bytes.size() >= 3 and raw_bytes[0] == 0xEF and raw_bytes[1] == 0xBB and raw_bytes[2] == 0xBF:
		raw_bytes = raw_bytes.slice(3)
	if raw_bytes.is_empty() or not _is_valid_utf8_no_nul(raw_bytes):
		return {}

	var raw_text: String = raw_bytes.get_string_from_utf8()
	if raw_text.strip_edges().is_empty():
		return {}

	var scan_error: String = _scan_unsafe_json_payload(raw_text, _get_prefilter_regex())
	if not scan_error.is_empty():
		return {}

	var json: JSON = JSON.new()
	if json.parse(raw_text) != OK:
		return {}

	var root_var: Variant = json.data
	if typeof(root_var) != TYPE_DICTIONARY:
		return {}

	var root: Dictionary = root_var
	if root.is_empty():
		return {}

	if root.has("schema_version") and not _is_exact_version_int(root["schema_version"], SAVE_VERSION):
		return {}

	var sanitized_override: bool = SchemasScript.safe_bool(
		root.get("campaign_all_unlocked_override", false),
		false
	)
	var raw_unlocked: Variant = root.get("unlocked_level_index", 1)
	if typeof(raw_unlocked) == TYPE_STRING:
		raw_unlocked = _sanitize_numeric_int_string(raw_unlocked as String)
	var sanitized_unlocked: int = clampi(_safe_int_no_overflow(raw_unlocked, 1), 1, 12)
	if sanitized_override:
		sanitized_unlocked = 12
	var sanitized_records: Dictionary = _sanitize_campaign_level_records_dict(
		root.get("campaign_level_records", {})
	)

	var gs: Node = _get_autoload("GameState")
	if gs != null:
		var cur_unlocked: int = clampi(_safe_int_no_overflow(gs.get("unlocked_level_index"), 1), 1, 12)
		var merged_unlocked: int = clampi(maxi(cur_unlocked, sanitized_unlocked), 1, 12)
		if sanitized_override:
			merged_unlocked = 12
		gs.set("campaign_all_unlocked_override", sanitized_override)
		gs.set("unlocked_level_index", merged_unlocked)

		var merged_records: Dictionary = _sanitize_campaign_level_records_dict(gs.get("campaign_level_records"))
		for lvl_key_var: Variant in sanitized_records.keys():
			var k_str: String = String(lvl_key_var)
			var loaded_rec: Dictionary = sanitized_records[lvl_key_var] as Dictionary
			if merged_records.has(k_str):
				var prev_rec: Dictionary = merged_records[k_str] as Dictionary
				var prev_cleared: bool = SchemasScript.safe_bool(prev_rec.get("cleared", false), false)
				var loaded_cleared: bool = SchemasScript.safe_bool(loaded_rec.get("cleared", false), false)
				var prev_clears: int = maxi(0, _safe_int_no_overflow(prev_rec.get("clears", 0), 0))
				var loaded_clears: int = maxi(0, _safe_int_no_overflow(loaded_rec.get("clears", 0), 0))
				var prev_best: float = maxf(0.0, _safe_finite_float(prev_rec.get("best_time_sec", 0.0), 0.0))
				var loaded_best: float = maxf(0.0, _safe_finite_float(loaded_rec.get("best_time_sec", 0.0), 0.0))
				var best_t: float = prev_best
				if prev_best <= 0.0:
					best_t = loaded_best
				elif loaded_best > 0.0:
					best_t = minf(prev_best, loaded_best)
				merged_records[k_str] = {
					"cleared": prev_cleared or loaded_cleared,
					"best_time_sec": best_t,
					"clears": maxi(prev_clears, loaded_clears),
				}
			else:
				merged_records[k_str] = loaded_rec.duplicate(true)
		gs.set("campaign_level_records", merged_records)

	return {
		"schema_version": SAVE_VERSION,
		"unlocked_level_index": sanitized_unlocked,
		"campaign_all_unlocked_override": sanitized_override,
		"campaign_level_records": sanitized_records.duplicate(true),
	}


# ==============================================================================
# Internal Read, Byte/UTF-8 Validation & Envelope Verification Pipeline
# ==============================================================================

func _get_prefilter_regex() -> RegEx:
	if _prefilter_regex == null:
		var re := RegEx.new()
		if re.compile("(?:[0-9]|\\.)[eE][+-]?[0-9]|[0-9]{300}") == OK:
			_prefilter_regex = re
	return _prefilter_regex


func _read_and_validate_slot(slot_index: int) -> Dictionary:
	if not is_valid_slot(slot_index):
		return _read_error(ERR_INVALID_PARAMETER, "Invalid save slot index: %d." % slot_index)

	var dst_path: String = get_save_path(slot_index)
	var abs_path: String = ProjectSettings.globalize_path(dst_path)

	if DirAccess.dir_exists_absolute(abs_path):
		return _read_error(ERR_FILE_CANT_OPEN, "Save path points to a directory: %s" % dst_path)

	if not FileAccess.file_exists(abs_path):
		return _read_error(ERR_FILE_NOT_FOUND, "Save file not found: %s" % dst_path)

	var file: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		return _read_error(
			open_err if open_err != OK else ERR_FILE_CANT_OPEN,
			"Failed to open save file for reading: %s" % dst_path
		)

	var file_len: int = file.get_length()
	if file_len <= 0:
		file.close()
		return _read_error(ERR_PARSE_ERROR, "Save file is empty: %s" % dst_path)
	if file_len > MAX_SAVE_FILE_BYTES:
		file.close()
		return _read_error(
			ERR_FILE_CORRUPT,
			"Save file exceeds %d byte safety limit (%d bytes)." % [MAX_SAVE_FILE_BYTES, file_len]
		)

	var raw_bytes: PackedByteArray = file.get_buffer(file_len)
	var read_err: Error = file.get_error()
	file.close()

	if raw_bytes.size() != file_len or (read_err != OK and read_err != ERR_FILE_EOF):
		return _read_error(ERR_FILE_CANT_READ, "Short read or I/O error reading save file.")

	# Strip optional UTF-8 BOM (EF BB BF).
	if raw_bytes.size() >= 3 and raw_bytes[0] == 0xEF and raw_bytes[1] == 0xBB and raw_bytes[2] == 0xBF:
		raw_bytes = raw_bytes.slice(3)
	if raw_bytes.is_empty():
		return _read_error(ERR_PARSE_ERROR, "Save file contains only a UTF-8 BOM.")

	# Validate raw bytes BEFORE get_string_from_utf8() to guarantee 0 B stderr and reject NULs.
	if not _is_valid_utf8_no_nul(raw_bytes):
		return _read_error(ERR_PARSE_ERROR, "Save file contains NUL bytes or invalid UTF-8 sequences.")

	var raw_text: String = raw_bytes.get_string_from_utf8()
	if raw_text.strip_edges().is_empty():
		return _read_error(ERR_PARSE_ERROR, "Save file contains only whitespace.")

	# Pre-parse scan: reject unescaped \u0000 escapes and out-of-range JSON numbers.
	var scan_error: String = _scan_unsafe_json_payload(raw_text, _get_prefilter_regex())
	if not scan_error.is_empty():
		return _read_error(ERR_PARSE_ERROR, scan_error)

	var json := JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		return _read_error(
			ERR_PARSE_ERROR,
			"JSON parse error at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		)

	var root_var: Variant = json.data
	if typeof(root_var) != TYPE_DICTIONARY:
		return _read_error(ERR_INVALID_DATA, "Save file root JSON value must be an Object.")

	var root: Dictionary = root_var
	if root.is_empty():
		return _read_error(ERR_INVALID_DATA, "Save file root JSON object is empty.")

	if root.has("format"):
		var fmt_var: Variant = root["format"]
		if typeof(fmt_var) != TYPE_STRING or String(fmt_var) != SAVE_FORMAT_ID:
			return _read_error(ERR_INVALID_DATA, "Save file format identifier mismatch.")

	if not root.has("save_version"):
		return _read_error(ERR_INVALID_DATA, "Save file missing required save_version field.")
	if not _is_exact_version_int(root["save_version"], SAVE_VERSION):
		return _read_error(ERR_INVALID_DATA, "Unsupported or malformed save_version value.")

	if root.has("schema_version"):
		if not _is_exact_version_int(root["schema_version"], SAVE_SCHEMA_VERSION):
			return _read_error(ERR_INVALID_DATA, "Unsupported or malformed root schema_version value.")

	if not root.has("game_state"):
		return _read_error(ERR_INVALID_DATA, "Save file missing required game_state object.")

	var gs_var: Variant = root["game_state"]
	if typeof(gs_var) != TYPE_DICTIONARY:
		return _read_error(ERR_INVALID_DATA, "Save file game_state must be a JSON Object.")

	var gs_dict: Dictionary = gs_var
	if gs_dict.is_empty():
		return _read_error(ERR_INVALID_DATA, "Save file game_state object is empty.")

	if gs_dict.has("schema_version"):
		if not _is_exact_version_int(gs_dict["schema_version"], SAVE_SCHEMA_VERSION):
			return _read_error(ERR_INVALID_DATA, "Unsupported or malformed game_state schema_version.")

	if not _has_canonical_game_state_key(gs_dict):
		return _read_error(
			ERR_INVALID_DATA,
			"Save file game_state contains no recognized canonical GameState keys."
		)

	var sanitized_gs: Dictionary = _sanitize_loaded_game_state(gs_dict)
	var metadata: Dictionary = _extract_validated_metadata(slot_index, root, sanitized_gs)

	return {
		"error": OK,
		"error_msg": "",
		"envelope": root,
		"game_state": sanitized_gs,
		"metadata": metadata,
	}


static func _read_error(code: Error, msg: String) -> Dictionary:
	return {
		"error": code,
		"error_msg": msg,
		"envelope": {},
		"game_state": {},
		"metadata": {},
	}


func _fail(code: Error, msg: String) -> Error:
	last_error_code = code
	last_error = msg
	return code


static func _is_valid_utf8_no_nul(bytes: PackedByteArray) -> bool:
	var n: int = bytes.size()
	if n == 0:
		return true
	if bytes.find(0) != -1:
		return false

	# Fast-skip pure ASCII prefix 8 bytes at a time (0x01..0x7F guaranteed valid UTF-8).
	var i: int = 0
	if n >= 8:
		var aligned: int = n - (n % 8)
		var words: PackedInt64Array = (
			bytes.to_int64_array() if aligned == n else bytes.slice(0, aligned).to_int64_array()
		)
		var word_idx: int = 0
		var word_count: int = words.size()
		while word_idx < word_count:
			if (words[word_idx] & _ASCII_HIGH_BIT_MASK_I64) != 0:
				break
			word_idx += 1
		i = word_idx * 8

	while i < n:
		var b0: int = bytes[i]
		if b0 == 0x00:
			return false
		if b0 <= 0x7F:
			i += 1
		elif b0 >= 0xC2 and b0 <= 0xDF:
			if i + 1 >= n:
				return false
			if (bytes[i + 1] & 0xC0) != 0x80:
				return false
			i += 2
		elif b0 == 0xE0:
			if i + 2 >= n:
				return false
			var b1: int = bytes[i + 1]
			if b1 < 0xA0 or b1 > 0xBF:
				return false
			if (bytes[i + 2] & 0xC0) != 0x80:
				return false
			i += 3
		elif (b0 >= 0xE1 and b0 <= 0xEC) or (b0 >= 0xEE and b0 <= 0xEF):
			if i + 2 >= n:
				return false
			if (bytes[i + 1] & 0xC0) != 0x80 or (bytes[i + 2] & 0xC0) != 0x80:
				return false
			i += 3
		elif b0 == 0xED:
			if i + 2 >= n:
				return false
			var b1_ed: int = bytes[i + 1]
			if b1_ed < 0x80 or b1_ed > 0x9F:
				return false
			if (bytes[i + 2] & 0xC0) != 0x80:
				return false
			i += 3
		elif b0 == 0xF0:
			if i + 3 >= n:
				return false
			var b1_f0: int = bytes[i + 1]
			if b1_f0 < 0x90 or b1_f0 > 0xBF:
				return false
			if (bytes[i + 2] & 0xC0) != 0x80 or (bytes[i + 3] & 0xC0) != 0x80:
				return false
			i += 4
		elif b0 >= 0xF1 and b0 <= 0xF3:
			if i + 3 >= n:
				return false
			if (
				(bytes[i + 1] & 0xC0) != 0x80
				or (bytes[i + 2] & 0xC0) != 0x80
				or (bytes[i + 3] & 0xC0) != 0x80
			):
				return false
			i += 4
		elif b0 == 0xF4:
			if i + 3 >= n:
				return false
			var b1_f4: int = bytes[i + 1]
			if b1_f4 < 0x80 or b1_f4 > 0x8F:
				return false
			if (bytes[i + 2] & 0xC0) != 0x80 or (bytes[i + 3] & 0xC0) != 0x80:
				return false
			i += 4
		else:
			return false
	return true


static func _scan_unsafe_json_payload(raw_text: String, prefilter_re: RegEx = null) -> String:
	# C++ pre-filter: if no \u0000/\U0000, no exponent syntax, and no 300+ digit run exist
	# anywhere in raw_text, no token can trigger the full state-machine rejection checks.
	if (
		prefilter_re != null
		and prefilter_re.is_valid()
		and raw_text.find("\\u0000") == -1
		and raw_text.find("\\U0000") == -1
		and prefilter_re.search(raw_text) == null
	):
		return ""

	var n: int = raw_text.length()
	var in_string: bool = false
	var escaped: bool = false
	var i: int = 0
	while i < n:
		var ch: int = raw_text.unicode_at(i)
		if in_string:
			if escaped:
				escaped = false
			elif ch == 92:  # '\'
				if (
					i + 5 < n
					and (raw_text.unicode_at(i + 1) == 117 or raw_text.unicode_at(i + 1) == 85)
					and raw_text.unicode_at(i + 2) == 48
					and raw_text.unicode_at(i + 3) == 48
					and raw_text.unicode_at(i + 4) == 48
					and raw_text.unicode_at(i + 5) == 48
				):
					return "Save file contains prohibited \\u0000 NUL escape sequence."
				escaped = true
			elif ch == 34:  # '"'
				in_string = false
			i += 1
			continue

		if ch == 34:  # '"'
			in_string = true
			i += 1
			continue

		var is_num_start: bool = false
		if ch >= 48 and ch <= 57:
			is_num_start = true
		elif (ch == 45 or ch == 43) and i + 1 < n:  # '-' or '+'
			var next_ch: int = raw_text.unicode_at(i + 1)
			if next_ch >= 48 and next_ch <= 57:
				is_num_start = true
			elif next_ch == 46 and i + 2 < n:
				var after_dot: int = raw_text.unicode_at(i + 2)
				if after_dot >= 48 and after_dot <= 57:
					is_num_start = true
		elif ch == 46 and i + 1 < n:  # '.'
			var next_after_dot: int = raw_text.unicode_at(i + 1)
			if next_after_dot >= 48 and next_after_dot <= 57:
				is_num_start = true

		if is_num_start:
			var scan_res: Vector2i = _scan_json_number_token(raw_text, i, MAX_SAFE_JSON_EXPONENT)
			if scan_res.y != 0:
				return "Save file contains out-of-range JSON numeric literal."
			i = maxi(i + 1, scan_res.x)
			continue

		i += 1
	return ""


static func _scan_json_number_token(text: String, start: int, max_exp: int) -> Vector2i:
	var n: int = text.length()
	var j: int = start
	if j < n:
		var first_ch: int = text.unicode_at(j)
		if first_ch == 43 or first_ch == 45:  # '+' or '-'
			j += 1

	var raw_int_digits: int = 0
	while j < n:
		var ch: int = text.unicode_at(j)
		if ch >= 48 and ch <= 57:
			raw_int_digits += 1
			j += 1
		else:
			break

	# Handle optional '.' and fractional digits (also covering lenient trailing-dot '1.e99999').
	if j < n and text.unicode_at(j) == 46:  # '.'
		j += 1
		while j < n:
			var f_ch: int = text.unicode_at(j)
			if f_ch >= 48 and f_ch <= 57:
				j += 1
			else:
				break

	# Handle optional exponent [eE][+-]?[0-9]+ (stripping leading zeros in exponent).
	var exp_neg: bool = false
	var raw_exp_digits: int = 0
	var sig_exp_digits: int = 0
	var exp_val: int = 0
	if j < n:
		var e_ch: int = text.unicode_at(j)
		if e_ch == 101 or e_ch == 69:  # 'e' or 'E'
			j += 1
			if j < n:
				var sign_ch: int = text.unicode_at(j)
				if sign_ch == 45:  # '-'
					exp_neg = true
					j += 1
				elif sign_ch == 43:  # '+'
					j += 1
			while j < n:
				var d_ch: int = text.unicode_at(j)
				if d_ch >= 48 and d_ch <= 57:
					raw_exp_digits += 1
					if d_ch != 48 or sig_exp_digits > 0:
						sig_exp_digits += 1
						if exp_val <= max_exp:
							exp_val = exp_val * 10 + (d_ch - 48)
					j += 1
				else:
					break

	var signed_exp: int = -exp_val if exp_neg else exp_val
	var is_unsafe: bool = (
		raw_int_digits > max_exp
		or raw_exp_digits > MAX_SAFE_EXPONENT_RAW_DIGITS
		or sig_exp_digits >= 4
		or exp_val > max_exp
		or (raw_int_digits > 0 and (raw_int_digits - 1 + signed_exp) > max_exp)
	)
	return Vector2i(j, 1 if is_unsafe else 0)


static func _string_has_extreme_float_exponent(s: String) -> bool:
	var trimmed: String = s.strip_edges()
	if trimmed.is_empty():
		return false
	var scan_res: Vector2i = _scan_json_number_token(trimmed, 0, MAX_SAFE_FLOAT_STRING_EXPONENT)
	return scan_res.y != 0


static func _is_all_ascii_digits(s: String) -> bool:
	var n: int = s.length()
	if n <= 0:
		return false
	for i: int in range(n):
		var ch: int = s.unicode_at(i)
		if ch < 48 or ch > 57:
			return false
	return true


static func _sanitize_numeric_int_string(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s.is_empty() or not s.is_valid_int():
		return raw
	var is_neg: bool = false
	var digits: String = s
	if digits.begins_with("-"):
		is_neg = true
		digits = digits.substr(1)
	elif digits.begins_with("+"):
		digits = digits.substr(1)
	if not _is_all_ascii_digits(digits):
		return "0"
	var trimmed: String = digits.lstrip("0")
	if trimmed.is_empty():
		return "0"
	if trimmed.length() > MAX_SAFE_INT_STRING_DIGITS:
		return "0"
	return ("-" + trimmed) if is_neg else trimmed


static func _sanitize_numeric_float_string(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s.is_empty():
		return raw
	if s.is_valid_float() and _string_has_extreme_float_exponent(s):
		return "0.0"
	return raw


static func _safe_unix_timestamp(val: Variant) -> int:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return clampi(val as int, 0, MAX_SAFE_UNIX_TIMESTAMP)
	if t == TYPE_FLOAT:
		var f: float = val
		if not is_finite(f) or f <= 0.0:
			return 0
		if f >= float(MAX_SAFE_UNIX_TIMESTAMP):
			return MAX_SAFE_UNIX_TIMESTAMP
		return int(f)
	if t == TYPE_STRING:
		var s: String = (val as String).strip_edges()
		if s.is_empty():
			return 0
		var is_neg: bool = false
		var digits: String = s
		if digits.begins_with("-"):
			is_neg = true
			digits = digits.substr(1)
		elif digits.begins_with("+"):
			digits = digits.substr(1)
		if digits.is_empty() or not _is_all_ascii_digits(digits):
			return 0
		var trimmed: String = digits.lstrip("0")
		if trimmed.is_empty() or is_neg:
			return 0
		if trimmed.length() > MAX_SAFE_INT_STRING_DIGITS:
			return 0
		var parsed: int = SchemasScript.safe_int(trimmed, 0)
		return clampi(parsed, 0, MAX_SAFE_UNIX_TIMESTAMP)
	return 0


static func _safe_int_no_overflow(val: Variant, fallback: int) -> int:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return val as int
	if t == TYPE_FLOAT:
		var f: float = val
		if is_finite(f) and absf(f) <= 9.0e18:
			return int(f)
		return fallback
	if t == TYPE_STRING:
		var cleaned: String = _sanitize_numeric_int_string(val as String)
		return SchemasScript.safe_int(cleaned, fallback)
	return fallback


static func _safe_finite_float(val: Variant, fallback: float) -> float:
	var t: int = typeof(val)
	if t == TYPE_FLOAT:
		var f: float = val
		return f if is_finite(f) else fallback
	if t == TYPE_INT:
		return float(val)
	if t == TYPE_STRING:
		var s: String = (val as String).strip_edges()
		if s.is_valid_float() and not _string_has_extreme_float_exponent(s):
			var parsed: float = s.to_float()
			if is_finite(parsed):
				return parsed
	return fallback


static func _safe_string_name_array_to_json(val: Variant) -> Array:
	var out: Array = []
	if val is Array:
		for item: Variant in (val as Array):
			var it: int = typeof(item)
			if it == TYPE_STRING or it == TYPE_STRING_NAME:
				out.append(String(item))
	return out


static func _is_exact_version_int(val: Variant, expected: int) -> bool:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return (val as int) == expected
	if t == TYPE_FLOAT:
		var f: float = val
		return is_finite(f) and f == floor(f) and is_equal_approx(f, float(expected))
	return false


static func _has_canonical_game_state_key(gs_dict: Dictionary) -> bool:
	for key_var: Variant in gs_dict.keys():
		if typeof(key_var) == TYPE_STRING and _CANONICAL_GAME_STATE_KEYS.has(key_var):
			return true
	return false


static func _normalize_game_mode_string(raw_val: Variant, fallback_is_freeroam: bool) -> String:
	var t: int = typeof(raw_val)
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var norm: String = String(raw_val).strip_edges().to_lower()
		if norm == "open_world":
			return "open_world"
		if norm == "campaign":
			return "campaign"
	return "open_world" if fallback_is_freeroam else "campaign"


static func _sanitize_checkpoint_id_string(raw_val: Variant) -> String:
	var t: int = typeof(raw_val)
	if t != TYPE_STRING and t != TYPE_STRING_NAME:
		return ""
	var s: String = String(raw_val).strip_edges()
	if s.is_empty():
		return ""
	var cleaned: String = ""
	for i: int in range(s.length()):
		if cleaned.length() >= 64:
			break
		var code: int = s.unicode_at(i)
		if code >= 32 and code != 127:
			cleaned += char(code)
	return cleaned.strip_edges()


static func _sanitize_campaign_level_records_dict(raw_val: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_val is Dictionary):
		return out
	var src: Dictionary = raw_val as Dictionary
	for k_var: Variant in src.keys():
		var kt: int = typeof(k_var)
		if kt != TYPE_STRING and kt != TYPE_STRING_NAME:
			continue
		var clean_key: String = String(k_var).strip_edges().to_upper()
		if not _CANONICAL_CAMPAIGN_LEVEL_IDS.has(clean_key):
			continue
		if out.size() >= 12 and not out.has(clean_key):
			break
		var entry_var: Variant = src[k_var]
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		var cleared_val: bool = SchemasScript.safe_bool(entry.get("cleared", false), false)
		var best_time_val: float = maxf(0.0, _safe_finite_float(entry.get("best_time_sec", 0.0), 0.0))
		var clears_val: int = maxi(0, _safe_int_no_overflow(entry.get("clears", 0), 0))
		out[clean_key] = {
			"cleared": cleared_val,
			"best_time_sec": best_time_val,
			"clears": clears_val,
		}
	return out


# ==============================================================================
# Cycle-Safe GameState Capture & Pre-Save / Post-Parse Sanitization
# ==============================================================================

static func _capture_game_state_dict(gs: Node, out_nodes_used: Array[int] = []) -> Dictionary:
	if gs == null:
		return {}

	var ammo_json: Dictionary = {}
	var raw_ammo: Variant = gs.get("weapon_ammo")
	if raw_ammo is Dictionary:
		var ammo_dict: Dictionary = raw_ammo
		for wid_variant: Variant in ammo_dict.keys():
			var wt: int = typeof(wid_variant)
			if wt != TYPE_STRING and wt != TYPE_STRING_NAME:
				continue
			var wid_str: String = String(wid_variant)
			if wid_str.is_empty():
				continue
			var entry_var: Variant = ammo_dict[wid_variant]
			if entry_var is Dictionary:
				var entry: Dictionary = entry_var
				ammo_json[wid_str] = {
					"mag": _safe_int_no_overflow(entry.get("mag", 0), 0),
					"reserve": _safe_int_no_overflow(entry.get("reserve", 0), 0),
				}

	var pos_arr: Array = [0.0, 0.0, 0.0]
	var pos_var: Variant = gs.get("player_position")
	if pos_var is Vector3:
		var v3: Vector3 = pos_var
		pos_arr = [
			v3.x if is_finite(v3.x) else 0.0,
			v3.y if is_finite(v3.y) else 0.0,
			v3.z if is_finite(v3.z) else 0.0,
		]
	elif pos_var is Array and (pos_var as Array).size() >= 3:
		var pa: Array = pos_var
		pos_arr = [
			_safe_finite_float(pa[0], 0.0),
			_safe_finite_float(pa[1], 0.0),
			_safe_finite_float(pa[2], 0.0),
		]

	var b_upg: Array[int] = [MAX_JSON_SANITIZE_NODES]
	var raw_upgrades: Variant = gs.get("upgrades")
	var safe_upgrades_var: Variant = (
		_sanitize_for_json_inner(raw_upgrades, 0, [], b_upg)
		if raw_upgrades is Dictionary
		else {}
	)
	var safe_upgrades: Dictionary = safe_upgrades_var if typeof(safe_upgrades_var) == TYPE_DICTIONARY else {}

	var b_flags: Array[int] = [MAX_JSON_SANITIZE_NODES]
	var raw_flags: Variant = gs.get("mission_flags")
	var safe_flags_var: Variant = (
		_sanitize_for_json_inner(raw_flags, 0, [], b_flags)
		if raw_flags is Dictionary
		else {}
	)
	var safe_flags: Dictionary = safe_flags_var if typeof(safe_flags_var) == TYPE_DICTIONARY else {}

	var b_rec: Array[int] = [MAX_JSON_SANITIZE_NODES]
	var raw_records: Variant = gs.get("side_activity_records")
	var safe_records_var: Variant = (
		_sanitize_for_json_inner(raw_records, 0, [], b_rec)
		if raw_records is Dictionary
		else {}
	)
	var safe_records: Dictionary = safe_records_var if typeof(safe_records_var) == TYPE_DICTIONARY else {}

	if not out_nodes_used.is_empty():
		out_nodes_used[0] = (3 * MAX_JSON_SANITIZE_NODES) - (b_upg[0] + b_flags[0] + b_rec[0])

	var is_fr_val: bool = SchemasScript.safe_bool(gs.get("is_freeroam"), false)
	var gm_str: String = _normalize_game_mode_string(gs.get("game_mode"), is_fr_val)
	var camp_lvl_idx: int = clampi(_safe_int_no_overflow(gs.get("campaign_level_index"), 1), 1, 12)
	var unlocked_lvl_idx: int = clampi(_safe_int_no_overflow(gs.get("unlocked_level_index"), 1), 1, 12)
	var camp_cp_str: String = _sanitize_checkpoint_id_string(gs.get("campaign_checkpoint_id"))
	var safe_camp_records: Dictionary = _sanitize_campaign_level_records_dict(gs.get("campaign_level_records"))

	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"hp": _safe_finite_float(gs.get("hp"), 0.0),
		"max_hp": _safe_finite_float(gs.get("max_hp"), 100.0),
		"armor": _safe_finite_float(gs.get("armor"), 0.0),
		"max_armor": _safe_finite_float(gs.get("max_armor"), 100.0),
		"cyber_ram": _safe_finite_float(gs.get("cyber_ram"), 0.0),
		"max_cyber_ram": _safe_finite_float(gs.get("max_cyber_ram"), 8.0),
		"cyber_ram_regen_per_sec": _safe_finite_float(gs.get("cyber_ram_regen_per_sec"), 0.85),
		"is_hack_mode_active": SchemasScript.safe_bool(gs.get("is_hack_mode_active"), false),
		"heat_score": _safe_finite_float(gs.get("heat_score"), 0.0),
		"heat_stars": _safe_int_no_overflow(gs.get("heat_stars"), 0),
		"panopticon_lock_progress": _safe_finite_float(gs.get("panopticon_lock_progress"), 0.0),
		"is_in_steam_tunnels": SchemasScript.safe_bool(gs.get("is_in_steam_tunnels"), false),
		"is_in_cryo_fog": SchemasScript.safe_bool(gs.get("is_in_cryo_fog"), false),
		"grit_tokens": _safe_int_no_overflow(gs.get("grit_tokens"), 0),
		"grit_skill_points": _safe_int_no_overflow(gs.get("grit_skill_points"), 0),
		"active_weapon_id": String(SchemasScript.safe_string_name(gs.get("active_weapon_id"), &"", true)),
		"unlocked_weapons": _safe_string_name_array_to_json(gs.get("unlocked_weapons")),
		"weapon_ammo": ammo_json,
		"active_quickhack_id": String(SchemasScript.safe_string_name(gs.get("active_quickhack_id"), &"", true)),
		"unlocked_quickhacks": _safe_string_name_array_to_json(gs.get("unlocked_quickhacks")),
		"active_grenade_id": String(SchemasScript.safe_string_name(gs.get("active_grenade_id"), &"", true)),
		"grenade_count": _safe_int_no_overflow(gs.get("grenade_count"), 0),
		"max_grenade_count": _safe_int_no_overflow(gs.get("max_grenade_count"), 4),
		"unlocked_vehicles": _safe_string_name_array_to_json(gs.get("unlocked_vehicles")),
		"upgrades": safe_upgrades,
		"is_freeroam": is_fr_val,
		"game_mode": gm_str,
		"campaign_level_index": camp_lvl_idx,
		"unlocked_level_index": unlocked_lvl_idx,
		"campaign_checkpoint_id": camp_cp_str,
		"campaign_level_records": safe_camp_records,
		"current_mission_id": String(SchemasScript.safe_string_name(gs.get("current_mission_id"), &"", true)),
		"current_objective_index": _safe_int_no_overflow(gs.get("current_objective_index"), 0),
		"completed_missions": _safe_string_name_array_to_json(gs.get("completed_missions")),
		"mission_flags": safe_flags,
		"collected_audio_logs": _safe_string_name_array_to_json(gs.get("collected_audio_logs")),
		"ending_choice": String(SchemasScript.safe_string_name(gs.get("ending_choice"), &"", true)),
		"side_activity_records": safe_records,
		"enemies_eliminated_total": _safe_int_no_overflow(gs.get("enemies_eliminated_total"), 0),
		"graphics_preset": String(SchemasScript.safe_string_name(gs.get("graphics_preset"), &"", true)),
		"weather_state": String(SchemasScript.safe_string_name(gs.get("weather_state"), &"", true)),
		"rain_wetness": _safe_finite_float(gs.get("rain_wetness"), 0.65),
		"active_vehicle_id": String(SchemasScript.safe_string_name(gs.get("active_vehicle_id"), &"", true)),
		"is_in_vehicle": SchemasScript.safe_bool(gs.get("is_in_vehicle"), false),
		"vehicle_third_person_camera": SchemasScript.safe_bool(gs.get("vehicle_third_person_camera"), false),
		"player_position": pos_arr,
		"player_rotation_y": _safe_finite_float(gs.get("player_rotation_y"), 0.0),
		"active_radio_station": SchemasScript.safe_str(gs.get("active_radio_station"), ""),
		"radio_enabled": SchemasScript.safe_bool(gs.get("radio_enabled"), false),
		"advisor_cues_seen": _safe_string_name_array_to_json(gs.get("advisor_cues_seen")),
		"play_time_sec": _safe_finite_float(gs.get("play_time_sec"), 0.0),
	}


static func _sanitize_for_json(
	val: Variant,
	depth: int = 0,
	ancestors: Array = [],
	budget: Array[int] = []
) -> Variant:
	var active_ancestors: Array = ancestors if not ancestors.is_empty() else []
	var active_budget: Array[int] = budget if not budget.is_empty() else ([MAX_JSON_SANITIZE_NODES] as Array[int])
	return _sanitize_for_json_inner(val, depth, active_ancestors, active_budget)


static func _sanitize_for_json_inner(
	val: Variant,
	depth: int,
	ancestors: Array,
	budget: Array[int]
) -> Variant:
	if depth > MAX_JSON_SANITIZE_DEPTH or budget[0] <= 0:
		return null
	budget[0] -= 1

	var t: int = typeof(val)
	if t == TYPE_DICTIONARY:
		for anc: Variant in ancestors:
			if is_same(anc, val):
				return null
		var src_dict: Dictionary = val
		ancestors.append(src_dict)
		var out_dict: Dictionary = {}
		for k_var: Variant in src_dict.keys():
			if budget[0] <= 0:
				break
			var kt: int = typeof(k_var)
			var key_str: String
			if kt == TYPE_STRING:
				key_str = k_var as String
			elif kt == TYPE_STRING_NAME:
				key_str = String(k_var)
			elif kt == TYPE_INT:
				key_str = str(k_var as int)
			elif kt == TYPE_FLOAT:
				var kf: float = k_var
				key_str = str(kf) if is_finite(kf) else "0.0"
			elif kt == TYPE_BOOL:
				key_str = str(k_var as bool)
			else:
				continue
			var raw_v: Variant = src_dict[k_var]
			var vt: int = typeof(raw_v)
			if vt == TYPE_OBJECT or vt == TYPE_CALLABLE or vt == TYPE_SIGNAL or vt == TYPE_RID:
				continue
			out_dict[key_str] = _sanitize_for_json_inner(raw_v, depth + 1, ancestors, budget)
		ancestors.pop_back()
		return out_dict

	match t:
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return val
		TYPE_STRING_NAME:
			return String(val)
		TYPE_FLOAT:
			var f: float = val
			return f if is_finite(f) else 0.0
		TYPE_ARRAY:
			for anc: Variant in ancestors:
				if is_same(anc, val):
					return null
			var src_arr: Array = val
			ancestors.append(src_arr)
			var out_arr: Array = []
			for item: Variant in src_arr:
				if budget[0] <= 0:
					break
				var it: int = typeof(item)
				if it == TYPE_OBJECT or it == TYPE_CALLABLE or it == TYPE_SIGNAL or it == TYPE_RID:
					continue
				out_arr.append(_sanitize_for_json_inner(item, depth + 1, ancestors, budget))
			ancestors.pop_back()
			return out_arr
		TYPE_VECTOR2:
			var v2: Vector2 = val
			return [
				v2.x if is_finite(v2.x) else 0.0,
				v2.y if is_finite(v2.y) else 0.0,
			]
		TYPE_VECTOR3:
			var v3: Vector3 = val
			return [
				v3.x if is_finite(v3.x) else 0.0,
				v3.y if is_finite(v3.y) else 0.0,
				v3.z if is_finite(v3.z) else 0.0,
			]
		TYPE_VECTOR2I:
			var v2i: Vector2i = val
			return [v2i.x, v2i.y]
		TYPE_VECTOR3I:
			var v3i: Vector3i = val
			return [v3i.x, v3i.y, v3i.z]
		TYPE_COLOR:
			var c: Color = val
			return [
				c.r if is_finite(c.r) else 0.0,
				c.g if is_finite(c.g) else 0.0,
				c.b if is_finite(c.b) else 0.0,
				c.a if is_finite(c.a) else 1.0,
			]
		TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			var out_packed: Array = []
			for item: Variant in val:
				if budget[0] <= 0:
					break
				out_packed.append(_sanitize_for_json_inner(item, depth + 1, ancestors, budget))
			return out_packed
		_:
			return null


static func _sanitize_loaded_value(val: Variant, depth: int) -> Variant:
	if depth > MAX_JSON_SANITIZE_DEPTH:
		return null

	var t: int = typeof(val)
	match t:
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return val
		TYPE_FLOAT:
			var f: float = val
			return f if is_finite(f) else 0.0
		TYPE_DICTIONARY:
			var src_dict: Dictionary = val
			var out_dict: Dictionary = {}
			for k_var: Variant in src_dict.keys():
				if typeof(k_var) == TYPE_STRING:
					out_dict[k_var] = _sanitize_loaded_value(src_dict[k_var], depth + 1)
			return out_dict
		TYPE_ARRAY:
			var src_arr: Array = val
			var out_arr: Array = []
			for item: Variant in src_arr:
				out_arr.append(_sanitize_loaded_value(item, depth + 1))
			return out_arr
		_:
			return null


static func _sanitize_loaded_game_state(gs_dict: Dictionary) -> Dictionary:
	var sanitized_var: Variant = _sanitize_loaded_value(gs_dict, 0)
	if typeof(sanitized_var) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = sanitized_var

	for fkey: String in _NUMERIC_FLOAT_GAME_STATE_KEYS.keys():
		if out.has(fkey) and typeof(out[fkey]) == TYPE_STRING:
			out[fkey] = _sanitize_numeric_float_string(out[fkey] as String)

	for ikey: String in _NUMERIC_INT_GAME_STATE_KEYS.keys():
		if out.has(ikey) and typeof(out[ikey]) == TYPE_STRING:
			out[ikey] = _sanitize_numeric_int_string(out[ikey] as String)

	if out.has("player_position") and out["player_position"] is Array:
		var pos_arr: Array = out["player_position"]
		for idx: int in range(pos_arr.size()):
			if typeof(pos_arr[idx]) == TYPE_STRING:
				pos_arr[idx] = _sanitize_numeric_float_string(pos_arr[idx] as String)

	if out.has("weapon_ammo") and out["weapon_ammo"] is Dictionary:
		var ammo_dict: Dictionary = out["weapon_ammo"]
		for wid_key: Variant in ammo_dict.keys():
			if ammo_dict[wid_key] is Dictionary:
				var entry: Dictionary = ammo_dict[wid_key]
				if entry.has("mag") and typeof(entry["mag"]) == TYPE_STRING:
					entry["mag"] = _sanitize_numeric_int_string(entry["mag"] as String)
				if entry.has("reserve") and typeof(entry["reserve"]) == TYPE_STRING:
					entry["reserve"] = _sanitize_numeric_int_string(entry["reserve"] as String)

	if out.has("upgrades") and out["upgrades"] is Dictionary:
		var upg_dict: Dictionary = out["upgrades"]
		for ukey: String in _UPGRADE_INT_KEYS.keys():
			if upg_dict.has(ukey) and typeof(upg_dict[ukey]) == TYPE_STRING:
				upg_dict[ukey] = _sanitize_numeric_int_string(upg_dict[ukey] as String)

	var is_fr_loaded: bool = SchemasScript.safe_bool(out.get("is_freeroam", false), false)
	if out.has("game_mode"):
		var gm_norm: String = _normalize_game_mode_string(out.get("game_mode", ""), is_fr_loaded)
		out["game_mode"] = gm_norm
		out["is_freeroam"] = (gm_norm == "open_world")
	else:
		out["game_mode"] = "open_world" if is_fr_loaded else "campaign"

	out["campaign_level_index"] = clampi(_safe_int_no_overflow(out.get("campaign_level_index", 1), 1), 1, 12)
	if out.has("unlocked_level_index"):
		out["unlocked_level_index"] = clampi(_safe_int_no_overflow(out.get("unlocked_level_index", 1), 1), 1, 12)
	else:
		out["unlocked_level_index"] = 1
	out["campaign_checkpoint_id"] = _sanitize_checkpoint_id_string(out.get("campaign_checkpoint_id", ""))
	out["campaign_level_records"] = _sanitize_campaign_level_records_dict(out.get("campaign_level_records", {}))

	return out


# ==============================================================================
# Metadata Construction, Upgrade Normalization & Post-Load Cross-Autoload Sync
# ==============================================================================

func _resolve_save_graphics_preset(gs: Node, raw_state: Dictionary) -> StringName:
	var gs_preset: StringName = SchemasScript.safe_string_name(
		gs.get("graphics_preset"),
		SchemasScript.safe_string_name(raw_state.get("graphics_preset", ""), &"")
	)
	if gs_preset != &"" and SchemasScript.ALL_GRAPHICS_PRESETS.has(gs_preset):
		return gs_preset

	var gpm: Node = _get_autoload("GraphicsPresetManager")
	if gpm != null and gpm.has_method(&"get_preset_name"):
		var gpm_preset: StringName = SchemasScript.safe_string_name(gpm.call(&"get_preset_name"), &"")
		if gpm_preset != &"" and SchemasScript.ALL_GRAPHICS_PRESETS.has(gpm_preset):
			return gpm_preset

	return SchemasScript.PRESET_RTX_ULTRA


static func _build_metadata(
	slot_index: int,
	saved_at_utc: String,
	saved_at_unix: int,
	resolved_preset: StringName,
	state_dict: Dictionary
) -> Dictionary:
	var completed_var: Variant = state_dict.get("completed_missions", [])
	var completed_count: int = (completed_var as Array).size() if completed_var is Array else 0
	var logs_var: Variant = state_dict.get("collected_audio_logs", [])
	var logs_count: int = (logs_var as Array).size() if logs_var is Array else 0
	var heat_score_val: float = clampf(
		SchemasScript.safe_float(state_dict.get("heat_score", 0.0), 0.0),
		0.0,
		SchemasScript.HEAT_MAX_SCORE
	)
	var heat_stars_val: int = SchemasScript.heat_score_to_stars(heat_score_val)
	var is_fr_meta: bool = SchemasScript.safe_bool(state_dict.get("is_freeroam", false), false)
	var gm_meta: String = _normalize_game_mode_string(state_dict.get("game_mode", ""), is_fr_meta)
	var camp_lvl_meta: int = clampi(_safe_int_no_overflow(state_dict.get("campaign_level_index", 1), 1), 1, 12)
	var unlocked_lvl_meta: int = clampi(_safe_int_no_overflow(state_dict.get("unlocked_level_index", 1), 1), 1, 12)

	return {
		"valid": true,
		"slot_index": slot_index,
		"save_version": SAVE_VERSION,
		"schema_version": SAVE_SCHEMA_VERSION,
		"saved_at_utc": saved_at_utc,
		"saved_at_unix": saved_at_unix,
		"is_freeroam": is_fr_meta,
		"game_mode": gm_meta,
		"campaign_level_index": camp_lvl_meta,
		"unlocked_level_index": unlocked_lvl_meta,
		"current_mission_id": SchemasScript.safe_str(state_dict.get("current_mission_id", ""), ""),
		"current_objective_index": maxi(0, SchemasScript.safe_int(state_dict.get("current_objective_index", 0), 0)),
		"completed_missions_count": completed_count,
		"ending_choice": SchemasScript.safe_str(state_dict.get("ending_choice", ""), ""),
		"heat_stars": heat_stars_val,
		"heat_score": heat_score_val,
		"grit_tokens": maxi(0, SchemasScript.safe_int(state_dict.get("grit_tokens", 0), 0)),
		"audio_logs_count": logs_count,
		"graphics_preset": String(resolved_preset),
		"play_time_sec": maxf(0.0, SchemasScript.safe_float(state_dict.get("play_time_sec", 0.0), 0.0)),
	}


static func _extract_validated_metadata(
	slot_index: int,
	envelope: Dictionary,
	sanitized_gs: Dictionary
) -> Dictionary:
	var preset_sn: StringName = SchemasScript.safe_string_name(
		sanitized_gs.get("graphics_preset", ""),
		SchemasScript.safe_string_name(envelope.get("graphics_preset", ""), SchemasScript.PRESET_RTX_ULTRA)
	)
	if not SchemasScript.ALL_GRAPHICS_PRESETS.has(preset_sn):
		preset_sn = SchemasScript.PRESET_RTX_ULTRA

	var env_utc: String = SchemasScript.safe_str(envelope.get("saved_at_utc", ""), "")
	var env_unix: int = _safe_unix_timestamp(envelope.get("saved_at_unix", 0))
	var synthesized: Dictionary = _build_metadata(slot_index, env_utc, env_unix, preset_sn, sanitized_gs)

	var raw_meta_var: Variant = envelope.get("metadata", null)
	if raw_meta_var is Dictionary:
		var raw_meta: Dictionary = raw_meta_var
		if env_utc.is_empty():
			synthesized["saved_at_utc"] = SchemasScript.safe_str(raw_meta.get("saved_at_utc", ""), "")
		if env_unix == 0:
			synthesized["saved_at_unix"] = _safe_unix_timestamp(raw_meta.get("saved_at_unix", 0))

	return synthesized


func _normalize_upgrades(gs: Node) -> void:
	var raw_upgrades: Variant = gs.get("upgrades")
	var normalized: Dictionary = raw_upgrades.duplicate(true) if raw_upgrades is Dictionary else {}

	var bool_defaults: Dictionary = {
		"snowplow_ram": false,
		"ln2_nitrous": false,
		"faraday_plating": false,
	}
	for bkey: String in bool_defaults.keys():
		var default_bool: bool = bool_defaults[bkey]
		normalized[bkey] = SchemasScript.safe_bool(normalized.get(bkey, default_bool), default_bool)

	var int_defaults: Dictionary = {
		"ram_capacitor_tier": 0,
		"weapon_overclock_tier": 0,
	}
	for ikey: String in int_defaults.keys():
		var default_int: int = int_defaults[ikey]
		normalized[ikey] = maxi(0, _safe_int_no_overflow(normalized.get(ikey, default_int), default_int))

	gs.set("upgrades", normalized)


func _sync_autoloads_after_load(gs: Node, envelope: Dictionary) -> void:
	var expected_cues: Array[StringName] = []
	var raw_cues: Variant = gs.get("advisor_cues_seen")
	if raw_cues is Array:
		for cue_item: Variant in raw_cues:
			if cue_item is StringName:
				expected_cues.append(cue_item)
			elif cue_item is String and not (cue_item as String).is_empty():
				expected_cues.append(StringName(cue_item))

	var expected_heat_score: float = SchemasScript.safe_float(gs.get("heat_score"), 0.0)
	var expected_heat_stars: int = SchemasScript.safe_int(gs.get("heat_stars"), 0)
	var expected_panopticon: float = SchemasScript.safe_float(gs.get("panopticon_lock_progress"), 0.0)
	var expected_preset: StringName = SchemasScript.safe_string_name(gs.get("graphics_preset"), &"")
	var expected_is_freeroam: bool = SchemasScript.safe_bool(gs.get("is_freeroam"), false)
	var expected_game_mode: StringName = StringName(
		_normalize_game_mode_string(gs.get("game_mode"), expected_is_freeroam)
	)
	var expected_campaign_level: int = clampi(_safe_int_no_overflow(gs.get("campaign_level_index"), 1), 1, 12)
	var expected_unlocked_level: int = clampi(_safe_int_no_overflow(gs.get("unlocked_level_index"), 1), 1, 12)
	var expected_checkpoint_id: StringName = StringName(_sanitize_checkpoint_id_string(gs.get("campaign_checkpoint_id")))
	var expected_mission_id: StringName = SchemasScript.safe_string_name(gs.get("current_mission_id"), &"", true)
	var expected_obj_index: int = maxi(0, SchemasScript.safe_int(gs.get("current_objective_index"), 0))

	if not SchemasScript.ALL_GRAPHICS_PRESETS.has(expected_preset):
		var env_preset: StringName = SchemasScript.safe_string_name(envelope.get("graphics_preset", ""), &"")
		if SchemasScript.ALL_GRAPHICS_PRESETS.has(env_preset):
			expected_preset = env_preset
		else:
			expected_preset = SchemasScript.PRESET_RTX_ULTRA

	# 1. Pre-sync and proactively suppress ProfessorWittAdvisor without wiping advisor_cues_seen.
	var witt: Node = _get_autoload("ProfessorWittAdvisor")
	if witt != null:
		if _has_property(witt, &"_was_freeroam"):
			witt.set("_was_freeroam", expected_is_freeroam)
		if _has_property(witt, &"_cue_queue"):
			var q_var: Variant = witt.get("_cue_queue")
			if q_var is Array:
				(q_var as Array).clear()
		if _has_property(witt, &"_dequeue_delay_sec"):
			witt.set(&"_dequeue_delay_sec", 0.0)
		var witt_has_active_cue: bool = false
		if witt.has_method(&"is_cue_active"):
			witt_has_active_cue = bool(witt.call(&"is_cue_active"))
		elif _has_property(witt, &"_active_cue_id"):
			var active_before: Variant = witt.get("_active_cue_id")
			witt_has_active_cue = (active_before is StringName and (active_before as StringName) != &"")
		if witt_has_active_cue and witt.has_method(&"dismiss_current_cue"):
			witt.call(&"dismiss_current_cue")
		if _has_property(witt, &"_cooldown_remaining"):
			var cd_var: Variant = witt.get("_cooldown_remaining")
			if cd_var is Dictionary:
				var cd_dict: Dictionary = cd_var
				cd_dict[&"witt_heat_high"] = 60.0
				cd_dict[&"witt_low_hp"] = 60.0
				cd_dict[&"witt_freeroam_welcome"] = 60.0

	# 2. Sync GraphicsPresetManager (0 B stderr headless; emits graphics_preset_changed).
	var gpm: Node = _get_autoload("GraphicsPresetManager")
	var preset_emitted_by_gpm: bool = false
	if gpm != null and gpm.has_method(&"apply_preset_by_name"):
		gpm.call(&"apply_preset_by_name", expected_preset)
		preset_emitted_by_gpm = true

	# 3. Pre-sync AudioSynthesizer heat tier (suppresses escalation SFX) & sync CampusDirector.
	var audio: Node = _get_autoload("AudioSynthesizer")
	if audio != null and audio.has_method(&"set_heat_intensity"):
		audio.call(&"set_heat_intensity", expected_heat_stars)

	var cd: Node = _get_autoload("CampusDirector")
	if cd != null:
		if cd.has_method(&"set_heat_score"):
			cd.call(&"set_heat_score", expected_heat_score)
		elif expected_heat_score <= 0.0 and cd.has_method(&"clear_heat"):
			cd.call(&"clear_heat")
		if cd.has_method(&"set_panopticon_lock"):
			cd.call(&"set_panopticon_lock", false, expected_panopticon)
		var flags_var: Variant = gs.get("mission_flags")
		if flags_var is Dictionary and (flags_var as Dictionary).has("curse_disabled"):
			var curse_flag: bool = SchemasScript.safe_bool(
				(flags_var as Dictionary).get("curse_disabled", false),
				false
			)
			if cd.has_method(&"set_curse_disabled"):
				cd.call(&"set_curse_disabled", curse_flag)
			elif _has_property(cd, &"curse_disabled"):
				cd.set("curse_disabled", curse_flag)
		elif _has_property(cd, &"curse_disabled"):
			cd.set("curse_disabled", false)
		# Hold passive 120 Hz physics-tick heat decay briefly so the immediate post-load
		# settle frame preserves exact restored heat_score and does not trigger spurious alerts.
		if _has_property(cd, &"_decay_hold_timer"):
			cd.set("_decay_hold_timer", POST_LOAD_HEAT_DECAY_HOLD_SEC)
		if _has_property(cd, &"_last_external_panopticon_heat_sec") and _has_property(cd, &"_sim_clock_sec"):
			cd.set("_last_external_panopticon_heat_sec", cd.get("_sim_clock_sec"))

	# 4. Sync MissionManager safely (NEVER call start_mission/start_freeroam/reset_campaign/complete_mission).
	var mm: Node = _get_autoload("MissionManager")
	var mm_synced: bool = false
	if mm != null:
		if mm.has_method(&"stop_side_activity"):
			mm.call(&"stop_side_activity")
		for sync_method: StringName in [
			&"sync_from_game_state",
			&"restore_from_game_state",
			&"refresh_from_game_state",
		]:
			if mm.has_method(sync_method):
				mm.call(sync_method)
				mm_synced = true
				break
	if mm_synced:
		expected_mission_id = SchemasScript.safe_string_name(gs.get("current_mission_id"), &"", true)
		expected_obj_index = maxi(0, SchemasScript.safe_int(gs.get("current_objective_index"), 0))

	# 5. Emit UI-refresh EventBus signals only (never narrative/combat trigger signals).
	var bus: Node = _get_autoload("EventBus")
	if bus != null:
		if bus.has_signal(&"player_health_changed"):
			bus.emit_signal(
				&"player_health_changed",
				SchemasScript.safe_float(gs.get("hp"), 100.0),
				SchemasScript.safe_float(gs.get("max_hp"), 100.0),
				SchemasScript.safe_float(gs.get("armor"), 50.0)
			)
		if bus.has_signal(&"cyber_ram_changed"):
			bus.emit_signal(
				&"cyber_ram_changed",
				SchemasScript.safe_float(gs.get("cyber_ram"), 8.0),
				SchemasScript.safe_float(gs.get("max_cyber_ram"), 8.0)
			)
		if bus.has_signal(&"grit_tokens_changed"):
			bus.emit_signal(
				&"grit_tokens_changed",
				SchemasScript.safe_int(gs.get("grit_tokens"), 0),
				0
			)
		if bus.has_signal(&"weather_state_changed"):
			bus.emit_signal(
				&"weather_state_changed",
				SchemasScript.safe_string_name(gs.get("weather_state"), SchemasScript.WEATHER_LIGHT_RAIN),
				SchemasScript.safe_float(gs.get("rain_wetness"), 0.65)
			)
		if bus.has_signal(&"vehicle_camera_mode_changed"):
			bus.emit_signal(
				&"vehicle_camera_mode_changed",
				SchemasScript.safe_bool(gs.get("vehicle_third_person_camera"), false)
			)
		if not preset_emitted_by_gpm and bus.has_signal(&"graphics_preset_changed"):
			bus.emit_signal(&"graphics_preset_changed", expected_preset)

	# 6. Final post-load integrity invariant restore against synchronous listener side-effects.
	var restored_cues: Array[StringName] = []
	restored_cues.assign(expected_cues)
	gs.set("advisor_cues_seen", restored_cues)
	gs.set("heat_score", expected_heat_score)
	gs.set("heat_stars", expected_heat_stars)
	gs.set("panopticon_lock_progress", expected_panopticon)
	gs.set("graphics_preset", expected_preset)
	gs.set("is_freeroam", expected_is_freeroam)
	gs.set("game_mode", expected_game_mode)
	gs.set("campaign_level_index", expected_campaign_level)
	gs.set("unlocked_level_index", expected_unlocked_level)
	gs.set("campaign_checkpoint_id", expected_checkpoint_id)
	gs.set("current_mission_id", expected_mission_id)
	gs.set("current_objective_index", expected_obj_index)

	if witt != null:
		if _has_property(witt, &"_was_freeroam"):
			witt.set("_was_freeroam", expected_is_freeroam)
		var cue_fired_during_load: bool = false
		if _has_property(witt, &"_cue_queue"):
			var q_after: Variant = witt.get("_cue_queue")
			if q_after is Array and not (q_after as Array).is_empty():
				(q_after as Array).clear()
				cue_fired_during_load = true
		if _has_property(witt, &"_dequeue_delay_sec"):
			witt.set(&"_dequeue_delay_sec", 0.0)
		if _has_property(witt, &"_active_cue_id"):
			var active_cue: Variant = witt.get("_active_cue_id")
			if active_cue is StringName and (active_cue as StringName) != &"":
				cue_fired_during_load = true
		if cue_fired_during_load and witt.has_method(&"dismiss_current_cue"):
			witt.call(&"dismiss_current_cue")
		if witt.has_method(&"reset_cooldowns"):
			witt.call(&"reset_cooldowns")


# ==============================================================================
# Low-Level Utilities
# ==============================================================================

func _get_autoload(node_name: String) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + node_name)


static func _has_property(obj: Object, prop_name: StringName) -> bool:
	if obj == null:
		return false
	var target: String = String(prop_name)
	for prop_info: Dictionary in obj.get_property_list():
		if str(prop_info.get("name", "")) == target:
			return true
	return false


static func _remove_file_if_exists(abs_path: String) -> void:
	if abs_path.is_empty():
		return
	if DirAccess.dir_exists_absolute(abs_path):
		return
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
