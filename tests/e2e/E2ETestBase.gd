extends Node

# Shared opaque-box E2E test base class for Protocol: Boilermaker.
# Zero compile-time coupling: dynamic runtime loading only, no global script class registration.
# Frozen contract defined in TEST_INFRA.md.

var _registered_tests: Array[Dictionary] = []
var _sub_suite_paths: Array[String] = []
var _current_errors: Array[String] = []
var _active_sandbox: Node3D = null
var _active_signal_cleanups: Array[Callable] = []
var _last_helper_error: String = ""


# =============================================================================
# Suite Metadata & Registration (Override in Subclasses)
# =============================================================================

func get_suite_name() -> String:
	return "E2ETestBase"


func get_tier() -> int:
	return 0


func register_tests() -> void:
	pass


func add_test(test_id: String, feature_id: String, test_fn: Callable) -> void:
	_registered_tests.append({
		"id": test_id,
		"feature": feature_id,
		"fn": test_fn,
	})


func add_sub_suite(script_path: String) -> void:
	_sub_suite_paths.append(script_path)


func get_last_helper_error() -> String:
	return _last_helper_error


# =============================================================================
# Suite Runner (Async, Isolated Per-Test Sandboxes)
# =============================================================================

func run_suite(filter_substr: String = "") -> Dictionary:
	var suite_start_ms: int = Time.get_ticks_msec()
	_registered_tests.clear()
	_sub_suite_paths.clear()
	register_tests()

	var results: Array[Dictionary] = []
	var total: int = 0
	var passed: int = 0
	var failed: int = 0
	var filter_lower: String = filter_substr.strip_edges().to_lower()

	# 1. Execute direct tests registered on this suite
	for entry: Dictionary in _registered_tests:
		var test_id: String = str(entry.get("id", "unnamed_test"))
		var feature_id: String = str(entry.get("feature", "UNKNOWN"))
		if not filter_lower.is_empty():
			var id_match: bool = test_id.to_lower().contains(filter_lower)
			var feat_match: bool = feature_id.to_lower().contains(filter_lower)
			if not id_match and not feat_match:
				continue

		_current_errors = []
		_last_helper_error = ""
		var t_start_ms: int = Time.get_ticks_msec()

		var fn_variant: Variant = entry.get("fn", Callable())
		if typeof(fn_variant) != TYPE_CALLABLE or not (fn_variant as Callable).is_valid():
			fail("Invalid test callable for '%s'" % test_id)
		else:
			var test_fn: Callable = fn_variant as Callable
			@warning_ignore("redundant_await")
			await test_fn.call()

		await _teardown_test()
		var t_dur_ms: int = Time.get_ticks_msec() - t_start_ms

		var errs_copy: Array[String] = []
		errs_copy.assign(_current_errors)
		var is_pass: bool = errs_copy.is_empty()

		total += 1
		if is_pass:
			passed += 1
		else:
			failed += 1

		results.append({
			"id": test_id,
			"feature": feature_id,
			"passed": is_pass,
			"errors": errs_copy,
			"duration_ms": t_dur_ms,
		})

	# 2. Execute delegated sub-suites (used by Tier1FeatureSuite / Tier2BoundarySuite)
	for script_path: String in _sub_suite_paths:
		var sub_start_ms: int = Time.get_ticks_msec()
		var sub_res: Resource = load_res(script_path)
		if sub_res == null or not (sub_res is Script):
			var load_errs: Array[String] = ["Failed to load sub-suite script: %s" % script_path]
			results.append({
				"id": "sub_suite_load::" + script_path.get_file(),
				"feature": "INFRA",
				"passed": false,
				"errors": load_errs,
				"duration_ms": Time.get_ticks_msec() - sub_start_ms,
			})
			total += 1
			failed += 1
			continue

		var sub_script: Script = sub_res as Script
		if not sub_script.can_instantiate():
			var inst_errs: Array[String] = ["Sub-suite script cannot be instantiated (parse/compile error): %s" % script_path]
			results.append({
				"id": "sub_suite_instantiate::" + script_path.get_file(),
				"feature": "INFRA",
				"passed": false,
				"errors": inst_errs,
				"duration_ms": Time.get_ticks_msec() - sub_start_ms,
			})
			total += 1
			failed += 1
			continue

		var child_obj: Variant = sub_script.call(&"new")
		if not is_instance_valid(child_obj) or not (child_obj is Node):
			if is_instance_valid(child_obj) and child_obj is Object and not (child_obj is RefCounted):
				(child_obj as Object).free()
			var node_errs: Array[String] = ["Sub-suite script does not instantiate a Node: %s" % script_path]
			results.append({
				"id": "sub_suite_type::" + script_path.get_file(),
				"feature": "INFRA",
				"passed": false,
				"errors": node_errs,
				"duration_ms": Time.get_ticks_msec() - sub_start_ms,
			})
			total += 1
			failed += 1
			continue

		var child_node: Node = child_obj as Node
		if not child_node.has_method(&"run_suite"):
			child_node.free()
			var meth_errs: Array[String] = ["Sub-suite missing run_suite() method: %s" % script_path]
			results.append({
				"id": "sub_suite_contract::" + script_path.get_file(),
				"feature": "INFRA",
				"passed": false,
				"errors": meth_errs,
				"duration_ms": Time.get_ticks_msec() - sub_start_ms,
			})
			total += 1
			failed += 1
			continue

		add_child(child_node)
		@warning_ignore("redundant_await")
		var sub_report_var: Variant = await child_node.call(&"run_suite", filter_substr)
		if is_instance_valid(child_node):
			child_node.queue_free()
		await step_frames(1)

		if typeof(sub_report_var) != TYPE_DICTIONARY:
			var rep_errs: Array[String] = ["Sub-suite run_suite() did not return Dictionary: %s" % script_path]
			results.append({
				"id": "sub_suite_report::" + script_path.get_file(),
				"feature": "INFRA",
				"passed": false,
				"errors": rep_errs,
				"duration_ms": Time.get_ticks_msec() - sub_start_ms,
			})
			total += 1
			failed += 1
			continue

		var sub_report: Dictionary = sub_report_var as Dictionary
		var sub_total: int = int(sub_report.get("total", 0))
		var sub_passed: int = int(sub_report.get("passed", 0))
		var sub_failed: int = int(sub_report.get("failed", 0))
		var sub_results_raw: Variant = sub_report.get("results", [])

		if filter_lower.is_empty() and sub_total <= 0:
			var empty_errs: Array[String] = ["Sub-suite registered 0 tests: %s" % script_path]
			results.append({
				"id": "sub_suite_empty::" + script_path.get_file(),
				"feature": "INFRA",
				"passed": false,
				"errors": empty_errs,
				"duration_ms": Time.get_ticks_msec() - sub_start_ms,
			})
			total += 1
			failed += 1
		else:
			total += sub_total
			passed += sub_passed
			failed += sub_failed
			if sub_results_raw is Array:
				for item: Variant in (sub_results_raw as Array):
					if item is Dictionary:
						results.append(item as Dictionary)

	return {
		"suite": get_suite_name(),
		"tier": get_tier(),
		"total": total,
		"passed": passed,
		"failed": failed,
		"duration_ms": Time.get_ticks_msec() - suite_start_ms,
		"results": results,
	}


func _teardown_test() -> void:
	for cleanup: Callable in _active_signal_cleanups:
		if cleanup.is_valid():
			cleanup.call()
	_active_signal_cleanups.clear()

	if _active_sandbox != null and is_instance_valid(_active_sandbox):
		_active_sandbox.queue_free()
		_active_sandbox = null
		await step_frames(1)


# =============================================================================
# Core Assertions
# =============================================================================

func fail(msg: String) -> void:
	_current_errors.append(msg)


func assert_true(cond: bool, msg: String) -> bool:
	if not cond:
		fail("assert_true failed: %s" % msg)
		return false
	return true


func assert_false(cond: bool, msg: String) -> bool:
	if cond:
		fail("assert_false failed: %s" % msg)
		return false
	return true


func assert_eq(actual: Variant, expected: Variant, msg: String) -> bool:
	if not _variants_equal(actual, expected):
		fail("assert_eq failed: %s (actual=%s [%s], expected=%s [%s])" % [
			msg,
			var_to_str(actual),
			type_string(typeof(actual)),
			var_to_str(expected),
			type_string(typeof(expected)),
		])
		return false
	return true


func assert_ne(actual: Variant, unexpected: Variant, msg: String) -> bool:
	if _variants_equal(actual, unexpected):
		fail("assert_ne failed: %s (value unexpectedly equals %s)" % [
			msg,
			var_to_str(unexpected),
		])
		return false
	return true


func assert_gt(actual: float, threshold: float, msg: String) -> bool:
	if is_nan(actual) or is_nan(threshold) or not (actual > threshold):
		fail("assert_gt failed: %s (actual=%s, expected > %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func assert_ge(actual: float, threshold: float, msg: String) -> bool:
	if is_nan(actual) or is_nan(threshold) or not (actual >= threshold):
		fail("assert_ge failed: %s (actual=%s, expected >= %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func assert_lt(actual: float, threshold: float, msg: String) -> bool:
	if is_nan(actual) or is_nan(threshold) or not (actual < threshold):
		fail("assert_lt failed: %s (actual=%s, expected < %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func assert_le(actual: float, threshold: float, msg: String) -> bool:
	if is_nan(actual) or is_nan(threshold) or not (actual <= threshold):
		fail("assert_le failed: %s (actual=%s, expected <= %s)" % [msg, str(actual), str(threshold)])
		return false
	return true


func assert_in_range(actual: float, min_val: float, max_val: float, msg: String) -> bool:
	if is_nan(actual) or is_nan(min_val) or is_nan(max_val) or actual < min_val or actual > max_val:
		fail("assert_in_range failed: %s (actual=%s, expected [%s, %s])" % [
			msg, str(actual), str(min_val), str(max_val),
		])
		return false
	return true


func assert_approx(actual: float, expected: float, eps: float, msg: String) -> bool:
	if is_nan(actual) or is_inf(actual) or is_nan(expected) or is_inf(expected) or is_nan(eps) or is_inf(eps) or eps < 0.0:
		fail("assert_approx failed (non-finite or negative eps): %s (actual=%s, expected=%s, eps=%s)" % [
			msg, str(actual), str(expected), str(eps),
		])
		return false
	if absf(actual - expected) > eps:
		fail("assert_approx failed: %s (actual=%s, expected=%s +- %s, diff=%s)" % [
			msg, str(actual), str(expected), str(eps), str(absf(actual - expected)),
		])
		return false
	return true


func assert_vec3_approx(actual: Vector3, expected: Vector3, eps: float, msg: String) -> bool:
	if not actual.is_finite() or not expected.is_finite() or is_nan(eps) or is_inf(eps) or eps < 0.0:
		fail("assert_vec3_approx failed (non-finite or negative eps): %s (actual=%s, expected=%s, eps=%s)" % [
			msg, str(actual), str(expected), str(eps),
		])
		return false
	var dist: float = actual.distance_to(expected)
	if dist > eps:
		fail("assert_vec3_approx failed: %s (actual=%s, expected=%s, dist=%s > eps=%s)" % [
			msg, str(actual), str(expected), str(dist), str(eps),
		])
		return false
	return true


func assert_not_null(val: Variant, msg: String) -> bool:
	if val == null:
		fail("assert_not_null failed (value is null): %s" % msg)
		return false
	if typeof(val) == TYPE_OBJECT and not is_instance_valid(val):
		fail("assert_not_null failed (freed/invalid Object): %s" % msg)
		return false
	return true


func assert_has(container: Variant, key_or_item: Variant, msg: String) -> bool:
	if container == null:
		fail("assert_has failed (container is null): %s" % msg)
		return false

	var ctype: int = typeof(container)
	var found: bool = false

	match ctype:
		TYPE_DICTIONARY:
			var d: Dictionary = container as Dictionary
			if d.has(key_or_item):
				found = true
			elif typeof(key_or_item) == TYPE_STRING_NAME and d.has(String(key_or_item)):
				found = true
			elif typeof(key_or_item) == TYPE_STRING and d.has(StringName(String(key_or_item))):
				found = true
		TYPE_ARRAY:
			for item: Variant in (container as Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_STRING, TYPE_STRING_NAME:
			var ktype_str: int = typeof(key_or_item)
			if ktype_str != TYPE_STRING and ktype_str != TYPE_STRING_NAME:
				fail("assert_has failed (expected String/StringName needle for %s container, got %s): %s" % [
					type_string(ctype), type_string(ktype_str), msg,
				])
				return false
			found = str(container).contains(str(key_or_item))
		TYPE_PACKED_STRING_ARRAY:
			for item: String in (container as PackedStringArray):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_INT32_ARRAY:
			for item: int in (container as PackedInt32Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_INT64_ARRAY:
			for item: int in (container as PackedInt64Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_FLOAT32_ARRAY:
			for item: float in (container as PackedFloat32Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_FLOAT64_ARRAY:
			for item: float in (container as PackedFloat64Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_BYTE_ARRAY:
			for item: int in (container as PackedByteArray):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_VECTOR2_ARRAY:
			for item: Vector2 in (container as PackedVector2Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_VECTOR3_ARRAY:
			for item: Vector3 in (container as PackedVector3Array):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_PACKED_COLOR_ARRAY:
			for item: Color in (container as PackedColorArray):
				if _variants_equal(item, key_or_item):
					found = true
					break
		TYPE_OBJECT:
			if is_instance_valid(container):
				var ktype_obj: int = typeof(key_or_item)
				if ktype_obj != TYPE_STRING and ktype_obj != TYPE_STRING_NAME:
					fail("assert_has failed (expected String/StringName member name for Object container, got %s): %s" % [
						type_string(ktype_obj), msg,
					])
					return false
				var obj: Object = container as Object
				var key_str: String = str(key_or_item)
				var key_sn: StringName = StringName(key_str)
				if obj.has_method(key_sn) or obj.has_signal(key_sn):
					found = true
				else:
					for prop: Dictionary in obj.get_property_list():
						if str(prop.get("name", "")) == key_str:
							found = true
							break
		_:
			fail("assert_has failed (unsupported container type %s): %s" % [type_string(ctype), msg])
			return false

	if not found:
		fail("assert_has failed: %s (item/key=%s not found in %s)" % [
			msg, var_to_str(key_or_item), type_string(ctype),
		])
		return false
	return true


func assert_file_exists(res_or_abs_path: String, msg: String) -> bool:
	var exists: bool = _path_exists(res_or_abs_path)
	if not exists:
		fail("assert_file_exists failed: %s (path='%s')" % [msg, res_or_abs_path])
		return false
	return true


# =============================================================================
# Dynamic Opaque-Box Engine Helpers (ZERO Compile-Time Coupling)
# =============================================================================

func get_autoload(autoload_name: StringName) -> Node:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(NodePath(String(autoload_name)))


func load_res(res_path: String) -> Resource:
	var p: String = res_path.strip_edges()
	if p.is_empty():
		return null
	if p.begins_with("res://") or p.begins_with("user://"):
		if ResourceLoader.exists(p):
			return ResourceLoader.load(p)
		var ext: String = p.get_extension().to_lower()
		var text_native: bool = (ext == "gd" or ext == "tscn" or ext == "tres" or ext == "gdshader" or ext == "shader")
		if text_native and FileAccess.file_exists(p):
			return ResourceLoader.load(p)
		return null
	if not FileAccess.file_exists(p):
		return null
	return ResourceLoader.load(p)


func instantiate_scene(res_path: String, parent: Node = null) -> Node:
	var res: Resource = load_res(res_path)
	if res == null or not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if inst == null:
		return null
	if parent != null and is_instance_valid(parent):
		parent.add_child(inst)
	else:
		get_test_sandbox().add_child(inst)
	return inst


func get_test_sandbox() -> Node3D:
	if _active_sandbox == null or not is_instance_valid(_active_sandbox):
		_active_sandbox = Node3D.new()
		_active_sandbox.name = "TestSandbox"
		add_child(_active_sandbox)
	return _active_sandbox


func step_frames(count: int = 1) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var n: int = maxi(0, count)
	for _i: int in range(n):
		await tree.process_frame


func step_physics(count: int = 1) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var n: int = maxi(0, count)
	for _i: int in range(n):
		await tree.physics_frame


func capture_signal(obj: Object, signal_name: StringName) -> Dictionary:
	var noop_disconnect: Callable = func() -> void:
		pass
	if obj == null or not is_instance_valid(obj) or not obj.has_signal(signal_name):
		return {
			"count": 0,
			"args": [],
			"last_args": [],
			"connected": false,
			"disconnect": noop_disconnect,
		}

	var record: Dictionary = {
		"count": 0,
		"args": [],
		"last_args": [],
		"connected": false,
		"disconnect": noop_disconnect,
	}

	var cb: Callable = func(...sig_args: Array) -> void:
		record["count"] = int(record["count"]) + 1
		var copied: Array = sig_args.duplicate()
		var history: Array = record["args"] as Array
		history.append(copied)
		record["last_args"] = copied

	var err: int = obj.connect(signal_name, cb)
	record["connected"] = (err == OK)

	if err == OK:
		var obj_id: int = obj.get_instance_id()
		var disconnect_fn: Callable = func() -> void:
			var target: Object = instance_from_id(obj_id)
			if target != null and is_instance_valid(target) and target.is_connected(signal_name, cb):
				target.disconnect(signal_name, cb)
			record["connected"] = false
			record["disconnect"] = noop_disconnect
		record["disconnect"] = disconnect_fn
		_active_signal_cleanups.append(disconnect_fn)

	return record


func read_text_file(res_or_abs_path: String) -> String:
	var resolved: String = _resolve_path_for_file_access(res_or_abs_path)
	if resolved.is_empty() or not FileAccess.file_exists(resolved):
		return ""
	var f: FileAccess = FileAccess.open(resolved, FileAccess.READ)
	if f == null:
		return ""
	var text: String = f.get_as_text()
	f.close()
	return text


func has_mesh_geometry(root: Node) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		elif cur is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = cur as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				if mmi.multimesh.mesh.get_surface_count() > 0 and mmi.multimesh.instance_count > 0:
					return true
		for child: Node in cur.get_children():
			stack.append(child)
	return false


func has_collision_shape(root: Node) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionShape3D:
			var cs: CollisionShape3D = cur as CollisionShape3D
			if cs.shape != null:
				return true
		elif cur is CollisionPolygon3D:
			var cp: CollisionPolygon3D = cur as CollisionPolygon3D
			if not cp.polygon.is_empty():
				return true
		for child: Node in cur.get_children():
			stack.append(child)
	return false


func find_nodes_by_class_or_name(root: Node, token: String) -> Array[Node]:
	var matches: Array[Node] = []
	if root == null or not is_instance_valid(root):
		return matches
	var tok_clean: String = token.strip_edges()
	if tok_clean.is_empty():
		return matches
	var tok_lower: String = tok_clean.to_lower()

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var matched: bool = false
		if cur.is_class(tok_clean) or cur.get_class().to_lower() == tok_lower:
			matched = true
		elif cur.name.to_lower().contains(tok_lower):
			matched = true
		else:
			var scr: Variant = cur.get_script()
			if scr is Script:
				var scr_obj: Script = scr as Script
				var global_name: String = String(scr_obj.get_global_name())
				if not global_name.is_empty() and global_name.to_lower() == tok_lower:
					matched = true
				elif scr_obj.resource_path.get_file().get_basename().to_lower() == tok_lower:
					matched = true
		if matched:
			matches.append(cur)
		# Preserve tree order by pushing children in reverse onto DFS stack
		var children: Array[Node] = cur.get_children()
		for i: int in range(children.size() - 1, -1, -1):
			stack.append(children[i])

	return matches


func verify_shader_compiles(shader_path: String, expected_uniforms: Array[String]) -> bool:
	_last_helper_error = ""
	if shader_path.strip_edges().is_empty() or not _path_exists(shader_path):
		_last_helper_error = "Shader file does not exist: %s" % shader_path
		return false

	var raw_code: String = read_text_file(shader_path)
	if raw_code.strip_edges().is_empty():
		_last_helper_error = "Shader file is empty: %s" % shader_path
		return false

	var clean_code: String = _strip_glsl_comments(raw_code)

	# 1. Verify valid shader_type declaration
	var re_type: RegEx = RegEx.new()
	re_type.compile("\\bshader_type\\s+(spatial|canvas_item|particles|sky|fog)\\s*;")
	if re_type.search(clean_code) == null:
		_last_helper_error = "Missing valid shader_type declaration in %s" % shader_path
		return false

	# 2. Verify balanced braces and parentheses, with at least one code block
	var brace_depth: int = 0
	var paren_depth: int = 0
	var brace_count: int = 0
	for i: int in range(clean_code.length()):
		var ch: String = clean_code.substr(i, 1)
		if ch == "{":
			brace_depth += 1
			brace_count += 1
		elif ch == "}":
			brace_depth -= 1
			if brace_depth < 0:
				_last_helper_error = "Unbalanced '}' in %s" % shader_path
				return false
		elif ch == "(":
			paren_depth += 1
		elif ch == ")":
			paren_depth -= 1
			if paren_depth < 0:
				_last_helper_error = "Unbalanced ')' in %s" % shader_path
				return false
	if brace_depth != 0 or paren_depth != 0 or brace_count < 1:
		_last_helper_error = "Unbalanced delimiters (brace=%d, paren=%d, blocks=%d) in %s" % [
			brace_depth, paren_depth, brace_count, shader_path,
		]
		return false

	# 3. Verify at least one canonical shader entry function
	var re_entry: RegEx = RegEx.new()
	re_entry.compile("\\bvoid\\s+(vertex|fragment|light|start|process|sky|fog)\\s*\\(\\s*\\)")
	if re_entry.search(clean_code) == null:
		_last_helper_error = "Missing shader entry point function in %s" % shader_path
		return false

	# 4. Extract declared global, instance, hint-sampler, and regular local uniforms up to ';'
	var source_globals: Dictionary = {}
	var source_instance_uniforms: Dictionary = {}
	var source_hint_samplers: Dictionary = {}
	var source_regular_locals: Dictionary = {}
	var re_uni: RegEx = RegEx.new()
	re_uni.compile("\\b(global\\s+|instance\\s+)?uniform\\s+(?:(?:lowp|mediump|highp)\\s+)?[A-Za-z_][A-Za-z0-9_]*\\s+([A-Za-z_][A-Za-z0-9_]*)([^;]*);")
	var re_hint_sampler: RegEx = RegEx.new()
	re_hint_sampler.compile("\\b(hint_depth_texture|hint_screen_texture|hint_normal_roughness_texture)\\b")
	var uni_matches: Array[RegExMatch] = re_uni.search_all(clean_code)
	for m: RegExMatch in uni_matches:
		var qualifier: String = m.get_string(1).strip_edges()
		var uname: String = m.get_string(2).strip_edges()
		var decl_tail: String = m.get_string(3)
		if qualifier == "global":
			source_globals[uname] = true
		elif qualifier == "instance":
			source_instance_uniforms[uname] = true
		elif re_hint_sampler.search(decl_tail) != null:
			source_hint_samplers[uname] = true
		else:
			source_regular_locals[uname] = true

	# 5. Load shader through Godot ResourceLoader & bind ShaderMaterial
	var shader: Shader = null
	if shader_path.begins_with("res://") or shader_path.begins_with("user://"):
		var loaded: Resource = load_res(shader_path)
		if loaded == null or not (loaded is Shader):
			_last_helper_error = "ResourceLoader failed to load Shader: %s" % shader_path
			return false
		shader = loaded as Shader
	else:
		shader = Shader.new()
		shader.code = raw_code

	if shader.code.strip_edges().is_empty():
		_last_helper_error = "Loaded Shader resource has empty code: %s" % shader_path
		return false

	if not shader.get_rid().is_valid():
		_last_helper_error = "Shader RID is invalid for %s" % shader_path
		return false

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = shader

	# 6. Reflect local uniforms & global shader parameters from engine
	# Godot 4.6 compiles shaders in both GPU and headless Dummy renderers and populates
	# get_shader_uniform_list(false) for valid shaders while returning [] on compile errors.
	var reflected_locals: Dictionary = {}
	var ul: Array = shader.get_shader_uniform_list(false)
	if ul.is_empty() and shader.get_rid().is_valid():
		ul = RenderingServer.get_shader_parameter_list(shader.get_rid())
	for item: Variant in ul:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			if d.has("name"):
				reflected_locals[str(d["name"])] = true

	var engine_globals: Dictionary = {}
	var global_list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	for gname: String in global_list:
		engine_globals[gname] = true

	if source_regular_locals.size() > 0:
		if reflected_locals.is_empty():
			_last_helper_error = "Shader compilation failed (reflected 0 local uniforms, expected %d) for %s" % [
				source_regular_locals.size(), shader_path,
			]
			return false
	elif not clean_code.contains("#include"):
		# Shader has 0 regular local uniforms (e.g. only hint samplers / globals):
		# probe compilation with an appended sentinel uniform so syntax errors still fail.
		var probe_shader: Shader = Shader.new()
		probe_shader.code = clean_code + "\nuniform float __e2e_compile_probe_u = 0.0;\n"
		var probe_ul: Array = probe_shader.get_shader_uniform_list(false)
		if probe_ul.is_empty():
			_last_helper_error = "Shader compilation failed (0-uniform probe reflected empty) for %s" % shader_path
			return false

	# 7. Unconditionally verify all declared global uniforms are registered in shader_globals
	for g_key: Variant in source_globals.keys():
		var g_name: String = str(g_key)
		var has_global: bool = (
			engine_globals.has(g_name)
			or ProjectSettings.has_setting("shader_globals/" + g_name)
		)
		if not has_global:
			_last_helper_error = "Global uniform '%s' declared in %s but not registered in shader_globals" % [
				g_name, shader_path,
			]
			return false

	# 8. Verify all expected uniforms (globals, instance uniforms, hint samplers, and regular locals)
	for expected_name: String in expected_uniforms:
		if source_globals.has(expected_name):
			# Already validated unconditionally against engine_globals / ProjectSettings above
			continue
		elif source_instance_uniforms.has(expected_name):
			# Godot 4.6 omits instance uniforms from get_shader_uniform_list();
			# declaration in source + clean compile (regular locals or sentinel probe) suffices.
			continue
		elif source_hint_samplers.has(expected_name):
			# Engine-bound hint samplers (hint_depth_texture, hint_screen_texture,
			# hint_normal_roughness_texture) are intentionally omitted from Godot's
			# get_shader_uniform_list(); declaration in source + clean compile suffices.
			continue
		else:
			if not source_regular_locals.has(expected_name):
				_last_helper_error = "Expected local uniform '%s' not found in %s" % [expected_name, shader_path]
				return false
			if not reflected_locals.has(expected_name):
				_last_helper_error = "Uniform '%s' missing from engine reflection for %s" % [expected_name, shader_path]
				return false

	return true


func verify_pcm_audio_frames(frames: PackedVector2Array, min_frames: int, min_abs_peak: float) -> bool:
	_last_helper_error = ""
	if min_frames < 0 or is_nan(min_abs_peak) or is_inf(min_abs_peak) or min_abs_peak < 0.0:
		_last_helper_error = "Invalid verify_pcm_audio_frames bounds"
		return false
	if frames.size() < min_frames:
		_last_helper_error = "PCM frame count %d < min_frames %d" % [frames.size(), min_frames]
		return false
	if min_frames > 0 and frames.is_empty():
		_last_helper_error = "PCM buffer is empty"
		return false

	var max_abs: float = 0.0
	for i: int in range(frames.size()):
		var sample: Vector2 = frames[i]
		if is_nan(sample.x) or is_inf(sample.x) or is_nan(sample.y) or is_inf(sample.y):
			_last_helper_error = "Non-finite PCM sample at index %d: %s" % [i, str(sample)]
			return false
		var peak: float = maxf(absf(sample.x), absf(sample.y))
		if peak > max_abs:
			max_abs = peak

	if max_abs < min_abs_peak:
		_last_helper_error = "PCM peak amplitude %.6f < min_abs_peak %.6f" % [max_abs, min_abs_peak]
		return false
	return true


func safe_call(obj: Object, method_name: StringName, args: Array = [], default_val: Variant = null) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return default_val
	if not obj.has_method(method_name):
		return default_val
	return obj.callv(method_name, args)


# =============================================================================
# Cross-Tier Autoload & AudioServer Baseline Snapshot / Restore
# =============================================================================

func capture_autoload_baseline() -> Dictionary:
	var baseline: Dictionary = {
		"game_state": {},
		"graphics_preset": &"",
		"audio_buses": {},
		"audio_synth": {},
		"campus_director": {},
		"mission_manager": {},
		"witt": {},
		"shader_globals": {},
	}

	# 1. GameState full canonical dictionary snapshot
	var gs: Node = _get_autoload_safe(&"GameState")
	if gs != null:
		if gs.has_method(&"to_dict"):
			var gs_bounds: Vector2i = _get_method_arg_bounds(gs, &"to_dict")
			if gs_bounds.x == 0:
				var gs_raw: Variant = gs.call(&"to_dict")
				if gs_raw is Dictionary:
					baseline["game_state"] = (gs_raw as Dictionary).duplicate(true)

	# 2. GraphicsPresetManager active preset name
	var gpm: Node = _get_autoload_safe(&"GraphicsPresetManager")
	var saved_preset: StringName = _read_graphics_preset_name(gpm, gs)
	baseline["graphics_preset"] = saved_preset

	# 3. AudioServer bus volumes, mute, and bypass states (incl. Music_Synthwave)
	var bus_snap: Dictionary = {}
	var bus_count: int = AudioServer.bus_count
	for idx: int in range(bus_count):
		var bname: String = AudioServer.get_bus_name(idx)
		if not bname.is_empty():
			bus_snap[bname] = {
				"volume_db": AudioServer.get_bus_volume_db(idx),
				"mute": AudioServer.is_bus_mute(idx),
				"bypass": AudioServer.is_bus_bypassing_effects(idx),
			}
	baseline["audio_buses"] = bus_snap

	# 4. AudioSynthesizer baseline runtime properties
	var synth: Node = _get_autoload_safe(&"AudioSynthesizer")
	if synth != null:
		var synth_snap: Dictionary = {}
		var synth_props: Array[String] = [
			"current_music_intensity",
			"current_radio_station",
			"is_music_ducked",
			"_current_duck_db",
			"_target_duck_db",
			"_applied_duck_db",
			"_current_heat_stars",
			"_boss_intensity_floor",
			"allow_dummy_driver_playback",
			"_music_base_volume_db",
		]
		for prop_name: String in synth_props:
			if _has_object_property(synth, prop_name):
				synth_snap[prop_name] = synth.get(prop_name)
		baseline["audio_synth"] = synth_snap

	# 5. CampusDirector baseline heat, Panopticon & Curse Protocol state
	var cd: Node = _get_autoload_safe(&"CampusDirector")
	if cd != null:
		var cd_snap: Dictionary = {
			"heat_score": 0.0,
			"panopticon_tracking": false,
			"panopticon_lock_progress": 0.0,
			"curse_disabled": false,
		}
		if cd.has_method(&"get_heat_score") and _get_method_arg_bounds(cd, &"get_heat_score").x == 0:
			cd_snap["heat_score"] = float(cd.call(&"get_heat_score"))
		if _has_object_property(cd, "_is_panopticon_tracking"):
			cd_snap["panopticon_tracking"] = bool(cd.get("_is_panopticon_tracking"))
		if _has_object_property(cd, "_panopticon_lock_progress"):
			cd_snap["panopticon_lock_progress"] = float(cd.get("_panopticon_lock_progress"))
		if cd.has_method(&"is_curse_disabled") and _get_method_arg_bounds(cd, &"is_curse_disabled").x == 0:
			cd_snap["curse_disabled"] = bool(cd.call(&"is_curse_disabled"))
		elif _has_object_property(cd, "curse_disabled"):
			cd_snap["curse_disabled"] = bool(cd.get("curse_disabled"))
		baseline["campus_director"] = cd_snap

	# 6. MissionManager baseline active side-activity / mission state
	var mm: Node = _get_autoload_safe(&"MissionManager")
	if mm != null:
		var mm_snap: Dictionary = {}
		if _has_object_property(mm, "active_side_activity_id"):
			mm_snap["active_side_activity_id"] = StringName(str(mm.get("active_side_activity_id")))
		baseline["mission_manager"] = mm_snap

	# 7. ProfessorWittAdvisor baseline freeroam edge flag
	var witt: Node = _get_autoload_safe(&"ProfessorWittAdvisor")
	if witt != null:
		var witt_snap: Dictionary = {}
		if _has_object_property(witt, "_was_freeroam"):
			witt_snap["_was_freeroam"] = bool(witt.get("_was_freeroam"))
		baseline["witt"] = witt_snap

	# 8. Canonical Global Shader Parameters (when readable on active renderer)
	var sg_snap: Dictionary = {}
	var registered_globals: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	for sg_name: StringName in [&"global_rain_wetness", &"global_corruption_pulse", &"global_panopticon_origin", &"global_emp_wave"]:
		if registered_globals.has(String(sg_name)):
			var sg_val: Variant = RenderingServer.global_shader_parameter_get(sg_name)
			if sg_val != null:
				sg_snap[String(sg_name)] = sg_val
	baseline["shader_globals"] = sg_snap

	return baseline


func restore_autoload_baseline(baseline: Dictionary) -> void:
	var gs: Node = _get_autoload_safe(&"GameState")
	var gpm: Node = _get_autoload_safe(&"GraphicsPresetManager")
	var cd: Node = _get_autoload_safe(&"CampusDirector")
	var mm: Node = _get_autoload_safe(&"MissionManager")
	var witt: Node = _get_autoload_safe(&"ProfessorWittAdvisor")
	var synth: Node = _get_autoload_safe(&"AudioSynthesizer")

	# 1. Restore GraphicsPresetManager (only re-apply if preset drifted)
	if gpm != null:
		if gpm.has_method(&"unregister_world_environment") and _get_method_arg_bounds(gpm, &"unregister_world_environment").x == 0:
			gpm.call(&"unregister_world_environment")
		var saved_preset: StringName = StringName(str(baseline.get("graphics_preset", "")))
		if saved_preset != &"":
			var cur_preset: StringName = _read_graphics_preset_name(gpm, gs)
			if cur_preset != saved_preset:
				if gpm.has_method(&"apply_preset_by_name"):
					var b_apply: Vector2i = _get_method_arg_bounds(gpm, &"apply_preset_by_name")
					if b_apply.x <= 1 and b_apply.y >= 1:
						gpm.call(&"apply_preset_by_name", saved_preset)
				elif gpm.has_method(&"set_preset"):
					var b_set: Vector2i = _get_method_arg_bounds(gpm, &"set_preset")
					if b_set.x <= 1 and b_set.y >= 1:
						gpm.call(&"set_preset", saved_preset)

	# 2. Restore CampusDirector heat, Panopticon tracking & Curse Protocol state
	var cd_snap_v: Variant = baseline.get("campus_director", {})
	var cd_snap: Dictionary = (cd_snap_v as Dictionary) if cd_snap_v is Dictionary else {}
	var saved_heat: float = float(cd_snap.get("heat_score", 0.0))
	var saved_tracking: bool = bool(cd_snap.get("panopticon_tracking", false))
	var saved_lock: float = float(cd_snap.get("panopticon_lock_progress", 0.0))
	var saved_curse_disabled: bool = bool(cd_snap.get("curse_disabled", false))
	if cd != null:
		var did_reset_cd: bool = false
		if cd.has_method(&"reset_director") and _get_method_arg_bounds(cd, &"reset_director").x == 0:
			cd.call(&"reset_director")
			did_reset_cd = true
		elif cd.has_method(&"reset_state") and _get_method_arg_bounds(cd, &"reset_state").x == 0:
			cd.call(&"reset_state")
			did_reset_cd = true

		if did_reset_cd:
			if saved_heat > 0.001 and cd.has_method(&"set_heat_score"):
				var b_sh_r: Vector2i = _get_method_arg_bounds(cd, &"set_heat_score")
				if b_sh_r.x <= 1 and b_sh_r.y >= 1:
					cd.call(&"set_heat_score", saved_heat)
			if (saved_tracking or saved_lock > 0.001) and cd.has_method(&"set_panopticon_lock"):
				var b_pl_r: Vector2i = _get_method_arg_bounds(cd, &"set_panopticon_lock")
				if b_pl_r.x <= 2 and b_pl_r.y >= 2:
					cd.call(&"set_panopticon_lock", saved_tracking, saved_lock)
			if saved_curse_disabled:
				if cd.has_method(&"set_curse_disabled"):
					var b_sc_r: Vector2i = _get_method_arg_bounds(cd, &"set_curse_disabled")
					if b_sc_r.x <= 1 and b_sc_r.y >= 1:
						cd.call(&"set_curse_disabled", true)
				elif _has_object_property(cd, "curse_disabled"):
					cd.set("curse_disabled", true)
		else:
			if cd.has_method(&"set_heat_score"):
				var b_sh: Vector2i = _get_method_arg_bounds(cd, &"set_heat_score")
				if b_sh.x <= 1 and b_sh.y >= 1:
					cd.call(&"set_heat_score", saved_heat)
			elif saved_heat <= 0.0 and cd.has_method(&"clear_heat") and _get_method_arg_bounds(cd, &"clear_heat").x == 0:
				cd.call(&"clear_heat")
			if cd.has_method(&"set_panopticon_lock"):
				var b_pl: Vector2i = _get_method_arg_bounds(cd, &"set_panopticon_lock")
				if b_pl.x <= 2 and b_pl.y >= 2:
					cd.call(&"set_panopticon_lock", saved_tracking, saved_lock)
			if cd.has_method(&"set_curse_disabled"):
				var b_sc: Vector2i = _get_method_arg_bounds(cd, &"set_curse_disabled")
				if b_sc.x <= 1 and b_sc.y >= 1:
					cd.call(&"set_curse_disabled", saved_curse_disabled)
			elif _has_object_property(cd, "curse_disabled"):
				cd.set("curse_disabled", saved_curse_disabled)

	# 3. Restore MissionManager active mission / free-roam / side-activity state
	var mm_snap_v: Variant = baseline.get("mission_manager", {})
	var mm_snap: Dictionary = (mm_snap_v as Dictionary) if mm_snap_v is Dictionary else {}
	if mm != null:
		if mm.has_method(&"reset_state") and _get_method_arg_bounds(mm, &"reset_state").x == 0:
			mm.call(&"reset_state")
		else:
			if mm.has_method(&"stop_side_activity") and _get_method_arg_bounds(mm, &"stop_side_activity").x == 0:
				mm.call(&"stop_side_activity")
			if _has_object_property(mm, "active_side_activity_id"):
				mm.set("active_side_activity_id", StringName(str(mm_snap.get("active_side_activity_id", ""))))

	# 4. Restore GameState canonical dict (player_position, rotation, preset, heat, unlocks, missions, etc.)
	var gs_snap_v: Variant = baseline.get("game_state", {})
	var gs_snap: Dictionary = (gs_snap_v as Dictionary) if gs_snap_v is Dictionary else {}
	if gs != null and not gs_snap.is_empty() and gs.has_method(&"from_dict"):
		var b_fd: Vector2i = _get_method_arg_bounds(gs, &"from_dict")
		if b_fd.x <= 1 and b_fd.y >= 1:
			gs.call(&"from_dict", gs_snap.duplicate(true))

	# 5. Restore ProfessorWittAdvisor session state (clears active cue, queue, cooldowns, one-shots)
	if witt != null:
		if witt.has_method(&"reset_session_state") and _get_method_arg_bounds(witt, &"reset_session_state").x == 0:
			witt.call(&"reset_session_state")
		else:
			if witt.has_method(&"dismiss_current_cue") and _get_method_arg_bounds(witt, &"dismiss_current_cue").x == 0:
				witt.call(&"dismiss_current_cue")
			if witt.has_method(&"reset_cooldowns") and _get_method_arg_bounds(witt, &"reset_cooldowns").x == 0:
				witt.call(&"reset_cooldowns")
			if _has_object_property(witt, "_active_cue_id"):
				witt.set("_active_cue_id", &"")
			if _has_object_property(witt, "_active_priority"):
				witt.set("_active_priority", -1)
			if _has_object_property(witt, "_active_remaining_sec"):
				witt.set("_active_remaining_sec", 0.0)
			if _has_object_property(witt, "_active_from_consult"):
				witt.set("_active_from_consult", false)
			if _has_object_property(witt, "_dequeue_delay_sec"):
				witt.set("_dequeue_delay_sec", 0.0)
			if _has_object_property(witt, "_cue_queue"):
				var q_val: Variant = witt.get("_cue_queue")
				if q_val is Array:
					(q_val as Array).clear()
			if _has_object_property(witt, "_cooldown_remaining"):
				var cd_val: Variant = witt.get("_cooldown_remaining")
				if cd_val is Dictionary:
					(cd_val as Dictionary).clear()
			if _has_object_property(witt, "_local_one_shots_seen"):
				var os_val: Variant = witt.get("_local_one_shots_seen")
				if os_val is Dictionary:
					(os_val as Dictionary).clear()

		# Re-apply baseline GameState.advisor_cues_seen if baseline was non-empty
		if gs != null and not gs_snap.is_empty():
			var baseline_seen: Variant = gs_snap.get("advisor_cues_seen", [])
			if baseline_seen is Array and not (baseline_seen as Array).is_empty() and gs.has_method(&"from_dict"):
				var b_fd2: Vector2i = _get_method_arg_bounds(gs, &"from_dict")
				if b_fd2.x <= 1 and b_fd2.y >= 1:
					gs.call(&"from_dict", gs_snap.duplicate(true))

		# Keep _was_freeroam in sync with restored GameState.is_freeroam to prevent spurious welcome cue
		if _has_object_property(witt, "_was_freeroam"):
			var witt_snap_v: Variant = baseline.get("witt", {})
			var witt_snap: Dictionary = (witt_snap_v as Dictionary) if witt_snap_v is Dictionary else {}
			var target_fr: bool = bool(witt_snap.get("_was_freeroam", false))
			if gs != null and _has_object_property(gs, "is_freeroam"):
				target_fr = bool(gs.get("is_freeroam"))
			witt.set("_was_freeroam", target_fr)

	# 6. Restore AudioSynthesizer (stop active voices/vocoder/pool, clear all timed duck sources)
	var synth_snap_v: Variant = baseline.get("audio_synth", {})
	var synth_snap: Dictionary = (synth_snap_v as Dictionary) if synth_snap_v is Dictionary else {}
	if synth != null:
		var voc_node: Node = synth.get_node_or_null("AureliusVocoder")
		if voc_node != null and voc_node.has_method(&"stop") and _get_method_arg_bounds(voc_node, &"stop").x == 0:
			voc_node.call(&"stop")
		var pool_node: Node = synth.get_node_or_null("SynthVoicePool")
		if pool_node != null and pool_node.has_method(&"stop_all") and _get_method_arg_bounds(pool_node, &"stop_all").x == 0:
			pool_node.call(&"stop_all")
		var adv_player: Node = synth.get_node_or_null("AdvisorVoicePlayer")
		if adv_player != null and adv_player.has_method(&"stop") and _get_method_arg_bounds(adv_player, &"stop").x == 0:
			adv_player.call(&"stop")
		var seq_node: Node = synth.get_node_or_null("SynthwaveSequencer")
		if seq_node != null:
			if seq_node.has_method(&"set_ducking"):
				var b_sd: Vector2i = _get_method_arg_bounds(seq_node, &"set_ducking")
				if b_sd.x <= 1 and b_sd.y >= 1:
					seq_node.call(&"set_ducking", 0.0)
			if seq_node.has_method(&"set_heat_level"):
				var b_shl: Vector2i = _get_method_arg_bounds(seq_node, &"set_heat_level")
				if b_shl.x <= 1 and b_shl.y >= 1:
					seq_node.call(&"set_heat_level", int(synth_snap.get("_current_heat_stars", 0)))
			if seq_node.has_method(&"set_driving_speed_mps"):
				var b_sds: Vector2i = _get_method_arg_bounds(seq_node, &"set_driving_speed_mps")
				if b_sds.x <= 1 and b_sds.y >= 1:
					seq_node.call(&"set_driving_speed_mps", 0.0)

		if synth.has_method(&"stop_all") and _get_method_arg_bounds(synth, &"stop_all").x == 0:
			synth.call(&"stop_all")
		if synth.has_method(&"stop_advisor_voice") and _get_method_arg_bounds(synth, &"stop_advisor_voice").x == 0:
			synth.call(&"stop_advisor_voice")
		if synth.has_method(&"unduck_music"):
			var b_um: Vector2i = _get_method_arg_bounds(synth, &"unduck_music")
			if b_um.x <= 1 and b_um.y >= 1:
				synth.call(&"unduck_music", 0.0)
			elif b_um.x == 0:
				synth.call(&"unduck_music")

		# Clear residual timed duck sources (e.g. DUCK_KEY_AURELIUS / EMP / RADIO / ADVISOR / MANUAL)
		if _has_object_property(synth, "_duck_sources"):
			var ds_val: Variant = synth.get("_duck_sources")
			if ds_val is Dictionary:
				(ds_val as Dictionary).clear()
			synth.set("_duck_sources", {})
		if _has_object_property(synth, "is_music_ducked"):
			synth.set("is_music_ducked", bool(synth_snap.get("is_music_ducked", false)))
		if _has_object_property(synth, "_current_duck_db"):
			synth.set("_current_duck_db", float(synth_snap.get("_current_duck_db", 0.0)))
		if _has_object_property(synth, "_target_duck_db"):
			synth.set("_target_duck_db", float(synth_snap.get("_target_duck_db", 0.0)))
		if _has_object_property(synth, "_applied_duck_db"):
			synth.set("_applied_duck_db", float(synth_snap.get("_applied_duck_db", 0.0)))
		if _has_object_property(synth, "_advisor_logical_playing"):
			synth.set("_advisor_logical_playing", false)
		if _has_object_property(synth, "_advisor_remaining_sec"):
			synth.set("_advisor_remaining_sec", 0.0)
		if _has_object_property(synth, "_current_advisor_clip_id"):
			synth.set("_current_advisor_clip_id", &"")
		if _has_object_property(synth, "current_radio_station"):
			synth.set("current_radio_station", str(synth_snap.get("current_radio_station", "")))
		if _has_object_property(synth, "current_music_intensity"):
			synth.set("current_music_intensity", int(synth_snap.get("current_music_intensity", 0)))
		if _has_object_property(synth, "_current_heat_stars"):
			synth.set("_current_heat_stars", int(synth_snap.get("_current_heat_stars", 0)))
		if _has_object_property(synth, "_boss_intensity_floor"):
			synth.set("_boss_intensity_floor", int(synth_snap.get("_boss_intensity_floor", 0)))
		if synth_snap.has("allow_dummy_driver_playback") and _has_object_property(synth, "allow_dummy_driver_playback"):
			synth.set("allow_dummy_driver_playback", bool(synth_snap["allow_dummy_driver_playback"]))
		if synth_snap.has("_music_base_volume_db") and _has_object_property(synth, "_music_base_volume_db"):
			synth.set("_music_base_volume_db", float(synth_snap["_music_base_volume_db"]))

	# 7. Restore AudioServer bus volumes, mute, and bypass states for all snapshotted buses
	var bus_snap_v: Variant = baseline.get("audio_buses", {})
	if bus_snap_v is Dictionary:
		var bus_snap: Dictionary = bus_snap_v as Dictionary
		for bname_var: Variant in bus_snap.keys():
			var bname_str: String = str(bname_var)
			var idx: int = AudioServer.get_bus_index(StringName(bname_str))
			if idx >= 0 and bus_snap[bname_var] is Dictionary:
				var binfo: Dictionary = bus_snap[bname_var] as Dictionary
				if binfo.has("volume_db"):
					AudioServer.set_bus_volume_db(idx, float(binfo["volume_db"]))
				if binfo.has("mute"):
					AudioServer.set_bus_mute(idx, bool(binfo["mute"]))
				if binfo.has("bypass"):
					AudioServer.set_bus_bypass_effects(idx, bool(binfo["bypass"]))

	# 8. Restore snapshotted global shader parameters (if any were readable)
	var sg_snap_v: Variant = baseline.get("shader_globals", {})
	if sg_snap_v is Dictionary and not (sg_snap_v as Dictionary).is_empty():
		var registered_globals: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
		var sg_snap: Dictionary = sg_snap_v as Dictionary
		for sg_key: Variant in sg_snap.keys():
			var sg_str: String = str(sg_key)
			if registered_globals.has(sg_str) and sg_snap[sg_key] != null:
				RenderingServer.global_shader_parameter_set(StringName(sg_str), sg_snap[sg_key])

	# 9. Release any stuck InputMap actions defensively
	for action_name: StringName in InputMap.get_actions():
		if Input.is_action_pressed(action_name):
			Input.action_release(action_name)


func _get_autoload_safe(autoload_name: StringName) -> Node:
	var found: Node = get_autoload(autoload_name)
	if found != null:
		return found
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var st: SceneTree = ml as SceneTree
		if st.root != null:
			return st.root.get_node_or_null(NodePath(String(autoload_name)))
	return null


func _has_object_property(obj: Object, prop_name: String) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop: Dictionary in obj.get_property_list():
		if str(prop.get("name", "")) == prop_name:
			return true
	return false


func _get_method_arg_bounds(obj: Object, method_name: StringName) -> Vector2i:
	if obj == null or not is_instance_valid(obj):
		return Vector2i(-1, -1)
	var target: String = String(method_name)
	for info: Dictionary in obj.get_method_list():
		if str(info.get("name", "")) == target:
			var args_v: Variant = info.get("args", [])
			var defs_v: Variant = info.get("default_args", [])
			var total: int = (args_v as Array).size() if args_v is Array else 0
			var defs: int = (defs_v as Array).size() if defs_v is Array else 0
			return Vector2i(maxi(0, total - defs), total)
	return Vector2i(-1, -1)


func _read_graphics_preset_name(gpm: Node, gs: Node) -> StringName:
	if gpm != null:
		if gpm.has_method(&"get_preset_name") and _get_method_arg_bounds(gpm, &"get_preset_name").x == 0:
			var name_v: Variant = gpm.call(&"get_preset_name")
			if name_v is StringName and (name_v as StringName) != &"":
				return name_v as StringName
			if name_v is String and not (name_v as String).strip_edges().is_empty():
				return StringName((name_v as String).strip_edges())
		if _has_object_property(gpm, "current_preset_name"):
			var cpn: StringName = StringName(str(gpm.get("current_preset_name")))
			if cpn != &"":
				return cpn
		if _has_object_property(gpm, "preset_name"):
			var pn: StringName = StringName(str(gpm.get("preset_name")))
			if pn != &"":
				return pn
	if gs != null and _has_object_property(gs, "graphics_preset"):
		var gsp: StringName = StringName(str(gs.get("graphics_preset")))
		if gsp != &"":
			return gsp
	return &""


# =============================================================================
# Internal Utilities
# =============================================================================

func _variants_equal(a: Variant, b: Variant) -> bool:
	var ta: int = typeof(a)
	var tb: int = typeof(b)

	# Exact 64-bit integer equality before float cross-comparison
	if ta == TYPE_INT and tb == TYPE_INT:
		return int(a) == int(b)

	# Numeric cross-comparison (int <-> float; essential for JSON numbers)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		var fa: float = float(a)
		var fb: float = float(b)
		if is_nan(fa) or is_nan(fb):
			return false
		return fa == fb

	# String <-> StringName cross-comparison
	if (ta == TYPE_STRING or ta == TYPE_STRING_NAME) and (tb == TYPE_STRING or tb == TYPE_STRING_NAME):
		return String(a) == String(b)

	if ta != tb:
		return false

	if ta == TYPE_NIL:
		return true

	if ta == TYPE_OBJECT:
		if not is_instance_valid(a) or not is_instance_valid(b):
			return false
		return a == b

	if ta == TYPE_ARRAY:
		var arr_a: Array = a as Array
		var arr_b: Array = b as Array
		if arr_a.size() != arr_b.size():
			return false
		for i: int in range(arr_a.size()):
			if not _variants_equal(arr_a[i], arr_b[i]):
				return false
		return true

	if ta == TYPE_DICTIONARY:
		var dict_a: Dictionary = a as Dictionary
		var dict_b: Dictionary = b as Dictionary
		if dict_a.size() != dict_b.size():
			return false
		for k: Variant in dict_a.keys():
			if not dict_b.has(k):
				return false
			if not _variants_equal(dict_a[k], dict_b[k]):
				return false
		return true

	return a == b


func _resolve_path_for_file_access(path_in: String) -> String:
	var p: String = path_in.strip_edges().replace("\\", "/")
	if p.is_empty():
		return ""
	if p.begins_with("res://") or p.begins_with("user://") or p.is_absolute_path():
		return p
	var root_abs: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	return root_abs.path_join(p)


func _path_exists(res_or_abs_path: String) -> bool:
	var p: String = res_or_abs_path.strip_edges().replace("\\", "/")
	if p.is_empty():
		return false
	if p.begins_with("res://") and ResourceLoader.exists(p):
		return true
	var resolved: String = _resolve_path_for_file_access(p)
	if FileAccess.file_exists(resolved):
		return true
	if p.begins_with("res://") or p.begins_with("user://"):
		var global_p: String = ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(global_p):
			return true
	return false


func _strip_glsl_comments(src: String) -> String:
	var out_chars: PackedStringArray = PackedStringArray()
	var n: int = src.length()
	var i: int = 0
	var in_block: bool = false
	var in_line: bool = false
	while i < n:
		var ch: String = src.substr(i, 1)
		var nxt: String = src.substr(i + 1, 1) if i + 1 < n else ""
		if in_block:
			if ch == "*" and nxt == "/":
				in_block = false
				i += 2
				out_chars.append(" ")
			else:
				if ch == "\n":
					out_chars.append("\n")
				i += 1
		elif in_line:
			if ch == "\n":
				in_line = false
				out_chars.append("\n")
			i += 1
		else:
			if ch == "/" and nxt == "*":
				in_block = true
				i += 2
			elif ch == "/" and nxt == "/":
				in_line = true
				i += 2
			else:
				out_chars.append(ch)
				i += 1
	return "".join(out_chars)
