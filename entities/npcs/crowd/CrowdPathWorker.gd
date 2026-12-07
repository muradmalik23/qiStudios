extends RefCounted
## Worker-thread A* for the pedestrian crowd (PedestrianCrowdManager, client-local cosmetic).
##
## Thread safety: a job owns all of its scratch arrays. The graph data is passed in as snapshots taken on the
## main thread when the request is made: `nodes` / `comp` are copy-on-write packed arrays (a later write on the
## main thread copies, the worker keeps reading its snapshot) and `adj` is the walk graph's adjacency, which is
## immutable after the graph is built (nothing mutates it at runtime; the manager drains in-flight jobs before
## it drops or swaps its graph). No scene-tree access, no statics, no shared mutable state.
##
## Determinism: the result depends only on (graph, start, goal, max_expand), never on timing. Only the frame the
## result is applied on varies.

const STATUS_IDLE: int = 0
const STATUS_FOUND: int = 2
const STATUS_FAILED: int = 3

var status: int = STATUS_IDLE
var path := PackedInt32Array()
var expanded: int = 0

var _g := PackedFloat32Array()
var _came := PackedInt32Array()
var _seen := PackedInt32Array()
var _done := PackedInt32Array()
var _gen: int = 0
var _hf := PackedFloat32Array()
var _hn := PackedInt32Array()
var _hs: int = 0


## Size the scratch arrays (call on the main thread when the job is created so workers never allocate big arrays).
func prepare(n: int) -> void:
	if _seen.size() == n:
		return
	_g.resize(n)
	_came.resize(n)
	_seen.resize(n)
	_seen.fill(0)
	_done.resize(n)
	_done.fill(0)
	_gen = 0
	if _hf.size() < 256:
		_hf.resize(256)
		_hn.resize(256)


## Runs a complete bounded A* search. Safe to call from a WorkerThreadPool task.
func solve(nodes: PackedVector3Array, adj: Array, comp: PackedInt32Array, start: int, goal: int, max_expand: int) -> void:
	path = PackedInt32Array()
	expanded = 0
	var n: int = nodes.size()
	if start < 0 or goal < 0 or start >= n or goal >= n or adj.size() != n or (comp.size() == n and comp[start] != comp[goal]):
		status = STATUS_FAILED
		return
	if start == goal:
		path.append(start)
		status = STATUS_FOUND
		return
	prepare(n)
	_gen += 1
	if _gen > 2000000000:
		_seen.fill(0)
		_done.fill(0)
		_gen = 1
	var gen: int = _gen
	var gp: Vector3 = nodes[goal]
	_hs = 0
	_g[start] = 0.0
	_came[start] = -1
	_seen[start] = gen
	_push(start, nodes[start].distance_to(gp))
	var found: bool = false
	while _hs > 0:
		var u: int = _pop()
		if _done[u] == gen:
			continue
		_done[u] = gen
		if u == goal:
			found = true
			break
		expanded += 1
		if expanded > max_expand:
			break
		var pu: Vector3 = nodes[u]
		var gu: float = _g[u]
		var nb: PackedInt32Array = adj[u]
		for v: int in nb:
			if _done[v] == gen:
				continue
			var pv: Vector3 = nodes[v]
			var ng: float = gu + pu.distance_to(pv)
			if _seen[v] != gen or ng < _g[v]:
				_seen[v] = gen
				_g[v] = ng
				_came[v] = u
				_push(v, ng + pv.distance_to(gp))
	if not found:
		status = STATUS_FAILED
		return
	var out := PackedInt32Array()
	var cur: int = goal
	while cur != -1:
		out.append(cur)
		cur = _came[cur]
	out.reverse()
	path = out
	status = STATUS_FOUND


func _push(node: int, f: float) -> void:
	if _hs >= _hf.size():
		var cap: int = maxi(256, _hf.size() * 2)
		_hf.resize(cap)
		_hn.resize(cap)
	var i: int = _hs
	_hs += 1
	while i > 0:
		var parent: int = (i - 1) >> 1
		if _hf[parent] <= f:
			break
		_hf[i] = _hf[parent]
		_hn[i] = _hn[parent]
		i = parent
	_hf[i] = f
	_hn[i] = node


func _pop() -> int:
	var top: int = _hn[0]
	_hs -= 1
	if _hs == 0:
		return top
	var lf: float = _hf[_hs]
	var ln: int = _hn[_hs]
	var i: int = 0
	var half: int = _hs >> 1
	while i < half:
		var c: int = 2 * i + 1
		if c + 1 < _hs and _hf[c + 1] < _hf[c]:
			c += 1
		if _hf[c] >= lf:
			break
		_hf[i] = _hf[c]
		_hn[i] = _hn[c]
		i = c
	_hf[i] = lf
	_hn[i] = ln
	return top
