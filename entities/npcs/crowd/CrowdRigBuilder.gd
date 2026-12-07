extends RefCounted
## Splits StudentAppearance.build_student() for the crowd's threaded rig builds:
##   build_parts()  - WORKER THREAD: random profile + body ArrayMesh from array data only. No Node creation,
##                    no scene-tree access; the only shared state it touches is StudentAppearance's material,
##                    which prime() creates on the main thread first and which is read-only afterwards.
##                    (StudentAppearance's mutable statics _lod_cache / _lod_profiles are not reached from here.)
##   assemble()     - MAIN THREAD: Student rig root, Skeleton3D, MeshInstance3D, mount nodes, setup_rig.
## Mirrors build_student(); if the visuals team exposes build_student_mesh(profile) -> Dictionary and
## assemble_student(profile, parts) -> Node3D, those are used instead.

static var _ok: int = -1          # -1 unknown, 0 unsupported, 1 local split, 2 visuals split API
static var _app_path: String = ""
static var _meshbuf: Variant = null
static var _rig: Variant = null
static var _bone_count: int = 0
static var _bone_names: Array = []
static var _bone_parents: Array = []


static func _has_static(app: Script, m: String) -> bool:
	for d: Dictionary in app.get_script_method_list():
		if String(d.get("name", "")) == m:
			return true
	return false


## MAIN THREAD. Resolves the split, caches inner classes / constants and primes the shared material.
static func prime(app: Script) -> bool:
	if app == null:
		return false
	if _ok >= 0 and _app_path == app.resource_path:
		return _ok > 0
	_app_path = app.resource_path
	_ok = 0
	if _has_static(app, "build_student_mesh") and _has_static(app, "assemble_student"):
		_ok = 2
	else:
		var cm: Dictionary = app.get_script_constant_map()
		if cm.has("MeshBuf") and cm.has("RIG") and _has_static(app, "_dims") and _has_static(app, "_build_body") \
				and _has_static(app, "shared_material") and _has_static(app, "_build_mount") and _has_static(app, "count_tris"):
			_meshbuf = cm["MeshBuf"]
			_rig = cm["RIG"]
			var rcm: Dictionary = (_rig as Script).get_script_constant_map() if _rig is Script else {}
			if rcm.has("BONE_COUNT") and rcm.has("BONE_NAMES") and rcm.has("BONE_PARENTS"):
				_bone_count = int(rcm["BONE_COUNT"])
				_bone_names = Array(rcm["BONE_NAMES"])
				_bone_parents = Array(rcm["BONE_PARENTS"])
				_ok = 1
	if _ok > 0 and _has_static(app, "shared_material"):
		app.call(&"shared_material")   # lazy static init happens here, never in a worker
	return _ok > 0


## WORKER THREAD. Returns {profile, mesh, d} (or {} on failure). Mesh/array data only.
static func build_parts(app: Script, s: int) -> Dictionary:
	var prof: Variant = app.call(&"random_profile", s)
	if typeof(prof) != TYPE_DICTIONARY:
		return {}
	var p: Dictionary = prof
	if _ok == 2:
		var r: Variant = app.call(&"build_student_mesh", p)
		if typeof(r) != TYPE_DICTIONARY:
			return {}
		(r as Dictionary)["profile"] = p
		return r
	if _ok != 1:
		return {}
	var d: Dictionary = app.call(&"_dims", p)
	var buf: Object = (_meshbuf as Object).call(&"new")
	app.call(&"_build_body", buf, p, d, 1)
	buf.call(&"scale_all", float(d["s"]))
	var mesh: ArrayMesh = buf.call(&"to_mesh", app.call(&"shared_material"), true)
	mesh.custom_aabb = AABB(Vector3(-1.0, -0.3, -1.2), Vector3(2.0, 2.7, 2.4))
	return {"profile": p, "mesh": mesh, "d": d}


## MAIN THREAD. Builds the node hierarchy around a worker-built body mesh (same layout as build_student()).
static func assemble(app: Script, parts: Dictionary) -> Node3D:
	if parts.is_empty():
		return null
	var p: Dictionary = parts["profile"]
	if _ok == 2:
		var n: Variant = app.call(&"assemble_student", p, parts)
		return n as Node3D
	var d: Dictionary = parts["d"]
	var root: Node3D = (_rig as Object).call(&"new")
	root.name = "Student"
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	var J: PackedVector3Array = d["joints"]
	for i in _bone_count:
		sk.add_bone(String(_bone_names[i]))
	for i in _bone_count:
		var par: int = int(_bone_parents[i])
		if par >= 0:
			sk.set_bone_parent(i, par)
		sk.set_bone_rest(i, Transform3D(Basis(), J[i] - (J[par] if par >= 0 else Vector3.ZERO)))
	sk.reset_bone_poses()
	root.add_child(sk)
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = parts["mesh"]
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	var mount_node: Node3D = null
	var wheels: Array = []
	var crank: Node3D = null
	var mk := String(p.get("mount", "none"))
	if mk != "none":
		var res: Array = app.call(&"_build_mount", mk, p, d)
		mount_node = res[0]
		wheels = res[1]
		crank = res[2]
		root.add_child(mount_node)
	root.call(&"setup_rig", sk, d, p, mount_node, wheels, crank)
	root.set_meta("tri_count", app.call(&"count_tris", root))
	return root
