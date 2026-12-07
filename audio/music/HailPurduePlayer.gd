extends AudioStreamPlayer
## One-shot player for the "hail_purdue_real" cue (HailPurdueArrangement.gd).
## Waits (non-blocking) for the cached/background render, plays it once on its bus, then frees itself.
## Logical lifetime is tracked by the clip length, not by `playing`, so it also behaves under the Dummy driver.
## No class_name (project rule). The music_enabled gate lives in MusicDirector / AudioDirector.

const Arr := preload("res://audio/music/HailPurdueArrangement.gd")
const MAX_WAIT_MS := 30000

signal cue_started
signal cue_finished

var base_volume_db: float = -2.0
var _t_created: int = 0
var _t_started: int = -1
var _len_ms: int = 0
var _fade_rate_db: float = 0.0   # dB per second while fading out (0 = not fading)
var _done := false


func _init() -> void:
	name = "HailPurdueCue"


func _ready() -> void:
	_t_created = Time.get_ticks_msec()
	volume_db = base_volume_db
	Arr.prewarm()
	set_process(true)
	_try_start()


func is_cue_active() -> bool:
	return not _done


func is_waiting_for_render() -> bool:
	return _t_started < 0 and not _done


func fade_out(sec: float = 1.0) -> void:
	if _done:
		return
	if _t_started < 0 or sec <= 0.0:
		_finish()
		return
	_fade_rate_db = 60.0 / maxf(0.05, sec)


func _try_start() -> void:
	if _t_started >= 0 or _done:
		return
	var s: AudioStreamWAV = Arr.get_stream()
	if s == null:
		return
	stream = s
	_len_ms = int(1000.0 * float(s.data.size()) / 4.0 / float(s.mix_rate))
	_t_started = Time.get_ticks_msec()
	if is_inside_tree():
		play()
	cue_started.emit()


func _process(delta: float) -> void:
	if _done:
		return
	if _t_started < 0:
		_try_start()
		if _t_started < 0 and Time.get_ticks_msec() - _t_created > MAX_WAIT_MS:
			push_warning("HailPurduePlayer: render did not finish in %d ms; cue skipped" % MAX_WAIT_MS)
			_finish()
		return
	if _fade_rate_db > 0.0:
		volume_db -= _fade_rate_db * delta
		if volume_db <= base_volume_db - 60.0:
			_finish()
			return
	if Time.get_ticks_msec() - _t_started > _len_ms + 250:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	stop()
	cue_finished.emit()
	queue_free()
