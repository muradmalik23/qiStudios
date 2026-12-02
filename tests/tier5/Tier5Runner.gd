extends Node

# Headless Tier-5 Adversarial Test Runner for Protocol: Boilermaker (Milestone M6 Phase 2).
# Executes all 38 white-box adversarial tests (T5_01..T5_38) in isolated per-test sandboxes,
# verifies zero orphan-node deltas and zero EventBus listener leaks, prints per-test status
# plus machine-readable TIER5_RESULT, and exits cleanly with 0 only on 38/38 PASS.

const SUITE_SCRIPT_PATH: String = "res://tests/tier5/Tier5AdversarialSuite.gd"
const EXPECTED_TEST_COUNT: int = 38


func _ready() -> void:
	call_deferred(&"_execute")


func _execute() -> void:
	var start_ms: int = Time.get_ticks_msec()
	print("[T5] Protocol: Boilermaker Tier-5 Adversarial Suite starting...")

	if not ResourceLoader.exists(SUITE_SCRIPT_PATH):
		print("[T5 FAIL] Missing suite script: %s" % SUITE_SCRIPT_PATH)
		print("TIER5_RESULT: PASSED=0/%d FAILED=%d" % [EXPECTED_TEST_COUNT, EXPECTED_TEST_COUNT])
		await _quit_cleanly(1)
		return

	var res: Resource = ResourceLoader.load(SUITE_SCRIPT_PATH)
	if res == null or not (res is Script):
		print("[T5 FAIL] Failed to load Script resource: %s" % SUITE_SCRIPT_PATH)
		print("TIER5_RESULT: PASSED=0/%d FAILED=%d" % [EXPECTED_TEST_COUNT, EXPECTED_TEST_COUNT])
		await _quit_cleanly(1)
		return

	var suite_script: Script = res as Script
	if not suite_script.can_instantiate():
		print("[T5 FAIL] Suite script cannot instantiate: %s" % SUITE_SCRIPT_PATH)
		print("TIER5_RESULT: PASSED=0/%d FAILED=%d" % [EXPECTED_TEST_COUNT, EXPECTED_TEST_COUNT])
		await _quit_cleanly(1)
		return

	var inst_var: Variant = suite_script.call(&"new")
	if not (inst_var is Node):
		if inst_var is Object and not (inst_var is RefCounted):
			(inst_var as Object).free()
		print("[T5 FAIL] Suite script did not instantiate a Node: %s" % SUITE_SCRIPT_PATH)
		print("TIER5_RESULT: PASSED=0/%d FAILED=%d" % [EXPECTED_TEST_COUNT, EXPECTED_TEST_COUNT])
		await _quit_cleanly(1)
		return

	var suite_node: Node = inst_var as Node
	suite_node.name = "Tier5AdversarialSuite"
	add_child(suite_node)

	@warning_ignore("redundant_await")
	var report_var: Variant = await suite_node.call(&"run_suite")

	if is_instance_valid(suite_node):
		suite_node.queue_free()
	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	if not (report_var is Dictionary):
		print("[T5 FAIL] Tier5AdversarialSuite.run_suite() did not return Dictionary")
		print("TIER5_RESULT: PASSED=0/%d FAILED=%d" % [EXPECTED_TEST_COUNT, EXPECTED_TEST_COUNT])
		await _quit_cleanly(1)
		return

	var report: Dictionary = report_var as Dictionary
	var total: int = int(report.get("total", 0))
	var passed: int = int(report.get("passed", 0))
	var failed: int = int(report.get("failed", 0))
	var results_var: Variant = report.get("results", [])

	if results_var is Array:
		for item: Variant in (results_var as Array):
			if item is Dictionary:
				var r: Dictionary = item as Dictionary
				var r_id: String = str(r.get("id", "T5_UNKNOWN"))
				var r_title: String = str(r.get("title", ""))
				var r_pass: bool = bool(r.get("passed", false))
				var r_ms: int = int(r.get("duration_ms", 0))
				var tag: String = "[T5 PASS]" if r_pass else "[T5 FAIL]"
				print("%s %s — %s (%d ms)" % [tag, r_id, r_title, r_ms])
				if not r_pass:
					var errs_var: Variant = r.get("errors", [])
					if errs_var is Array:
						for err_item: Variant in (errs_var as Array):
							print("    -> %s" % str(err_item))

	var dur_ms: int = Time.get_ticks_msec() - start_ms
	print("[T5 SUMMARY] total=%d passed=%d failed=%d duration_ms=%d" % [total, passed, failed, dur_ms])
	print("TIER5_RESULT: PASSED=%d/%d FAILED=%d" % [passed, total, failed])

	var exit_code: int = 0 if (total == EXPECTED_TEST_COUNT and failed == 0 and passed == EXPECTED_TEST_COUNT) else 1
	await _quit_cleanly(exit_code)


func _quit_cleanly(code: int) -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
		await tree.process_frame
		await tree.process_frame
		tree.quit(code)
