extends Node
## SaveManager — BOILER DOWN persistent PROFILE store (Foundation).
##
## The co-op PvE game has no campaign saves. What persists across runs is the
## player profile: display name, earned Credit Hours (meta currency) and
## unlocks. Stored at user://profile.json (atomic tmp-then-rename write).
##
## Legacy slot API (save_slot/load_slot/list_save_slots/...) is kept as a thin
## compatibility layer for the old pause/title menus: a slot simply stores the
## GameState run snapshot (GameState.to_dict()) plus a timestamp. Delete those
## shims once ui/MenusOverlay.gd and ui/TitleScreen.gd are retired.

signal profile_changed(profile: Dictionary)
signal credit_hours_changed(total: int, delta: int)
signal unlock_added(unlock_id: StringName)

const PROFILE_PATH: String = "user://profile.json"
const PROFILE_TMP_PATH: String = "user://profile.json.tmp"
const PROFILE_VERSION: int = 1
const DEFAULT_PLAYER_NAME: String = "Boilermaker"
const MAX_PLAYER_NAME_LEN: int = 24
const MAX_CREDIT_HOURS: int = 999999999
const MAX_UNLOCKS: int = 4096
const MAX_FILE_BYTES: int = 4 * 1024 * 1024

# Legacy slot layer.
const SAVE_DIR: String = "user://"
const SAVE_FILE_PATTERN: String = "user://save_slot_%d.json"
const MAX_SLOTS: int = 3
const SAVE_FORMAT_ID: String = "boiler_down_run_snapshot"
const SAVE_VERSION: int = 2

var last_error: String = ""
var last_error_code: Error = OK

var _profile: Dictionary = {}


func _ready() -> void:
	load_profile()


# ─────────────────────────────────────────────────────────────────────────────
# Profile API
# ─────────────────────────────────────────────────────────────────────────────

static func default_profile() -> Dictionary:
	return {
		"version": PROFILE_VERSION,
		"player_name": DEFAULT_PLAYER_NAME,
		"credit_hours": 0,
		"unlocks": [],
	}


## Loads user://profile.json (falls back to profile.json.bak, then defaults). Returns a copy.
## Emits profile_changed (deferred, so autoloads/scenes connecting in _ready still get it).
func load_profile() -> Dictionary:
	_profile = default_profile()
	if FileAccess.file_exists(PROFILE_PATH) or FileAccess.file_exists(PROFILE_PATH + ".bak"):
		var parsed: Variant = _read_json_with_backup(PROFILE_PATH)
		if parsed is Dictionary:
			_profile = _sanitize_profile(parsed as Dictionary)
			_clear_error()
		else:
			_set_error(ERR_FILE_CORRUPT, "profile.json unreadable; using defaults")
			# Preserve the corrupt file for inspection before any later save overwrites it.
			if FileAccess.file_exists(PROFILE_PATH):
				DirAccess.copy_absolute(ProjectSettings.globalize_path(PROFILE_PATH),
					ProjectSettings.globalize_path(PROFILE_PATH + ".corrupt"))
	_emit_profile_changed_deferred.call_deferred()
	return get_profile()


func _emit_profile_changed_deferred() -> void:
	profile_changed.emit(get_profile())


func save_profile() -> bool:
	_profile = _sanitize_profile(_profile)
	var err: Error = _write_json_atomic(PROFILE_PATH, PROFILE_TMP_PATH, _profile)
	if err != OK:
		_set_error(err, "failed to write profile.json")
		return false
	_clear_error()
	return true


func get_profile() -> Dictionary:
	return _profile.duplicate(true)


func get_player_name() -> String:
	return str(_profile.get("player_name", DEFAULT_PLAYER_NAME))


func set_player_name(new_name: String) -> void:
	var clean: String = _clean_name(new_name)
	if clean == get_player_name():
		return
	_profile["player_name"] = clean
	save_profile()
	profile_changed.emit(get_profile())


func get_credit_hours() -> int:
	return int(_profile.get("credit_hours", 0))


## Adds (or subtracts, if negative) Credit Hours; clamps at [0, MAX]. Returns new total.
func add_credit_hours(delta: int) -> int:
	var before: int = get_credit_hours()
	var after: int = clampi(before + delta, 0, MAX_CREDIT_HOURS)
	if after == before:
		return after
	_profile["credit_hours"] = after
	save_profile()
	credit_hours_changed.emit(after, after - before)
	profile_changed.emit(get_profile())
	return after


## Spends Credit Hours if affordable. Returns true on success.
func spend_credit_hours(cost: int) -> bool:
	if cost < 0 or cost > get_credit_hours():
		return false
	add_credit_hours(-cost)
	return true


func get_unlocks() -> Array:
	return (_profile.get("unlocks", []) as Array).duplicate()


func has_unlock(unlock_id: StringName) -> bool:
	return (_profile.get("unlocks", []) as Array).has(String(unlock_id))


func unlock(unlock_id: StringName) -> bool:
	var key: String = String(unlock_id).strip_edges()
	if key.is_empty() or has_unlock(StringName(key)):
		return false
	var arr: Array = _profile.get("unlocks", []) as Array
	if arr.size() >= MAX_UNLOCKS:
		return false
	arr.append(key)
	_profile["unlocks"] = arr
	save_profile()
	unlock_added.emit(StringName(key))
	profile_changed.emit(get_profile())
	return true


func reset_profile() -> void:
	_profile = default_profile()
	save_profile()
	profile_changed.emit(get_profile())


# ─────────────────────────────────────────────────────────────────────────────
# Legacy slot compatibility (pause/title menus). Stores GameState run snapshot.
# ─────────────────────────────────────────────────────────────────────────────

func is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < MAX_SLOTS


func get_save_path(slot_index: int = 0) -> String:
	if not is_valid_slot(slot_index):
		return ""
	return SAVE_FILE_PATTERN % slot_index


func save_slot(slot_index: int = 0) -> Error:
	if not is_valid_slot(slot_index):
		return _set_error(ERR_PARAMETER_RANGE_ERROR, "invalid slot %d" % slot_index)
	var gs: Node = get_node_or_null(^"/root/GameState")
	if gs == null or not gs.has_method(&"to_dict"):
		return _set_error(ERR_UNAVAILABLE, "GameState unavailable")
	var payload: Dictionary = {
		"format": SAVE_FORMAT_ID,
		"version": SAVE_VERSION,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"game_state": gs.call(&"to_dict"),
	}
	var path: String = get_save_path(slot_index)
	var err: Error = _write_json_atomic(path, path + ".tmp", payload)
	if err != OK:
		return _set_error(err, "failed to write slot %d" % slot_index)
	_clear_error()
	return OK


func load_slot(slot_index: int = 0) -> Error:
	if not has_save_slot(slot_index):
		return _set_error(ERR_FILE_NOT_FOUND, "slot %d empty" % slot_index)
	var parsed: Variant = _read_json(get_save_path(slot_index))
	if not (parsed is Dictionary) or str((parsed as Dictionary).get("format", "")) != SAVE_FORMAT_ID:
		return _set_error(ERR_FILE_CORRUPT, "slot %d corrupt or legacy format" % slot_index)
	var snap: Variant = (parsed as Dictionary).get("game_state", {})
	var gs: Node = get_node_or_null(^"/root/GameState")
	if gs == null or not gs.has_method(&"from_dict") or not (snap is Dictionary):
		return _set_error(ERR_UNAVAILABLE, "GameState unavailable")
	gs.call(&"from_dict", snap)
	_clear_error()
	return OK


func has_save_slot(slot_index: int = 0) -> bool:
	return is_valid_slot(slot_index) and FileAccess.file_exists(get_save_path(slot_index))


func delete_save_slot(slot_index: int = 0) -> Error:
	if not has_save_slot(slot_index):
		return OK
	var err: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(get_save_path(slot_index)))
	if err != OK:
		return _set_error(err, "failed to delete slot %d" % slot_index)
	_clear_error()
	return OK


func get_slot_metadata(slot_index: int = 0) -> Dictionary:
	if not has_save_slot(slot_index):
		return {}
	var parsed: Variant = _read_json(get_save_path(slot_index))
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = parsed as Dictionary
	var gsd: Dictionary = d.get("game_state", {}) if d.get("game_state", {}) is Dictionary else {}
	return {
		"saved_unix": int(d.get("saved_unix", 0)),
		"version": int(d.get("version", 0)),
		"mode": str(gsd.get("mode", "")),
		"difficulty": str(gsd.get("difficulty", "")),
	}


func list_save_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(MAX_SLOTS):
		out.append({"slot_index": i, "exists": has_save_slot(i), "metadata": get_slot_metadata(i)})
	return out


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
	for i: int in range(MAX_SLOTS):
		if has_save_slot(i):
			return true
	return false


func get_last_error() -> String:
	return last_error


## Campaign progress no longer exists (PvE pivot). Kept as no-ops for old callers.
func save_campaign_progress() -> bool:
	return false


func load_campaign_progress() -> Dictionary:
	return {}


# ─────────────────────────────────────────────────────────────────────────────
# Internals
# ─────────────────────────────────────────────────────────────────────────────

func _sanitize_profile(src: Dictionary) -> Dictionary:
	var out: Dictionary = default_profile()
	out["player_name"] = _clean_name(str(src.get("player_name", DEFAULT_PLAYER_NAME)))
	var ch: Variant = src.get("credit_hours", 0)
	if ch is int or ch is float:
		var f: float = float(ch)
		if is_finite(f):
			out["credit_hours"] = int(clampf(f, 0.0, float(MAX_CREDIT_HOURS)))
	var unlocks: Array = []
	var raw: Variant = src.get("unlocks", [])
	if raw is Array:
		for u: Variant in raw as Array:
			if unlocks.size() >= MAX_UNLOCKS:
				break
			if u is String or u is StringName:
				var s: String = str(u).strip_edges()
				if not s.is_empty() and not unlocks.has(s):
					unlocks.append(s)
	out["unlocks"] = unlocks
	return out


func _clean_name(raw: String) -> String:
	var s: String = ""
	for ch: String in raw.strip_edges():
		var c: int = ch.unicode_at(0)
		if c >= 32 and c != 127:
			s += ch
	s = s.strip_edges().left(MAX_PLAYER_NAME_LEN)
	return DEFAULT_PLAYER_NAME if s.is_empty() else s


func _read_json(path: String) -> Variant:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	if f.get_length() > MAX_FILE_BYTES:
		f.close()
		return null
	var text: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _write_json_atomic(path: String, tmp_path: String, data: Variant) -> Error:
	# 1) write + verify tmp, 2) move current file to .bak, 3) move tmp into place.
	# If step 3 fails the .bak is restored; _read_json_with_backup() falls back to .bak.
	var text: String = JSON.stringify(data, "\t")
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	var werr: Error = f.get_error()
	f.close()
	if werr != OK:
		return werr
	var check: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if check == null or check.get_length() != text.to_utf8_buffer().size():
		return ERR_FILE_CANT_WRITE
	check.close()
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_bak: String = abs_path + ".bak"
	var had_old: bool = FileAccess.file_exists(path)
	if had_old:
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(abs_bak)
		var berr: Error = DirAccess.rename_absolute(abs_path, abs_bak)
		if berr != OK:
			return berr
	var rerr: Error = DirAccess.rename_absolute(abs_tmp, abs_path)
	if rerr != OK and had_old:
		DirAccess.rename_absolute(abs_bak, abs_path)
	return rerr


## Reads path; if missing or corrupt, falls back to path.bak (left by an interrupted write).
func _read_json_with_backup(path: String) -> Variant:
	var parsed: Variant = _read_json(path)
	if parsed == null and FileAccess.file_exists(path + ".bak"):
		parsed = _read_json(path + ".bak")
	return parsed


func _set_error(code: Error, msg: String) -> Error:
	last_error_code = code
	last_error = msg
	return code


func _clear_error() -> void:
	last_error_code = OK
	last_error = ""
