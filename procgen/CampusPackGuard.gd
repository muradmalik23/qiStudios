extends RefCounted
## CampusPackGuard — serialises PackedScene.pack() across threads.
##
## Why: SceneState::pack() → PropertyUtils::get_property_default_value() →
## ClassDB::class_get_default_property_value(), which LAZILY fills a global,
## UNLOCKED HashMap (ClassDB::default_values) the first time a class is seen.
## Concurrent pack() calls on WorkerThreadPool threads (landmark prewarm jobs)
## corrupt that map → 0xc0000005 in the joiner right after NET_MATCH_LOADING
## (see docs/pve/requests/crash_to_map_pack_race.md).
##
## Rules:
##   * Never call PackedScene.pack() off the main thread except via
##     CampusPackGuard.pack(root).
##   * Call CampusPackGuard.warm_classes() on the MAIN thread before dispatching
##     any threaded builder (CampusLandmarkRegistry.prewarm_all does this), so
##     main-thread packs elsewhere (AssetRegistry) only READ the cache.
## Usage: const PackGuard := preload("res://procgen/CampusPackGuard.gd")

static var _mx: Mutex = Mutex.new()
static var _warmed: Dictionary = {}  # StringName -> true (guarded by _mx)
static var _base_warmed: bool = false

const BASE_CLASSES: Array[StringName] = [
	&"Node", &"Node3D", &"MeshInstance3D", &"MultiMeshInstance3D",
	&"StaticBody3D", &"AnimatableBody3D", &"RigidBody3D", &"CharacterBody3D",
	&"CollisionShape3D", &"CollisionPolygon3D", &"Area3D",
	&"OmniLight3D", &"SpotLight3D", &"DirectionalLight3D",
	&"Marker3D", &"Decal", &"GPUParticles3D", &"CPUParticles3D",
	&"Label3D", &"Sprite3D", &"AnimatedSprite3D", &"ReflectionProbe",
	&"CSGBox3D", &"CSGCylinder3D", &"CSGSphere3D", &"CSGMesh3D",
	&"CSGPolygon3D", &"CSGTorus3D", &"CSGCombiner3D",
	&"Skeleton3D", &"BoneAttachment3D", &"AnimationPlayer", &"AnimationTree",
	&"OccluderInstance3D", &"VisibleOnScreenNotifier3D",
	&"VisibleOnScreenEnabler3D", &"NavigationRegion3D", &"Path3D",
	&"PathFollow3D", &"RemoteTransform3D", &"Timer", &"AudioStreamPlayer3D",
	&"AudioStreamPlayer", &"GeometryInstance3D", &"VisualInstance3D",
	&"LightmapGI", &"VoxelGI", &"FogVolume", &"WorldEnvironment",
	&"Camera3D", &"RayCast3D", &"ShapeCast3D", &"PhysicalBone3D",
]


## Main thread: pre-fill ClassDB default-value cache for common node classes
## (plus every instantiable Node3D inheritor). Idempotent, cheap after first call.
static func warm_classes(extra: Array = []) -> void:
	_mx.lock()
	if not _base_warmed:
		_base_warmed = true
		for c in BASE_CLASSES:
			_warm_one_locked(c)
		for c in ClassDB.get_inheriters_from_class(&"Node3D"):
			var s := String(c)
			if s.begins_with("Editor") or s.begins_with("XR") or s.begins_with("OpenXR"):
				continue
			if ClassDB.can_instantiate(c):
				_warm_one_locked(StringName(c))
	for c in extra:
		_warm_one_locked(StringName(c))
	_mx.unlock()


static func _warm_one_locked(c: StringName) -> void:
	if _warmed.has(c):
		return
	_warmed[c] = true
	if not ClassDB.class_exists(c):
		return
	# One lookup fills the whole class (and its ancestors) in ClassDB's cache.
	ClassDB.class_get_property_default_value(c, &"name")


static func _warm_tree_locked(n: Node) -> void:
	_warm_one_locked(StringName(n.get_class()))
	for ch in n.get_children():
		_warm_tree_locked(ch)


## Any thread: pack `root` (owners must already be set) with all packs
## serialised and every class in the subtree pre-warmed under the lock.
static func pack(root: Node) -> PackedScene:
	var ps := PackedScene.new()
	_mx.lock()
	_warm_tree_locked(root)
	ps.pack(root)
	_mx.unlock()
	return ps
