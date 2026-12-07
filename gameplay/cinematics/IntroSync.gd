extends Node
## IntroSync (Cinematics team, Worker C): once-per-match BOILER DOWN intro trigger, network sync and skip voting.
##
## Lives at <world>/IntroSync on EVERY peer (identical node path, required for RPCs). Added by
## res://gameplay/mounts/cinematic_mount.gd. Node authority stays 1 (host).
##
## Flow:
##  - Trigger (host only): Match.state_changed(&"intro") (deferred one call so Match's own skip_intro -> begin()
##    runs first), or Match.state == &"intro" at ready. EventBus.match_state_changed only when /root/Match is
##    missing. Fallback when Match has no `intro_finished()`: host auto-starts once players spawned (or timeout).
##  - Not played at all when Match.skip_intro / Net.match_config.skip_intro, solo + local skip_intro, or Match is
##    already past "intro" (e.g. its INTRO_MAX_SEC safety advanced it).
##  - Host: director.prepare() FIRST (stage build can take > 1 s), then schedules the start START_DELAY_SEC ahead and
##    broadcasts `_rpc_start_intro(delay_sec, player_count, start_offset_sec, host_deadline_usec)` (reliable, call_local).
##    Clients clock-sync to the host (min-RTT ping/pong), prepare() on receipt, ACK (`_rpc_ack_start`), and begin at
##    the host's scheduled instant. Playback only begins from tick() in a frame AFTER the prepare stall, and lateness
##    is measured from that frame's start (so the director's next frame delta isn't counted twice) and passed as
##    start_offset_sec so late peers catch up.
##  - Peers that connect after the start was broadcast (or never ACK because their world wasn't loaded) are excluded:
##    they get no cutscene, keep control of their avatar and don't count in the skip vote.
##  - Skip: hold SPACE/ESC (or `cutscene_skip`) for HOLD_SEC -> vote. Solo: instant skip. Multiplayer:
##    rpc_id(1, _rpc_vote_skip) -> host tallies (ACKed senders only), broadcasts counts, and on votes*2 > players
##    broadcasts `_rpc_skip`. Peer disconnects drop that peer's vote/ACK and recompute.
##  - Natural end: host broadcasts `_rpc_end_intro` before notifying Match; clients force-finish on it, or on Match
##    leaving "intro" (snapshot), or on server disconnect.
##  - Settings gameplay.skip_intro / --skip_intro: auto-vote.
##  - On finish the host calls Match.intro_finished() (preferred) or Match.begin() exactly once.
##  - Match returning to lobby resets the once-per-match latch.

signal intro_started(player_count: int, start_offset_sec: float)
signal intro_finished(was_skipped: bool)
signal skip_votes_changed(votes: int, needed: int)
signal match_hook_called(method_name: StringName)

const INTRO_ID: StringName = &"intro_boiler_down"
## While the intro plays locally this node is in this group; pause menus should ignore Esc then.
const CINEMATIC_GROUP: StringName = &"cinematic_playing"
const HOLD_SEC: float = 0.8
const START_DELAY_SEC: float = 1.0         # host -> peers lead time (covers client prepare() + RPC latency)
const FALLBACK_MIN_WAIT_SEC: float = 1.5
const FALLBACK_TIMEOUT_SEC: float = 10.0
const WATCHDOG_PAD_SEC: float = 20.0
const DEFAULT_INTRO_LEN_SEC: float = 120.0
## Match states in which the intro may still start; anything else means "already past the intro".
const PRE_INTRO_STATES: Array[StringName] = [&"", &"lobby", &"intro"]

enum State { IDLE, PENDING, PLAYING, DONE }

var director: Node = null
var overlay: CanvasLayer = null

## Test hooks.
var player_count_override: int = 0          # >0 replaces the computed player count / vote population
var match_override: Node = null              # replaces /root/Match
var settings_override: Dictionary = {}       # {"skip_intro": bool, "match_skip_intro": bool}
var poll_input: bool = true                  # false: tests drive tick(delta, held) manually
var auto_trigger: bool = true                # false: no Match/fallback trigger (tests call host_start_intro)
var verbose: bool = true
var start_delay_sec: float = START_DELAY_SEC # networked lead time (tests may lengthen it)

var _state: int = State.IDLE
var _triggered: bool = false
var _start_countdown: float = 0.0
var _start_offset: float = 0.0
var _player_count: int = 1                   # from the start RPC (authoritative on every peer)
var _elapsed: float = 0.0                    # time since local playback started (incl. offset)
var _host_start_msec: int = 0
var _hold: float = 0.0
var _voted: bool = false
var _was_skipped: bool = false
var _skip_requested: bool = false            # skip broadcast arrived before playback started
var _votes: Dictionary = {}                  # host: peer_id -> true
var _acked: Dictionary = {}                  # host: peer_id -> true (peers that received the start)
var _votes_needed: int = 1
var _match_notified: bool = false
var _since_ready: float = 0.0
var _players_spawned: int = 0
var _match_signal_connected: bool = false
# Start scheduling (local Time.get_ticks_usec clock).
var _deadline_usec: int = 0                  # local ticks when playback should begin
var _host_deadline_usec: int = 0             # host: its own scheduled start (host ticks)
var _prepared: bool = false                  # director.prepare() already ran for this start
var _prepare_frame: int = -1                 # process frame in which prepare() ran (begin strictly later)
var _frame_start_usec: int = 0               # ticks at SceneTree.process_frame (start of this frame's _process)
var _content_zero_unix: float = 0.0          # wall time at which intro time 0 happened locally
var _last_lateness_sec: float = 0.0          # how late local playback began vs schedule (caught up via offset)
var _last_prepare_ms: float = -1.0
var _last_play_call_ms: float = 0.0
# Client clock sync to the host (NTP-style, min-RTT sample wins).
const CLOCK_SAMPLES_MAX: int = 12
const CLOCK_PING_INTERVAL_USEC: int = 120000
var _clock_offset_usec: int = 0              # host_ticks - local_ticks
var _clock_best_rtt_usec: int = -1
var _clock_samples: int = 0
var _clock_next_ping_usec: int = 0


func setup(p_director: Node, p_overlay: CanvasLayer) -> void:
	director = p_director
	overlay = p_overlay
	if director != null and director.has_signal(&"cutscene_finished"):
		var cb := Callable(self, &"_on_director_finished")
		if not director.is_connected(&"cutscene_finished", cb):
			director.connect(&"cutscene_finished", cb)


func _ready() -> void:
	# Run after the director's _process so a begin never shares a frame with the director's catch-up step.
	process_priority = 100
	var mp := multiplayer
	if mp != null:
		if not mp.peer_disconnected.is_connected(_on_peer_disconnected):
			mp.peer_disconnected.connect(_on_peer_disconnected)
		if not mp.peer_connected.is_connected(_on_peer_connected):
			mp.peer_connected.connect(_on_peer_connected)
		if not mp.server_disconnected.is_connected(_on_server_disconnected):
			mp.server_disconnected.connect(_on_server_disconnected)
	var tree := get_tree()
	if tree != null and not tree.process_frame.is_connected(_on_process_frame):
		tree.process_frame.connect(_on_process_frame)
	var m := _match()
	if m != null and m.has_signal(&"state_changed"):
		m.connect(&"state_changed", _on_match_state_changed)
		_match_signal_connected = true
	var bus := get_node_or_null("/root/EventBus")
	if bus != null:
		# Match re-emits on the bus; only listen there when Match itself can't be connected (no double handling).
		if not _match_signal_connected and bus.has_signal(&"match_state_changed"):
			bus.connect(&"match_state_changed", _on_match_state_changed)
		if bus.has_signal(&"player_spawned"):
			bus.connect(&"player_spawned", _on_player_spawned)
	# Match may already be in the intro state when we mount.
	if auto_trigger and m != null and _match_state() == &"intro":
		_on_match_state_changed.call_deferred(&"intro")


func _process(delta: float) -> void:
	tick(delta, _read_skip_held() if poll_input else false)


func _on_process_frame() -> void:
	_frame_start_usec = Time.get_ticks_usec()


# =====================================================================================
# Public API
# =====================================================================================

func is_playing() -> bool:
	return _state == State.PLAYING


func is_pending() -> bool:
	return _state == State.PENDING


func is_done() -> bool:
	return _state == State.DONE


func get_state_name() -> String:
	return ["idle", "pending", "playing", "done"][_state]


func get_skip_votes() -> int:
	return _votes.size()


func get_votes_needed() -> int:
	return _votes_needed


func has_voted() -> bool:
	return _voted


func was_skipped() -> bool:
	return _was_skipped


## Host: peers that ACKed the start (excluding the host).
func get_acked_peers() -> Array:
	return _acked.keys()


## Host: begin the intro for everyone (idempotent; once per match).
func host_start_intro() -> void:
	if not _is_host() or _triggered:
		return
	_triggered = true
	var n := get_player_count()
	var ms := _match_state()
	if not PRE_INTRO_STATES.has(ms):
		_log("Match already past the intro (state %s) -> intro not played" % ms)
		_end_without_playing()
		return
	if _match_skip_intro() or (n <= 1 and wants_skip_intro()):
		_log("skip_intro set (%s) -> intro not played" % ("match" if _match_skip_intro() else "solo"))
		_end_without_playing()
		return
	_votes.clear()
	_acked.clear()
	var networked := _is_networked()
	if networked:
		# Build the stage BEFORE scheduling: prepare() can take > 1 s and must not eat the lead time.
		_run_prepare(n)
	_host_start_msec = Time.get_ticks_msec()
	var delay := start_delay_sec if networked else 0.0
	_host_deadline_usec = Time.get_ticks_usec() + int(delay * 1000000.0)
	_log("host start: players=%d delay=%.2f" % [n, delay])
	_broadcast(&"_rpc_start_intro", [delay, n, 0.0, _host_deadline_usec])


## Advance timers and the skip hold. `held` = skip key currently held this frame.
func tick(delta: float, held: bool) -> void:
	_since_ready += delta
	_clock_sync_tick()
	if auto_trigger and not _triggered and _is_host() and _uses_fallback_trigger():
		var expected := maxi(get_player_count(), 1)
		var spawned := maxi(_players_spawned, _count_player_nodes())
		if (_since_ready >= FALLBACK_MIN_WAIT_SEC and spawned >= expected) or _since_ready >= FALLBACK_TIMEOUT_SEC:
			_log("fallback trigger (no Match intro hook): spawned=%d expected=%d t=%.1f" % [spawned, expected, _since_ready])
			host_start_intro()
	match _state:
		State.PENDING:
			_start_countdown -= delta
			# Never begin in the frame that ran prepare(): that frame's stall would be in the director's next delta.
			if Time.get_ticks_usec() >= _deadline_usec and Engine.get_process_frames() > _prepare_frame:
				_begin_local_playback(true)
		State.PLAYING:
			_elapsed += delta
			_update_hold(delta, held)
			# Safety net: director stopped without emitting cutscene_finished -> treat as natural end.
			if _state == State.PLAYING and _elapsed - _start_offset > 0.25 and director != null \
					and director.has_method(&"is_playing") and not bool(director.call(&"is_playing")):
				_log("director stopped without cutscene_finished -> finishing")
				_on_director_finished(INTRO_ID, false)
				return
			if _is_host() and _elapsed > _watchdog_limit():
				_log("watchdog: intro overran, forcing skip")
				_broadcast(&"_rpc_skip", [])


## Local player finished holding skip (also callable directly).
func cast_local_vote() -> void:
	if _voted or (_state != State.PLAYING and _state != State.PENDING):
		return
	_voted = true
	if overlay != null and overlay.has_method(&"set_skip_progress"):
		overlay.call(&"set_skip_progress", 1.0)
	# Host knows the live vote population; clients trust the player count the host sent with the start.
	var solo := _vote_population() <= 1 if _is_host() else _player_count <= 1
	if solo:
		_log("solo skip")
		if _is_host():
			_broadcast(&"_rpc_skip", [])
		else:
			_apply_skip()
		return
	if _is_host():
		register_vote(multiplayer.get_unique_id())
	else:
		_log("vote -> host")
		_rpc_vote_skip.rpc_id(1)


## Host: count a skip vote from `peer_id`. Returns true if the vote triggered the skip.
func register_vote(peer_id: int) -> bool:
	if not _is_host():
		return false
	if _state != State.PLAYING and _state != State.PENDING:
		return false
	_votes[peer_id] = true
	return _host_eval_votes()


## Host: a peer left; drop its vote/ACK and recompute the majority.
func handle_peer_left(peer_id: int) -> bool:
	if not _is_host():
		return false
	_votes.erase(peer_id)
	_acked.erase(peer_id)
	if _state != State.PLAYING and _state != State.PENDING:
		return false
	return _host_eval_votes()


## Players in the match (stand-in count for the start). See _vote_population() for the vote's n.
func get_player_count() -> int:
	if player_count_override > 0:
		return clampi(player_count_override, 1, 5)
	var connected := 1
	if _is_networked():
		connected = multiplayer.get_peers().size() + 1
	var net := get_node_or_null("/root/Net")
	if net != null and &"players" in net:
		var p: Variant = net.get(&"players")
		if p is Dictionary and (p as Dictionary).size() > 0:
			var np := (p as Dictionary).size()
			# Net.players may lag a disconnect by a frame: never count more than are connected.
			return clampi(mini(np, connected) if _is_networked() else np, 1, 5)
	return clampi(connected, 1, 5)


## True if the local player asked to skip intros (Settings gameplay.skip_intro or --skip_intro CLI).
func wants_skip_intro() -> bool:
	if settings_override.has("skip_intro"):
		return bool(settings_override["skip_intro"])
	var s := get_node_or_null("/root/Settings")
	if s != null and s.has_method(&"get_value"):
		var v: Variant = s.call(&"get_value", &"gameplay", &"skip_intro", false)
		if v != null and bool(v):
			return true
	return _cli_skip_intro()


# =====================================================================================
# RPCs (all on <world>/IntroSync)
# =====================================================================================

@rpc("authority", "call_local", "reliable")
func _rpc_start_intro(delay_sec: float, player_count: int, start_offset_sec: float, host_deadline_usec: int) -> void:
	if _state != State.IDLE:
		return
	_triggered = true
	_player_count = clampi(player_count, 1, 5)
	var now := Time.get_ticks_usec()
	var how := ""
	if _is_host() or not _is_networked():
		# Our own clock: the scheduled host deadline is authoritative.
		_deadline_usec = host_deadline_usec if host_deadline_usec > 0 else now + int(maxf(delay_sec, 0.0) * 1000000.0)
		_start_offset = maxf(start_offset_sec, 0.0)
		how = "host clock"
	elif _clock_samples > 0 and host_deadline_usec > 0 and start_offset_sec <= 0.0:
		# Synced clock: start at the host's scheduled instant; any lateness (late packet, stall)
		# is turned into a seek offset when playback begins.
		_deadline_usec = host_deadline_usec - _clock_offset_usec
		_start_offset = 0.0
		var naive := now + int(maxf(delay_sec, 0.0) * 1000000.0)
		if absi(_deadline_usec - naive) > 3000000:
			# Clock estimate is nonsense (should never differ by >3 s): fall back.
			how = "fallback (clock off by %.2f s)" % (float(_deadline_usec - naive) / 1000000.0)
			_deadline_usec = naive - _rtt_half_usec()
		else:
			how = "synced clock (rtt %.1f ms, %d samples)" % [_clock_best_rtt_usec / 1000.0, _clock_samples]
	else:
		_deadline_usec = now + int(maxf(delay_sec, 0.0) * 1000000.0) - _rtt_half_usec()
		_start_offset = maxf(start_offset_sec, 0.0)
		how = "receipt + delay - rtt/2"
	_start_countdown = float(_deadline_usec - now) / 1000000.0
	_state = State.PENDING
	_log("start received: players=%d delay=%.2f offset=%.2f -> begins in %.3f s (%s)" % [_player_count, delay_sec, start_offset_sec, _start_countdown, how])
	if _is_networked():
		if not _is_host():
			_rpc_ack_start.rpc_id(1)
		# Pre-warm the stage during the lead time so play_cutscene() is cheap at the deadline (host did it already).
		if not _prepared:
			_run_prepare(_player_count)
		# Playback begins from tick() in a later frame.
	elif Time.get_ticks_usec() >= _deadline_usec:
		_begin_local_playback(false)
	elif not _prepared:
		_run_prepare(_player_count)   # offline with a lead time (tests): same pre-warm path as networked


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ack_start() -> void:
	if not _is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if _state != State.PENDING and _state != State.PLAYING:
		return
	_acked[sender] = true
	_votes_needed = _needed_for(_vote_population())
	_log("ack from peer %d (population %d)" % [sender, _vote_population()])
	if _state == State.PLAYING:
		_host_eval_votes()


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_clock_ping(client_usec: int) -> void:
	if not _is_host():
		return
	_rpc_clock_pong.rpc_id(multiplayer.get_remote_sender_id(), client_usec, Time.get_ticks_usec())


@rpc("authority", "call_remote", "unreliable")
func _rpc_clock_pong(client_usec: int, host_usec: int) -> void:
	var now := Time.get_ticks_usec()
	var rtt := now - client_usec
	if rtt < 0:
		return
	_clock_samples += 1
	if _clock_best_rtt_usec < 0 or rtt < _clock_best_rtt_usec:
		_clock_best_rtt_usec = rtt
		_clock_offset_usec = host_usec + rtt / 2 - now


@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote_skip() -> void:
	if not _is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not _acked.has(sender):
		_log("vote from peer %d ignored (not in the intro)" % sender)
		return
	_log("vote from peer %d" % sender)
	register_vote(sender)


@rpc("authority", "call_local", "reliable")
func _rpc_vote_count(votes: int, needed: int) -> void:
	_votes_needed = needed
	if overlay != null and overlay.has_method(&"set_skip_votes"):
		overlay.call(&"set_skip_votes", votes, needed)
	skip_votes_changed.emit(votes, needed)


@rpc("authority", "call_local", "reliable")
func _rpc_skip() -> void:
	_log("skip received")
	_apply_skip()


## Host's intro ended naturally: clients still playing (a few ms behind) end now, unskipped.
@rpc("authority", "call_remote", "reliable")
func _rpc_end_intro() -> void:
	if _state != State.PLAYING and _state != State.PENDING:
		return
	_log("host intro ended -> ending locally")
	_force_finish(false)


# =====================================================================================
# Internals
# =====================================================================================

func _run_prepare(pc: int) -> void:
	_prepared = true
	_prepare_frame = Engine.get_process_frames()
	if director == null or not director.has_method(&"prepare"):
		return
	var t0 := Time.get_ticks_usec()
	director.call(&"prepare", INTRO_ID, {"player_count": pc})
	_last_prepare_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_log("director.prepare() took %.1f ms" % _last_prepare_ms)


func _begin_local_playback(from_tick: bool) -> void:
	if _skip_requested:
		_finish_local(true)
		return
	_state = State.PLAYING
	add_to_group(CINEMATIC_GROUP)
	# Catch up by however late we are vs the schedule (frame hitch, late packet). Measured from the start of
	# this frame's _process: the director's next delta covers the rest of this frame, so it isn't counted twice.
	var now_usec := Time.get_ticks_usec()
	var ref_usec := now_usec
	if from_tick and _frame_start_usec > 0 and _frame_start_usec <= now_usec and now_usec - _frame_start_usec < 250000:
		ref_usec = _frame_start_usec
	_last_lateness_sec = maxf(float(ref_usec - _deadline_usec) / 1000000.0, 0.0) if _deadline_usec > 0 else 0.0
	if _last_lateness_sec > 0.004:
		_start_offset += _last_lateness_sec
	_content_zero_unix = Time.get_unix_time_from_system() - _start_offset - float(now_usec - ref_usec) / 1000000.0
	_elapsed = _start_offset
	_hold = 0.0
	var ok := false
	if director != null and director.has_method(&"play_cutscene"):
		var ctx := {"player_count": _player_count, "start_offset_sec": _start_offset}
		ok = bool(director.call(&"play_cutscene", INTRO_ID, ctx))
	_last_play_call_ms = float(Time.get_ticks_usec() - now_usec) / 1000.0
	_log("playback began: late %.1f ms, offset %.3f s, play_cutscene() took %.1f ms" % [_last_lateness_sec * 1000.0, _start_offset, _last_play_call_ms])
	if not ok:
		_log("director missing or refused intro -> finishing immediately")
		_finish_local(false)
		return
	if overlay != null:
		if overlay.has_method(&"set_skip_hint_text"):
			overlay.call(&"set_skip_hint_text", "Hold SPACE to skip" if _player_count <= 1 else "Hold SPACE to vote skip")
		if overlay.has_method(&"set_skip_hint_visible"):
			overlay.call(&"set_skip_hint_visible", true)
		if overlay.has_method(&"set_skip_votes"):
			overlay.call(&"set_skip_votes", 0, _needed_for(_player_count) if _player_count > 1 else 0)
	intro_started.emit(_player_count, _start_offset)
	if _is_host() and _is_networked():
		# Peers that never ACKed are not in the vote: publish the real "needed".
		var pop := _vote_population()
		_votes_needed = _needed_for(pop)
		if pop != _player_count:
			_broadcast(&"_rpc_vote_count", [_votes.size(), _votes_needed if pop > 1 else 0])
	if wants_skip_intro():
		_log("skip_intro preference -> auto-vote")
		cast_local_vote()


func _update_hold(delta: float, held: bool) -> void:
	if _voted:
		return
	if held:
		_hold += delta
	else:
		_hold = 0.0
	if overlay != null and overlay.has_method(&"set_skip_progress"):
		overlay.call(&"set_skip_progress", clampf(_hold / HOLD_SEC, 0.0, 1.0))
	if _hold >= HOLD_SEC:
		cast_local_vote()


func _needed_for(n: int) -> int:
	return int(floor(n / 2.0)) + 1   # smallest v with v*2 > n


## Host: number of players who are actually watching (host + connected peers that ACKed the start).
func _vote_population() -> int:
	if player_count_override > 0:
		return clampi(player_count_override, 1, 5)
	if not _is_networked():
		return get_player_count()
	var peers := multiplayer.get_peers()
	var n := 1
	for pid: Variant in _acked.keys():
		if peers.has(int(pid)):
			n += 1
	return clampi(n, 1, 5)


func _host_eval_votes() -> bool:
	var n := _vote_population()
	_votes_needed = _needed_for(n)
	var v := _votes.size()
	_log("votes %d/%d (players %d)" % [v, _votes_needed, n])
	_broadcast(&"_rpc_vote_count", [v, _votes_needed])
	if v * 2 > n:
		_broadcast(&"_rpc_skip", [])
		return true
	return false


func _apply_skip() -> void:
	if _state == State.DONE:
		return
	if _state != State.PLAYING:
		_skip_requested = true
		if _state == State.PENDING:
			_finish_local(true)
		return
	_was_skipped = true
	if director != null and director.has_method(&"skip_cutscene") and director.has_method(&"is_playing") and bool(director.call(&"is_playing")):
		director.call(&"skip_cutscene")   # emits cutscene_finished(id, true) -> _on_director_finished
	if _state != State.DONE:
		_finish_local(true)


## End locally regardless of the director (natural end from the host, Match moved on, host gone).
func _force_finish(skipped: bool) -> void:
	if _state == State.DONE:
		return
	var was_playing := _state == State.PLAYING
	_finish_local(skipped)   # DONE first: the director's cutscene_finished below is then ignored
	if was_playing and director != null and director.has_method(&"is_playing") and bool(director.call(&"is_playing")) \
			and director.has_method(&"skip_cutscene"):
		director.call(&"skip_cutscene")


func _on_director_finished(cutscene_id: StringName, was_skipped_flag: bool) -> void:
	if cutscene_id != INTRO_ID and String(cutscene_id) != "":
		return
	if _state != State.PLAYING:
		return
	if not was_skipped_flag and _is_host() and _is_networked():
		# Tell clients before Match changes state (Match sends its snapshot synchronously on begin()).
		_rpc_end_intro.rpc()
	_finish_local(was_skipped_flag)


func _finish_local(skipped: bool) -> void:
	if _state == State.DONE:
		return
	var was_playing := _state == State.PLAYING
	_state = State.DONE
	if not was_playing and _prepared and director != null and director.has_method(&"discard_prepared"):
		director.call(&"discard_prepared")
	_prepared = false
	if is_in_group(CINEMATIC_GROUP):
		remove_from_group(CINEMATIC_GROUP)
	_was_skipped = skipped or _was_skipped
	if overlay != null:
		if overlay.has_method(&"set_skip_hint_visible"):
			overlay.call(&"set_skip_hint_visible", false)
		if overlay.has_method(&"set_skip_votes"):
			overlay.call(&"set_skip_votes", 0, 0)
	_log("finished (skipped=%s)" % str(_was_skipped))
	intro_finished.emit(_was_skipped)
	if _is_host():
		_notify_match()


func _end_without_playing() -> void:
	_state = State.DONE
	_was_skipped = true
	intro_finished.emit(true)
	_notify_match()


func _notify_match() -> void:
	if _match_notified:
		return
	_match_notified = true
	var m := _match()
	if m == null:
		_log("no Match node; nothing to notify")
		return
	var method: StringName = &""
	if m.has_method(&"intro_finished"):
		method = &"intro_finished"
	elif m.has_method(&"begin"):
		method = &"begin"
	if method != &"":
		_log("Match.%s()" % method)
		m.call(method)
		match_hook_called.emit(method)


func _on_match_state_changed(state: Variant) -> void:
	var s := StringName(str(state))
	if s == &"intro":
		if auto_trigger and _is_host() and not _triggered:
			# Deferred: Match._enter_intro() calls begin() right after emitting when skip_intro is set.
			_deferred_host_start.call_deferred()
		return
	if s == &"lobby":
		# Back in the lobby (after results): allow the next match's intro. Ignored mid-intro (stale snapshot).
		if _state == State.DONE or (_state == State.IDLE and _triggered):
			_reset_for_next_match()
		return
	if _state == State.PENDING or _state == State.PLAYING:
		_log("Match left the intro (state %s) while %s -> ending" % [s, get_state_name()])
		if _is_host():
			_broadcast(&"_rpc_skip", [])
		else:
			_force_finish(true)


func _deferred_host_start() -> void:
	if _triggered or not _is_host():
		return
	host_start_intro()


func _reset_for_next_match() -> void:
	_log("match over -> intro latch reset")
	_state = State.IDLE
	_triggered = false
	_votes.clear()
	_acked.clear()
	_voted = false
	_was_skipped = false
	_skip_requested = false
	_match_notified = false
	_prepared = false
	_prepare_frame = -1
	_hold = 0.0
	_since_ready = 0.0
	_players_spawned = 0
	_content_zero_unix = 0.0


func _on_player_spawned(_peer_id: Variant = null, _node: Variant = null) -> void:
	_players_spawned += 1


func _on_peer_connected(peer_id: int) -> void:
	# Late joiners are excluded from a running/pending intro: no start is sent, they keep control of their
	# avatar, and they don't count toward the skip vote (only ACKed peers do).
	if _is_host() and (_state == State.PLAYING or _state == State.PENDING):
		_log("peer %d joined during the intro -> excluded (spawns into gameplay)" % peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if peer_id == 1 and not _is_host():
		# Host gone: just end locally so the camera is restored.
		_force_finish(true)
		return
	handle_peer_left(peer_id)


func _on_server_disconnected() -> void:
	_log("server disconnected -> ending locally")
	_force_finish(true)


## Wall time (unix seconds) at which intro time 0 happened locally; 0 if not started.
func get_content_zero_unix() -> float:
	return _content_zero_unix


## Diagnostics: {lateness_ms, prepare_ms, play_call_ms, clock_samples, clock_rtt_ms, clock_offset_ms, acked}.
func get_sync_stats() -> Dictionary:
	return {
		"lateness_ms": _last_lateness_sec * 1000.0,
		"prepare_ms": _last_prepare_ms,
		"play_call_ms": _last_play_call_ms,
		"clock_samples": _clock_samples,
		"clock_rtt_ms": _clock_best_rtt_usec / 1000.0,
		"clock_offset_ms": _clock_offset_usec / 1000.0,
		"acked": _acked.size(),
	}


func _clock_sync_tick() -> void:
	if _clock_samples >= CLOCK_SAMPLES_MAX or _state == State.DONE or _is_host() or not _is_networked():
		return
	var now := Time.get_ticks_usec()
	if now < _clock_next_ping_usec:
		return
	_clock_next_ping_usec = now + CLOCK_PING_INTERVAL_USEC
	_rpc_clock_ping.rpc_id(1, now)


func _rtt_half_usec() -> int:
	if _clock_best_rtt_usec >= 0:
		return _clock_best_rtt_usec / 2
	var p := multiplayer.multiplayer_peer if is_inside_tree() and multiplayer != null else null
	if p is ENetMultiplayerPeer:
		var hp: ENetPacketPeer = (p as ENetMultiplayerPeer).get_peer(1)
		if hp != null:
			return int(hp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) * 1000.0 * 0.5)
	return 0


func _broadcast(method: StringName, args: Array) -> void:
	if _is_networked():
		var rpc_args: Array = [method]
		rpc_args.append_array(args)
		callv(&"rpc", rpc_args)
	else:
		callv(method, args)


func _is_networked() -> bool:
	if not is_inside_tree():
		return false
	var mp := multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return false
	if mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _is_host() -> bool:
	if not is_inside_tree() or multiplayer == null:
		return true
	return multiplayer.is_server()


func _match() -> Node:
	if match_override != null:
		return match_override
	return get_node_or_null("/root/Match")


func _match_state() -> StringName:
	var m := _match()
	if m == null:
		return &""
	var st: Variant = m.get(&"state") if &"state" in m else null
	if st == null and m.has_method(&"get_state"):
		st = m.call(&"get_state")
	return StringName(str(st)) if st != null else &""


func _uses_fallback_trigger() -> bool:
	var m := _match()
	return m == null or not m.has_method(&"intro_finished")


func _match_skip_intro() -> bool:
	if settings_override.has("match_skip_intro"):
		return bool(settings_override["match_skip_intro"])
	var m := _match()
	if m != null and &"skip_intro" in m and bool(m.get(&"skip_intro")):
		return true
	var net := get_node_or_null("/root/Net")
	if net != null and &"match_config" in net:
		var mc: Variant = net.get(&"match_config")
		if mc is Dictionary:
			return bool((mc as Dictionary).get("skip_intro", false))
	return false


func _cli_skip_intro() -> bool:
	var net := get_node_or_null("/root/Net")
	if net != null:
		for prop in [&"skip_intro", &"cli_skip_intro"]:
			if prop in net:
				var v: Variant = net.get(prop)
				if v is bool:
					return v
		for prop in [&"cli", &"cli_flags", &"flags"]:
			if prop in net:
				var d: Variant = net.get(prop)
				if d is Dictionary and (d as Dictionary).has("skip_intro"):
					return bool((d as Dictionary)["skip_intro"])
	for a in OS.get_cmdline_user_args():
		if String(a) == "--skip_intro" or String(a) == "--skip-intro":
			return true
	return false


func _count_player_nodes() -> int:
	var tree := get_tree()
	return tree.get_nodes_in_group(&"player").size() if tree != null else 0


func _watchdog_limit() -> float:
	var total := DEFAULT_INTRO_LEN_SEC
	if director != null and director.has_method(&"get_total_duration"):
		var d := float(director.call(&"get_total_duration", INTRO_ID))
		if d > 0.0:
			total = d
	return total + WATCHDOG_PAD_SEC


func _read_skip_held() -> bool:
	if _state != State.PLAYING:
		return false
	# Don't treat typing (chat / text fields) as a skip hold.
	var vp := get_viewport()
	if vp != null:
		var focus := vp.gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return false
	if InputMap.has_action(&"cutscene_skip") and Input.is_action_pressed(&"cutscene_skip"):
		return true
	return Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_ESCAPE)


func _log(msg: String) -> void:
	if verbose:
		var pid := multiplayer.get_unique_id() if is_inside_tree() and multiplayer != null else 0
		print("[IntroSync %d] %s" % [pid, msg])
