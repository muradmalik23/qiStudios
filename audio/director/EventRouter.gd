extends Node
## EventRouter (Audio CORE): EventBus signals -> AudioDirector reactions. No class_name.
##
## Every connection is guarded with has_signal (Foundation is still adding signals). Handlers
## take Variant arguments so a signature change on the bus can't break the connection.
## The router never plays weapon-fire or hurt sounds: weapon_fired / damage_dealt /
## player_hurt / player_damaged only drive notify_combat_activity (the owning systems call
## play_weapon / play_sfx themselves; see docs/pve/requests/audio_double_triggers.md).
## enemy_killed is the single path for enemy death SFX. The legacy enemy_eliminated signal also
## plays one, but is de-duplicated against enemy_killed (same type within 250 ms and 1.5 m).
##
## Single announcer owner (review P1-1 / P1-3): every event announcement is keyed
## ("boss_spawn:<boss_id>", "boss_down:<boss_id>", "extraction", "rest_stop_open:<stop>", ...).
## A key is voiced at most once per EVENT_WINDOW_MS. Foreign EventBus.announcer_line lines from
## gameplay (Match / BossEncounter / RestStopSystem / ExtractionController) and direct
## AudioDirector.announce calls are mapped to the same keys (EXTERNAL_EVENT_KEYS / POOL ->
## key) and dropped when that event was already voiced inside the window, whoever came first.
## boss_spawned is a no-op while that boss is alive (it is emitted 2-4x per spawn).
## Rest-stop music only follows the LOCAL listener (within REST_STOP_MUSIC_RADIUS of the stop).

## Announcer / bark pool ids (data/audio/barks/*.json).
const POOLS: Dictionary = {
	&"match_start": &"announcer_match_start",
	&"sector_contested": &"announcer_sector_contested",
	&"sector_lost": &"announcer_sector_lost",
	&"sector_won": &"announcer_sector_won",
	&"rest_stop_contested": &"announcer_rest_stop_contested",
	&"hunger_raid": &"announcer_hunger_raid",
	&"boss_spawn": &"announcer_boss_spawn",
	&"boss_phase": &"announcer_boss_phase",
	&"boss_down": &"announcer_boss_down",
	&"player_down": &"announcer_player_down",
	&"all_revived": &"announcer_all_revived",
	&"squad_wiped": &"announcer_squad_wiped",
	&"extraction": &"announcer_extraction",
	&"victory": &"announcer_victory",
	&"final_exam": &"announcer_final_exam",
	&"callout_downed": &"callout_downed",
	&"callout_revived_thanks": &"callout_revived_thanks",
	&"reaction_kill": &"reaction_kill",
	&"taunt_player_down": &"taunt_player_down",
	&"rest_stop_arrival": &"reaction_rest_stop_arrival",
}
const REACTION_BARK_CHANCE := 0.10
const REACTION_BARK_COOLDOWN_MS := 20000
const LEGACY_DEATH_DEDUP_MS := 250
const LEGACY_DEATH_DEDUP_M := 1.5
const COMBAT_FROM_KILL := 0.5
const COMBAT_FROM_HIT := 0.35
const COMBAT_FROM_HURT := 0.8
const COMBAT_FROM_FIRE := 0.25
const COMBAT_THROTTLE_MS := 100

## Event announcement dedupe windows (ms) per base key; anything else uses DEFAULT_EVENT_WINDOW_MS.
const DEFAULT_EVENT_WINDOW_MS := 6000
const EVENT_WINDOW_MS: Dictionary = {
	&"boss_spawn": 20000, &"boss_down": 20000, &"extraction": 20000, &"victory": 20000,
	&"match_start": 20000, &"squad_wiped": 15000, &"rest_stop_open": 12000, &"hunger_raid": 12000,
	&"rest_stop_contested": 10000, &"sector_won": 10000, &"sector_lost": 10000,
}
## Foreign announcer line ids (Match AnnouncerLines / BossEncounter / RestStop / Extraction) -> base event key.
const EXTERNAL_EVENT_KEYS: Dictionary = {
	&"ann_boss_engaged": &"boss_spawn", &"ann_final_exam": &"boss_spawn",
	&"announcer_07": &"boss_spawn", &"announcer_13": &"boss_spawn",
	&"ann_boss_defeated": &"boss_down",
	&"ann_extract_1": &"extraction", &"ann_extract_2": &"extraction", &"extract_inbound": &"extraction",
	&"ann_stop_captured_1": &"rest_stop_open", &"ann_stop_captured_2": &"rest_stop_open",
	&"reststop_captured": &"rest_stop_open", &"reststop_recaptured": &"rest_stop_open",
	&"reststop_raid": &"hunger_raid",
	&"ann_stop_contested": &"rest_stop_contested", &"reststop_contested": &"rest_stop_contested",
	&"ann_sector_reclaimed": &"sector_won", &"ann_sector_liberated": &"sector_won",
	&"ann_sector_lost": &"sector_lost",
	&"ann_campus_closed": &"match_start", &"ann_match_start_1": &"match_start", &"ann_match_start_2": &"match_start",
	&"ann_student_fallen": &"player_down", &"ann_all_revived": &"all_revived",
	&"ann_squad_wipe": &"squad_wiped", &"ann_victory": &"victory",
}
## A boss id seen in boss_defeated ignores late boss_spawned / boss_health_changed for this long.
const BOSS_DEAD_IGNORE_MS := 30000
## Rest-stop music: local listener within this radius of the stop; leaves past the exit radius.
const REST_STOP_MUSIC_RADIUS := 25.0
const REST_STOP_EXIT_RADIUS := 35.0
const REST_STOP_POLL_MS := 500

const CONNECTIONS: Array = [
	[&"match_state_changed", &"_on_match_state_changed"],
	[&"boss_spawned", &"_on_boss_spawned"],
	[&"boss_defeated", &"_on_boss_defeated"],
	[&"boss_health_changed", &"_on_boss_health_changed"],
	[&"rest_stop_state_changed", &"_on_rest_stop_state_changed"],
	[&"sector_state_changed", &"_on_sector_state_changed"],
	[&"player_downed", &"_on_player_downed"],
	[&"player_revived", &"_on_player_revived"],
	[&"player_died", &"_on_player_died"],
	[&"squad_wiped", &"_on_squad_wiped"],
	[&"enemy_killed", &"_on_enemy_killed"],
	[&"enemy_eliminated", &"_on_enemy_eliminated"],
	[&"damage_dealt", &"_on_damage_dealt"],
	[&"player_hurt", &"_on_player_hurt"],
	[&"weapon_fired", &"_on_weapon_fired"],
	[&"player_damaged", &"_on_player_damaged"],
	[&"announcer_line", &"_on_announcer_line"],
]

var _director: Object = null
var _bus: Node = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _connected: Array[StringName] = []
var _counts: Dictionary = {}
var _reactions: Dictionary = {}

# Per-match state.
var _match_state: StringName = &""
var _match_failed: bool = false
var _match_start_announced: bool = false
var _sector_states: Dictionary = {}
var _stop_states: Dictionary = {}
var _downed: Dictionary = {}
var _boss_active: bool = false
var _boss_defeated_ids: Dictionary = {}
var _boss_name: String = ""
var _boss_phase: int = -1
var _boss_dead_by_hp: bool = false
var _last_reaction_bark_ms: int = -1000000
var _last_combat_ms: int = -1000000
var _recent_kills: Array[Dictionary] = []
var _boss_alive: Dictionary = {}          # boss_id -> display name (spawned, not yet defeated)
var _boss_dead_names: Dictionary = {}     # lower-case id / display name -> ms of death
var _voiced_events: Array[Dictionary] = []   # {key, base, ms, external}
var _local_stop: StringName = &""         # stop whose rest_stop music the local player is hearing
var _last_stop_poll_ms: int = -1000000
## Tests: Vector3 to force the listener position (else AudioDirector.sfx/voice override, else Camera3D).
var listener_override: Variant = null


func _init() -> void:
	_rng.randomize()


func setup(director: Object) -> void:
	_director = director
	_connect_bus()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _connected.is_empty():
		_connect_bus()


func _process(_delta: float) -> void:
	_poll_rest_stop_proximity()


func _exit_tree() -> void:
	if _bus == null or not is_instance_valid(_bus):
		return
	for pair: Array in CONNECTIONS:
		var c := Callable(self, pair[1])
		if _bus.has_signal(pair[0]) and _bus.is_connected(pair[0], c):
			_bus.disconnect(pair[0], c)
	_connected.clear()


func set_seed(n: int) -> void:
	_rng.seed = n


func stats() -> Dictionary:
	return {
		"connected": _connected.duplicate(),
		"events": _counts.duplicate(),
		"reactions": _reactions.duplicate(),
		"match_state": _match_state,
		"boss_active": _boss_active,
		"bosses_alive": _boss_alive.keys(),
		"local_stop": _local_stop,
	}


func reset_match_state() -> void:
	_boss_alive.clear()
	_boss_dead_names.clear()
	_voiced_events.clear()
	_local_stop = &""
	_set_boss_theme(&"")
	_match_failed = false
	_match_start_announced = false
	_sector_states.clear()
	_stop_states.clear()
	_downed.clear()
	_boss_active = false
	_boss_defeated_ids.clear()
	_boss_name = ""
	_boss_phase = -1
	_boss_dead_by_hp = false
	_recent_kills.clear()


# ------------------------------------------------------------------ handlers

func _on_match_state_changed(state: Variant) -> void:
	var s: StringName = StringName(str(state))
	_count(&"match_state_changed")
	if s == _match_state:
		return
	_match_state = s
	match s:
		&"lobby":
			reset_match_state()
			_music(&"menu")
		&"intro":
			_music(&"off")
		&"sector":
			_music(&"explore")
			if not _match_start_announced:
				_match_start_announced = true
				_announce(&"match_start")
		&"boss":
			_music(&"boss")
		&"extract":
			_music(&"explore")
			_stinger(&"sector_won")
			_announce(&"extraction")
		&"results":
			if _match_failed:
				_music(&"off")
			else:
				_stinger(&"victory")
				_announce(&"victory")
				_music(&"menu")
		&"failed":
			_match_failed = true
			_stinger(&"defeat")
			_music(&"off")


func _on_boss_spawned(boss_id: Variant, display_name: Variant = "") -> void:
	_count(&"boss_spawned")
	var bid: StringName = StringName(str(boss_id))
	# Emitted 2-4x per spawn (EnemyBase._ready, BossEncounter, Match._emit_all/_emit_remote): no-op repeats.
	if _boss_alive.has(bid):
		_react(&"boss_spawn_deduped")
		return
	if _is_dead_boss(str(bid)):
		_react(&"boss_spawn_after_death_ignored")
		return
	_boss_defeated_ids.erase(bid)   # same boss id fought again later (retake / replay)
	_boss_active = true
	_boss_dead_by_hp = false
	_boss_phase = -1
	_boss_name = str(display_name) if str(display_name) != "" and str(display_name) != "<null>" else str(bid).capitalize()
	_boss_alive[bid] = _boss_name
	_set_boss_theme(bid)   # carillon_overlord -> corrupted-carillon score, BEFORE boss music starts
	_music(&"boss")
	_announce(&"boss_spawn", {"boss": _boss_name}, String(bid))
	var intro: StringName = StringName("boss_%s_intro" % str(bid).to_lower())
	if _has_pool(intro):
		_bark(intro, &"boss", null, {"boss": _boss_name})


func _on_boss_defeated(boss_id: Variant) -> void:
	_count(&"boss_defeated")
	var bid: StringName = StringName(str(boss_id))
	if _boss_defeated_ids.has(bid):
		return
	_boss_defeated_ids[bid] = true
	var bname: String = str(_boss_alive.get(bid, _boss_name if _boss_name != "" else str(bid).capitalize()))
	_boss_alive.erase(bid)
	_mark_boss_dead(str(bid))
	_mark_boss_dead(bname)
	_boss_active = not _boss_alive.is_empty()
	if not _boss_dead_by_hp:
		_stinger(&"boss_down")
	_boss_dead_by_hp = false
	_announce(&"boss_down", {"boss": bname}, String(bid))
	if not _boss_active:
		_set_boss_theme(&"")
		_music(&"explore")


## Legacy single-player boss HUD signal (still emitted by older boss scripts).
func _on_boss_health_changed(boss_name: Variant, hp: Variant, _max_hp: Variant = 1.0, _shield: Variant = 0.0, _max_shield: Variant = 0.0, phase: Variant = 0) -> void:
	_count(&"boss_health_changed")
	var h: float = float(hp)
	var ph: int = int(phase)
	if h > 0.0:
		# Late packet / multi-boss: a boss that already died must never restart boss music.
		if _is_dead_boss(str(boss_name)) or (not _boss_active and _any_boss_died_recently()):
			_react(&"boss_hp_after_death_ignored")
			return
		if not _boss_active:
			_boss_active = true
			_boss_dead_by_hp = false
			_boss_name = str(boss_name)
			_set_boss_theme(StringName(str(boss_name).to_lower().replace(" ", "_")))
			_music(&"boss")
		if _boss_phase >= 0 and ph != _boss_phase:
			_call_director(&"set_music_intensity", [clampf(0.5 + 0.2 * float(ph), 0.0, 1.0)])
			_announce(&"boss_phase", {"boss": str(boss_name)}, "%s:%d" % [str(boss_name).to_lower(), ph])
		_boss_phase = ph
	elif _boss_active and not _boss_dead_by_hp:
		_boss_active = false
		_boss_dead_by_hp = true
		_mark_boss_dead(str(boss_name))
		_stinger(&"boss_down")
		_set_boss_theme(&"")
		_music(&"explore")


func _on_rest_stop_state_changed(stop_id: Variant, state: Variant) -> void:
	_count(&"rest_stop_state_changed")
	var sid: StringName = StringName(str(stop_id))
	var s: StringName = StringName(str(state))
	if _stop_states.get(sid, &"") == s:
		return
	_stop_states[sid] = s
	var stop_name: String = _pretty(sid)
	var spos: Variant = _stop_position(sid)
	match s:
		&"capturing":
			_combat(COMBAT_FROM_HIT)
		&"open":
			# Only the local player's own stop changes the music (a remote stop opening across the map must not).
			if _listener_near(spos, REST_STOP_MUSIC_RADIUS):
				_local_stop = sid
				if not _boss_active:
					_music(&"rest_stop")
			else:
				_react(&"rest_stop_music_remote_skipped")
			_bark(POOLS[&"rest_stop_arrival"], &"", spos, {"stop": stop_name})
		&"raided":
			_announce(&"hunger_raid", {"stop": stop_name, "location": stop_name}, String(sid))
			_combat(1.0)
		&"closed":
			var was_local: bool = _local_stop == sid or _local_stop == &""
			if _local_stop == sid:
				_local_stop = &""
			if was_local and _call_director(&"get_music_state", []) == &"rest_stop":
				_music(&"explore")
	if s != &"open" and _local_stop == sid:
		_local_stop = &""


func _on_sector_state_changed(sector_id: Variant, state: Variant, _progress: Variant = 0.0) -> void:
	_count(&"sector_state_changed")
	var sid: StringName = StringName(str(sector_id))
	var s: StringName = StringName(str(state))
	if _sector_states.get(sid, &"") == s:
		return   # progress updates re-emit the same state
	_sector_states[sid] = s
	var loc: String = _pretty(sid)
	match s:
		&"contested":
			_announce(&"sector_contested", {"location": loc}, String(sid))
		&"liberated":
			_stinger(&"sector_won")
			_announce(&"sector_won", {"location": loc}, String(sid))
		&"lost", &"failed":
			_stinger(&"sector_lost")
			_announce(&"sector_lost", {"location": loc}, String(sid))


func _on_player_downed(peer_id: Variant) -> void:
	_count(&"player_downed")
	var pid: int = int(peer_id)
	if _downed.get(pid, false):
		return
	_downed[pid] = true
	_had_downed = true
	var pname: String = _player_name(pid)
	if pid == _local_peer():
		_stinger(&"player_down")
	_announce(&"player_down", {"name": pname}, str(pid))
	_bark(POOLS[&"callout_downed"], StringName("peer_%d" % pid), null, {"name": pname})


func _on_player_revived(peer_id: Variant, by_peer: Variant = 0) -> void:
	_count(&"player_revived")
	var pid: int = int(peer_id)
	_downed.erase(pid)
	var rescuer: int = int(by_peer)
	if rescuer > 0 and rescuer != pid:
		_bark(POOLS[&"callout_revived_thanks"], StringName("peer_%d" % pid), null, {"name": _player_name(rescuer)})
	var anyone_down: bool = false
	for k: Variant in _downed.keys():
		if bool(_downed[k]):
			anyone_down = true
	if not anyone_down and _had_downed:
		_had_downed = false
		_announce(&"all_revived")


var _had_downed: bool = false


func _on_player_died(peer_id: Variant) -> void:
	_count(&"player_died")
	var pid: int = int(peer_id)
	_downed.erase(pid)
	if pid == _local_peer():
		_stinger(&"player_down")


func _on_squad_wiped() -> void:
	_count(&"squad_wiped")
	_downed.clear()
	_announce(&"squad_wiped")


func _on_enemy_killed(enemy_type: Variant, killer_peer: Variant = 0, pos: Variant = null, _bounty: Variant = 0, _weakpoint: Variant = false) -> void:
	_count(&"enemy_killed")
	var et: StringName = StringName(str(enemy_type))
	var p: Variant = pos if pos is Vector3 else null
	_note_kill(et, p)
	_death_sfx(et, p)
	_combat(COMBAT_FROM_KILL)
	_maybe_reaction_bark(int(killer_peer))


func _on_enemy_eliminated(enemy_type: Variant, world_pos: Variant = null, _bounty: Variant = 0) -> void:
	_count(&"enemy_eliminated")
	var et: StringName = StringName(str(enemy_type))
	var p: Variant = world_pos if world_pos is Vector3 else null
	if _is_duplicate_kill(et, p):
		_react(&"legacy_death_deduped")
		return
	_note_kill(et, p)
	_death_sfx(et, p)
	_combat(COMBAT_FROM_KILL)


func _on_damage_dealt(_peer_id: Variant = 0, _target: Variant = null, _amount: Variant = 0.0, _crit: Variant = false, _pos: Variant = null) -> void:
	_count(&"damage_dealt")
	_combat(COMBAT_FROM_HIT)


func _on_player_hurt(_peer_id: Variant = 0, _amount: Variant = 0.0, _from_pos: Variant = null) -> void:
	_count(&"player_hurt")
	_combat(COMBAT_FROM_HURT)


func _on_weapon_fired(_weapon_id: Variant = &"", _muzzle: Variant = null, _mag: Variant = 0, _reserve: Variant = 0) -> void:
	_count(&"weapon_fired")
	_combat(COMBAT_FROM_FIRE)   # combat activity only; the weapon plays its own sound


func _on_player_damaged(_amount: Variant = 0.0, _source: Variant = null, _is_emp: Variant = false) -> void:
	_count(&"player_damaged")
	_combat(COMBAT_FROM_HURT)


func _on_announcer_line(line_id: Variant, text: Variant = "") -> void:
	_count(&"announcer_line")
	var lid: StringName = StringName(str(line_id))
	if bool(_call_director(&"is_own_announcer_line", [lid])):
		return
	# Single announcer owner: a gameplay line for an event the router already voiced (or another
	# gameplay system already announced) inside the window is dropped.
	var key: StringName = external_event_key(lid)
	if _event_blocked(key, true):
		_react(&"external_announcer_deduped")
		return
	_mark_event(key, true)
	# Deferred so VoiceManager's own announcer_line handler (which marks the line as external and
	# so stops it from being re-emitted) has run first, whatever the connection order is.
	_voice_external.call_deferred(lid, str(text), String(key))


func _voice_external(lid: StringName, text: String, key: String = "") -> void:
	if _director == null or not is_instance_valid(_director):
		return
	_react(&"external_announcer_voiced")
	_director.call(&"play_voice", lid, &"announcer", 80, 6.0, text,
		{"speaker": &"announcer", "voice": &"announcer", "emit_event": false, "event_key": key})


## Base event key for a foreign announcer line id or announcer pool id ("line:<id>" if unknown).
func external_event_key(id: StringName) -> StringName:
	if EXTERNAL_EVENT_KEYS.has(id):
		return EXTERNAL_EVENT_KEYS[id]
	for k: Variant in POOLS.keys():
		if POOLS[k] == id:
			return StringName(k)
	return StringName("line:" + String(id))


## AudioDirector.announce() asks this for calls that did not come from the router: false = the
## event was already voiced inside its window (drop it); true = voice it (the event is marked).
func filter_external_announce(pool_id: StringName) -> bool:
	var key: StringName = external_event_key(pool_id)
	if _event_blocked(key, true):
		_react(&"external_announce_deduped")
		return false
	_mark_event(key, true)
	return true


# ------------------------------------------------------------------ helpers

func _connect_bus() -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return
	_bus = (ml as SceneTree).root.get_node_or_null(^"EventBus")
	if _bus == null:
		return
	for pair: Array in CONNECTIONS:
		var sig: StringName = pair[0]
		if not _bus.has_signal(sig):
			continue
		var c := Callable(self, pair[1])
		if not _bus.is_connected(sig, c):
			_bus.connect(sig, c)
		if not _connected.has(sig):
			_connected.append(sig)


func _now() -> int:
	if _director != null and is_instance_valid(_director) and _director.has_method(&"now_ms"):
		return int(_director.call(&"now_ms"))
	return Time.get_ticks_msec()


func _call_director(method: StringName, args: Array) -> Variant:
	if _director == null or not is_instance_valid(_director) or not _director.has_method(method):
		return null
	return _director.callv(method, args)


func _count(sig: StringName) -> void:
	_counts[sig] = int(_counts.get(sig, 0)) + 1


func _react(what: StringName) -> void:
	_reactions[what] = int(_reactions.get(what, 0)) + 1


func _music(state: StringName) -> void:
	_react(StringName("music_" + String(state)))
	_call_director(&"set_music_state", [state])


func _stinger(id: StringName) -> void:
	_react(StringName("stinger_" + String(id)))
	_call_director(&"play_stinger", [id])


func _combat(strength: float) -> void:
	var now: int = _now()
	if now - _last_combat_ms < COMBAT_THROTTLE_MS and now >= _last_combat_ms:
		return
	_last_combat_ms = now
	_call_director(&"notify_combat_activity", [strength])


func _bark_library() -> Object:
	if _director == null or not is_instance_valid(_director):
		return null
	var lib: Variant = _director.get(&"bark_library")
	if lib is Object and is_instance_valid(lib):
		return lib
	return null


func _has_pool(pool_id: StringName) -> bool:
	var lib: Object = _bark_library()
	if lib == null or not lib.has_method(&"has_pool"):
		return false
	return bool(lib.call(&"has_pool", pool_id))


## Router announcement. `qualifier` scopes the dedupe key ("boss_down:hydra_pump"): the same
## key is voiced at most once per window, and any foreign line for the same base event is dropped.
func _announce(key: StringName, tags: Dictionary = {}, qualifier: String = "") -> String:
	var ekey: StringName = key if qualifier == "" else StringName(String(key) + ":" + qualifier.to_lower())
	if _event_blocked(ekey, false):
		_react(&"announce_deduped")
		return ""
	var pool: StringName = POOLS.get(key, key)
	if not _has_pool(pool):
		_react(&"announce_missing_pool")
		return ""
	var text: String = str(_call_director(&"announce", [pool, tags, {"from_router": true, "event_key": String(ekey)}]))
	var spoken: bool = text != "" and text != "<null>"
	_react(&"announce_spoken" if spoken else &"announce_suppressed")
	if spoken:
		_mark_event(ekey, false)
	return text if spoken else ""


static func _event_base(key: StringName) -> String:
	var s: String = String(key)
	if s.begins_with("line:"):
		return s   # unknown foreign line ids only dedupe against themselves
	return s.get_slice(":", 0)


func _prune_events(now: int) -> void:
	var keep: Array[Dictionary] = []
	for e: Dictionary in _voiced_events:
		var win: int = int(EVENT_WINDOW_MS.get(StringName(e["base"]), DEFAULT_EVENT_WINDOW_MS))
		if now - int(e["ms"]) < win and now >= int(e["ms"]):
			keep.append(e)
	_voiced_events = keep


## True when `key` (or, for foreign lines, any key of the same base event) was voiced inside its window.
## Router keys with different qualifiers (two different bosses) do not block each other.
func _event_blocked(key: StringName, from_external: bool) -> bool:
	var now: int = _now()
	_prune_events(now)
	var base: String = _event_base(key)
	for e: Dictionary in _voiced_events:
		if String(e["key"]) == String(key):
			return true
		if String(e["base"]) == base and (from_external or bool(e["external"])):
			return true
	return false


func _mark_event(key: StringName, external: bool) -> void:
	_voiced_events.append({"key": String(key), "base": _event_base(key), "ms": _now(), "external": external})
	while _voiced_events.size() > 64:
		_voiced_events.pop_front()


func _set_boss_theme(theme: StringName) -> void:
	_react(StringName("boss_theme_" + String(theme)) if theme != &"" else &"boss_theme_cleared")
	_call_director(&"set_boss_theme", [theme])


static func _boss_name_variants(n: String) -> PackedStringArray:
	var l: String = n.strip_edges().to_lower()
	var out := PackedStringArray([l])
	var u: String = l.replace(" ", "_")
	if u != l:
		out.append(u)
	return out


func _mark_boss_dead(n: String) -> void:
	if n == "" or n == "<null>":
		return
	var now: int = _now()
	for v: String in _boss_name_variants(n):
		_boss_dead_names[v] = now


func _is_dead_boss(n: String) -> bool:
	var now: int = _now()
	for v: String in _boss_name_variants(n):
		if _boss_dead_names.has(v):
			var ms: int = int(_boss_dead_names[v])
			if now - ms < BOSS_DEAD_IGNORE_MS and now >= ms:
				return true
	return false


func _any_boss_died_recently() -> bool:
	var now: int = _now()
	for k: Variant in _boss_dead_names.keys():
		var ms: int = int(_boss_dead_names[k])
		if now - ms < 10000 and now >= ms:
			return true
	return false


## World position of a rest stop node (group "rest_stop", var stop_id), or null if unknown.
func _stop_position(sid: StringName) -> Variant:
	if not is_inside_tree():
		return null
	for n: Node in get_tree().get_nodes_in_group(&"rest_stop"):
		if str(n.get(&"stop_id")) != String(sid):
			continue
		if n.has_method(&"get_safe_center"):
			var c: Variant = n.call(&"get_safe_center")
			if c is Vector3:
				return c
		if n is Node3D and (n as Node3D).is_inside_tree():
			return (n as Node3D).global_position
	return null


## Local listener: own override, then AudioDirector sfx/voice listener_override, then the active Camera3D.
func _listener_pos() -> Variant:
	if listener_override is Vector3:
		return listener_override
	if _director != null and is_instance_valid(_director):
		for sub: StringName in [&"sfx", &"voice"]:
			var o: Variant = _director.get(sub)
			if o is Object and is_instance_valid(o):
				var lo: Variant = (o as Object).get(&"listener_override")
				if lo is Vector3:
					return lo
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera3D = vp.get_camera_3d()
			if cam != null and cam.is_inside_tree():
				return cam.global_position
	return null


## Unknown stop position or listener -> true (legacy behaviour: the event itself is trusted).
func _listener_near(spos: Variant, radius: float) -> bool:
	if not (spos is Vector3):
		return true
	var lp: Variant = _listener_pos()
	if not (lp is Vector3):
		return true
	return (lp as Vector3).distance_to(spos as Vector3) <= radius


## Walking into / out of an already-open stop switches rest_stop music for the local player.
func _poll_rest_stop_proximity() -> void:
	var now: int = _now()
	if now - _last_stop_poll_ms < REST_STOP_POLL_MS and now >= _last_stop_poll_ms:
		return
	_last_stop_poll_ms = now
	if _stop_states.is_empty():
		return
	var lp: Variant = _listener_pos()
	if not (lp is Vector3):
		return
	if _local_stop != &"":
		var cp: Variant = _stop_position(_local_stop)
		if cp is Vector3 and (lp as Vector3).distance_to(cp) > REST_STOP_EXIT_RADIUS:
			_local_stop = &""
			if _call_director(&"get_music_state", []) == &"rest_stop":
				_music(&"explore")
		return
	if _boss_active:
		return
	for sid: Variant in _stop_states.keys():
		if _stop_states[sid] != &"open":
			continue
		var sp: Variant = _stop_position(StringName(sid))
		if sp is Vector3 and (lp as Vector3).distance_to(sp) <= REST_STOP_MUSIC_RADIUS:
			_local_stop = StringName(sid)
			if _call_director(&"get_music_state", []) != &"rest_stop":
				_music(&"rest_stop")
			return


func _bark(pool: StringName, speaker: StringName, pos: Variant, tags: Dictionary) -> String:
	if not _has_pool(pool):
		_react(&"bark_missing_pool")
		return ""
	var text: String = str(_call_director(&"bark", [pool, speaker, pos, tags]))
	return text if text != "<null>" else ""


func _death_sfx(et: StringName, p: Variant) -> void:
	if _director == null or not is_instance_valid(_director):
		return
	var sid: StringName = &"enemy_death_small"
	var reg: Variant = _director.get(&"registry")
	if reg is Object and (reg as Object).has_method(&"resolve_enemy_death"):
		sid = (reg as Object).call(&"resolve_enemy_death", et)
	_react(&"death_sfx")
	_director.call(&"play_sfx", sid, p, {})


func _note_kill(et: StringName, p: Variant) -> void:
	var now: int = _now()
	_recent_kills.append({"type": et, "pos": p, "ms": now})
	while _recent_kills.size() > 32 or (not _recent_kills.is_empty() and now - int(_recent_kills[0]["ms"]) > 2000):
		_recent_kills.pop_front()


func _is_duplicate_kill(et: StringName, p: Variant) -> bool:
	var now: int = _now()
	for k: Dictionary in _recent_kills:
		if now - int(k["ms"]) > LEGACY_DEATH_DEDUP_MS:
			continue
		if k["type"] != et:
			continue
		var kp: Variant = k["pos"]
		if kp == null or p == null or (kp as Vector3).distance_to(p as Vector3) <= LEGACY_DEATH_DEDUP_M:
			return true
	return false


func _maybe_reaction_bark(killer_peer: int) -> void:
	var now: int = _now()
	if now - _last_reaction_bark_ms < REACTION_BARK_COOLDOWN_MS:
		return
	if _rng.randf() >= REACTION_BARK_CHANCE:
		return
	_last_reaction_bark_ms = now
	var speaker: StringName = StringName("peer_%d" % killer_peer) if killer_peer > 0 else &"player"
	if _bark(POOLS[&"reaction_kill"], speaker, null, {}) != "":
		_react(&"reaction_bark")


func _local_peer() -> int:
	if not is_inside_tree():
		return 1
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return 1
	return mp.get_unique_id()


func _player_name(pid: int) -> String:
	var net: Node = get_node_or_null(^"/root/Net") if is_inside_tree() else null
	if net != null:
		if net.has_method(&"get_player_name"):
			var n: String = str(net.call(&"get_player_name", pid))
			if n != "" and n != "<null>":
				return n
		var players: Variant = net.get(&"players")
		if players is Dictionary and (players as Dictionary).has(pid):
			var info: Variant = players[pid]
			if info is Dictionary and (info as Dictionary).has("name"):
				return str(info["name"])
	return "Player %d" % pid


static func _pretty(id: StringName) -> String:
	return String(id).replace("_", " ").strip_edges().capitalize()
