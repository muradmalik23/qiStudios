extends Node3D
## RoadStreamer — the "RoadNetwork" root node built by RoadNetworkBuilder.build().
##
## Streams the baked road chunks (data/purdue/roads/chunk_*.bin, see RoadNetworkBuilder.gd for the format)
## around the active camera: chunks whose nearest point is within LOAD_RADIUS_M are built (time-sliced,
## nearest first), chunks beyond UNLOAD_RADIUS_M are freed. Bridge-deck collision is built once for the whole
## map and kept (the DEM is bare earth, so bridges need it everywhere for AI traffic).
## Street-name sign posts (graph.json "signs") are built with their chunk.
##
## Capture / tooling hooks: prime_at_position(pos) builds everything around pos synchronously and keeps pos
## as focus when there is no camera; force_update_streaming() runs a full unbudgeted update now.

const CHUNK_SIZE_M: float = 160.0
const HEADER_LAYER_BYTES: int = 36
const LOAD_RADIUS_M: float = 1250.0
const UNLOAD_RADIUS_M: float = 1400.0
const UPDATE_INTERVAL_S: float = 0.2
const FRAME_BUDGET_MS: float = 3.0
## MAP lod: chunk files are read + decoded on WorkerThreadPool (read_chunk is pure data); the main thread only
## builds the ArrayMesh / nodes. At most this many reads in flight.
const MAX_READS_IN_FLIGHT: int = 4

const L_ASPHALT: int = 0
const L_CURBS: int = 1
const L_WHITE: int = 2
const L_YELLOW: int = 3
const L_XWALK: int = 4
const L_BRIDGE_DECK: int = 5
const L_BRIDGE_STRUCT: int = 6

const BASE_RANGE_M: float = 1250.0
const DETAIL_RANGE_M: float = 650.0
const SIGN_RANGE_M: float = 320.0

const SHADER_ASPHALT: String = "res://shaders/road_asphalt.gdshader"
const SHADER_MARKINGS: String = "res://shaders/road_markings.gdshader"
const SHADER_CURB: String = "res://shaders/road_curb.gdshader"
const PhysicsLayersScript: GDScript = preload("res://core/PhysicsLayers.gd")

var data_dir: String = "res://data/purdue/roads/"
var streaming_enabled: bool = true

var _files: Dictionary = {}  # Vector2i -> file name
var _loaded: Dictionary = {}  # Vector2i -> Node3D
var _signs_by_chunk: Dictionary = {}  # Vector2i -> Array[Dictionary]
var _materials: Dictionary = {}
var _focus: Vector3 = Vector3.ZERO
var _has_focus: bool = false
var _timer: float = 0.0
var _queue: Array[Vector2i] = []
var _sign_meshes: Dictionary = {}
var _sign_mat: StandardMaterial3D = null
var _pole_mat: StandardMaterial3D = null
# threaded chunk reads: key -> WorkerThreadPool task id; finished results land in _read_results under _read_mutex
var _read_tasks: Dictionary = {}
var _read_results: Dictionary = {}
var _read_mutex: Mutex = Mutex.new()
var _last_pos: Vector3 = Vector3.ZERO
var _has_last_pos: bool = false
# temporary stream foci (x, z, radius) from ChunkStreamer3D.get_stream_focus_points(), refreshed in _update
var _last_foci: PackedVector3Array = PackedVector3Array()
var _stream_stats: Dictionary = {"mounts": 0, "mount_max_ms": 0.0, "mount_last_ms": 0.0, "read_max_ms": 0.0,
	"frame_max_ms": 0.0, "frame_last_ms": 0.0, "sync_loads": 0}


func setup(index: Dictionary, graph: Dictionary, dir: String) -> void:
	data_dir = dir
	for ev: Variant in index.get("chunks", []):
		if ev is Dictionary:
			var e: Dictionary = ev
			_files[Vector2i(int(e.get("cx", 0)), int(e.get("cz", 0)))] = str(e.get("file", ""))
	for sv: Variant in graph.get("signs", []):
		if not (sv is Dictionary):
			continue
		var s: Dictionary = sv
		var p: Array = s.get("pos", [0, 0, 0])
		var key: Vector2i = Vector2i(floori(float(p[0]) / CHUNK_SIZE_M), floori(float(p[2]) / CHUNK_SIZE_M))
		if not _signs_by_chunk.has(key):
			_signs_by_chunk[key] = []
		(_signs_by_chunk[key] as Array).append(s)
	_build_bridge_collision(index)


func get_loaded_chunk_count() -> int:
	return _loaded.size()


func prime_at_position(pos: Vector3) -> void:
	_focus = pos
	_has_focus = true
	_update(pos, -1.0)


func force_update_streaming() -> void:
	var p: Variant = _viewer_position()
	if p != null:
		_update(p, -1.0)


## Builds every chunk (tests / offline tools). Heavy: ~2 M triangles.
func load_all() -> void:
	for key: Vector2i in _files:
		if not _loaded.has(key):
			_load_chunk(key)


func _process(delta: float) -> void:
	if not streaming_enabled:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL_S
		var p: Variant = _viewer_position()
		if p != null:
			_update(p, 0.0, true)
	if _queue.is_empty() and _read_tasks.is_empty():
		return
	var t0: int = Time.get_ticks_usec()
	# 1) mount finished reads (nearest-first order of _queue is not needed: reads are issued nearest first)
	_collect_reads(t0)
	# 2) issue new reads, nearest first
	while not _queue.is_empty() and _read_tasks.size() < MAX_READS_IN_FLIGHT:
		var key: Vector2i = _queue.pop_front()
		if _loaded.has(key) or _read_tasks.has(key):
			continue
		var path: String = data_dir + str(_files[key])
		_read_tasks[key] = WorkerThreadPool.add_task(_thread_read.bind(key, path), false, "RoadStreamer.read_chunk")
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_stream_stats["frame_last_ms"] = ms
	_stream_stats["frame_max_ms"] = maxf(float(_stream_stats["frame_max_ms"]), ms)


## Worker thread: decode one chunk file (no scene tree / no RenderingServer access).
func _thread_read(key: Vector2i, path: String) -> void:
	var t0: int = Time.get_ticks_usec()
	var layers: Dictionary = read_chunk(path)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_read_mutex.lock()
	_read_results[key] = layers
	_stream_stats["read_max_ms"] = maxf(float(_stream_stats["read_max_ms"]), ms)
	_read_mutex.unlock()


## Main thread: join completed read tasks and mount them within FRAME_BUDGET_MS (at least one per frame).
func _collect_reads(t0: int) -> void:
	var done: Array[Vector2i] = []
	for key: Vector2i in _read_tasks:
		if WorkerThreadPool.is_task_completed(int(_read_tasks[key])):
			done.append(key)
	var mounted: int = 0
	for key: Vector2i in done:
		if mounted > 0 and float(Time.get_ticks_usec() - t0) / 1000.0 > FRAME_BUDGET_MS:
			break
		var layers: Dictionary = _take_read(key)
		if _loaded.has(key):
			continue
		if _has_last_pos and _chunk_distance(key, Vector2(_last_pos.x, _last_pos.z)) > UNLOAD_RADIUS_M \
				and not _near_stream_focus(key, UNLOAD_RADIUS_M - LOAD_RADIUS_M):
			continue  # walked away while it was being read
		_mount_chunk(key, layers)
		mounted += 1


## Waits for (joins) the read task of key and returns its decoded layers.
func _take_read(key: Vector2i) -> Dictionary:
	if _read_tasks.has(key):
		WorkerThreadPool.wait_for_task_completion(int(_read_tasks[key]))
		_read_tasks.erase(key)
	_read_mutex.lock()
	var layers: Dictionary = _read_results.get(key, {})
	_read_results.erase(key)
	_read_mutex.unlock()
	return layers


## Joins every in-flight chunk read (world teardown / quit: never free the streamer under a running task).
func wait_all_read_tasks() -> void:
	for key: Vector2i in _read_tasks.keys():
		WorkerThreadPool.wait_for_task_completion(int(_read_tasks[key]))
	_read_tasks.clear()
	_read_mutex.lock()
	_read_results.clear()
	_read_mutex.unlock()


func _exit_tree() -> void:
	wait_all_read_tasks()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		wait_all_read_tasks()


func get_stream_stats() -> Dictionary:
	_read_mutex.lock()
	var s: Dictionary = _stream_stats.duplicate()
	_read_mutex.unlock()
	s["loaded"] = _loaded.size()
	s["reads_in_flight"] = _read_tasks.size()
	s["queued"] = _queue.size()
	return s


func reset_stream_stats() -> void:
	_read_mutex.lock()
	for k: String in ["mount_max_ms", "read_max_ms", "frame_max_ms"]:
		_stream_stats[k] = 0.0
	_read_mutex.unlock()


func _viewer_position() -> Variant:
	var vp: Viewport = get_viewport()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null and cam.is_inside_tree():
			return cam.global_position
	if _has_focus:
		return _focus
	return null


## budget_ms < 0: load synchronously now; queue_only: only refresh the build queue.
func _update(pos: Vector3, budget_ms: float, queue_only: bool = false) -> void:
	var p2: Vector2 = Vector2(pos.x, pos.z)
	_last_pos = pos
	_has_last_pos = true
	_last_foci = _query_stream_foci()
	var want_d: Dictionary = {}  # Vector2i -> nearest distance (viewer or stream focus)
	var r_chunks: int = int(ceil(LOAD_RADIUS_M / CHUNK_SIZE_M)) + 1
	var c0: Vector2i = Vector2i(floori(pos.x / CHUNK_SIZE_M), floori(pos.z / CHUNK_SIZE_M))
	for dz: int in range(-r_chunks, r_chunks + 1):
		for dx: int in range(-r_chunks, r_chunks + 1):
			var key: Vector2i = c0 + Vector2i(dx, dz)
			if not _files.has(key) or _loaded.has(key):
				continue
			var d: float = _chunk_distance(key, p2)
			if d <= LOAD_RADIUS_M:
				want_d[key] = d
	for f: Vector3 in _last_foci:
		var fr: int = int(ceil(f.z / CHUNK_SIZE_M)) + 1
		var fc: Vector2i = Vector2i(floori(f.x / CHUNK_SIZE_M), floori(f.y / CHUNK_SIZE_M))
		for dz: int in range(-fr, fr + 1):
			for dx: int in range(-fr, fr + 1):
				var key: Vector2i = fc + Vector2i(dx, dz)
				if not _files.has(key) or _loaded.has(key):
					continue
				var fd: float = _chunk_distance(key, Vector2(f.x, f.y))
				if fd <= f.z and fd < float(want_d.get(key, INF)):
					want_d[key] = fd
	var want: Array = []
	for key: Vector2i in want_d:
		want.append([float(want_d[key]), key])
	want.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	# free far chunks (never inside a live stream focus)
	var drop: Array[Vector2i] = []
	for key: Vector2i in _loaded:
		if _chunk_distance(key, p2) > UNLOAD_RADIUS_M and not _near_stream_focus(key, UNLOAD_RADIUS_M - LOAD_RADIUS_M):
			drop.append(key)
	for key: Vector2i in drop:
		var n: Node3D = _loaded[key]
		_loaded.erase(key)
		if is_instance_valid(n):
			n.queue_free()
	_queue.clear()
	for w: Array in want:
		_queue.append(w[1])
	if queue_only:
		return
	if budget_ms < 0.0:
		while not _queue.is_empty():
			var key2: Vector2i = _queue.pop_front()
			if not _loaded.has(key2):
				_load_chunk(key2)


## Live temporary stream foci (x, z, radius) from the campus ChunkStreamer3D (Match CityBus pre-stream).
func _query_stream_foci() -> PackedVector3Array:
	if not is_inside_tree():
		return PackedVector3Array()
	var cs: Node = get_tree().get_first_node_in_group(&"campus_chunk_streamer")
	if cs != null and cs.has_method(&"get_stream_focus_points"):
		var fv: Variant = cs.call(&"get_stream_focus_points")
		if fv is PackedVector3Array:
			return fv
	return PackedVector3Array()


func _near_stream_focus(key: Vector2i, margin_m: float) -> bool:
	for f: Vector3 in _last_foci:
		if _chunk_distance(key, Vector2(f.x, f.y)) <= f.z + margin_m:
			return true
	return false


func _chunk_distance(key: Vector2i, p: Vector2) -> float:
	var x0: float = float(key.x) * CHUNK_SIZE_M
	var z0: float = float(key.y) * CHUNK_SIZE_M
	var dx: float = maxf(0.0, maxf(x0 - p.x, p.x - (x0 + CHUNK_SIZE_M)))
	var dz: float = maxf(0.0, maxf(z0 - p.y, p.y - (z0 + CHUNK_SIZE_M)))
	return sqrt(dx * dx + dz * dz)


# -----------------------------------------------------------------------------------------------------------
## Synchronous load (prime / force_update / load_all). Reuses an in-flight threaded read if there is one.
func _load_chunk(key: Vector2i) -> void:
	var layers: Dictionary
	if _read_tasks.has(key):
		layers = _take_read(key)
	else:
		layers = read_chunk(data_dir + str(_files[key]))
	_stream_stats["sync_loads"] = int(_stream_stats["sync_loads"]) + 1
	_mount_chunk(key, layers)


## Main-thread half of a chunk load: ArrayMeshes, MeshInstances, street signs.
func _mount_chunk(key: Vector2i, layers: Dictionary) -> void:
	var tm: int = Time.get_ticks_usec()
	var chunk: Node3D = Node3D.new()
	chunk.name = "RoadChunk_%d_%d" % [key.x, key.y]
	chunk.position = Vector3((float(key.x) + 0.5) * CHUNK_SIZE_M, 0.0, (float(key.y) + 0.5) * CHUNK_SIZE_M)
	add_child(chunk)
	_loaded[key] = chunk
	if not layers.is_empty():
		_add_group(chunk, "Base", layers, [L_ASPHALT, L_BRIDGE_DECK, L_BRIDGE_STRUCT], BASE_RANGE_M, true)
		_add_group(chunk, "Detail", layers, [L_CURBS, L_WHITE, L_YELLOW, L_XWALK], DETAIL_RANGE_M, false)
	if _signs_by_chunk.has(key):
		var signs_root: Node3D = Node3D.new()
		signs_root.name = "StreetSigns"
		chunk.add_child(signs_root)
		for s: Dictionary in _signs_by_chunk[key]:
			_build_sign(signs_root, s, chunk.position)
	var mms: float = float(Time.get_ticks_usec() - tm) / 1000.0
	_stream_stats["mounts"] = int(_stream_stats["mounts"]) + 1
	_stream_stats["mount_last_ms"] = mms
	_stream_stats["mount_max_ms"] = maxf(float(_stream_stats["mount_max_ms"]), mms)


func _add_group(chunk: Node3D, group_name: String, layers: Dictionary, ids: Array, range_m: float, base: bool) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	var has_bridge: bool = false
	for lid: int in ids:
		if not layers.has(lid):
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, layers[lid])
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material_for(lid))
		if lid == L_BRIDGE_DECK or lid == L_BRIDGE_STRUCT:
			has_bridge = true
	if mesh.get_surface_count() == 0:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = group_name
	mi.mesh = mesh
	mi.visibility_range_end = range_m
	mi.visibility_range_end_margin = 50.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (base and has_bridge) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	chunk.add_child(mi)


func _build_bridge_collision(index: Dictionary) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "BridgeCollision"
	add_child(holder)
	for ev: Variant in index.get("chunks", []):
		var e: Dictionary = ev
		var tris: Dictionary = e.get("tris", {})
		if not tris.has("bridge_deck"):
			continue
		var layers: Dictionary = read_chunk(data_dir + str(e.get("file", "")))
		if not layers.has(L_BRIDGE_DECK):
			continue
		var arrays: Array = layers[L_BRIDGE_DECK]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var faces: PackedVector3Array = PackedVector3Array()
		faces.resize(idx.size())
		for i: int in range(idx.size()):
			faces[i] = verts[idx[i]]
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "Bridge_%d_%d" % [int(e.get("cx", 0)), int(e.get("cz", 0))]
		body.position = Vector3((float(e.get("cx", 0)) + 0.5) * CHUNK_SIZE_M, 0.0, (float(e.get("cz", 0)) + 0.5) * CHUNK_SIZE_M)
		PhysicsLayersScript.configure_static(body)
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		holder.add_child(body)


func get_bridge_body_count() -> int:
	var h: Node = get_node_or_null("BridgeCollision")
	return h.get_child_count() if h != null else 0


func _material_for(lid: int) -> Material:
	if _materials.has(lid):
		return _materials[lid]
	var mat: ShaderMaterial = ShaderMaterial.new()
	match lid:
		L_ASPHALT:
			mat.shader = load(SHADER_ASPHALT)
		L_BRIDGE_DECK:
			mat.shader = load(SHADER_ASPHALT)
			mat.set_shader_parameter("draped_layer", 0.0)
		L_WHITE:
			mat.shader = load(SHADER_MARKINGS)
			mat.set_shader_parameter("paint_color", Color(0.86, 0.87, 0.86))
		L_YELLOW:
			mat.shader = load(SHADER_MARKINGS)
			mat.set_shader_parameter("paint_color", Color(0.93, 0.70, 0.12))
			mat.set_shader_parameter("wear_amount", 0.35)
		L_XWALK:
			mat.shader = load(SHADER_MARKINGS)
			mat.set_shader_parameter("paint_color", Color(0.90, 0.90, 0.88))
			mat.set_shader_parameter("wear_amount", 0.55)
		L_BRIDGE_STRUCT:
			mat.shader = load(SHADER_CURB)
			mat.set_shader_parameter("fade_start_m", 1000.0)
			mat.set_shader_parameter("fade_end_m", 1200.0)
			mat.set_shader_parameter("concrete_color", Color(0.58, 0.57, 0.55))
		_:
			mat.shader = load(SHADER_CURB)
	_materials[lid] = mat
	return mat


# -----------------------------------------------------------------------------------------------------------
# Street-name signs: galvanised pole + green MUTCD-style blades (one per street, parallel to it).
func _build_sign(parent: Node3D, s: Dictionary, chunk_origin: Vector3) -> void:
	if _sign_mat == null:
		_sign_mat = StandardMaterial3D.new()
		_sign_mat.albedo_color = Color(0.02, 0.36, 0.17)
		_sign_mat.roughness = 0.45
		_pole_mat = StandardMaterial3D.new()
		_pole_mat.albedo_color = Color(0.62, 0.64, 0.66)
		_pole_mat.metallic = 0.7
		_pole_mat.roughness = 0.4
	var p: Array = s.get("pos", [0, 0, 0])
	var post: Node3D = Node3D.new()
	post.name = "Sign_%d" % int(s.get("junction", 0))
	post.position = Vector3(float(p[0]), float(p[1]), float(p[2])) - chunk_origin
	parent.add_child(post)
	var pole: MeshInstance3D = MeshInstance3D.new()
	pole.mesh = _pole_mesh()
	pole.position = Vector3(0.0, 1.65, 0.0)
	pole.material_override = _pole_mat
	pole.visibility_range_end = SIGN_RANGE_M
	post.add_child(pole)
	var blades: Array = s.get("blades", [])
	for bi: int in range(blades.size()):
		var b: Dictionary = blades[bi]
		var text: String = str(b.get("text", ""))
		var dir: Array = b.get("dir", [1.0, 0.0])
		var blade_root: Node3D = Node3D.new()
		blade_root.position = Vector3(0.0, 3.05 - 0.26 * float(bi), 0.0)
		blade_root.rotation.y = atan2(-float(dir[1]), float(dir[0]))
		post.add_child(blade_root)
		var width: float = clampf(0.105 * float(text.length()) + 0.3, 0.9, 2.4)
		var blade: MeshInstance3D = MeshInstance3D.new()
		blade.mesh = _blade_mesh(width)
		blade.material_override = _sign_mat
		blade.visibility_range_end = SIGN_RANGE_M
		blade_root.add_child(blade)
		for side: int in [0, 1]:
			var lbl: Label3D = Label3D.new()
			lbl.text = text
			lbl.font_size = 64
			lbl.pixel_size = 0.0024
			lbl.outline_size = 0
			lbl.modulate = Color(0.96, 0.97, 0.96)
			lbl.shaded = true
			lbl.double_sided = false
			lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			lbl.position = Vector3(0.0, 0.0, 0.0135 if side == 0 else -0.0135)
			if side == 1:
				lbl.rotation.y = PI
			lbl.visibility_range_end = SIGN_RANGE_M * 0.6
			blade_root.add_child(lbl)


func _pole_mesh() -> Mesh:
	if not _sign_meshes.has("pole"):
		var m: CylinderMesh = CylinderMesh.new()
		m.top_radius = 0.035
		m.bottom_radius = 0.035
		m.height = 3.3
		m.radial_segments = 8
		m.rings = 1
		_sign_meshes["pole"] = m
	return _sign_meshes["pole"]


func _blade_mesh(width: float) -> Mesh:
	var key: String = "blade_%d" % int(round(width * 10.0))
	if not _sign_meshes.has(key):
		var m: BoxMesh = BoxMesh.new()
		m.size = Vector3(round(width * 10.0) / 10.0, 0.22, 0.025)
		_sign_meshes[key] = m
	return _sign_meshes[key]


# -----------------------------------------------------------------------------------------------------------
# Binary loading (QRDZ = u32 size + gzip(QRD1))
static func read_chunk(path: String) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(path):
		return out
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() >= 8 and bytes.slice(0, 4).get_string_from_ascii() == "QRDZ":
		var raw_size: int = bytes.decode_u32(4)
		bytes = bytes.slice(8).decompress(raw_size, FileAccess.COMPRESSION_GZIP)
	if bytes.size() < 12 or bytes.slice(0, 4).get_string_from_ascii() != "QRD1":
		push_warning("RoadStreamer: bad chunk %s" % path)
		return out
	var n_layers: int = bytes.decode_u32(8)
	var off: int = 12 + n_layers * HEADER_LAYER_BYTES
	for li: int in range(n_layers):
		var h: int = 12 + li * HEADER_LAYER_BYTES
		var lid: int = bytes.decode_u32(h)
		var vc: int = bytes.decode_u32(h + 4)
		var ic: int = bytes.decode_u32(h + 8)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _to_vec3(bytes, off, vc)
		off += vc * 12
		arrays[Mesh.ARRAY_NORMAL] = _to_vec3(bytes, off, vc)
		off += vc * 12
		arrays[Mesh.ARRAY_TEX_UV] = _to_vec2(bytes, off, vc)
		off += vc * 8
		arrays[Mesh.ARRAY_TEX_UV2] = _to_vec2(bytes, off, vc)
		off += vc * 8
		arrays[Mesh.ARRAY_INDEX] = bytes.slice(off, off + ic * 4).to_int32_array()
		off += ic * 4
		if vc > 0 and ic > 0:
			out[lid] = arrays
	return out


## Fast float32 -> PackedVector3Array: prepend a Variant header to the raw floats and decode natively.
static func _to_vec3(bytes: PackedByteArray, off: int, count: int) -> PackedVector3Array:
	var hdr: PackedByteArray = PackedByteArray()
	hdr.resize(8)
	hdr.encode_u32(0, TYPE_PACKED_VECTOR3_ARRAY)
	hdr.encode_u32(4, count)
	var v: Variant = bytes_to_var(hdr + bytes.slice(off, off + count * 12))
	if v is PackedVector3Array:
		return v
	var f: PackedFloat32Array = bytes.slice(off, off + count * 12).to_float32_array()
	var r: PackedVector3Array = PackedVector3Array()
	r.resize(count)
	for i: int in range(count):
		r[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return r


static func _to_vec2(bytes: PackedByteArray, off: int, count: int) -> PackedVector2Array:
	var hdr: PackedByteArray = PackedByteArray()
	hdr.resize(8)
	hdr.encode_u32(0, TYPE_PACKED_VECTOR2_ARRAY)
	hdr.encode_u32(4, count)
	var v: Variant = bytes_to_var(hdr + bytes.slice(off, off + count * 8))
	if v is PackedVector2Array:
		return v
	var f: PackedFloat32Array = bytes.slice(off, off + count * 8).to_float32_array()
	var r: PackedVector2Array = PackedVector2Array()
	r.resize(count)
	for i: int in range(count):
		r[i] = Vector2(f[i * 2], f[i * 2 + 1])
	return r
