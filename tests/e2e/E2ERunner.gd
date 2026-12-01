extends Node

# Scene-mounted E2E runner preserving all 9 project.godot Autoloads & 120 Hz Jolt Physics.
# Zero compile-time coupling to implementation or sibling tier suites.

const BASE_TEST_SCRIPT: String = "res://tests/e2e/E2ETestBase.gd"

const TIER_SUITES: Dictionary = {
	1: "res://tests/e2e/Tier1FeatureSuite.gd",
	2: "res://tests/e2e/Tier2BoundarySuite.gd",
	3: "res://tests/e2e/Tier3PairwiseSuite.gd",
	4: "res://tests/e2e/Tier4WorkloadSuite.gd",
}


func _ready() -> void:
	call_deferred(&"_execute")


func _execute() -> void:
	var run_start_ms: int = Time.get_ticks_msec()
	var parsed: Dictionary = _parse_cli_args(OS.get_cmdline_user_args())

	if not bool(parsed.get("ok", false)):
		print("[FAIL] [E2E] CLI error: %s" % str(parsed.get("error", "unknown argument error")))
		await _quit_cleanly(1)
		return

	var requested_tiers: Array[int] = []
	requested_tiers.assign(parsed.get("tiers", []))
	var filter_substr: String = str(parsed.get("filter", ""))
	var json_out: String = str(parsed.get("json_out", ""))

	print("[E2E] Protocol: Boilermaker E2E Runner starting (tiers=%s, filter='%s')" % [
		str(requested_tiers), filter_substr,
	])

	var baseline_helper: Node = _create_baseline_helper()
	var autoload_baseline: Dictionary = {}
	if baseline_helper != null:
		add_child(baseline_helper)
		if baseline_helper.has_method(&"capture_autoload_baseline"):
			var cap_var: Variant = baseline_helper.call(&"capture_autoload_baseline")
			if cap_var is Dictionary:
				autoload_baseline = cap_var as Dictionary

	var grand_total: int = 0
	var grand_passed: int = 0
	var grand_failed: int = 0
	var suite_reports: Array[Dictionary] = []

	for tier_num: int in requested_tiers:
		var script_path: String = str(TIER_SUITES.get(tier_num, ""))
		var report: Dictionary = await _run_single_tier(tier_num, script_path, filter_substr)
		suite_reports.append(report)

		# Restore pristine autoload & AudioServer baseline between EVERY tier AND after the final tier
		if baseline_helper != null and is_instance_valid(baseline_helper) and baseline_helper.has_method(&"restore_autoload_baseline"):
			baseline_helper.call(&"restore_autoload_baseline", autoload_baseline)
		var tree_after: SceneTree = get_tree()
		if tree_after != null:
			await tree_after.process_frame

		var t_total: int = int(report.get("total", 0))
		var t_passed: int = int(report.get("passed", 0))
		var t_failed: int = int(report.get("failed", 0))
		var t_dur: int = int(report.get("duration_ms", 0))
		var t_name: String = str(report.get("suite", "Tier%d" % tier_num))

		var results_raw: Variant = report.get("results", [])
		if results_raw is Array:
			for res_item: Variant in (results_raw as Array):
				if res_item is Dictionary:
					var r: Dictionary = res_item as Dictionary
					var r_pass: bool = bool(r.get("passed", false))
					var r_id: String = str(r.get("id", "unknown"))
					var r_feat: String = str(r.get("feature", "UNKNOWN"))
					var r_dur: int = int(r.get("duration_ms", 0))
					var tag: String = "[PASS]" if r_pass else "[FAIL]"
					print("%s [T%d] [%s] %s (%d ms)" % [tag, tier_num, r_feat, r_id, r_dur])
					if not r_pass:
						var errs_raw: Variant = r.get("errors", [])
						if errs_raw is Array:
							for e: Variant in (errs_raw as Array):
								print("    -> %s" % str(e))

		print("[TIER %d SUMMARY] suite=%s total=%d passed=%d failed=%d duration_ms=%d" % [
			tier_num, t_name, t_total, t_passed, t_failed, t_dur,
		])

		grand_total += t_total
		grand_passed += t_passed
		grand_failed += t_failed

	if baseline_helper != null and is_instance_valid(baseline_helper):
		baseline_helper.queue_free()

	var grand_dur_ms: int = Time.get_ticks_msec() - run_start_ms
	if grand_total <= 0:
		print("[FAIL] [E2E] Zero tests executed (tiers=%s, filter='%s')" % [
			str(requested_tiers), filter_substr,
		])

	var io_error: bool = false
	var overall_pass: bool = (grand_total > 0 and grand_failed == 0)

	if not json_out.is_empty():
		var payload: Dictionary = {
			"schema_version": "1.0",
			"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
			"tiers_requested": requested_tiers,
			"filter": filter_substr,
			"total": grand_total,
			"passed": grand_passed,
			"failed": grand_failed,
			"duration_ms": grand_dur_ms,
			"pass": overall_pass,
			"suites": suite_reports,
		}
		var write_err: String = _write_json_report(json_out, payload)
		if not write_err.is_empty():
			io_error = true
			print("[FAIL] [E2E] %s" % write_err)
		else:
			print("[E2E] JSON report written: %s" % _resolve_output_path(json_out))

	print("[E2E SUMMARY] tiers=%s filter=\"%s\" total=%d passed=%d failed=%d duration_ms=%d status=%s" % [
		str(requested_tiers),
		filter_substr,
		grand_total,
		grand_passed,
		grand_failed,
		grand_dur_ms,
		"PASS" if (overall_pass and not io_error) else "FAIL",
	])

	var exit_code: int = 0 if (overall_pass and not io_error) else 1
	await _quit_cleanly(exit_code)


func _run_single_tier(tier_num: int, script_path: String, filter_substr: String) -> Dictionary:
	var start_ms: int = Time.get_ticks_msec()
	if script_path.is_empty():
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_config",
			"No suite script path mapped for tier %d" % tier_num, start_ms)

	if not ResourceLoader.exists(script_path) and not FileAccess.file_exists(script_path):
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_missing",
			"Suite script does not exist: %s" % script_path, start_ms)

	var res: Resource = ResourceLoader.load(script_path)
	if res == null or not (res is Script):
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_load",
			"Failed to load Script resource: %s" % script_path, start_ms)

	var script_obj: Script = res as Script
	if not script_obj.can_instantiate():
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_compile",
			"Suite script failed compilation / cannot instantiate: %s" % script_path, start_ms)

	var instance_var: Variant = script_obj.call(&"new")
	if not is_instance_valid(instance_var) or not (instance_var is Node):
		if is_instance_valid(instance_var) and instance_var is Object and not (instance_var is RefCounted):
			(instance_var as Object).free()
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_type",
			"Suite script does not instantiate a Node: %s" % script_path, start_ms)

	var suite_node: Node = instance_var as Node
	if not suite_node.has_method(&"run_suite"):
		suite_node.free()
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_contract",
			"Suite node missing run_suite() method: %s" % script_path, start_ms)

	add_child(suite_node)
	@warning_ignore("redundant_await")
	var report_var: Variant = await suite_node.call(&"run_suite", filter_substr)
	if is_instance_valid(suite_node):
		suite_node.queue_free()
	await get_tree().process_frame

	if typeof(report_var) != TYPE_DICTIONARY:
		return _make_infra_failure(tier_num, "Tier%d" % tier_num, "suite_report",
			"Suite run_suite() did not return a Dictionary: %s" % script_path, start_ms)

	var report: Dictionary = report_var as Dictionary
	var t_total: int = int(report.get("total", 0))
	if filter_substr.strip_edges().is_empty() and t_total <= 0:
		return _make_infra_failure(tier_num, str(report.get("suite", "Tier%d" % tier_num)),
			"suite_empty",
			"Suite registered 0 tests (unfiltered run must execute >= 1 test): %s" % script_path,
			start_ms)

	return report


func _make_infra_failure(tier_num: int, suite_name: String, err_id: String, msg: String, start_ms: int) -> Dictionary:
	var dur: int = Time.get_ticks_msec() - start_ms
	var errs: Array[String] = [msg]
	var results: Array[Dictionary] = [{
		"id": err_id,
		"feature": "INFRA",
		"passed": false,
		"errors": errs,
		"duration_ms": dur,
	}]
	return {
		"suite": suite_name,
		"tier": tier_num,
		"total": 1,
		"passed": 0,
		"failed": 1,
		"duration_ms": dur,
		"results": results,
	}


func _parse_cli_args(args: PackedStringArray) -> Dictionary:
	var tier_spec: String = "all"
	var filter_val: String = ""
	var json_out: String = ""

	var i: int = 0
	while i < args.size():
		var raw: String = args[i].strip_edges()
		if raw == "--tier":
			if i + 1 >= args.size():
				return {"ok": false, "error": "Missing value after --tier"}
			tier_spec = args[i + 1].strip_edges()
			i += 2
		elif raw.begins_with("--tier="):
			tier_spec = raw.substr(7).strip_edges()
			i += 1
		elif raw == "--filter":
			if i + 1 >= args.size():
				return {"ok": false, "error": "Missing value after --filter"}
			filter_val = args[i + 1]
			i += 2
		elif raw.begins_with("--filter="):
			filter_val = raw.substr(9)
			i += 1
		elif raw == "--json-out":
			if i + 1 >= args.size():
				return {"ok": false, "error": "Missing value after --json-out"}
			json_out = args[i + 1].strip_edges()
			i += 2
		elif raw.begins_with("--json-out="):
			json_out = raw.substr(11).strip_edges()
			i += 1
		else:
			# Ignore unknown passthrough flags cleanly only if not a malformed flag
			i += 1

	var tiers: Array[int] = []
	var lower_spec: String = tier_spec.to_lower()
	if lower_spec.is_empty():
		return {"ok": false, "error": "Empty --tier specification"}
	elif lower_spec == "all":
		tiers = [1, 2, 3, 4]
	else:
		var parts: PackedStringArray = lower_spec.split(",", true)
		if parts.is_empty():
			return {"ok": false, "error": "Empty --tier specification"}
		for part: String in parts:
			var tok: String = part.strip_edges()
			if tok.is_empty():
				return {"ok": false, "error": "Malformed --tier list '%s' (empty segment)" % tier_spec}
			elif tok == "all":
				return {"ok": false, "error": "Malformed --tier list '%s' ('all' cannot be combined with other tier tokens)" % tier_spec}
			elif tok.is_valid_int() and str(tok.to_int()) == tok:
				var n: int = tok.to_int()
				if not TIER_SUITES.has(n):
					return {"ok": false, "error": "Invalid tier '%s' (expected 1, 2, 3, 4, or all)" % tok}
				if tiers.has(n):
					return {"ok": false, "error": "Duplicate tier '%d' in --tier list '%s'" % [n, tier_spec]}
				tiers.append(n)
			else:
				return {"ok": false, "error": "Invalid --tier token '%s' (expected 1, 2, 3, 4, or all)" % tok}

	return {
		"ok": true,
		"tiers": tiers,
		"filter": filter_val,
		"json_out": json_out,
	}


func _create_baseline_helper() -> Node:
	if not ResourceLoader.exists(BASE_TEST_SCRIPT) and not FileAccess.file_exists(BASE_TEST_SCRIPT):
		return null
	var res: Resource = ResourceLoader.load(BASE_TEST_SCRIPT)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var inst: Variant = scr.call(&"new")
	if is_instance_valid(inst) and inst is Node:
		return inst as Node
	if is_instance_valid(inst) and inst is Object and not (inst is RefCounted):
		(inst as Object).free()
	return null


func _resolve_output_path(path_in: String) -> String:
	var p: String = path_in.strip_edges().replace("\\", "/")
	if p.begins_with("user://") or p.begins_with("res://"):
		return ProjectSettings.globalize_path(p).replace("\\", "/")
	if p.is_absolute_path():
		return p
	var root_abs: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	return root_abs.path_join(p)


func _write_json_report(path_in: String, payload: Dictionary) -> String:
	var abs_path: String = _resolve_output_path(path_in)
	if abs_path.is_empty():
		return "Resolved JSON output path is empty"
	var parent_dir: String = abs_path.get_base_dir()
	if not parent_dir.is_empty():
		var mk_err: int = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mk_err != OK:
			return "Failed to create directory '%s' (err=%d)" % [parent_dir, mk_err]
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return "Failed to open JSON output file '%s' (err=%d)" % [abs_path, FileAccess.get_open_error()]
	f.store_string(JSON.stringify(payload, "  "))
	f.close()
	return ""


func _quit_cleanly(code: int) -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
		tree.quit(code)
