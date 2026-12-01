extends "res://tests/e2e/E2ETestBase.gd"

# Tier 2 Boundary, Corner & Negative/Robustness Tests — Module 1: Engine, Shaders & World (F01-F06).
# 34 distinct opaque-box tests: F01(6) + F02(5) + F03(5) + F04(6) + F05(6) + F06(6).
# Strict parallel parse safety: zero parse-time preloads, zero external class_name/autoload globals,
# explicit static types on all Variant expressions, honest failures on missing/stubbed systems.

const CANONICAL_PRESETS: Array[StringName] = [
	&"RTX_ULTRA",
	&"HIGH",
	&"LAPTOP",
]

const EXPECTED_AUTOLOAD_ORDER: Array[String] = [
	"EventBus",
	"GameState",
	"GraphicsPresetManager",
	"AssetRegistry",
	"AudioSynthesizer",
	"CampusDirector",
	"MissionManager",
	"SaveManager",
	"ProfessorWittAdvisor",
]

const EXPECTED_AUDIO_BUSES: Array[StringName] = [
	&"Master",
	&"SFX_World",
	&"Vehicles",
	&"Music_Synthwave",
	&"Voice_Aurelius",
	&"Voice_Advisor",
]


func get_suite_name() -> String:
	return "t2_engine_world"


func get_tier() -> int:
	return 2


func register_tests() -> void:
	# F01 — Godot 4.6 Vulkan Forward+ & Jolt Stack (6 tests)
	add_test("t2_f01_physics_layers_bitmask_boundaries", "F01", Callable(self, "_test_f01_physics_layers_bitmask_boundaries"))
	add_test("t2_f01_inputmap_zero_conflict_bindings", "F01", Callable(self, "_test_f01_inputmap_zero_conflict_bindings"))
	add_test("t2_f01_project_jolt_tickrate_and_substeps_bounds", "F01", Callable(self, "_test_f01_project_jolt_tickrate_and_substeps_bounds"))
	add_test("t2_f01_autoload_init_order_and_zero_missing", "F01", Callable(self, "_test_f01_autoload_init_order_and_zero_missing"))
	add_test("t2_f01_shader_globals_exact_types_and_defaults", "F01", Callable(self, "_test_f01_shader_globals_exact_types_and_defaults"))
	add_test("t2_f01_audio_bus_layout_six_buses_and_limiter_ceiling", "F01", Callable(self, "_test_f01_audio_bus_layout_six_buses_and_limiter_ceiling"))

	# F02 — Runtime Graphics Preset Switcher (5 tests)
	add_test("t2_f02_invalid_unknown_preset_rejected_or_clamped", "F02", Callable(self, "_test_f02_invalid_unknown_preset_rejected_or_clamped"))
	add_test("t2_f02_headless_dummy_gpu_adapter_fallback", "F02", Callable(self, "_test_f02_headless_dummy_gpu_adapter_fallback"))
	add_test("t2_f02_preset_switch_without_world_environment_safe", "F02", Callable(self, "_test_f02_preset_switch_without_world_environment_safe"))
	add_test("t2_f02_laptop_preset_disables_heavy_gpu_features", "F02", Callable(self, "_test_f02_laptop_preset_disables_heavy_gpu_features"))
	add_test("t2_f02_rtx_ultra_vs_high_upper_bound_thresholds", "F02", Callable(self, "_test_f02_rtx_ultra_vs_high_upper_bound_thresholds"))

	# F03 — Hybrid Procedural + .glb Asset Registry (5 tests)
	add_test("t2_f03_missing_glb_fallback_to_procedural_mesh", "F03", Callable(self, "_test_f03_missing_glb_fallback_to_procedural_mesh"))
	add_test("t2_f03_invalid_empty_id_and_null_fallback_graceful", "F03", Callable(self, "_test_f03_invalid_empty_id_and_null_fallback_graceful"))
	add_test("t2_f03_procedural_mesh_cache_deduplication_and_non_empty", "F03", Callable(self, "_test_f03_procedural_mesh_cache_deduplication_and_non_empty"))
	add_test("t2_f03_vertex_color_channel_bounds_and_finite_normals", "F03", Callable(self, "_test_f03_vertex_color_channel_bounds_and_finite_normals"))
	add_test("t2_f03_standardized_socket_markers_present_and_finite", "F03", Callable(self, "_test_f03_standardized_socket_markers_present_and_finite"))

	# F04 — 7 Custom .gdshader PBR & Post-FX Shaders + MaterialLibrary (6 tests)
	add_test("t2_f04_rain_wetness_extreme_boundaries_zero_and_one", "F04", Callable(self, "_test_f04_rain_wetness_extreme_boundaries_zero_and_one"))
	add_test("t2_f04_corruption_pulse_and_emp_wave_inactive_vs_active_bounds", "F04", Callable(self, "_test_f04_corruption_pulse_and_emp_wave_inactive_vs_active_bounds"))
	add_test("t2_f04_reverse_z_depth_reconstruction_no_opengl_bias", "F04", Callable(self, "_test_f04_reverse_z_depth_reconstruction_no_opengl_bias"))
	add_test("t2_f04_visor_postfx_zero_bypass_and_max_trauma_bounds", "F04", Callable(self, "_test_f04_visor_postfx_zero_bypass_and_max_trauma_bounds"))
	add_test("t2_f04_world_space_varying_not_inv_view_matrix_in_fragment", "F04", Callable(self, "_test_f04_world_space_varying_not_inv_view_matrix_in_fragment"))
	add_test("t2_f04_material_library_unknown_variant_negative_fallback", "F04", Callable(self, "_test_f04_material_library_unknown_variant_negative_fallback"))

	# F05 — 800m x 800m Purdue West Lafayette Campus (6 tests)
	add_test("t2_f05_campus_perimeter_bounds_clamp_and_barricades", "F05", Callable(self, "_test_f05_campus_perimeter_bounds_clamp_and_barricades"))
	add_test("t2_f05_zero_nan_geometry_and_positive_surface_counts", "F05", Callable(self, "_test_f05_zero_nan_geometry_and_positive_surface_counts"))
	add_test("t2_f05_diagonal_northwestern_ave_uv_and_width_bounds", "F05", Callable(self, "_test_f05_diagonal_northwestern_ave_uv_and_width_bounds"))
	add_test("t2_f05_all_9_corridors_width_and_elevation_continuity", "F05", Callable(self, "_test_f05_all_9_corridors_width_and_elevation_continuity"))
	add_test("t2_f05_world_static_collision_layer_and_mask_invariant", "F05", Callable(self, "_test_f05_world_static_collision_layer_and_mask_invariant"))
	add_test("t2_f05_mathgeo_degenerate_spline_and_polygon_negative_inputs", "F05", Callable(self, "_test_f05_mathgeo_degenerate_spline_and_polygon_negative_inputs"))

	# F06 — 8 Major Procedural Landmarks + Secondary Structures (6 tests)
	add_test("t2_f06_bell_tower_origin_height_and_panopticon_alignment", "F06", Callable(self, "_test_f06_bell_tower_origin_height_and_panopticon_alignment"))
	add_test("t2_f06_bell_tower_90m_boss_plaza_and_4_couplers_bounds", "F06", Callable(self, "_test_f06_bell_tower_90m_boss_plaza_and_4_couplers_bounds"))
	add_test("t2_f06_walc_accessible_interior_and_portico_bounds", "F06", Callable(self, "_test_f06_walc_accessible_interior_and_portico_bounds"))
	add_test("t2_f06_all_8_landmarks_canonical_coordinates_and_footprint_bounds", "F06", Callable(self, "_test_f06_all_8_landmarks_canonical_coordinates_and_footprint_bounds"))
	add_test("t2_f06_secondary_structures_and_spawn_coordinates", "F06", Callable(self, "_test_f06_secondary_structures_and_spawn_coordinates"))
	add_test("t2_f06_arch_primitives_invalid_degenerate_params_guard", "F06", Callable(self, "_test_f06_arch_primitives_invalid_degenerate_params_guard"))


# =============================================================================
# Shared Internal Helpers (Opaque-Box, Zero Built-in Shadowing)
# =============================================================================

func _get_script_const(scr: Script, const_key: String, default_val: Variant = null) -> Variant:
	if scr == null:
		return default_val
	var cmap: Dictionary = scr.get_script_constant_map()
	if cmap.has(const_key):
		return cmap[const_key]
	var sn_key: StringName = StringName(const_key)
	if cmap.has(sn_key):
		return cmap[sn_key]
	return default_val


func _get_action_keycodes(action_name: StringName) -> Array[int]:
	var codes: Array[int] = []
	if not InputMap.has_action(action_name):
		return codes
	var events: Array[InputEvent] = InputMap.action_get_events(action_name)
	for ev: InputEvent in events:
		if ev is InputEventKey:
			var key_ev: InputEventKey = ev as InputEventKey
			var code: int = int(key_ev.physical_keycode) if key_ev.physical_keycode != KEY_NONE else int(key_ev.keycode)
			if code != int(KEY_NONE) and not codes.has(code):
				codes.append(code)
	return codes


func _parse_project_autoload_order(project_text: String) -> Array[String]:
	var order: Array[String] = []
	var in_section: bool = false
	var lines: PackedStringArray = project_text.replace("\r\n", "\n").split("\n")
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with(";"):
			continue
		if trimmed.begins_with("[") and trimmed.ends_with("]"):
			in_section = (trimmed == "[autoload]")
			continue
		if in_section:
			var eq_idx: int = trimmed.find("=")
			if eq_idx > 0:
				var key_part: String = trimmed.substr(0, eq_idx).strip_edges()
				if not key_part.is_empty():
					order.append(key_part)
	return order


func _disconnect_capture(cap: Dictionary) -> void:
	if cap.has("disconnect"):
		var disc_var: Variant = cap["disconnect"]
		if disc_var is Callable:
			var disc_cb: Callable = disc_var as Callable
			if disc_cb.is_valid():
				disc_cb.call()


func _resolve_preset_name_from_value(gpm: Node, raw_val: Variant) -> StringName:
	var vt: int = typeof(raw_val)
	if vt == TYPE_STRING_NAME:
		return raw_val as StringName
	if vt == TYPE_STRING:
		return StringName(String(raw_val))
	if vt == TYPE_INT:
		if gpm != null and gpm.has_method(&"get_preset_name"):
			var mapped: Variant = safe_call(gpm, &"get_preset_name", [int(raw_val)], &"")
			return StringName(String(mapped))
		match int(raw_val):
			0:
				return &"RTX_ULTRA"
			1:
				return &"HIGH"
			2:
				return &"LAPTOP"
	return &""


func _get_current_preset_name(gpm: Node) -> StringName:
	if gpm == null:
		return &""
	if gpm.has_method(&"get_preset_name"):
		var v1: Variant = safe_call(gpm, &"get_preset_name", [], &"")
		var sn1: StringName = _resolve_preset_name_from_value(gpm, v1)
		if sn1 != &"":
			return sn1
	if gpm.has_method(&"get_current_preset"):
		var v2: Variant = safe_call(gpm, &"get_current_preset", [], &"")
		var sn2: StringName = _resolve_preset_name_from_value(gpm, v2)
		if sn2 != &"":
			return sn2
	var prop_name: Variant = gpm.get("current_preset_name")
	if prop_name != null:
		var sn3: StringName = _resolve_preset_name_from_value(gpm, prop_name)
		if sn3 != &"":
			return sn3
	var prop_enum: Variant = gpm.get("current_preset")
	if prop_enum != null:
		return _resolve_preset_name_from_value(gpm, prop_enum)
	return &""


func _has_preset_name_setter(gpm: Node) -> bool:
	if gpm == null:
		return false
	return (
		gpm.has_method(&"apply_preset_by_name")
		or gpm.has_method(&"set_preset")
		or gpm.has_method(&"set_preset_by_name")
	)


func _apply_preset_by_string_name(gpm: Node, preset_name: StringName) -> Variant:
	if gpm == null:
		return null
	if gpm.has_method(&"apply_preset_by_name"):
		return safe_call(gpm, &"apply_preset_by_name", [preset_name], null)
	if gpm.has_method(&"set_preset_by_name"):
		return safe_call(gpm, &"set_preset_by_name", [preset_name], null)
	if gpm.has_method(&"set_preset"):
		return safe_call(gpm, &"set_preset", [preset_name], null)
	return null


func _strip_shader_comments_local(src: String) -> String:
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


func _extract_glsl_function_body(clean_src: String, func_id: String) -> String:
	var re: RegEx = RegEx.new()
	re.compile("\\bvoid\\s+" + func_id + "\\s*\\(\\s*\\)\\s*\\{")
	var m: RegExMatch = re.search(clean_src)
	if m == null:
		return ""
	var open_idx: int = m.get_end() - 1
	var depth: int = 0
	var n: int = clean_src.length()
	for i: int in range(open_idx, n):
		var ch: String = clean_src.substr(i, 1)
		if ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
			if depth == 0:
				return clean_src.substr(open_idx + 1, i - open_idx - 1)
	return ""


func _script_has_method(scr: Script, method_name: StringName) -> bool:
	if scr == null:
		return false
	var target_str: String = String(method_name)
	for info: Dictionary in scr.get_script_method_list():
		if String(info.get("name", "")) == target_str:
			return true
	return false


func _script_method_min_args(scr: Script, method_name: StringName) -> int:
	if scr == null:
		return -1
	var target_str: String = String(method_name)
	for info: Dictionary in scr.get_script_method_list():
		if String(info.get("name", "")) == target_str:
			var args_var: Variant = info.get("args", [])
			var defs_var: Variant = info.get("default_args", [])
			var total_args: int = (args_var as Array).size() if args_var is Array else 0
			var def_args: int = (defs_var as Array).size() if defs_var is Array else 0
			return maxi(0, total_args - def_args)
	return -1


func _try_invoke_builder_script(script_path: String, candidates: Array[StringName]) -> Node:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	var sandbox: Node3D = get_test_sandbox()

	# 1. Try static 0-arg (or defaulted) builder methods on the Script directly
	for mname: StringName in candidates:
		if _script_has_method(scr, mname) and _script_method_min_args(scr, mname) == 0:
			if scr.has_method(mname):
				var built_var: Variant = scr.call(mname)
				var mounted: Node = _mount_built_result(built_var, sandbox, script_path.get_file().get_basename())
				if mounted != null:
					return mounted

	# 2. Try instantiating the Script (Node or RefCounted) and calling instance builders
	if not scr.can_instantiate():
		return null
	var inst_var: Variant = scr.call(&"new")
	if inst_var == null:
		return null

	if inst_var is Node:
		var inst_node: Node = inst_var as Node
		sandbox.add_child(inst_node)
		if has_mesh_geometry(inst_node) or has_collision_shape(inst_node):
			return inst_node
		for mname: StringName in candidates:
			if inst_node.has_method(mname) and _script_method_min_args(scr, mname) == 0:
				var built_n: Variant = inst_node.call(mname)
				var mounted_n: Node = _mount_built_result(built_n, sandbox, script_path.get_file().get_basename())
				if mounted_n != null:
					return mounted_n
				if has_mesh_geometry(inst_node) or has_collision_shape(inst_node):
					return inst_node
		return inst_node

	if inst_var is Object:
		var inst_obj: Object = inst_var as Object
		for mname: StringName in candidates:
			if inst_obj.has_method(mname) and _script_method_min_args(scr, mname) == 0:
				var built_o: Variant = inst_obj.call(mname)
				var mounted_o: Node = _mount_built_result(built_o, sandbox, script_path.get_file().get_basename())
				if mounted_o != null:
					return mounted_o
	return null


func _mount_built_result(built_var: Variant, parent_node: Node, fallback_label: String) -> Node:
	if built_var == null:
		return null
	if built_var is Node:
		var node_out: Node = built_var as Node
		if node_out.get_parent() == null:
			parent_node.add_child(node_out)
		return node_out
	if built_var is Mesh:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = fallback_label
		mi.mesh = built_var as Mesh
		parent_node.add_child(mi)
		return mi
	if built_var is Array:
		var group: Node3D = Node3D.new()
		group.name = fallback_label
		parent_node.add_child(group)
		var any_added: bool = false
		for item: Variant in (built_var as Array):
			if item is Node:
				var child_n: Node = item as Node
				if child_n.get_parent() == null:
					group.add_child(child_n)
				any_added = true
			elif item is Mesh:
				var mi_item: MeshInstance3D = MeshInstance3D.new()
				mi_item.mesh = item as Mesh
				group.add_child(mi_item)
				any_added = true
		if any_added:
			return group
		group.queue_free()
	return null


func _compute_combined_world_aabb(root: Node, exclude_tokens: Array[String] = []) -> Dictionary:
	var has_any: bool = false
	var has_nan: bool = false
	var mesh_count: int = 0
	var combined: AABB = AABB()

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var lower_name: String = cur.name.to_lower()
		var excluded: bool = false
		for tok: String in exclude_tokens:
			if lower_name.contains(tok):
				excluded = true
				break

		if not excluded and cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var local_aabb: AABB = mi.mesh.get_aabb()
				if not local_aabb.position.is_finite() or not local_aabb.size.is_finite():
					has_nan = true
				else:
					var xf: Transform3D = mi.global_transform
					var p: Vector3 = local_aabb.position
					var s: Vector3 = local_aabb.size
					var corners: Array[Vector3] = [
						xf * p,
						xf * (p + Vector3(s.x, 0.0, 0.0)),
						xf * (p + Vector3(0.0, s.y, 0.0)),
						xf * (p + Vector3(0.0, 0.0, s.z)),
						xf * (p + Vector3(s.x, s.y, 0.0)),
						xf * (p + Vector3(s.x, 0.0, s.z)),
						xf * (p + Vector3(0.0, s.y, s.z)),
						xf * (p + s),
					]
					for c: Vector3 in corners:
						if not c.is_finite():
							has_nan = true
							continue
						if not has_any:
							combined = AABB(c, Vector3.ZERO)
							has_any = true
						else:
							combined = combined.expand(c)
					mesh_count += 1

		for child: Node in cur.get_children():
			stack.append(child)

	return {
		"valid": has_any and not has_nan,
		"aabb": combined,
		"mesh_count": mesh_count,
		"has_nan": has_nan,
	}


func _collect_mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root == null or not is_instance_valid(root):
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			out.append(cur as MeshInstance3D)
		for child: Node in cur.get_children():
			stack.append(child)
	return out


func _collect_static_bodies(root: Node) -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	if root == null or not is_instance_valid(root):
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is StaticBody3D:
			out.append(cur as StaticBody3D)
		for child: Node in cur.get_children():
			stack.append(child)
	return out


func _raycast_3d(from_pt: Vector3, to_pt: Vector3, collision_mask: int, hit_from_inside: bool = false) -> Dictionary:
	var sandbox: Node3D = get_test_sandbox()
	var w3d: World3D = sandbox.get_world_3d()
	if w3d == null:
		return {}
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space_state == null:
		return {}
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pt, to_pt, collision_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.hit_from_inside = hit_from_inside
	return space_state.intersect_ray(query)


func _inspect_mesh_surfaces_strict(mesh: Mesh, label: String) -> Dictionary:
	var result: Dictionary = {
		"ok": true,
		"surface_count": 0,
		"vertex_count": 0,
		"normal_count": 0,
		"color_count": 0,
		"error": "",
	}
	if mesh == null:
		result["ok"] = false
		result["error"] = "%s has null mesh" % label
		return result
	var sc: int = mesh.get_surface_count()
	result["surface_count"] = sc
	if sc <= 0:
		result["ok"] = false
		result["error"] = "%s has 0 surfaces" % label
		return result

	for s: int in range(sc):
		var arrays: Array = mesh.surface_get_arrays(s)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			result["ok"] = false
			result["error"] = "%s surface %d missing ARRAY_VERTEX" % [label, s]
			return result
		var verts_var: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not (verts_var is PackedVector3Array) or (verts_var as PackedVector3Array).is_empty():
			result["ok"] = false
			result["error"] = "%s surface %d has empty ARRAY_VERTEX" % [label, s]
			return result
		var verts: PackedVector3Array = verts_var as PackedVector3Array
		result["vertex_count"] = int(result["vertex_count"]) + verts.size()
		for vi: int in range(verts.size()):
			var v: Vector3 = verts[vi]
			if not v.is_finite():
				result["ok"] = false
				result["error"] = "%s surface %d vertex[%d] is non-finite (%s)" % [label, s, vi, str(v)]
				return result

		var norms_var: Variant = arrays[Mesh.ARRAY_NORMAL] if arrays.size() > Mesh.ARRAY_NORMAL else null
		if norms_var is PackedVector3Array and not (norms_var as PackedVector3Array).is_empty():
			var norms: PackedVector3Array = norms_var as PackedVector3Array
			result["normal_count"] = int(result["normal_count"]) + norms.size()
			for ni: int in range(norms.size()):
				var nv: Vector3 = norms[ni]
				if not nv.is_finite():
					result["ok"] = false
					result["error"] = "%s surface %d normal[%d] is non-finite" % [label, s, ni]
					return result
				var nlen: float = nv.length()
				if nlen < 0.95 or nlen > 1.05:
					result["ok"] = false
					result["error"] = "%s surface %d normal[%d] length %.4f outside [0.95, 1.05]" % [label, s, ni, nlen]
					return result

		var cols_var: Variant = arrays[Mesh.ARRAY_COLOR] if arrays.size() > Mesh.ARRAY_COLOR else null
		if cols_var is PackedColorArray and not (cols_var as PackedColorArray).is_empty():
			var cols: PackedColorArray = cols_var as PackedColorArray
			result["color_count"] = int(result["color_count"]) + cols.size()
			for ci: int in range(cols.size()):
				var col: Color = cols[ci]
				var channels: Array[float] = [col.r, col.g, col.b, col.a]
				for ch_val: float in channels:
					if is_nan(ch_val) or is_inf(ch_val) or ch_val < 0.0 or ch_val > 1.0:
						result["ok"] = false
						result["error"] = "%s surface %d color[%d] out of [0,1]: %s" % [label, s, ci, str(col)]
						return result

	return result


func _find_landmark_node(root: Node, name_tokens: Array[String], target_pos: Vector3, max_dist: float) -> Node3D:
	# 1. Prefer named matches within tolerance of canonical coordinate
	var best_named: Node3D = null
	var best_named_dist: float = INF
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and cur != root:
			var lower_n: String = cur.name.to_lower()
			var matched_token: bool = false
			for tok: String in name_tokens:
				if lower_n.contains(tok):
					matched_token = true
					break
			if matched_token:
				var n3d: Node3D = cur as Node3D
				var gp: Vector3 = n3d.global_position
				var xz_dist: float = Vector2(gp.x - target_pos.x, gp.z - target_pos.z).length()
				if xz_dist <= max_dist and (has_mesh_geometry(n3d) or has_collision_shape(n3d)):
					if xz_dist < best_named_dist:
						best_named = n3d
						best_named_dist = xz_dist
		for child: Node in cur.get_children():
			stack.append(child)
	if best_named != null:
		return best_named

	# 2. Fallback: look for any named landmark node matching tokens (even if AABB center carries world offset)
	stack = [root]
	while not stack.is_empty():
		var cur2: Node = stack.pop_back()
		if cur2 is Node3D and cur2 != root:
			var lower_n2: String = cur2.name.to_lower()
			for tok2: String in name_tokens:
				if lower_n2.contains(tok2):
					var n3d2: Node3D = cur2 as Node3D
					if has_mesh_geometry(n3d2):
						var info: Dictionary = _compute_combined_world_aabb(n3d2)
						if bool(info.get("valid", false)):
							var aabb_val: AABB = info["aabb"] as AABB
							var ctr: Vector3 = aabb_val.get_center()
							var d2: float = Vector2(ctr.x - target_pos.x, ctr.z - target_pos.z).length()
							if d2 <= max_dist:
								return n3d2
		for child2: Node in cur2.get_children():
			stack.append(child2)

	return null


func _load_world_or_campus_fixture() -> Node:
	var world_node: Node = instantiate_scene("res://world/MainWorld.tscn")
	if world_node != null:
		return world_node
	var campus_methods: Array[StringName] = [
		&"build_campus",
		&"generate_campus",
		&"build",
		&"generate",
		&"build_layout",
	]
	return _try_invoke_builder_script("res://procgen/CampusLayoutGenerator.gd", campus_methods)


# =============================================================================
# F01 — Godot 4.6 Vulkan Forward+ & Jolt Stack (6 Tests)
# =============================================================================

func _test_f01_physics_layers_bitmask_boundaries() -> void:
	var pl_res: Resource = load_res("res://core/PhysicsLayers.gd")
	if not assert_not_null(pl_res, "core/PhysicsLayers.gd must exist and load"):
		return
	if not assert_true(pl_res is Script, "core/PhysicsLayers.gd must be a Script resource"):
		return
	var pl_scr: Script = pl_res as Script

	var expected_layers: Dictionary = {
		"WORLD_STATIC": 0x01,
		"PLAYER_BODY": 0x02,
		"VEHICLES": 0x04,
		"ENEMIES_NPCS": 0x08,
		"DYNAMIC_PROPS": 0x10,
		"PROJ_PLAYER": 0x20,
		"PROJ_ENEMY": 0x40,
		"INTERACT_HACK": 0x80,
	}

	var observed_bits: Array[int] = []
	var bit_union: int = 0
	for lname: String in expected_layers.keys():
		var expected_bit: int = int(expected_layers[lname])
		var actual_var: Variant = _get_script_const(pl_scr, lname, -1)
		assert_eq(actual_var, expected_bit, "PhysicsLayers.%s must equal 0x%02X" % [lname, expected_bit])
		if typeof(actual_var) == TYPE_INT:
			var bval: int = int(actual_var)
			assert_true(bval > 0 and (bval & (bval - 1)) == 0, "PhysicsLayers.%s must be a single power-of-two bit" % lname)
			observed_bits.append(bval)
			bit_union = bit_union | bval

	for i: int in range(observed_bits.size()):
		for j: int in range(i + 1, observed_bits.size()):
			assert_eq(observed_bits[i] & observed_bits[j], 0, "Physics layer bits %d and %d must be strictly disjoint" % [i, j])
	assert_eq(bit_union, 0xFF, "Union of all 8 PhysicsLayers bitmasks must equal 0xFF")

	var expected_masks: Dictionary = {
		"MASK_WORLD_STATIC": 0x00,
		"MASK_PLAYER_BODY": 0x1D,
		"MASK_VEHICLES": 0x1F,
		"MASK_ENEMIES_NPCS": 0x1F,
		"MASK_DYNAMIC_PROPS": 0x1F,
		"MASK_PROJ_PLAYER": 0x9D,
		"MASK_PROJ_ENEMY": 0x17,
		"MASK_INTERACT_HACK": 0x06,
		"MASK_HACK_QUERY": 0x8C,
		"MASK_LOS_OCCLUSION": 0x07,
	}
	for mname: String in expected_masks.keys():
		var expected_mask: int = int(expected_masks[mname])
		var actual_mask: Variant = _get_script_const(pl_scr, mname, -1)
		assert_eq(actual_mask, expected_mask, "PhysicsLayers.%s must equal 0x%02X" % [mname, expected_mask])

	var proj_txt: String = read_text_file("res://project.godot")
	assert_false(proj_txt.is_empty(), "res://project.godot must exist and be readable")
	var ordered_layer_names: Array[String] = [
		"WORLD_STATIC",
		"PLAYER_BODY",
		"VEHICLES",
		"ENEMIES_NPCS",
		"DYNAMIC_PROPS",
		"PROJ_PLAYER",
		"PROJ_ENEMY",
		"INTERACT_HACK",
	]
	for idx: int in range(ordered_layer_names.size()):
		var layer_num: int = idx + 1
		var setting_key: String = "layer_names/3d_physics/layer_%d" % layer_num
		assert_true(proj_txt.contains("3d_physics/layer_%d=" % layer_num), "project.godot must declare %s" % setting_key)
		var configured_name: Variant = ProjectSettings.get_setting(setting_key, "")
		assert_eq(String(configured_name), ordered_layer_names[idx], "%s must match canonical layer name" % setting_key)


func _test_f01_inputmap_zero_conflict_bindings() -> void:
	var ib_res: Resource = load_res("res://core/InputBootstrap.gd")
	if not assert_not_null(ib_res, "core/InputBootstrap.gd must exist and load"):
		return
	if assert_true(ib_res is Script, "core/InputBootstrap.gd must be a Script"):
		var ib_scr: Script = ib_res as Script
		if _script_has_method(ib_scr, &"ensure_actions"):
			safe_call(ib_scr, &"ensure_actions", [])

	var required_actions: Array[StringName] = [
		&"move_forward",
		&"move_back",
		&"move_left",
		&"move_right",
		&"reload",
		&"hack_visor",
		&"hack_execute",
		&"interact",
		&"lean_left",
		&"lean_right",
		&"toggle_grenade",
		&"throw_grenade",
		&"vehicle_camera_toggle",
		&"vehicle_enter_exit",
		&"advisor_consult",
		&"map_toggle",
	]
	var all_actions: Array[StringName] = InputMap.get_actions()
	for act: StringName in required_actions:
		assert_true(all_actions.has(act), "InputMap must define canonical action '%s'" % String(act))

	var hack_keys: Array[int] = _get_action_keycodes(&"hack_execute")
	var interact_keys: Array[int] = _get_action_keycodes(&"interact")
	var lean_l_keys: Array[int] = _get_action_keycodes(&"lean_left")
	var lean_r_keys: Array[int] = _get_action_keycodes(&"lean_right")
	var toggle_gren_keys: Array[int] = _get_action_keycodes(&"toggle_grenade")
	var throw_gren_keys: Array[int] = _get_action_keycodes(&"throw_grenade")
	var cam_toggle_keys: Array[int] = _get_action_keycodes(&"vehicle_camera_toggle")
	var veh_enter_keys: Array[int] = _get_action_keycodes(&"vehicle_enter_exit")
	var advisor_keys: Array[int] = _get_action_keycodes(&"advisor_consult")
	var map_keys: Array[int] = _get_action_keycodes(&"map_toggle")

	assert_true(hack_keys.has(int(KEY_Q)), "hack_execute must be bound to KEY_Q")
	assert_false(lean_l_keys.has(int(KEY_Q)), "lean_left must NOT conflict with KEY_Q")
	assert_false(lean_r_keys.has(int(KEY_Q)), "lean_right must NOT conflict with KEY_Q")
	assert_false(interact_keys.has(int(KEY_Q)), "interact must NOT conflict with KEY_Q")

	assert_true(interact_keys.has(int(KEY_E)), "interact must be bound to KEY_E")
	assert_false(lean_l_keys.has(int(KEY_E)), "lean_left must NOT conflict with KEY_E")
	assert_false(lean_r_keys.has(int(KEY_E)), "lean_right must NOT conflict with KEY_E")
	assert_false(hack_keys.has(int(KEY_E)), "hack_execute must NOT conflict with KEY_E")

	assert_true(toggle_gren_keys.has(int(KEY_X)), "toggle_grenade must be bound to KEY_X")
	assert_true(throw_gren_keys.has(int(KEY_G)), "throw_grenade must be bound to KEY_G")
	assert_true(cam_toggle_keys.has(int(KEY_V)), "vehicle_camera_toggle must be bound to KEY_V")
	assert_true(veh_enter_keys.has(int(KEY_F)), "vehicle_enter_exit must be bound to KEY_F")
	assert_true(advisor_keys.has(int(KEY_K)), "advisor_consult must be bound to KEY_K")
	assert_true(map_keys.has(int(KEY_M)), "map_toggle must be bound to KEY_M")

	assert_gt(float(lean_l_keys.size()), 0.0, "lean_left must have at least one key bound")
	assert_gt(float(lean_r_keys.size()), 0.0, "lean_right must have at least one key bound")

	var forbidden_for_lean: Array[int] = [
		int(KEY_Q), int(KEY_E), int(KEY_X), int(KEY_G), int(KEY_F), int(KEY_V),
		int(KEY_K), int(KEY_M), int(KEY_R), int(KEY_W), int(KEY_A), int(KEY_S), int(KEY_D),
	]
	for kc: int in forbidden_for_lean:
		assert_false(lean_l_keys.has(kc), "lean_left must not collide with reserved keycode %d" % kc)
		assert_false(lean_r_keys.has(kc), "lean_right must not collide with reserved keycode %d" % kc)
	for lkc: int in lean_l_keys:
		assert_false(lean_r_keys.has(lkc), "lean_left and lean_right must not share keycode %d" % lkc)


func _test_f01_project_jolt_tickrate_and_substeps_bounds() -> void:
	if not assert_file_exists("res://project.godot", "res://project.godot must exist"):
		return
	var cfg: ConfigFile = ConfigFile.new()
	var load_err: int = cfg.load("res://project.godot")
	assert_eq(load_err, OK, "project.godot must parse cleanly via ConfigFile")

	var phys_engine_var: Variant = ProjectSettings.get_setting("physics/3d/physics_engine", "")
	assert_eq(String(phys_engine_var), "Jolt Physics", "physics/3d/physics_engine must be 'Jolt Physics'")

	assert_eq(Engine.physics_ticks_per_second, 120, "Live Engine.physics_ticks_per_second must be exactly 120 Hz")
	var cfg_ticks_var: Variant = ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 0)
	assert_eq(int(cfg_ticks_var), 120, "project.godot physics_ticks_per_second must be 120 Hz")

	var substeps_var: Variant = ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 0)
	var substeps: int = int(substeps_var)
	assert_in_range(float(substeps), 4.0, 16.0, "max_physics_steps_per_frame must lie in [4, 16]")
	assert_eq(substeps, 8, "Canonical max_physics_steps_per_frame must be 8")

	var renderer_var: Variant = ProjectSettings.get_setting("rendering/renderer/rendering_method", "")
	assert_eq(String(renderer_var), "forward_plus", "rendering_method must be 'forward_plus'")

	var dir_size_var: Variant = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 0)
	var dir_16_var: Variant = ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits", true)
	var pos_size_var: Variant = ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/atlas_size", 0)
	var pos_16_var: Variant = ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/atlas_16_bits", true)

	assert_eq(int(dir_size_var), 8192, "Directional shadow atlas size must be 8192")
	assert_false(bool(dir_16_var), "Directional shadow must use 32-bit Reverse-Z (16_bits=false)")
	assert_eq(int(pos_size_var), 8192, "Positional shadow atlas size must be 8192")
	assert_false(bool(pos_16_var), "Positional shadow atlas must use 32-bit Reverse-Z (atlas_16_bits=false)")

	for q_idx: int in range(4):
		var q_key: String = "rendering/lights_and_shadows/positional_shadow/atlas_quadrant_%d_subdiv" % q_idx
		var q_val_var: Variant = ProjectSettings.get_setting(q_key, -1)
		var q_val: int = int(q_val_var)
		assert_in_range(float(q_val), 1.0, 5.0, "%s must be an integer in [1, 5]" % q_key)


func _test_f01_autoload_init_order_and_zero_missing() -> void:
	var proj_txt: String = read_text_file("res://project.godot")
	if not assert_false(proj_txt.is_empty(), "res://project.godot must exist and be non-empty"):
		return
	var actual_order: Array[String] = _parse_project_autoload_order(proj_txt)
	assert_eq(actual_order.size(), EXPECTED_AUTOLOAD_ORDER.size(), "project.godot [autoload] must declare exactly 9 singletons")

	var min_count: int = mini(actual_order.size(), EXPECTED_AUTOLOAD_ORDER.size())
	for i: int in range(min_count):
		assert_eq(actual_order[i], EXPECTED_AUTOLOAD_ORDER[i], "Autoload index %d must be '%s'" % [i, EXPECTED_AUTOLOAD_ORDER[i]])

	var eb_idx: int = actual_order.find("EventBus")
	assert_eq(eb_idx, 0, "EventBus must be at autoload index 0 so it initializes before every consumer")

	for singleton_name: String in EXPECTED_AUTOLOAD_ORDER:
		var node_ref: Node = get_autoload(StringName(singleton_name))
		assert_not_null(node_ref, "Autoload singleton '%s' must be instantiated live under /root" % singleton_name)


func _test_f01_shader_globals_exact_types_and_defaults() -> void:
	var proj_txt: String = read_text_file("res://project.godot")
	assert_true(proj_txt.contains("[shader_globals]"), "project.godot must define [shader_globals] section")

	var rain_var: Variant = ProjectSettings.get_setting("shader_globals/global_rain_wetness", null)
	if assert_true(rain_var is Dictionary, "shader_globals/global_rain_wetness must be registered as Dictionary"):
		var rain_d: Dictionary = rain_var as Dictionary
		assert_eq(String(rain_d.get("type", "")), "float", "global_rain_wetness type must be 'float'")
		var rain_val: float = float(rain_d.get("value", -99.0))
		assert_in_range(rain_val, 0.0, 1.0, "global_rain_wetness default must lie in [0.0, 1.0]")
		assert_approx(rain_val, 0.65, 0.05, "global_rain_wetness default must be ~0.65")

	var corr_var: Variant = ProjectSettings.get_setting("shader_globals/global_corruption_pulse", null)
	if assert_true(corr_var is Dictionary, "shader_globals/global_corruption_pulse must be registered as Dictionary"):
		var corr_d: Dictionary = corr_var as Dictionary
		assert_eq(String(corr_d.get("type", "")), "float", "global_corruption_pulse type must be 'float'")
		var corr_val: float = float(corr_d.get("value", -99.0))
		assert_approx(corr_val, 0.0, 0.001, "global_corruption_pulse default must be 0.0")

	var pan_var: Variant = ProjectSettings.get_setting("shader_globals/global_panopticon_origin", null)
	if assert_true(pan_var is Dictionary, "shader_globals/global_panopticon_origin must be registered as Dictionary"):
		var pan_d: Dictionary = pan_var as Dictionary
		assert_eq(String(pan_d.get("type", "")), "vec3", "global_panopticon_origin type must be 'vec3'")
		var pan_val_var: Variant = pan_d.get("value", Vector3.ZERO)
		if assert_true(pan_val_var is Vector3, "global_panopticon_origin value must be Vector3"):
			assert_vec3_approx(pan_val_var as Vector3, Vector3(0.0, 52.0, 0.0), 0.5, "global_panopticon_origin must equal Vector3(0, 52, 0)")

	var emp_var: Variant = ProjectSettings.get_setting("shader_globals/global_emp_wave", null)
	if assert_true(emp_var is Dictionary, "shader_globals/global_emp_wave must be registered as Dictionary"):
		var emp_d: Dictionary = emp_var as Dictionary
		assert_eq(String(emp_d.get("type", "")), "vec4", "global_emp_wave type must be 'vec4'")
		var emp_val_var: Variant = emp_d.get("value", Vector4(0.0, 0.0, 0.0, 1.0))
		if assert_true(emp_val_var is Vector4, "global_emp_wave value must be Vector4"):
			var emp_v: Vector4 = emp_val_var as Vector4
			assert_lt(emp_v.w, 0.0, "global_emp_wave.w must be < 0.0 at boot (inactive sentinel)")
			assert_approx(emp_v.w, -1.0, 0.001, "global_emp_wave.w canonical boot default must be -1.0")


func _test_f01_audio_bus_layout_six_buses_and_limiter_ceiling() -> void:
	if not assert_file_exists("res://default_bus_layout.tres", "res://default_bus_layout.tres must exist"):
		return
	var layout_res: Resource = load_res("res://default_bus_layout.tres")
	assert_true(layout_res is AudioBusLayout, "default_bus_layout.tres must load as AudioBusLayout")

	var master_idx: int = AudioServer.get_bus_index(&"Master")
	assert_eq(master_idx, 0, "AudioServer Master bus must be at index 0")

	for bus_sn: StringName in EXPECTED_AUDIO_BUSES:
		var idx: int = AudioServer.get_bus_index(bus_sn)
		if assert_ge(float(idx), 0.0, "AudioServer must contain bus '%s'" % String(bus_sn)):
			if bus_sn != &"Master":
				var send_target: StringName = AudioServer.get_bus_send(idx)
				assert_eq(send_target, &"Master", "Audio bus '%s' must route to Master" % String(bus_sn))

	if master_idx < 0:
		return
	var fx_count: int = AudioServer.get_bus_effect_count(master_idx)
	var found_limiter: bool = false
	var limiter_ceiling: float = 99.0
	for fx_i: int in range(fx_count):
		var fx: AudioEffect = AudioServer.get_bus_effect(master_idx, fx_i)
		if fx is AudioEffectLimiter:
			found_limiter = true
			var lim: AudioEffectLimiter = fx as AudioEffectLimiter
			limiter_ceiling = lim.ceiling_db
			break
	if assert_true(found_limiter, "Master bus must have a brickwall AudioEffectLimiter"):
		assert_le(limiter_ceiling, -0.5, "Master AudioEffectLimiter ceiling_db must be <= -0.5 dB")
		assert_ge(limiter_ceiling, -6.0, "Master AudioEffectLimiter ceiling_db must be >= -6.0 dB")


# =============================================================================
# F02 — Runtime Graphics Preset Switcher (5 Tests)
# =============================================================================

func _test_f02_invalid_unknown_preset_rejected_or_clamped() -> void:
	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	if not assert_not_null(gpm, "GraphicsPresetManager autoload must exist"):
		return
	if not assert_true(_has_preset_name_setter(gpm), "GraphicsPresetManager must expose apply_preset_by_name / set_preset"):
		return

	var orig_preset: StringName = _get_current_preset_name(gpm)
	_apply_preset_by_string_name(gpm, &"HIGH")
	assert_eq(_get_current_preset_name(gpm), &"HIGH", "Applying canonical preset &'HIGH' must succeed")

	var bad_inputs: Array[StringName] = [
		&"",
		&"POTATO_9000",
		&"rtx_ultra_lowercase_bad",
		&"NULL",
		&"RTX_MEGA_999",
	]
	for bad_id: StringName in bad_inputs:
		var ret_var: Variant = _apply_preset_by_string_name(gpm, bad_id)
		if typeof(ret_var) == TYPE_BOOL:
			assert_false(bool(ret_var), "Invalid preset '%s' must return false" % String(bad_id))
		var after_id: StringName = _get_current_preset_name(gpm)
		assert_true(CANONICAL_PRESETS.has(after_id), "Active preset '%s' must remain inside canonical set after invalid '%s'" % [String(after_id), String(bad_id)])
		assert_eq(after_id, &"HIGH", "Invalid preset '%s' must not corrupt previously active &'HIGH' preset" % String(bad_id))

	if CANONICAL_PRESETS.has(orig_preset):
		_apply_preset_by_string_name(gpm, orig_preset)


func _test_f02_headless_dummy_gpu_adapter_fallback() -> void:
	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	if not assert_not_null(gpm, "GraphicsPresetManager autoload must exist"):
		return

	var detect_method: StringName = &""
	for cand: StringName in [&"detect_recommended_preset", &"auto_detect_preset", &"detect_gpu_preset"]:
		if gpm.has_method(cand):
			detect_method = cand
			break
	if not assert_ne(detect_method, &"", "GraphicsPresetManager must expose GPU auto-detection method"):
		return

	var detected_raw: Variant = safe_call(gpm, detect_method, [], null)
	var detected_sn: StringName = _resolve_preset_name_from_value(gpm, detected_raw)
	assert_true(CANONICAL_PRESETS.has(detected_sn), "Auto-detected preset '%s' must be a valid canonical preset" % String(detected_sn))

	var adapter_str: String = RenderingServer.get_video_adapter_name().strip_edges().to_lower()
	var is_headless_or_dummy: bool = (
		DisplayServer.get_name().to_lower() == "headless"
		or adapter_str.is_empty()
		or adapter_str.contains("dummy")
		or adapter_str.contains("llvmpipe")
		or adapter_str.contains("swiftshader")
	)
	if is_headless_or_dummy:
		var safe_headless: bool = (detected_sn == &"LAPTOP" or detected_sn == &"HIGH")
		assert_true(safe_headless, "Headless/Dummy GPU adapter must safely resolve to LAPTOP or HIGH (got '%s')" % String(detected_sn))

	# If manager also exposes a pure adapter-string classifier, verify exact GPU tier classification boundaries
	var classify_method: StringName = &""
	for ccand: StringName in [&"detect_preset_for_adapter", &"classify_gpu_adapter", &"recommend_preset_for_adapter"]:
		if gpm.has_method(ccand):
			classify_method = ccand
			break
	if classify_method != &"":
		var p_empty: StringName = _resolve_preset_name_from_value(gpm, safe_call(gpm, classify_method, [""], &""))
		var p_dummy: StringName = _resolve_preset_name_from_value(gpm, safe_call(gpm, classify_method, ["Dummy"], &""))
		var p_basic: StringName = _resolve_preset_name_from_value(gpm, safe_call(gpm, classify_method, ["Microsoft Basic Render Driver"], &""))
		var p_arc: StringName = _resolve_preset_name_from_value(gpm, safe_call(gpm, classify_method, ["Intel(R) Arc(TM) 140V GPU"], &""))
		var p_rtx: StringName = _resolve_preset_name_from_value(gpm, safe_call(gpm, classify_method, ["NVIDIA GeForce RTX 3070 Ti"], &""))
		assert_true(p_empty == &"LAPTOP" or p_empty == &"HIGH", "Empty GPU string must map to LAPTOP or HIGH")
		assert_true(p_dummy == &"LAPTOP" or p_dummy == &"HIGH", "'Dummy' GPU string must map to LAPTOP or HIGH")
		assert_true(CANONICAL_PRESETS.has(p_basic), "'Microsoft Basic Render Driver' must map to a canonical preset")
		assert_eq(p_arc, &"LAPTOP", "Intel Arc iGPU must map to &'LAPTOP'")
		assert_eq(p_rtx, &"RTX_ULTRA", "NVIDIA GeForce RTX 3070 Ti must map to &'RTX_ULTRA'")


func _test_f02_preset_switch_without_world_environment_safe() -> void:
	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(gpm, "GraphicsPresetManager autoload must exist"):
		return
	if not assert_not_null(eb, "EventBus autoload must exist"):
		return
	if not assert_true(_has_preset_name_setter(gpm), "GraphicsPresetManager must expose preset name setter"):
		return

	var orig_preset: StringName = _get_current_preset_name(gpm)
	var orig_we: Variant = gpm.get("world_environment")
	if gpm.has_method(&"register_world_environment"):
		safe_call(gpm, &"register_world_environment", [null])

	var cap: Dictionary = capture_signal(eb, &"graphics_preset_changed")
	assert_true(bool(cap.get("connected", false)), "EventBus must expose graphics_preset_changed signal")

	_apply_preset_by_string_name(gpm, &"RTX_ULTRA")
	_apply_preset_by_string_name(gpm, &"LAPTOP")
	_apply_preset_by_string_name(gpm, &"HIGH")

	var emit_count: int = int(cap.get("count", 0))
	assert_ge(float(emit_count), 2.0, "Switching RTX_ULTRA -> LAPTOP -> HIGH without WorldEnvironment must emit graphics_preset_changed >= 2 times")
	var last_args_var: Variant = cap.get("last_args", [])
	if assert_true(last_args_var is Array and (last_args_var as Array).size() >= 1, "graphics_preset_changed must deliver preset argument"):
		var last_preset: Variant = (last_args_var as Array)[0]
		assert_eq(StringName(String(last_preset)), &"HIGH", "Last emitted graphics_preset_changed argument must be &'HIGH'")

	_disconnect_capture(cap)
	if gpm.has_method(&"register_world_environment"):
		safe_call(gpm, &"register_world_environment", [orig_we])
	if CANONICAL_PRESETS.has(orig_preset):
		_apply_preset_by_string_name(gpm, orig_preset)


func _test_f02_laptop_preset_disables_heavy_gpu_features() -> void:
	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	if not assert_not_null(gpm, "GraphicsPresetManager autoload must exist"):
		return
	if not assert_true(_has_preset_name_setter(gpm), "GraphicsPresetManager must expose preset name setter"):
		return

	var orig_preset: StringName = _get_current_preset_name(gpm)
	var orig_we: Variant = gpm.get("world_environment")

	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	# Pre-enable heavy RTX features so a no-op stub cannot pass accidentally
	env.sdfgi_enabled = true
	env.volumetric_fog_enabled = true
	env.ssr_enabled = true
	env.ssil_enabled = true
	env.fog_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_white = 16.0
	we.environment = env
	get_test_sandbox().add_child(we)

	if gpm.has_method(&"register_world_environment"):
		safe_call(gpm, &"register_world_environment", [we])

	_apply_preset_by_string_name(gpm, &"LAPTOP")

	assert_false(env.sdfgi_enabled, "LAPTOP preset must disable SDFGI")
	assert_false(env.volumetric_fog_enabled, "LAPTOP preset must disable Volumetric Fog")
	assert_false(env.ssr_enabled, "LAPTOP preset must disable SSR")
	assert_false(env.ssil_enabled, "LAPTOP preset must disable SSIL")
	assert_true(env.fog_enabled, "LAPTOP preset must enable analytical aerial Fog fallback")
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "LAPTOP preset must keep AgX tonemapper")
	assert_le(env.tonemap_white, 7.0, "LAPTOP preset tonemap_white must be <= 7.0 (canonical 6.5)")

	if gpm.has_method(&"register_world_environment"):
		safe_call(gpm, &"register_world_environment", [orig_we])
	if CANONICAL_PRESETS.has(orig_preset):
		_apply_preset_by_string_name(gpm, orig_preset)


func _test_f02_rtx_ultra_vs_high_upper_bound_thresholds() -> void:
	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	if not assert_not_null(gpm, "GraphicsPresetManager autoload must exist"):
		return
	if not assert_true(_has_preset_name_setter(gpm), "GraphicsPresetManager must expose preset name setter"):
		return

	var orig_preset: StringName = _get_current_preset_name(gpm)
	var orig_we: Variant = gpm.get("world_environment")

	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	# Start with everything disabled so a stubbed no-op fails honestly
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	env.ssr_enabled = false
	env.ssil_enabled = false
	env.ssao_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_white = 1.0
	we.environment = env
	get_test_sandbox().add_child(we)

	if gpm.has_method(&"register_world_environment"):
		safe_call(gpm, &"register_world_environment", [we])

	_apply_preset_by_string_name(gpm, &"RTX_ULTRA")
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "RTX_ULTRA must enable AgX tonemapper")
	assert_approx(env.tonemap_white, 8.0, 0.2, "RTX_ULTRA tonemap_white must be ~8.0")
	assert_true(env.sdfgi_enabled, "RTX_ULTRA must enable SDFGI")
	assert_eq(env.sdfgi_cascades, 6, "RTX_ULTRA must use 6 SDFGI cascades")
	assert_true(env.volumetric_fog_enabled, "RTX_ULTRA must enable Volumetric Fog")
	assert_ge(env.volumetric_fog_length, 200.0, "RTX_ULTRA volumetric_fog_length must be >= 200.0m (canonical 220m)")
	assert_true(env.ssr_enabled, "RTX_ULTRA must enable SSR")
	assert_eq(env.ssr_max_steps, 96, "RTX_ULTRA ssr_max_steps must be 96")
	assert_true(env.ssil_enabled, "RTX_ULTRA must enable SSIL")
	assert_true(env.ssao_enabled, "RTX_ULTRA must enable SSAO")

	_apply_preset_by_string_name(gpm, &"HIGH")
	assert_true(env.sdfgi_enabled, "HIGH preset must keep SDFGI enabled")
	assert_eq(env.sdfgi_cascades, 4, "HIGH preset must step down to 4 SDFGI cascades")
	assert_true(env.ssr_enabled, "HIGH preset must keep SSR enabled")
	assert_eq(env.ssr_max_steps, 48, "HIGH preset ssr_max_steps must step down to 48")
	assert_false(env.ssil_enabled, "HIGH preset must disable SSIL")
	assert_true(env.volumetric_fog_enabled, "HIGH preset must keep Volumetric Fog enabled")
	assert_le(env.volumetric_fog_length, 160.0, "HIGH preset volumetric_fog_length must be <= 160.0m (canonical 150m)")

	if gpm.has_method(&"register_world_environment"):
		safe_call(gpm, &"register_world_environment", [orig_we])
	if CANONICAL_PRESETS.has(orig_preset):
		_apply_preset_by_string_name(gpm, orig_preset)


# =============================================================================
# F03 — Hybrid Procedural + .glb Asset Registry (5 Tests)
# =============================================================================

func _test_f03_missing_glb_fallback_to_procedural_mesh() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload must exist"):
		return
	if not assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry must expose instantiate_visual()"):
		return

	var probe_id: StringName = &"t2_missing_glb_probe"
	var tracker: Dictionary = {"calls": 0}
	var fallback_cb: Callable = func() -> Node3D:
		tracker["calls"] = int(tracker["calls"]) + 1
		var root_n: Node3D = Node3D.new()
		root_n.name = "FallbackProbeNode"
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		root_n.add_child(mi)
		return root_n

	var built_var: Variant = safe_call(reg, &"instantiate_visual", [probe_id, fallback_cb], null)
	if assert_true(built_var is Node3D, "Missing .glb override must fall back and return a Node3D"):
		var built_node: Node3D = built_var as Node3D
		get_test_sandbox().add_child(built_node)
		assert_true(has_mesh_geometry(built_node), "Fallback procedural Node3D must contain valid mesh geometry")
	assert_eq(int(tracker["calls"]), 1, "Fallback builder Callable must execute exactly once when .glb is missing")

	if reg.has_method(&"unregister_mesh"):
		safe_call(reg, &"unregister_mesh", [probe_id])


func _test_f03_invalid_empty_id_and_null_fallback_graceful() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload must exist"):
		return
	if not assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry must expose instantiate_visual()"):
		return

	var bad_ids: Array[StringName] = [
		&"",
		&"../../project.godot",
		&"../../../etc/passwd",
		&"res://project.godot",
	]
	for bad_id: StringName in bad_ids:
		if reg.has_method(&"resolve_glb_path"):
			var resolved_var: Variant = safe_call(reg, &"resolve_glb_path", [bad_id], "")
			var resolved_str: String = String(resolved_var)
			assert_false(resolved_str.contains(".."), "resolve_glb_path('%s') must sanitize path traversal '..' (got '%s')" % [String(bad_id), resolved_str])
			if not resolved_str.is_empty():
				assert_true(resolved_str.begins_with("res://assets/models/"), "resolve_glb_path('%s') must stay inside res://assets/models/ (got '%s')" % [String(bad_id), resolved_str])
				assert_true(resolved_str.ends_with(".glb"), "resolve_glb_path('%s') must only reference .glb assets (got '%s')" % [String(bad_id), resolved_str])

		if reg.has_method(&"has_glb_override"):
			var has_ov: Variant = safe_call(reg, &"has_glb_override", [bad_id], false)
			assert_false(bool(has_ov), "has_glb_override('%s') must return false for invalid/traversal IDs" % String(bad_id))

		var res_var: Variant = safe_call(reg, &"instantiate_visual", [bad_id, Callable()], null)
		if res_var is Node:
			var maybe_node: Node = res_var as Node
			get_test_sandbox().add_child(maybe_node)
			assert_false(maybe_node.scene_file_path.ends_with("project.godot"), "Path traversal must never load non-.glb project files")


func _test_f03_procedural_mesh_cache_deduplication_and_non_empty() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload must exist"):
		return
	if not assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry must expose instantiate_visual()"):
		return

	var probe_id: StringName = &"t2_cached_box_probe"
	var mesh_builder: Callable = func() -> Mesh:
		var b: BoxMesh = BoxMesh.new()
		b.size = Vector3(1.2, 0.8, 2.0)
		return b

	var a_var: Variant = safe_call(reg, &"instantiate_visual", [probe_id, mesh_builder], null)
	var b_var: Variant = safe_call(reg, &"instantiate_visual", [probe_id, mesh_builder], null)
	if not assert_true(a_var is Node3D and b_var is Node3D, "Repeated instantiate_visual() must return Node3D wrappers both times"):
		if reg.has_method(&"unregister_mesh"):
			safe_call(reg, &"unregister_mesh", [probe_id])
		return

	var node_a: Node3D = a_var as Node3D
	var node_b: Node3D = b_var as Node3D
	assert_ne(node_a, node_b, "Repeated instantiate_visual() must return distinct Node3D instances safe to double-mount")

	var sandbox: Node3D = get_test_sandbox()
	sandbox.add_child(node_a)
	sandbox.add_child(node_b)
	assert_true(has_mesh_geometry(node_a), "First instantiated visual must have non-empty mesh geometry")
	assert_true(has_mesh_geometry(node_b), "Second instantiated visual must have non-empty mesh geometry")

	await step_frames(2)
	assert_true(is_instance_valid(node_a) and is_instance_valid(node_b), "Both visual instances must stay valid after 2 frames")

	# Verify _mesh_cache deduplication via get_mesh() (single builder execution + shared Mesh resource)
	# and cache-backed instantiate_visual(cache_id, Callable()) returning a distinct Node3D sharing that Mesh.
	if reg.has_method(&"get_mesh"):
		var cache_id: StringName = &"t2_cached_mesh_dedup_probe"
		if reg.has_method(&"unregister_mesh"):
			safe_call(reg, &"unregister_mesh", [cache_id])
		var calls: Dictionary = {"count": 0}
		var counted_builder: Callable = func() -> Mesh:
			calls["count"] = int(calls["count"]) + 1
			var bm: BoxMesh = BoxMesh.new()
			bm.size = Vector3(1.0, 1.0, 1.0)
			return bm
		var m1_var: Variant = safe_call(reg, &"get_mesh", [cache_id, counted_builder], null)
		var m2_var: Variant = safe_call(reg, &"get_mesh", [cache_id, counted_builder], null)
		if assert_true(m1_var is Mesh and m2_var is Mesh, "get_mesh() must return Mesh resources on initial and cached calls"):
			assert_eq(m1_var, m2_var, "Repeated get_mesh() for same ID must share identical cached Mesh instance")
			assert_eq(int(calls["count"]), 1, "Cached get_mesh() must invoke procedural builder exactly once (deduplicated)")
			var cached_vis: Variant = safe_call(reg, &"instantiate_visual", [cache_id, Callable()], null)
			if assert_true(cached_vis is Node3D, "instantiate_visual() with empty fallback must wrap cached Mesh in Node3D"):
				var cv_node: Node3D = cached_vis as Node3D
				sandbox.add_child(cv_node)
				var cv_meshes: Array[MeshInstance3D] = _collect_mesh_instances(cv_node)
				assert_gt(float(cv_meshes.size()), 0.0, "Cached visual wrapper must contain >= 1 MeshInstance3D")
				if not cv_meshes.is_empty():
					assert_eq(cv_meshes[0].mesh, m1_var, "Cached instantiate_visual() must share the exact cached Mesh resource")
		if reg.has_method(&"unregister_mesh"):
			safe_call(reg, &"unregister_mesh", [cache_id])

	if reg.has_method(&"unregister_mesh"):
		safe_call(reg, &"unregister_mesh", [probe_id])


func _test_f03_vertex_color_channel_bounds_and_finite_normals() -> void:
	var builder_specs: Array[Dictionary] = [
		{
			"path": "res://procgen/BellTowerBuilder.gd",
			"methods": [&"build_bell_tower", &"build", &"generate"],
		},
		{
			"path": "res://procgen/VehicleMeshBuilder.gd",
			"methods": [&"build_spin_scooter", &"build_boilermaker_special", &"build_interceptor", &"build"],
		},
		{
			"path": "res://procgen/RobotMeshBuilder.gd",
			"methods": [&"build_star_stalker", &"build_valkyrie_drone", &"build_boiler_hound", &"build"],
		},
	]

	var builders_verified: int = 0
	var total_meshes_checked: int = 0

	for spec: Dictionary in builder_specs:
		var spath: String = String(spec["path"])
		var m_list: Array[StringName] = []
		m_list.assign(spec["methods"])
		var built_node: Node = _try_invoke_builder_script(spath, m_list)
		if built_node == null:
			continue
		var mis: Array[MeshInstance3D] = _collect_mesh_instances(built_node)
		var checked_here: int = 0
		for mi: MeshInstance3D in mis:
			if mi.mesh == null:
				continue
			var report: Dictionary = _inspect_mesh_surfaces_strict(mi.mesh, "%s:%s" % [spath.get_file(), mi.name])
			assert_true(bool(report.get("ok", false)), String(report.get("error", "Surface validation failed")))
			assert_gt(float(int(report.get("vertex_count", 0))), 0.0, "%s:%s must have > 0 vertices" % [spath.get_file(), mi.name])
			checked_here += 1
			total_meshes_checked += 1
		if checked_here > 0:
			builders_verified += 1

	assert_ge(float(builders_verified), 2.0, "At least 2 procedural builders (BellTower/Vehicle/Robot) must exist and generate valid finite meshes")
	assert_gt(float(total_meshes_checked), 0.0, "Must inspect >= 1 procedural mesh surface for finite normals and [0,1] vertex colors")


func _test_f03_standardized_socket_markers_present_and_finite() -> void:
	var veh_node: Node = instantiate_scene("res://entities/vehicles/BoilermakerSpecial.tscn")
	if assert_not_null(veh_node, "res://entities/vehicles/BoilermakerSpecial.tscn must instantiate"):
		var cockpit_matches: Array[Node] = find_nodes_by_class_or_name(veh_node, "Socket_CockpitCam")
		if assert_gt(float(cockpit_matches.size()), 0.0, "BoilermakerSpecial.tscn must contain Socket_CockpitCam"):
			var cam_sock: Node = cockpit_matches[0]
			if assert_true(cam_sock is Node3D, "Socket_CockpitCam must be a Node3D/Marker3D"):
				var pos: Vector3 = (cam_sock as Node3D).position
				assert_true(pos.is_finite(), "Socket_CockpitCam position must be finite")
				assert_in_range(pos.x, -10.0, 10.0, "Socket_CockpitCam X offset must lie in [-10, +10]m")
				assert_in_range(pos.y, -10.0, 10.0, "Socket_CockpitCam Y offset must lie in [-10, +10]m")
				assert_in_range(pos.z, -10.0, 10.0, "Socket_CockpitCam Z offset must lie in [-10, +10]m")
		var all_sockets: Array[Node] = find_nodes_by_class_or_name(veh_node, "Socket_")
		assert_ge(float(all_sockets.size()), 2.0, "BoilermakerSpecial.tscn must expose >= 2 standardized Socket_* markers")

	var tower_node: Node = _try_invoke_builder_script("res://procgen/BellTowerBuilder.gd", [&"build_bell_tower", &"build", &"generate"])
	if tower_node == null:
		var world_n: Node = instantiate_scene("res://world/MainWorld.tscn")
		if world_n != null:
			var bt_hits: Array[Node] = find_nodes_by_class_or_name(world_n, "BellTower")
			if not bt_hits.is_empty():
				tower_node = bt_hits[0]
	if assert_not_null(tower_node, "Bell Tower must be buildable via BellTowerBuilder.gd or present in MainWorld.tscn"):
		var eye_matches: Array[Node] = find_nodes_by_class_or_name(tower_node, "Socket_PanopticonEye")
		if eye_matches.is_empty():
			eye_matches = find_nodes_by_class_or_name(tower_node, "PanopticonEye")
		if assert_gt(float(eye_matches.size()), 0.0, "Bell Tower must expose Socket_PanopticonEye (or PanopticonEye) node"):
			var eye_node: Node = eye_matches[0]
			if assert_true(eye_node is Node3D, "Panopticon eye socket must be a Node3D/Marker3D"):
				var eye_gp: Vector3 = (eye_node as Node3D).global_position
				var tower_gp: Vector3 = (tower_node as Node3D).global_position if tower_node is Node3D else Vector3.ZERO
				assert_true(eye_gp.is_finite(), "Socket_PanopticonEye global_position must be finite")
				assert_in_range(eye_gp.y - tower_gp.y, 47.0, 54.0, "Socket_PanopticonEye local height must lie in [47.0, 54.0]m")
				var radial_xz: float = Vector2(eye_gp.x - tower_gp.x, eye_gp.z - tower_gp.z).length()
				assert_le(radial_xz, 2.5, "Socket_PanopticonEye XZ must be centered within 2.5m of tower axis")


# =============================================================================
# F04 — 7 Custom .gdshader PBR & Post-FX Shaders + MaterialLibrary (6 Tests)
# =============================================================================

func _test_f04_rain_wetness_extreme_boundaries_zero_and_one() -> void:
	var rain_shaders: Array[String] = [
		"res://shaders/purdue_brick.gdshader",
		"res://shaders/indiana_limestone.gdshader",
		"res://shaders/wet_asphalt.gdshader",
	]
	var expected_u: Array[String] = ["global_rain_wetness"]
	var re_clamp: RegEx = RegEx.new()
	re_clamp.compile("clamp\\s*\\([^;]*global_rain_wetness[^;]*,\\s*0\\.0?\\s*,\\s*1\\.0?\\s*\\)")
	var re_pow_guard: RegEx = RegEx.new()
	re_pow_guard.compile("pow\\s*\\(\\s*max\\s*\\(")

	for spath: String in rain_shaders:
		assert_true(verify_shader_compiles(spath, expected_u), "Rain shader %s must compile with global_rain_wetness (%s)" % [spath, get_last_helper_error()])
		var src: String = _strip_shader_comments_local(read_text_file(spath))
		if assert_false(src.is_empty(), "Shader source must be readable: %s" % spath):
			assert_true(re_clamp.search(src) != null, "%s must clamp wetness derived from global_rain_wetness to [0.0, 1.0]" % spath)
			assert_true(re_pow_guard.search(src) != null, "%s must guard pow(max(...)) against pow(0, x) NaN" % spath)

	var orig_var: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
	var restore_val: float = float(orig_var) if (typeof(orig_var) == TYPE_FLOAT or typeof(orig_var) == TYPE_INT) else 0.65

	var test_vals: Array[float] = [0.0, 1.0, -0.5, 2.5]
	for tv: float in test_vals:
		RenderingServer.global_shader_parameter_set(&"global_rain_wetness", tv)
	RenderingServer.global_shader_parameter_set(&"global_rain_wetness", restore_val)


func _test_f04_corruption_pulse_and_emp_wave_inactive_vs_active_bounds() -> void:
	var spath: String = "res://shaders/cyber_corruption.gdshader"
	var expected_u: Array[String] = [
		"global_corruption_pulse",
		"global_emp_wave",
		"corruption_level",
		"emission_energy",
		"vertex_pulse_amp",
	]
	if not assert_true(verify_shader_compiles(spath, expected_u), "cyber_corruption.gdshader must compile (%s)" % get_last_helper_error()):
		return

	var src: String = _strip_shader_comments_local(read_text_file(spath))
	var re_emp_guard: RegEx = RegEx.new()
	re_emp_guard.compile("global_emp_wave\\.w\\s*>=?\\s*0\\.0")
	assert_true(re_emp_guard.search(src) != null, "cyber_corruption.gdshader must guard EMP activation with 'global_emp_wave.w > 0.0' or '>= 0.0'")

	var orig_pulse_var: Variant = RenderingServer.global_shader_parameter_get(&"global_corruption_pulse")
	var orig_emp_var: Variant = RenderingServer.global_shader_parameter_get(&"global_emp_wave")
	var restore_pulse: float = float(orig_pulse_var) if (typeof(orig_pulse_var) == TYPE_FLOAT or typeof(orig_pulse_var) == TYPE_INT) else 0.0
	var restore_emp: Vector4 = (orig_emp_var as Vector4) if orig_emp_var is Vector4 else Vector4(0.0, 0.0, 0.0, -1.0)

	RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", 0.0)
	RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", 1.0)
	RenderingServer.global_shader_parameter_set(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	RenderingServer.global_shader_parameter_set(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"global_emp_wave", Vector4(10.0, 0.0, 10.0, 25.0))

	RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", restore_pulse)
	RenderingServer.global_shader_parameter_set(&"global_emp_wave", restore_emp)


func _test_f04_reverse_z_depth_reconstruction_no_opengl_bias() -> void:
	var holo_path: String = "res://shaders/hologram_ui.gdshader"
	var beam_path: String = "res://shaders/volumetric_beam.gdshader"
	var holo_u: Array[String] = ["depth_texture", "contact_glow_width"]
	var beam_u: Array[String] = ["depth_texture", "soft_depth_fade"]

	var holo_ok: bool = assert_true(verify_shader_compiles(holo_path, holo_u), "hologram_ui.gdshader must compile (%s)" % get_last_helper_error())
	var beam_ok: bool = assert_true(verify_shader_compiles(beam_path, beam_u), "volumetric_beam.gdshader must compile (%s)" % get_last_helper_error())
	if not holo_ok and not beam_ok:
		return

	var re_opengl_bias: RegEx = RegEx.new()
	re_opengl_bias.compile("\\b(?:raw_)?depth\\s*\\*\\s*2\\.0?\\s*-\\s*1\\.0?")

	var re_contact_range: RegEx = RegEx.new()
	re_contact_range.compile("contact_glow_width\\s*:\\s*hint_range\\s*\\(\\s*([0-9]+\\.?[0-9]*)")
	var re_soft_range: RegEx = RegEx.new()
	re_soft_range.compile("soft_depth_fade\\s*:\\s*hint_range\\s*\\(\\s*([0-9]+\\.?[0-9]*)")

	if holo_ok:
		var holo_src: String = _strip_shader_comments_local(read_text_file(holo_path))
		assert_true(holo_src.contains("hint_depth_texture"), "hologram_ui.gdshader must use hint_depth_texture")
		assert_true(holo_src.contains("INV_PROJECTION_MATRIX"), "hologram_ui.gdshader must reconstruct view depth via INV_PROJECTION_MATRIX")
		assert_true(re_opengl_bias.search(holo_src) == null, "hologram_ui.gdshader must NOT use OpenGL 'raw_depth * 2.0 - 1.0' under Vulkan Reverse-Z")
		assert_true(holo_src.contains("clamp("), "hologram_ui.gdshader must clamp intersection/alpha to [0.0, 1.0]")
		var cm: RegExMatch = re_contact_range.search(holo_src)
		if assert_not_null(cm, "hologram_ui.gdshader must declare hint_range on contact_glow_width"):
			assert_ge(cm.get_string(1).to_float(), 0.01, "contact_glow_width hint_range min must be strictly > 0.0")

	if beam_ok:
		var beam_src: String = _strip_shader_comments_local(read_text_file(beam_path))
		assert_true(beam_src.contains("hint_depth_texture"), "volumetric_beam.gdshader must use hint_depth_texture")
		assert_true(beam_src.contains("INV_PROJECTION_MATRIX"), "volumetric_beam.gdshader must reconstruct view depth via INV_PROJECTION_MATRIX")
		assert_true(re_opengl_bias.search(beam_src) == null, "volumetric_beam.gdshader must NOT use OpenGL 'raw_depth * 2.0 - 1.0' under Vulkan Reverse-Z")
		assert_true(beam_src.contains("clamp("), "volumetric_beam.gdshader must clamp depth_fade to [0.0, 1.0]")
		var sm: RegExMatch = re_soft_range.search(beam_src)
		if assert_not_null(sm, "volumetric_beam.gdshader must declare hint_range on soft_depth_fade"):
			assert_ge(sm.get_string(1).to_float(), 0.05, "soft_depth_fade hint_range min must be strictly > 0.0")


func _test_f04_visor_postfx_zero_bypass_and_max_trauma_bounds() -> void:
	var spath: String = "res://shaders/tactical_visor_postfx.gdshader"
	var expected_u: Array[String] = [
		"screen_tex",
		"damage_trauma",
		"hack_mode_blend",
		"emp_screen_uv",
		"emp_progress",
		"hack_tint_gold",
		"hack_tint_cyan",
	]
	if not assert_true(verify_shader_compiles(spath, expected_u), "tactical_visor_postfx.gdshader must compile (%s)" % get_last_helper_error()):
		return

	var src: String = _strip_shader_comments_local(read_text_file(spath))
	assert_true(src.contains("shader_type canvas_item"), "tactical_visor_postfx must be a canvas_item shader")

	var re_hack_gate: RegEx = RegEx.new()
	re_hack_gate.compile("if\\s*\\([^\\)]*hack_mode_blend\\s*>\\s*0\\.0")
	assert_true(re_hack_gate.search(src) != null, "tactical_visor_postfx must bypass Sobel pass when hack_mode_blend == 0.0")

	var re_emp_gate_inline: RegEx = RegEx.new()
	re_emp_gate_inline.compile("if\\s*\\([^\\)]*emp_progress\\s*>=?\\s*0\\.0")
	var re_emp_bool_decl: RegEx = RegEx.new()
	re_emp_bool_decl.compile("bool\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=[^;]*emp_progress\\s*>=?\\s*0\\.0")
	var emp_gated: bool = re_emp_gate_inline.search(src) != null
	if not emp_gated:
		var m_emp_bool: RegExMatch = re_emp_bool_decl.search(src)
		if m_emp_bool != null:
			var emp_var: String = m_emp_bool.get_string(1)
			var re_emp_var_if: RegEx = RegEx.new()
			re_emp_var_if.compile("if\\s*\\([^\\)]*\\b" + emp_var + "\\b")
			emp_gated = re_emp_var_if.search(src) != null
	assert_true(emp_gated, "tactical_visor_postfx must gate EMP shockwave when emp_progress == 0.0")

	var re_uv_clamp: RegEx = RegEx.new()
	re_uv_clamp.compile("clamp\\s*\\(\\s*uv")
	assert_true(re_uv_clamp.search(src) != null, "tactical_visor_postfx must clamp chromatic aberration screen UVs inside (0.0, 1.0)")

	var sh_res: Resource = load_res(spath)
	if assert_true(sh_res is Shader, "tactical_visor_postfx.gdshader must load as Shader"):
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = sh_res as Shader
		mat.set_shader_parameter(&"damage_trauma", 0.0)
		mat.set_shader_parameter(&"damage_trauma", 1.0)
		mat.set_shader_parameter(&"hack_mode_blend", 0.0)
		mat.set_shader_parameter(&"hack_mode_blend", 1.0)
		mat.set_shader_parameter(&"emp_progress", 0.0)
		mat.set_shader_parameter(&"emp_progress", 1.35)
		mat.set_shader_parameter(&"emp_progress", 1.5)
		mat.set_shader_parameter(&"emp_screen_uv", Vector2(0.0, 0.0))
		mat.set_shader_parameter(&"emp_screen_uv", Vector2(1.0, 1.0))
		var read_trauma: Variant = mat.get_shader_parameter(&"damage_trauma")
		var read_emp: Variant = mat.get_shader_parameter(&"emp_progress")
		assert_approx(float(read_trauma), 1.0, 0.001, "ShaderMaterial must retain boundary damage_trauma=1.0")
		assert_approx(float(read_emp), 1.5, 0.001, "ShaderMaterial must retain boundary emp_progress=1.5")


func _test_f04_world_space_varying_not_inv_view_matrix_in_fragment() -> void:
	var pbr_shaders: Array[String] = [
		"res://shaders/purdue_brick.gdshader",
		"res://shaders/indiana_limestone.gdshader",
		"res://shaders/wet_asphalt.gdshader",
		"res://shaders/cyber_corruption.gdshader",
	]
	var triplanar_shaders: Array[String] = [
		"res://shaders/purdue_brick.gdshader",
		"res://shaders/indiana_limestone.gdshader",
		"res://shaders/cyber_corruption.gdshader",
	]
	var empty_u: Array[String] = []
	var re_div_guard: RegEx = RegEx.new()
	re_div_guard.compile("max\\s*\\([^;]+,\\s*(?:1e-[0-9]+|0\\.0+1)\\s*\\)")

	for spath: String in pbr_shaders:
		if not assert_true(verify_shader_compiles(spath, empty_u), "%s must compile cleanly (%s)" % [spath, get_last_helper_error()]):
			continue
		var clean_src: String = _strip_shader_comments_local(read_text_file(spath))
		var vert_body: String = _extract_glsl_function_body(clean_src, "vertex")
		var frag_body: String = _extract_glsl_function_body(clean_src, "fragment")
		assert_false(vert_body.is_empty(), "%s must declare void vertex()" % spath)
		assert_false(frag_body.is_empty(), "%s must declare void fragment()" % spath)
		assert_true(vert_body.contains("MODEL_MATRIX") and vert_body.contains("v_world_pos"), "%s vertex() must compute v_world_pos via MODEL_MATRIX" % spath)
		assert_false(frag_body.contains("INV_VIEW_MATRIX"), "%s fragment() must NOT reconstruct world pos via INV_VIEW_MATRIX" % spath)
		if triplanar_shaders.has(spath):
			assert_true(re_div_guard.search(clean_src) != null, "Triplanar shader %s must guard weight divisor with max(..., 1e-5)" % spath)


func _test_f04_material_library_unknown_variant_negative_fallback() -> void:
	var ml_res: Resource = load_res("res://materials/MaterialLibrary.gd")
	if not assert_not_null(ml_res, "res://materials/MaterialLibrary.gd must exist and load"):
		return
	if not assert_true(ml_res is Script, "MaterialLibrary.gd must be a Script"):
		return
	var ml_scr: Script = ml_res as Script
	var target_obj: Object = ml_scr
	if ml_scr.can_instantiate():
		var inst_var: Variant = ml_scr.call(&"new")
		if inst_var is Node:
			get_test_sandbox().add_child(inst_var as Node)
			target_obj = inst_var as Object
		elif inst_var is Object:
			target_obj = inst_var as Object

	var lookup_method: StringName = &""
	for cand: StringName in [&"get_material", &"get_variant", &"get_shader_material", &"create_material"]:
		if target_obj.has_method(cand):
			lookup_method = cand
			break
		if ml_scr.has_method(cand):
			target_obj = ml_scr
			lookup_method = cand
			break

	# Verify canonical shader variants exist and return non-null ShaderMaterials with valid Shaders
	var valid_found: int = 0
	var first_valid_key: Variant = null
	if lookup_method != &"":
		var key_groups: Array[Array] = [
			[&"purdue_brick", &"brick", "purdue_brick", "brick"],
			[&"indiana_limestone", &"limestone", "indiana_limestone", "limestone"],
			[&"wet_asphalt", &"asphalt", "wet_asphalt", "asphalt"],
			[&"cyber_corruption", &"corruption", "cyber_corruption", "corruption"],
			[&"hologram_ui", &"hologram", "hologram_ui", "hologram"],
			[&"volumetric_beam", &"beam", "volumetric_beam", "beam"],
			[&"tactical_visor_postfx", &"visor", "tactical_visor_postfx", "visor"],
		]
		for aliases: Array in key_groups:
			for k_var: Variant in aliases:
				var m_var: Variant = target_obj.call(lookup_method, k_var)
				if m_var is ShaderMaterial and (m_var as ShaderMaterial).shader != null:
					valid_found += 1
					if first_valid_key == null:
						first_valid_key = k_var
					break
		assert_ge(float(valid_found), 5.0, "MaterialLibrary.%s must provide valid ShaderMaterials for canonical variants (found %d/7)" % [String(lookup_method), valid_found])

		# Negative lookups must not crash or corrupt cache
		var neg_empty: Variant = target_obj.call(lookup_method, &"")
		var neg_unknown: Variant = target_obj.call(lookup_method, &"invalid_nonexistent_material_999")
		assert_true(neg_empty == null or neg_empty is Material, "Empty variant lookup must return null or safe fallback Material")
		assert_true(neg_unknown == null or neg_unknown is Material, "Unknown variant lookup must return null or safe fallback Material")

		if first_valid_key != null:
			var after_valid: Variant = target_obj.call(lookup_method, first_valid_key)
			assert_true(after_valid is ShaderMaterial and (after_valid as ShaderMaterial).shader != null, "Negative lookups must leave cached valid ShaderMaterials uncorrupted")
	else:
		# Fallback check: dedicated getter methods like get_brick_material(), etc.
		var getter_cands: Array[StringName] = [
			&"get_purdue_brick", &"get_brick_material",
			&"get_indiana_limestone", &"get_limestone_material",
			&"get_wet_asphalt", &"get_asphalt_material",
			&"get_cyber_corruption", &"get_corruption_material",
			&"get_hologram_ui", &"get_hologram_material",
			&"get_volumetric_beam", &"get_beam_material",
			&"get_tactical_visor", &"get_visor_material",
		]
		for gm: StringName in getter_cands:
			if target_obj.has_method(gm):
				var mv: Variant = safe_call(target_obj, gm, [], null)
				if mv is ShaderMaterial and (mv as ShaderMaterial).shader != null:
					valid_found += 1
		assert_ge(float(valid_found), 5.0, "MaterialLibrary must expose get_material() or >= 5 canonical ShaderMaterial getters")


# =============================================================================
# F05 — 800m x 800m Purdue West Lafayette Campus (6 Tests)
# =============================================================================

func _test_f05_campus_perimeter_bounds_clamp_and_barricades() -> void:
	var fixture: Node = _load_world_or_campus_fixture()
	if not assert_not_null(fixture, "CampusLayoutGenerator.gd or MainWorld.tscn must exist to verify 800m x 800m perimeter"):
		return

	var aabb_info: Dictionary = _compute_combined_world_aabb(fixture)
	assert_false(bool(aabb_info.get("has_nan", true)), "Campus geometry must have zero NaN/Inf bounds")
	if not assert_true(bool(aabb_info.get("valid", false)), "Campus fixture must produce non-empty visual geometry"):
		return

	var bounds: AABB = aabb_info["aabb"] as AABB
	var end_pt: Vector3 = bounds.position + bounds.size
	assert_ge(bounds.position.x, -440.0, "Campus min X must stay within perimeter tolerance [-440, +440]")
	assert_le(end_pt.x, 440.0, "Campus max X must stay within perimeter tolerance [-440, +440]")
	assert_ge(bounds.position.z, -440.0, "Campus min Z must stay within perimeter tolerance [-440, +440]")
	assert_le(end_pt.z, 440.0, "Campus max Z must stay within perimeter tolerance [-440, +440]")
	assert_ge(bounds.size.x, 600.0, "Campus X span must cover at least 600m of the 800m campus")
	assert_ge(bounds.size.z, 600.0, "Campus Z span must cover at least 600m of the 800m campus")

	await step_physics(2)

	# Verify physical perimeter blockers/barricades prevent driving off +-400m world edge
	var perimeter_probes: Array[Dictionary] = [
		{"label": "East (+X)", "from": Vector3(380.0, 1.5, 0.0), "to": Vector3(425.0, 1.5, 0.0)},
		{"label": "West (-X)", "from": Vector3(-380.0, 1.5, 0.0), "to": Vector3(-425.0, 1.5, 0.0)},
		{"label": "South (+Z)", "from": Vector3(0.0, 1.5, 380.0), "to": Vector3(0.0, 1.5, 425.0)},
		{"label": "North (-Z)", "from": Vector3(0.0, 1.5, -380.0), "to": Vector3(0.0, 1.5, -425.0)},
	]
	var blocked_edges: int = 0
	for probe: Dictionary in perimeter_probes:
		var hit: Dictionary = _raycast_3d(probe["from"] as Vector3, probe["to"] as Vector3, 0x01)
		if not hit.is_empty():
			blocked_edges += 1

	var barricade_bodies: int = 0
	var bodies: Array[StaticBody3D] = _collect_static_bodies(fixture)
	for sb: StaticBody3D in bodies:
		if not has_collision_shape(sb):
			continue
		var ln: String = sb.name.to_lower()
		var gp: Vector3 = sb.global_position
		if (
			ln.contains("barricade")
			or ln.contains("perimeter")
			or ln.contains("boundary")
			or ln.contains("checkpoint")
			or ln.contains("seal")
			or absf(gp.x) >= 310.0
			or absf(gp.z) >= 310.0
		):
			barricade_bodies += 1

	assert_true(blocked_edges >= 4 or barricade_bodies >= 4, "Campus perimeter must physically block +-400m void exits (blocked_edges=%d, perimeter_colliders=%d)" % [blocked_edges, barricade_bodies])


func _test_f05_zero_nan_geometry_and_positive_surface_counts() -> void:
	var campus_node: Node = _try_invoke_builder_script("res://procgen/CampusLayoutGenerator.gd", [&"build_campus", &"generate_campus", &"build", &"generate"])
	var prop_node: Node = _try_invoke_builder_script("res://procgen/PropBuilder.gd", [&"build_props", &"generate_props", &"build_street_props", &"build", &"generate"])

	assert_not_null(campus_node, "procgen/CampusLayoutGenerator.gd must exist and generate campus geometry")
	assert_not_null(prop_node, "procgen/PropBuilder.gd must exist and generate street prop geometry")
	if campus_node == null and prop_node == null:
		return

	var sandbox: Node3D = get_test_sandbox()
	var mis: Array[MeshInstance3D] = _collect_mesh_instances(sandbox)
	assert_gt(float(mis.size()), 0.0, "Campus + PropBuilder must produce > 0 MeshInstance3D nodes")

	for mi: MeshInstance3D in mis:
		if not assert_not_null(mi.mesh, "MeshInstance3D '%s' must have non-null mesh" % mi.name):
			continue
		assert_gt(float(mi.mesh.get_surface_count()), 0.0, "MeshInstance3D '%s' must have > 0 surfaces" % mi.name)
		var local_aabb: AABB = mi.mesh.get_aabb()
		assert_true(local_aabb.position.is_finite() and local_aabb.size.is_finite(), "MeshInstance3D '%s' AABB must be finite" % mi.name)
		assert_gt(local_aabb.size.length(), 0.01, "MeshInstance3D '%s' AABB size must be > 0.01m" % mi.name)
		var surf_check: Dictionary = _inspect_mesh_surfaces_strict(mi.mesh, mi.name)
		assert_true(bool(surf_check.get("ok", false)), String(surf_check.get("error", "Invalid mesh surface on %s" % mi.name)))


func _test_f05_diagonal_northwestern_ave_uv_and_width_bounds() -> void:
	var fixture: Node = _load_world_or_campus_fixture()
	if not assert_not_null(fixture, "CampusLayoutGenerator.gd or MainWorld.tscn must exist"):
		return

	var mis: Array[MeshInstance3D] = _collect_mesh_instances(fixture)
	var nw_mi: MeshInstance3D = null
	for mi: MeshInstance3D in mis:
		var ln: String = mi.name.to_lower()
		if ln.contains("northwestern"):
			nw_mi = mi
			break

	if nw_mi == null:
		# Fallback geometric search for the diagonal road spanning (+160,-390) -> (+360,+120)
		for mi2: MeshInstance3D in mis:
			if mi2.mesh == null or mi2.mesh.get_surface_count() <= 0:
				continue
			var info: Dictionary = _compute_combined_world_aabb(mi2)
			if not bool(info.get("valid", false)):
				continue
			var bb: AABB = info["aabb"] as AABB
			var end_p: Vector3 = bb.position + bb.size
			if bb.position.x >= 120.0 and end_p.x <= 400.0 and bb.size.x >= 150.0 and bb.size.z >= 350.0 and bb.size.y <= 5.0:
				nw_mi = mi2
				break

	if assert_not_null(nw_mi, "Northwestern Ave diagonal road mesh (+160,-390 -> +360,+120) must exist"):
		var mesh: Mesh = nw_mi.mesh
		var found_valid_uvs: bool = false
		var min_u: float = INF
		var max_u: float = -INF
		var min_v: float = INF
		var max_v: float = -INF
		var diag_dir: Vector2 = Vector2(200.0, 510.0).normalized()
		var perp_dir: Vector2 = Vector2(-diag_dir.y, diag_dir.x)
		var min_along: float = INF
		var max_along: float = -INF
		var min_perp: float = INF
		var max_perp: float = -INF

		var xf: Transform3D = nw_mi.global_transform
		for s: int in range(mesh.get_surface_count()):
			var arrs: Array = mesh.surface_get_arrays(s)
			var verts_var: Variant = arrs[Mesh.ARRAY_VERTEX] if arrs.size() > Mesh.ARRAY_VERTEX else null
			var uvs_var: Variant = arrs[Mesh.ARRAY_TEX_UV] if arrs.size() > Mesh.ARRAY_TEX_UV else null
			if verts_var is PackedVector3Array:
				var verts: PackedVector3Array = verts_var as PackedVector3Array
				for v: Vector3 in verts:
					var wp: Vector3 = xf * v
					var p2: Vector2 = Vector2(wp.x, wp.z)
					var along: float = p2.dot(diag_dir)
					var perp: float = p2.dot(perp_dir)
					min_along = minf(min_along, along)
					max_along = maxf(max_along, along)
					min_perp = minf(min_perp, perp)
					max_perp = maxf(max_perp, perp)
			if uvs_var is PackedVector2Array and not (uvs_var as PackedVector2Array).is_empty():
				found_valid_uvs = true
				var uvs: PackedVector2Array = uvs_var as PackedVector2Array
				for uv: Vector2 in uvs:
					assert_true(uv.is_finite(), "Northwestern Ave UV must be finite")
					min_u = minf(min_u, uv.x)
					max_u = maxf(max_u, uv.x)
					min_v = minf(min_v, uv.y)
					max_v = maxf(max_v, uv.y)

		if assert_true(found_valid_uvs, "Northwestern Ave ArrayMesh must include ARRAY_TEX_UV"):
			assert_le(min_u, 0.05, "Northwestern Ave UV.x min must start near 0.0")
			assert_ge(max_u, 0.95, "Northwestern Ave UV.x max must span to 1.0 across road width")
			assert_gt(max_v - min_v, 10.0, "Northwestern Ave UV.y must advance monotonically along road length (>10)")
		assert_ge(max_along - min_along, 400.0, "Northwestern Ave diagonal length must span >= 400m (canonical ~547.8m)")
		assert_in_range(max_perp - min_perp, 13.0, 22.0, "Northwestern Ave cross-road width must lie near 16m ([13, 22]m)")

	# Also verify wet_asphalt.gdshader uses spline-aligned UV.y instead of axis-skewed world X+Z dashes
	var asphalt_src: String = _strip_shader_comments_local(read_text_file("res://shaders/wet_asphalt.gdshader"))
	if assert_false(asphalt_src.is_empty(), "res://shaders/wet_asphalt.gdshader must exist"):
		var re_skewed_dash: RegEx = RegEx.new()
		re_skewed_dash.compile("v_world_pos\\.z\\s*\\*\\s*0\\.12\\s*\\+\\s*v_world_pos\\.x\\s*\\*\\s*0\\.12")
		assert_true(re_skewed_dash.search(asphalt_src) == null, "wet_asphalt.gdshader must NOT use axis-skewed (x+z) lane dashes on diagonal Northwestern Ave")
		assert_true(asphalt_src.contains("UV.y"), "wet_asphalt.gdshader should align dashes along spline UV.y")


func _test_f05_all_9_corridors_width_and_elevation_continuity() -> void:
	var fixture: Node = _load_world_or_campus_fixture()
	if not assert_not_null(fixture, "CampusLayoutGenerator.gd or MainWorld.tscn must exist"):
		return

	await step_physics(2)

	var corridors: Array[Dictionary] = [
		{"name": "State St", "pos": Vector3(0.0, 0.0, 285.0)},
		{"name": "Stadium Ave", "pos": Vector3(0.0, 0.0, -340.0)},
		{"name": "Northwestern Ave", "pos": Vector3(260.0, 0.0, -135.0)},
		{"name": "Grant St", "pos": Vector3(265.0, 0.0, 50.0)},
		{"name": "University St", "pos": Vector3(-185.0, 0.0, 0.0)},
		{"name": "Mitch Daniels Blvd", "pos": Vector3(-100.0, 0.0, 355.0)},
		{"name": "Third St", "pos": Vector3(-270.0, 0.0, -25.0)},
		{"name": "Centennial Mall", "pos": Vector3(65.0, 0.0, 0.0)},
		{"name": "Engineering Mall", "pos": Vector3(35.0, 0.0, -150.0)},
	]

	for c: Dictionary in corridors:
		var cname: String = String(c["name"])
		var cpos: Vector3 = c["pos"] as Vector3
		var from_pt: Vector3 = Vector3(cpos.x, 5.0, cpos.z)
		var to_pt: Vector3 = Vector3(cpos.x, -5.0, cpos.z)
		var hit: Dictionary = _raycast_3d(from_pt, to_pt, 0x01)
		if assert_false(hit.is_empty(), "Downward WORLD_STATIC ray must hit ground on corridor '%s' at %s" % [cname, str(cpos)]):
			var hit_pos: Vector3 = hit["position"] as Vector3
			assert_in_range(hit_pos.y, -0.5, 0.5, "Corridor '%s' drivable surface Y must lie in [-0.5, +0.5]m" % cname)


func _test_f05_world_static_collision_layer_and_mask_invariant() -> void:
	var campus_node: Node = _try_invoke_builder_script("res://procgen/CampusLayoutGenerator.gd", [&"build_campus", &"generate_campus", &"build", &"generate"])
	if not assert_not_null(campus_node, "procgen/CampusLayoutGenerator.gd must exist and generate static campus bodies"):
		return

	var bodies: Array[StaticBody3D] = _collect_static_bodies(campus_node)
	assert_gt(float(bodies.size()), 0.0, "CampusLayoutGenerator must create > 0 StaticBody3D colliders")

	for sb: StaticBody3D in bodies:
		assert_true(has_collision_shape(sb), "Campus StaticBody3D '%s' must have a non-null CollisionShape3D" % sb.name)
		assert_ne(sb.collision_layer & 0x01, 0, "Campus StaticBody3D '%s' must include WORLD_STATIC (0x01)" % sb.name)
		assert_eq(sb.collision_layer, 0x01, "Campus static road/curb body '%s' must use exact collision_layer == 0x01" % sb.name)
		assert_eq(sb.collision_mask, 0x00, "Campus static body '%s' must use collision_mask == 0x00 for Jolt broadphase efficiency" % sb.name)


func _test_f05_mathgeo_degenerate_spline_and_polygon_negative_inputs() -> void:
	var mg_res: Resource = load_res("res://core/MathGeo.gd")
	if not assert_not_null(mg_res, "core/MathGeo.gd must exist and load"):
		return
	if not assert_true(mg_res is Script, "core/MathGeo.gd must be a Script"):
		return
	var mg_scr: Script = mg_res as Script

	# 1. Empty, single-point, coincident, zero-width & negative-width road ribbons
	if assert_true(_script_has_method(mg_scr, &"generate_road_ribbon"), "MathGeo must expose generate_road_ribbon"):
		var r_empty: Variant = mg_scr.call(&"generate_road_ribbon", PackedVector3Array(), 12.0)
		assert_true(r_empty is Dictionary and (r_empty["vertices"] as PackedVector3Array).is_empty(), "Empty ribbon point array must return 0 vertices")

		var r_one: Variant = mg_scr.call(&"generate_road_ribbon", PackedVector3Array([Vector3.ZERO]), 12.0)
		assert_true(r_one is Dictionary and (r_one["vertices"] as PackedVector3Array).is_empty(), "Single-point ribbon must return 0 vertices")

		var r_zero_w: Variant = mg_scr.call(&"generate_road_ribbon", PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.0, 10.0)]), 0.0)
		assert_true(r_zero_w is Dictionary and (r_zero_w["vertices"] as PackedVector3Array).is_empty(), "Zero-width ribbon must return 0 vertices")

		var r_neg_w: Variant = mg_scr.call(&"generate_road_ribbon", PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.0, 10.0)]), -5.0)
		assert_true(r_neg_w is Dictionary and (r_neg_w["vertices"] as PackedVector3Array).is_empty(), "Negative-width ribbon must return 0 vertices")

		var r_coinc: Variant = mg_scr.call(&"generate_road_ribbon", PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]), 10.0)
		if assert_true(r_coinc is Dictionary, "Coincident-point ribbon must return Dictionary without crashing"):
			for v: Vector3 in (r_coinc["vertices"] as PackedVector3Array):
				assert_true(v.is_finite(), "Coincident-point ribbon vertex must be finite")
			for n: Vector3 in (r_coinc["normals"] as PackedVector3Array):
				assert_true(n.is_finite(), "Coincident-point ribbon normal must be finite")

	# 2. Degenerate polygons (< 3 vertices) and 0 / negative extrusion heights
	if assert_true(_script_has_method(mg_scr, &"triangulate_polygon_2d"), "MathGeo must expose triangulate_polygon_2d"):
		var t_empty: Variant = mg_scr.call(&"triangulate_polygon_2d", PackedVector2Array())
		assert_true(t_empty is PackedInt32Array and (t_empty as PackedInt32Array).is_empty(), "Empty polygon triangulation must return empty PackedInt32Array")
		var t_two: Variant = mg_scr.call(&"triangulate_polygon_2d", PackedVector2Array([Vector2.ZERO, Vector2(1.0, 0.0)]))
		assert_true(t_two is PackedInt32Array and (t_two as PackedInt32Array).is_empty(), "2-vertex polygon triangulation must return empty PackedInt32Array")

	if assert_true(_script_has_method(mg_scr, &"extrude_polygon_prism"), "MathGeo must expose extrude_polygon_prism"):
		var sq: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, 0.0), Vector2(4.0, 0.0), Vector2(4.0, 4.0), Vector2(0.0, 4.0),
		])
		var e_empty: Variant = mg_scr.call(&"extrude_polygon_prism", PackedVector2Array(), 5.0)
		assert_true(e_empty is Dictionary and (e_empty["vertices"] as PackedVector3Array).is_empty(), "Empty polygon extrusion must return 0 vertices")

		var e_zero_h: Variant = mg_scr.call(&"extrude_polygon_prism", sq, 0.0)
		assert_true(e_zero_h is Dictionary and (e_zero_h["vertices"] as PackedVector3Array).is_empty(), "Zero-height extrusion must return 0 vertices")

		var e_neg_h: Variant = mg_scr.call(&"extrude_polygon_prism", sq, -5.0)
		if assert_true(e_neg_h is Dictionary, "Negative-height extrusion must not crash"):
			for ev: Vector3 in (e_neg_h["vertices"] as PackedVector3Array):
				assert_true(ev.is_finite(), "Negative-height extrusion vertex must be finite")
			for en: Vector3 in (e_neg_h["normals"] as PackedVector3Array):
				assert_true(en.is_finite(), "Negative-height extrusion normal must be finite")

	# 3. Zero-length tangent, parallel-up frame, and degenerate smooth normals
	if _script_has_method(mg_scr, &"eval_cubic_bezier_tangent"):
		var bt_var: Variant = mg_scr.call(&"eval_cubic_bezier_tangent", Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.5)
		if assert_true(bt_var is Vector3, "Degenerate cubic Bezier tangent must return Vector3"):
			var bt: Vector3 = bt_var as Vector3
			assert_true(bt.is_finite(), "Degenerate cubic Bezier tangent must be finite")
			assert_approx(bt.length(), 1.0, 0.05, "Degenerate cubic Bezier tangent must fallback to unit vector")

	if _script_has_method(mg_scr, &"compute_up_stabilized_frame"):
		var f_zero_var: Variant = mg_scr.call(&"compute_up_stabilized_frame", Vector3.ZERO, Vector3.UP)
		var f_up_var: Variant = mg_scr.call(&"compute_up_stabilized_frame", Vector3.UP, Vector3.UP)
		if assert_true(f_zero_var is Basis and f_up_var is Basis, "Up-stabilized frame must return finite Basis on degenerate tangents"):
			var b0: Basis = f_zero_var as Basis
			var b1: Basis = f_up_var as Basis
			assert_true(b0.x.is_finite() and b0.y.is_finite() and b0.z.is_finite(), "Zero-tangent Basis must be finite")
			assert_true(b1.x.is_finite() and b1.y.is_finite() and b1.z.is_finite(), "Parallel-up Basis must be finite")

	if _script_has_method(mg_scr, &"compute_smooth_normals"):
		var sn_var: Variant = mg_scr.call(&"compute_smooth_normals", PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]), PackedInt32Array([0, 1, 2]))
		if assert_true(sn_var is PackedVector3Array, "Degenerate triangle normal calculation must return PackedVector3Array"):
			for nv: Vector3 in (sn_var as PackedVector3Array):
				assert_true(nv.is_finite(), "Degenerate smooth normal must be finite (no divide-by-zero NaN)")


# =============================================================================
# F06 — 8 Major Procedural Landmarks + Secondary Structures (6 Tests)
# =============================================================================

func _test_f06_bell_tower_origin_height_and_panopticon_alignment() -> void:
	var tower_node: Node = null
	var world_node: Node = instantiate_scene("res://world/MainWorld.tscn")
	if world_node != null:
		tower_node = _find_landmark_node(world_node, ["belltower", "bell_tower", "campanile"], Vector3.ZERO, 8.0)
	if tower_node == null:
		tower_node = _try_invoke_builder_script("res://procgen/BellTowerBuilder.gd", [&"build_bell_tower", &"build", &"generate"])
	if not assert_not_null(tower_node, "Bell Tower must be present in MainWorld.tscn or built by BellTowerBuilder.gd"):
		return

	if tower_node is Node3D:
		var root_pos: Vector3 = (tower_node as Node3D).global_position
		var root_xz: float = Vector2(root_pos.x, root_pos.z).length()
		assert_le(root_xz, 1.5, "Bell Tower root world XZ must lie within 1.5m of origin (0, 0)")

	var full_info: Dictionary = _compute_combined_world_aabb(tower_node)
	if assert_true(bool(full_info.get("valid", false)), "Bell Tower must have valid finite mesh geometry"):
		var full_bb: AABB = full_info["aabb"] as AABB
		var top_y: float = full_bb.position.y + full_bb.size.y
		assert_in_range(full_bb.position.y, -1.5, 0.5, "Bell Tower base Y must be grounded near 0.0 ([-1.5, +0.5]m)")
		assert_in_range(top_y, 47.0, 56.0, "Bell Tower top height Y must lie in [47.0, 56.0]m (canonical 49m + Eye)")

	var exclude_plaza: Array[String] = ["plaza", "pad", "ground", "coupler", "beam", "cone"]
	var shaft_info: Dictionary = _compute_combined_world_aabb(tower_node, exclude_plaza)
	if bool(shaft_info.get("valid", false)):
		var shaft_bb: AABB = shaft_info["aabb"] as AABB
		assert_in_range(shaft_bb.size.x, 10.0, 22.0, "Bell Tower shaft X span must lie near 14m ([10, 22]m)")
		assert_in_range(shaft_bb.size.z, 10.0, 22.0, "Bell Tower shaft Z span must lie near 14m ([10, 22]m)")

	var eye_hits: Array[Node] = find_nodes_by_class_or_name(tower_node, "Socket_PanopticonEye")
	if eye_hits.is_empty():
		eye_hits = find_nodes_by_class_or_name(tower_node, "PanopticonEye")
	if assert_gt(float(eye_hits.size()), 0.0, "Bell Tower must contain Panopticon Eye socket/node"):
		if assert_true(eye_hits[0] is Node3D, "Panopticon Eye node must be a Node3D"):
			var eye_gp: Vector3 = (eye_hits[0] as Node3D).global_position
			assert_le(Vector2(eye_gp.x, eye_gp.z).length(), 2.0, "Panopticon Eye XZ must align within 2.0m of (0, 0)")
			assert_in_range(eye_gp.y, 47.0, 54.0, "Panopticon Eye Y must align with global_panopticon_origin (0, 52, 0)")


func _test_f06_bell_tower_90m_boss_plaza_and_4_couplers_bounds() -> void:
	var root_fixture: Node = instantiate_scene("res://world/MainWorld.tscn")
	if root_fixture == null:
		root_fixture = _try_invoke_builder_script("res://procgen/BellTowerBuilder.gd", [&"build_bell_tower", &"build", &"generate"])
	if not assert_not_null(root_fixture, "BellTowerBuilder.gd or MainWorld.tscn must exist to verify plaza & 4 couplers"):
		return

	var raw_couplers: Array[Node] = find_nodes_by_class_or_name(root_fixture, "Coupler")
	var couplers: Array[Node3D] = []
	for n: Node in raw_couplers:
		if n is Node3D:
			var n3d: Node3D = n as Node3D
			# Skip nested child meshes inside an already-collected coupler parent
			var is_child_of_found: bool = false
			for existing: Node3D in couplers:
				if existing.is_ancestor_of(n3d):
					is_child_of_found = true
					break
			if not is_child_of_found and (has_mesh_geometry(n3d) or has_collision_shape(n3d)):
				couplers.append(n3d)

	assert_eq(couplers.size(), 4, "Bell Tower boss plaza must contain exactly 4 Resonance Couplers")

	var expected_quads: Array[Vector3] = [
		Vector3(28.0, 0.0, 28.0),
		Vector3(28.0, 0.0, -28.0),
		Vector3(-28.0, 0.0, 28.0),
		Vector3(-28.0, 0.0, -28.0),
	]
	var matched_quads: int = 0
	for qpos: Vector3 in expected_quads:
		var matched_node: Node3D = null
		for c_node: Node3D in couplers:
			var gp: Vector3 = c_node.global_position
			var xz_d: float = Vector2(gp.x - qpos.x, gp.z - qpos.z).length()
			if xz_d <= 3.0:
				matched_node = c_node
				break
		if assert_not_null(matched_node, "Must find Resonance Coupler within 3.0m XZ of %s" % str(qpos)):
			matched_quads += 1
			assert_true(has_mesh_geometry(matched_node), "Coupler at %s must have valid mesh geometry" % str(qpos))
			assert_true(has_collision_shape(matched_node), "Coupler at %s must have Jolt collision shape" % str(qpos))
			# Verify coupler collider is hitable by PROJ_PLAYER mask (0x9D)
			var col_objs: Array[Node] = find_nodes_by_class_or_name(matched_node, "CollisionObject3D")
			var targetable: bool = false
			for co: Node in col_objs:
				if co is CollisionObject3D and ((co as CollisionObject3D).collision_layer & 0x9D) != 0:
					targetable = true
					break
			assert_true(targetable, "Coupler at %s must be on a layer hit by PROJ_PLAYER (0x9D)" % str(qpos))

	assert_eq(matched_quads, 4, "All 4 canonical Resonance Coupler quadrants (+-28, 0, +-28) must be populated")

	# Verify 90m x 90m plaza spans at least [-42, +42] on X and Z
	await step_physics(2)
	var plaza_corners: Array[Vector3] = [
		Vector3(42.0, 0.0, 42.0),
		Vector3(42.0, 0.0, -42.0),
		Vector3(-42.0, 0.0, 42.0),
		Vector3(-42.0, 0.0, -42.0),
	]
	var aabb_info: Dictionary = _compute_combined_world_aabb(root_fixture)
	var plaza_bb_ok: bool = false
	if bool(aabb_info.get("valid", false)):
		var bb: AABB = aabb_info["aabb"] as AABB
		var bb_end: Vector3 = bb.position + bb.size
		plaza_bb_ok = (bb.position.x <= -42.0 and bb_end.x >= 42.0 and bb.position.z <= -42.0 and bb_end.z >= 42.0)

	var corner_hits: int = 0
	for cp: Vector3 in plaza_corners:
		var hit: Dictionary = _raycast_3d(Vector3(cp.x, 4.0, cp.z), Vector3(cp.x, -3.0, cp.z), 0x01)
		if not hit.is_empty():
			corner_hits += 1
	assert_true(plaza_bb_ok or corner_hits == 4, "Bell Tower 90x90m boss plaza must cover at least [-42, +42] XZ (bb_ok=%s, corner_hits=%d/4)" % [str(plaza_bb_ok), corner_hits])


func _test_f06_walc_accessible_interior_and_portico_bounds() -> void:
	var walc_node: Node = null
	var from_main_world: bool = false
	var world_node: Node = instantiate_scene("res://world/MainWorld.tscn")
	if world_node != null:
		walc_node = _find_landmark_node(world_node, ["walc", "wilmeth"], Vector3(105.0, 0.0, 55.0), 15.0)
		if walc_node != null:
			from_main_world = true
	if walc_node == null:
		walc_node = _try_invoke_builder_script("res://procgen/WalcBuilder.gd", [&"build_walc", &"build", &"generate"])
	if not assert_not_null(walc_node, "WALC must exist in MainWorld.tscn or be built by procgen/WalcBuilder.gd"):
		return

	var walc_center: Vector3 = Vector3.ZERO
	if walc_node is Node3D:
		walc_center = (walc_node as Node3D).global_position
		if from_main_world or walc_center.length() > 1.0:
			var dist_xz: float = Vector2(walc_center.x - 105.0, walc_center.z - 55.0).length()
			assert_le(dist_xz, 5.0, "WALC position must be within 5.0m of canonical (+105, 0, +55)")

	var bb_info: Dictionary = _compute_combined_world_aabb(walc_node)
	if assert_true(bool(bb_info.get("valid", false)), "WALC must have valid finite mesh geometry"):
		var bb: AABB = bb_info["aabb"] as AABB
		var minor_xz: float = minf(bb.size.x, bb.size.z)
		var major_xz: float = maxf(bb.size.x, bb.size.z)
		assert_in_range(minor_xz, 44.0, 74.0, "WALC minor footprint must be within ~20%% of 58m (got %.1fm)" % minor_xz)
		assert_in_range(major_xz, 58.0, 96.0, "WALC major footprint must be within ~20%% of 76m (got %.1fm)" % major_xz)
		assert_in_range(bb.size.y, 17.0, 29.0, "WALC height must lie in [17, 29]m (canonical 22m)")
		walc_center = Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)

	assert_true(has_collision_shape(walc_node), "WALC must have Jolt collision shapes")
	await step_physics(2)

	# 1. Interior rotunda clearance probe: NOT a single solid impassable box
	var eye_origin: Vector3 = Vector3(walc_center.x, 1.5, walc_center.z)
	var cardinal_dirs: Array[Vector3] = [
		Vector3(4.0, 0.0, 0.0),
		Vector3(-4.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 4.0),
		Vector3(0.0, 0.0, -4.0),
	]
	var clear_rays: int = 0
	for dvec: Vector3 in cardinal_dirs:
		var rhit: Dictionary = _raycast_3d(eye_origin, eye_origin + dvec, 0x01, true)
		if rhit.is_empty():
			clear_rays += 1
	assert_ge(float(clear_rays), 2.0, "WALC interior rotunda at Y=1.5m must be hollow/accessible (not trapped inside a solid box collider)")

	# 2. Ground floor collider near Y=0.0
	var floor_hit: Dictionary = _raycast_3d(Vector3(walc_center.x, 3.0, walc_center.z), Vector3(walc_center.x, -2.0, walc_center.z), 0x01)
	if assert_false(floor_hit.is_empty(), "WALC interior must have a walkable 1F ground floor collider"):
		var fy: float = (floor_hit["position"] as Vector3).y
		assert_in_range(fy, -0.5, 1.0, "WALC 1F interior floor elevation must lie near Y=0.0")

	# 3. 2F Mezzanine floor collider at Y in [4.0, 10.0] (probe center + rotunda ring offsets)
	var mezz_offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(12.0, 0.0), Vector2(-12.0, 0.0), Vector2(0.0, 12.0), Vector2(0.0, -12.0),
		Vector2(18.0, 0.0), Vector2(-18.0, 0.0), Vector2(0.0, 18.0), Vector2(0.0, -18.0),
		Vector2(14.0, 14.0), Vector2(-14.0, 14.0), Vector2(14.0, -14.0), Vector2(-14.0, -14.0),
	]
	var found_mezzanine: bool = false
	for off: Vector2 in mezz_offsets:
		var m_from: Vector3 = Vector3(walc_center.x + off.x, 11.0, walc_center.z + off.y)
		var m_to: Vector3 = Vector3(walc_center.x + off.x, 3.5, walc_center.z + off.y)
		var mhit: Dictionary = _raycast_3d(m_from, m_to, 0x01)
		if not mhit.is_empty():
			var my: float = (mhit["position"] as Vector3).y
			if my >= 4.0 and my <= 10.0:
				found_mezzanine = true
				break
	assert_true(found_mezzanine, "WALC must contain a walkable 2F Mezzanine floor collider at Y in [4.0, 10.0]m")


func _test_f06_all_8_landmarks_canonical_coordinates_and_footprint_bounds() -> void:
	var root_node: Node = instantiate_scene("res://world/MainWorld.tscn")
	if root_node == null:
		# Progressive fallback: build all landmark builders directly into sandbox
		var sb: Node3D = get_test_sandbox()
		var bt: Node = _try_invoke_builder_script("res://procgen/BellTowerBuilder.gd", [&"build_bell_tower", &"build", &"generate"])
		var wa: Node = _try_invoke_builder_script("res://procgen/WalcBuilder.gd", [&"build_walc", &"build", &"generate"])
		var ef: Node = _try_invoke_builder_script("res://procgen/EngineeringFountainBuilder.gd", [&"build_fountain", &"build_engineering_fountain", &"build", &"generate"])
		var hv: Node = _try_invoke_builder_script("res://procgen/HovdeHallBuilder.gd", [&"build_hovde", &"build_hovde_hall", &"build", &"generate"])
		var lb: Node = _try_invoke_builder_script("res://procgen/LandmarkBuilders.gd", [&"build_all_landmarks", &"build_landmarks", &"build", &"generate"])
		if bt != null or wa != null or ef != null or hv != null or lb != null:
			root_node = sb

	if not assert_not_null(root_node, "MainWorld.tscn or procedural landmark builders must exist"):
		return

	var landmarks: Array[Dictionary] = [
		{"label": "Bell Tower", "tokens": ["belltower", "bell_tower", "campanile"], "pos": Vector3(0.0, 0.0, 0.0), "tol": 10.0, "min_h": 45.0, "min_span": 10.0},
		{"label": "WALC", "tokens": ["walc", "wilmeth"], "pos": Vector3(105.0, 0.0, 55.0), "tol": 15.0, "min_h": 16.0, "min_span": 35.0},
		{"label": "Engineering Fountain", "tokens": ["fountain", "engineering_fountain", "engineeringfountain"], "pos": Vector3(35.0, 0.0, -175.0), "tol": 15.0, "min_h": 8.0, "min_span": 24.0},
		{"label": "Hovde Hall", "tokens": ["hovde"], "pos": Vector3(-25.0, 0.0, -135.0), "tol": 15.0, "min_h": 14.0, "min_span": 20.0},
		{"label": "Lawson CS", "tokens": ["lawson", "lwsn"], "pos": Vector3(-245.0, 0.0, -45.0), "tol": 18.0, "min_h": 12.0, "min_span": 30.0},
		{"label": "MSEE/Knoy/BIDC", "tokens": ["msee", "knoy", "bidc"], "pos": Vector3(225.0, 0.0, -140.0), "tol": 30.0, "min_h": 10.0, "min_span": 30.0},
		{"label": "PMU & Stewart Center", "tokens": ["pmu", "stew", "stewart", "union"], "pos": Vector3(160.0, 0.0, 230.0), "tol": 75.0, "min_h": 16.0, "min_span": 25.0},
		{"label": "Birck Nanotech", "tokens": ["birck", "nanotech"], "pos": Vector3(-275.0, 0.0, 335.0), "tol": 25.0, "min_h": 10.0, "min_span": 30.0},
	]

	for lm: Dictionary in landmarks:
		var lbl: String = String(lm["label"])
		var toks: Array[String] = []
		toks.assign(lm["tokens"])
		var target_pos: Vector3 = lm["pos"] as Vector3
		var tol: float = float(lm["tol"])
		var found: Node3D = _find_landmark_node(root_node, toks, target_pos, tol)
		if not assert_not_null(found, "Canonical landmark '%s' must exist near %s (tol=%.1fm)" % [lbl, str(target_pos), tol]):
			continue
		assert_true(has_mesh_geometry(found), "Landmark '%s' must have non-empty mesh geometry" % lbl)
		assert_true(has_collision_shape(found), "Landmark '%s' must have Jolt collision shapes" % lbl)
		var bb_info: Dictionary = _compute_combined_world_aabb(found)
		if assert_true(bool(bb_info.get("valid", false)), "Landmark '%s' AABB must be finite" % lbl):
			var bb: AABB = bb_info["aabb"] as AABB
			assert_in_range(bb.position.y, -2.5, 0.5, "Landmark '%s' must be grounded (base Y in [-2.5, +0.5], not floating)" % lbl)
			assert_ge(bb.position.y + bb.size.y, float(lm["min_h"]), "Landmark '%s' top height must meet canonical minimum %.1fm" % [lbl, float(lm["min_h"])])
			var max_span: float = maxf(bb.size.x, bb.size.z)
			assert_ge(max_span, float(lm["min_span"]), "Landmark '%s' footprint span must be >= %.1fm" % [lbl, float(lm["min_span"])])


func _test_f06_secondary_structures_and_spawn_coordinates() -> void:
	var root_node: Node = instantiate_scene("res://world/MainWorld.tscn")
	if root_node == null:
		root_node = _try_invoke_builder_script("res://procgen/LandmarkBuilders.gd", [&"build_all_landmarks", &"build_secondary_structures", &"build_landmarks", &"build", &"generate"])
	if not assert_not_null(root_node, "MainWorld.tscn or LandmarkBuilders.gd must exist to verify 6 secondary structures"):
		return

	var secondaries: Array[Dictionary] = [
		{"label": "BHEE Spawn", "tokens": ["bhee", "ee_building", "electrical"], "pos": Vector3(145.0, 0.0, -155.0)},
		{"label": "MATH", "tokens": ["math"], "pos": Vector3(-105.0, 0.0, 145.0)},
		{"label": "Elliott Hall", "tokens": ["elliott"], "pos": Vector3(-135.0, 0.0, -55.0)},
		{"label": "Purdue Armory", "tokens": ["armory"], "pos": Vector3(-190.0, 0.0, -285.0)},
		{"label": "State St West Checkpoint", "tokens": ["checkpoint", "state_st_west", "west_checkpoint"], "pos": Vector3(-320.0, 0.0, 285.0)},
		{"label": "Wabash/Chauncey Barricade", "tokens": ["wabash", "chauncey", "barricade", "east_seal"], "pos": Vector3(365.0, 0.0, 285.0)},
	]

	for sec: Dictionary in secondaries:
		var lbl: String = String(sec["label"])
		var toks: Array[String] = []
		toks.assign(sec["tokens"])
		var tpos: Vector3 = sec["pos"] as Vector3
		var found: Node3D = _find_landmark_node(root_node, toks, tpos, 15.0)
		if not assert_not_null(found, "Secondary structure '%s' must exist within 15.0m of %s" % [lbl, str(tpos)]):
			continue
		var bb_info: Dictionary = _compute_combined_world_aabb(found)
		if bool(bb_info.get("valid", false)):
			var ctr: Vector3 = (bb_info["aabb"] as AABB).get_center()
			assert_gt(Vector2(ctr.x, ctr.z).length(), 20.0, "Secondary structure '%s' must not be stuck at world origin (0,0,0)" % lbl)
		assert_true(has_mesh_geometry(found), "Secondary structure '%s' must have non-empty mesh geometry" % lbl)
		assert_true(has_collision_shape(found), "Secondary structure '%s' must have collision shapes" % lbl)


func _test_f06_arch_primitives_invalid_degenerate_params_guard() -> void:
	var ap_res: Resource = load_res("res://procgen/ArchPrimitives.gd")
	if not assert_not_null(ap_res, "res://procgen/ArchPrimitives.gd must exist and load"):
		return
	if not assert_true(ap_res is Script, "ArchPrimitives.gd must be a Script"):
		return
	var ap_scr: Script = ap_res as Script

	var target_obj: Object = ap_scr
	if ap_scr.can_instantiate():
		var inst_var: Variant = ap_scr.call(&"new")
		if inst_var is Node:
			get_test_sandbox().add_child(inst_var as Node)
			target_obj = inst_var as Object
		elif inst_var is Object:
			target_obj = inst_var as Object

	var methods: Array[Dictionary] = ap_scr.get_script_method_list()
	var builder_methods: Array[Dictionary] = []
	for minfo: Dictionary in methods:
		var mname: String = String(minfo.get("name", ""))
		if mname.begins_with("_"):
			continue
		var lm: String = mname.to_lower()
		if (
			lm.contains("column")
			or lm.contains("arch")
			or lm.contains("cornice")
			or lm.contains("mullion")
			or lm.contains("pediment")
			or lm.contains("pilaster")
			or lm.contains("build")
			or lm.contains("create")
			or lm.contains("make")
		):
			builder_methods.append(minfo)

	if not assert_gt(float(builder_methods.size()), 0.0, "ArchPrimitives.gd must expose public procedural geometry builder methods"):
		return

	var tested_degenerate: int = 0
	var tested_valid_min: int = 0

	for minfo: Dictionary in builder_methods:
		var mname: String = String(minfo.get("name", ""))
		var msn: StringName = StringName(mname)
		var call_target: Object = ap_scr if ap_scr.has_method(msn) else target_obj
		if not call_target.has_method(msn):
			continue

		var args_info: Array = minfo.get("args", []) as Array
		var zero_args: Array = []
		var neg_args: Array = []
		var min_valid_args: Array = []
		var supported: bool = true

		for arg_dict_var: Variant in args_info:
			if not (arg_dict_var is Dictionary):
				supported = false
				break
			var arg_d: Dictionary = arg_dict_var as Dictionary
			var atype: int = int(arg_d.get("type", TYPE_NIL))
			var aname: String = String(arg_d.get("name", "")).to_lower()
			match atype:
				TYPE_INT:
					zero_args.append(0)
					neg_args.append(-4)
					if aname.contains("seg") or aname.contains("flute") or aname.contains("side"):
						min_valid_args.append(3)
					else:
						min_valid_args.append(1)
				TYPE_FLOAT:
					zero_args.append(0.0)
					neg_args.append(-1.0)
					if aname.contains("rad") or aname.contains("thick") or aname.contains("bevel"):
						min_valid_args.append(0.1)
					else:
						min_valid_args.append(0.5)
				TYPE_BOOL:
					zero_args.append(false)
					neg_args.append(false)
					min_valid_args.append(true)
				TYPE_VECTOR2:
					zero_args.append(Vector2.ZERO)
					neg_args.append(Vector2(-1.0, -1.0))
					min_valid_args.append(Vector2(0.5, 0.5))
				TYPE_VECTOR3:
					zero_args.append(Vector3.ZERO)
					neg_args.append(Vector3(-1.0, -1.0, -1.0))
					min_valid_args.append(Vector3(0.5, 0.5, 0.5))
				TYPE_COLOR:
					zero_args.append(Color(1.0, 0.0, 0.0, 0.0))
					neg_args.append(Color(1.0, 0.0, 0.0, 0.0))
					min_valid_args.append(Color(1.0, 0.0, 0.0, 0.0))
				TYPE_TRANSFORM3D:
					zero_args.append(Transform3D.IDENTITY)
					neg_args.append(Transform3D.IDENTITY)
					min_valid_args.append(Transform3D.IDENTITY)
				TYPE_BASIS:
					zero_args.append(Basis.IDENTITY)
					neg_args.append(Basis.IDENTITY)
					min_valid_args.append(Basis.IDENTITY)
				TYPE_OBJECT:
					var cls_name: String = String(arg_d.get("class_name", ""))
					if cls_name == "SurfaceTool":
						var st0: SurfaceTool = SurfaceTool.new()
						st0.begin(Mesh.PRIMITIVE_TRIANGLES)
						var st1: SurfaceTool = SurfaceTool.new()
						st1.begin(Mesh.PRIMITIVE_TRIANGLES)
						var st2: SurfaceTool = SurfaceTool.new()
						st2.begin(Mesh.PRIMITIVE_TRIANGLES)
						zero_args.append(st0)
						neg_args.append(st1)
						min_valid_args.append(st2)
					elif cls_name == "Material" or cls_name == "ShaderMaterial" or cls_name == "StandardMaterial3D":
						zero_args.append(null)
						neg_args.append(null)
						min_valid_args.append(null)
					else:
						supported = false
						break
				_:
					supported = false
					break

		if not supported or args_info.is_empty():
			continue

		var out_zero: Variant = call_target.callv(msn, zero_args)
		var out_neg: Variant = call_target.callv(msn, neg_args)
		tested_degenerate += 1

		for deg_out: Variant in [out_zero, out_neg]:
			if deg_out is Mesh and (deg_out as Mesh).get_surface_count() > 0:
				var rep_deg: Dictionary = _inspect_mesh_surfaces_strict(deg_out as Mesh, "ArchPrimitives.%s(degenerate)" % mname)
				assert_true(bool(rep_deg.get("ok", false)), String(rep_deg.get("error", "Degenerate mesh error")))
			elif deg_out is Node:
				get_test_sandbox().add_child(deg_out as Node)
				for mi_d: MeshInstance3D in _collect_mesh_instances(deg_out as Node):
					if mi_d.mesh != null and mi_d.mesh.get_surface_count() > 0:
						var rep_n: Dictionary = _inspect_mesh_surfaces_strict(mi_d.mesh, "ArchPrimitives.%s(degenerate)" % mname)
						assert_true(bool(rep_n.get("ok", false)), String(rep_n.get("error", "Degenerate node mesh error")))

		var out_min: Variant = call_target.callv(msn, min_valid_args)
		if out_min is Mesh and (out_min as Mesh).get_surface_count() > 0:
			var rep_ok: Dictionary = _inspect_mesh_surfaces_strict(out_min as Mesh, "ArchPrimitives.%s(min_valid)" % mname)
			assert_true(bool(rep_ok.get("ok", false)), String(rep_ok.get("error", "Min-valid mesh error")))
			tested_valid_min += 1
		elif out_min is Node:
			get_test_sandbox().add_child(out_min as Node)
			if has_mesh_geometry(out_min as Node):
				tested_valid_min += 1
		elif out_min is Dictionary and out_min.has("vertices"):
			var verts_v: Variant = out_min["vertices"]
			if verts_v is PackedVector3Array and not (verts_v as PackedVector3Array).is_empty():
				tested_valid_min += 1
		else:
			# Check if a SurfaceTool argument received valid vertices
			for arg_v: Variant in min_valid_args:
				if arg_v is SurfaceTool:
					var committed: ArrayMesh = (arg_v as SurfaceTool).commit()
					if committed != null and committed.get_surface_count() > 0:
						var rep_st: Dictionary = _inspect_mesh_surfaces_strict(committed, "ArchPrimitives.%s(SurfaceTool)" % mname)
						assert_true(bool(rep_st.get("ok", false)), String(rep_st.get("error", "SurfaceTool mesh error")))
						tested_valid_min += 1
						break

	assert_gt(float(tested_degenerate), 0.0, "Must exercise degenerate (0/negative) params on >= 1 ArchPrimitives builder method")
	assert_gt(float(tested_valid_min), 0.0, "ArchPrimitives must generate valid non-empty finite geometry for minimum legal bounds")
