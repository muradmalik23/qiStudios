extends "res://tests/pve/match/wave_fakes/fake_spawn_api.gd"
## Test-only fake EnemyService with the budgeted spawn queue (queue_spawn / pending_spawn_count /
## cancel_queued). Drained manually by the test via drain_frame() so runs stay deterministic.

var budget_per_frame: int = 3
var _q: Array = []
var _ticket: int = 0
var per_frame_log: Array = []   # spawns per drain_frame() call
var cancelled: int = 0


func queue_spawn(type: StringName, pos: Vector3, opts: Dictionary = {}, callback: Callable = Callable()) -> int:
	_ticket += 1
	_q.append({t = type, p = pos, o = opts, cb = callback, k = _ticket})
	return _ticket


func pending_spawn_count() -> int:
	return _q.size()


func cancel_queued(ticket: int = -1) -> int:
	var before := _q.size()
	if ticket < 0:
		_q.clear()
	else:
		_q = _q.filter(func(d: Dictionary) -> bool: return int(d.k) != ticket)
	cancelled += before - _q.size()
	return before - _q.size()


func drain_frame() -> int:
	var done := 0
	while not _q.is_empty() and done < maxi(1, budget_per_frame):
		var d: Dictionary = _q.pop_front()
		var n: Node = spawn_enemy(StringName(d.t), d.p, d.o)
		done += 1
		var cb: Callable = d.cb
		if cb.is_valid():
			cb.call(n, int(d.k))
	if done > 0:
		per_frame_log.append(done)
	return done
